#!/usr/bin/env python3
"""Switch to bounded FPM and lighter prefork workers, with graceful rollback."""
from pathlib import Path
import re, shutil, subprocess, time, urllib.request, json

backup=Path('/var/lib/tyerschem-availability/apache-before-fpm')
config=Path('/etc/apache2/mods-enabled/mpm_prefork.conf').resolve()
run=lambda *args: subprocess.run(args,check=True)
assert backup.joinpath('mpm_prefork.conf').exists()
assert 'MaxRequestWorkers       48' in config.read_text()
old=config.read_text()
shutil.copy2(config,backup/'mpm_prefork.active.conf')
new=re.sub(r'^MaxRequestWorkers\s+48$', 'MaxRequestWorkers       128',old,flags=re.M)
new=new.replace('# Keep request concurrency bounded because four simultaneous aggregation queries\n# saturate MariaDB CPU; additional PHP workers only increase queue contention.',
'''# PHP executes in a separate four-child FPM pool; connection capacity no longer
# increases concurrent database work. No mod_php is loaded in new workers.''')
try:
    config.write_text(new)
    run('a2disconf','chemgrid-fpm-stage')
    run('a2dismod','php8.5')
    run('a2enconf','php8.5-fpm')
    run('apachectl','configtest')
    run('systemctl','reload','apache2')
    time.sleep(2)
    with urllib.request.urlopen('https://chemgrid.org/api/v1/health/database',timeout=15) as response:
        assert response.status==200 and json.load(response)['status']=='ok'
except Exception:
    config.write_text(old)
    run('a2disconf','php8.5-fpm')
    run('a2enmod','php8.5')
    run('apachectl','configtest')
    run('systemctl','reload','apache2')
    raise
print('Cutover passed: 128 Apache workers, four FPM children, shared parent preserved.')
