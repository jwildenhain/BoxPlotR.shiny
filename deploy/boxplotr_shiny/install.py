#!/usr/bin/env python3
"""Stage an isolated runtime. Does not change Apache or restart shared Shiny."""
from pathlib import Path
import shutil
import subprocess

source = Path('/opt/shiny-server')
target = Path('/opt/boxplotr-shiny-server')
bundle = Path(__file__).resolve().parent
assert not target.exists(), 'Runtime already exists; review before upgrading'
original = (source / 'lib/proxy/http.js').read_text()
marker = '      const isAppPage = !worker && url_util.isAppPagePath(pathname);'
timer = 'wrk.pushPendingReleaseTimer(45 * 1000);'
assert original.count(marker) == 1 and original.count(timer) == 1
patched = original.replace("var http = require('http');", "var http = require('http');\nvar admitHomepage = require('./boxplotr-admission').createLimiter();")
patched = patched.replace(marker, marker + '''

      // Only this isolated server is patched. Assets, uploads, downloads and
      // established SockJS sessions are not subject to the homepage limiter.
      if (pathname === '/' && !admitHomepage(req)) {
        req.resume();
        res.writeHead(429, {
          'Content-Type': 'text/plain; charset=utf-8',
          'Cache-Control': 'no-store',
          'Retry-After': '5'
        });
        res.end('Too many page reloads. Please wait five seconds and try again.');
        return;
      }
''')
patched = patched.replace(timer, 'wrk.pushPendingReleaseTimer(15 * 1000);')
target.mkdir(mode=0o755)
for item in source.iterdir():
    if item.name == 'lib':
        shutil.copytree(item, target / item.name)
    else:
        (target / item.name).symlink_to(item)
(target / 'lib/proxy/http.js').write_text(patched)
shutil.copy2(bundle / 'admission.js', target / 'lib/proxy/boxplotr-admission.js')
shutil.copy2(bundle / 'shiny-server.conf', '/etc/shiny-server/boxplotr.conf')
shutil.copy2(bundle / 'boxplotr-shiny.service', '/etc/systemd/system/boxplotr-shiny.service')
Path('/var/log/boxplotr-shiny').mkdir(mode=0o755, exist_ok=True)
subprocess.run(['/opt/shiny-server/ext/node/bin/node', '--check', str(target / 'lib/proxy/http.js')], check=True)
subprocess.run(['systemctl', 'daemon-reload'], check=True)
subprocess.run(['systemctl', 'enable', '--now', 'boxplotr-shiny'], check=True)
print('Isolated service staged; Apache routes unchanged.')
