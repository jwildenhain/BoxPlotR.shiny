#!/usr/bin/env python3
"""Run as root on TyersChem2, after installing matching php8.5-fpm."""
from pathlib import Path
import shutil, subprocess

backup = Path('/var/lib/tyerschem-availability/apache-before-fpm')
backup.mkdir(exist_ok=False)
for source in ['/etc/php/8.5/fpm/php.ini', '/etc/php/8.5/fpm/pool.d/www.conf',
               '/etc/apache2/mods-available/mpm_prefork.conf']:
    shutil.copy2(source, backup / Path(source).name)
shutil.copy2('/etc/php/8.5/apache2/php.ini', '/etc/php/8.5/fpm/php.ini')
for source in Path('/etc/php/8.5/apache2/conf.d').glob('*.ini'):
    dest = Path('/etc/php/8.5/fpm/conf.d') / source.name
    if not dest.exists():
        shutil.copy2(source, dest)
pool = Path('/etc/php/8.5/fpm/pool.d/www.conf')
text = pool.read_text()
import re
text = re.sub(r'^pm = .*$', 'pm = ondemand', text, flags=re.M)
text = re.sub(r'^pm.max_children = .*$', 'pm.max_children = 4', text, flags=re.M)
text += '\n; Bound ChemGrid PHP/DB work independently of Apache connections.\npm.process_idle_timeout = 30s\npm.max_requests = 500\n'
pool.write_text(text)
subprocess.run(['php-fpm8.5', '-t'], check=True)
subprocess.run(['systemctl', 'restart', 'php8.5-fpm'], check=True)
subprocess.run(['a2enmod', 'proxy_fcgi'], check=True)
# Private listener only: production vhosts and handlers remain unchanged.
stage = '''Listen 127.0.0.1:8086
<VirtualHost 127.0.0.1:8086>
    ServerName chemgrid-fpm-stage.local
    DocumentRoot /var/www/chemgrid/backend/public
    DirectoryIndex index.php
    <Directory /var/www/chemgrid/backend/public>
        Options -Indexes
        AllowOverride None
        Require local
        FallbackResource /index.php
        <FilesMatch "\\.ph(?:ar|p|tml)$">
            SetHandler "proxy:unix:/run/php/php8.5-fpm.sock|fcgi://localhost"
        </FilesMatch>
    </Directory>
    ErrorLog /var/log/apache2/fpm-stage-error.log
    CustomLog /var/log/apache2/fpm-stage-access.log combined
</VirtualHost>
'''
Path('/etc/apache2/conf-available/chemgrid-fpm-stage.conf').write_text(stage)
subprocess.run(['a2enconf', 'chemgrid-fpm-stage'], check=True)
subprocess.run(['apachectl', 'configtest'], check=True)
subprocess.run(['systemctl', 'reload', 'apache2'], check=True)
print('FPM staging available on loopback 8086; production PHP unchanged.')
