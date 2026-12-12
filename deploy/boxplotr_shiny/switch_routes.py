#!/usr/bin/env python3
"""Switch only BoxPlotR upstreams; keep exact backups and test before reload."""
from pathlib import Path
import shutil
import subprocess
import datetime

backup = Path('/var/lib/boxplotr-availability-20261119') / ('apache-backup-' + datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ'))
backup.mkdir()
changed = []
for name in ['boxplotr.conf', 'boxplotr-le-ssl.conf', '000-chemgrid.conf', '000-chemgrid-le-ssl.conf', 'shiny-le-ssl.conf']:
    path = (Path('/etc/apache2/sites-enabled') / name).resolve()
    old = path.read_text()
    if name == 'shiny-le-ssl.conf':
        marker = '    ProxyPassMatch ^/(.+)/websocket$'
        assert old.count(marker) == 1
        new = old.replace(marker, '''    # BoxPlotR has its own admission limits and pending timeout.
    ProxyPassMatch ^/(boxplotr(?:/.+)?)/websocket$ ws://127.0.0.1:3839/$1/websocket
    ProxyPass /boxplotr/ http://127.0.0.1:3839/boxplotr/
    ProxyPassReverse /boxplotr/ http://127.0.0.1:3839/boxplotr/
''' + marker)
    else:
        new = ''.join(line.replace(':3838/', ':3839/') if 'boxplotr' in line and 'ProxyPass' in line else line for line in old.splitlines(keepends=True))
        assert new.count(':3839/') == 3, name
    shutil.copy2(path, backup / name)
    changed.append((path, old))
    path.write_text(new)
try:
    subprocess.run(['apachectl', 'configtest'], check=True)
    subprocess.run(['systemctl', 'reload', 'apache2'], check=True)
except Exception:
    for path, old in changed:
        path.write_text(old)
    subprocess.run(['apachectl', 'configtest'], check=True)
    subprocess.run(['systemctl', 'reload', 'apache2'], check=True)
    raise
print('BoxPlotR routes switched. Backup:', backup)
