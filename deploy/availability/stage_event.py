"""Root-only, loopback Apache event-MPM qualification using copied live vhosts."""
import os, pathlib, re, shutil, subprocess, json
root=pathlib.Path('/var/lib/tyerschem-availability/event-20261207')
root.mkdir(mode=0o700,exist_ok=True)
stage=root/'apache2'
assert not stage.exists(), 'staging config already exists'
shutil.copytree('/etc/apache2',stage,symlinks=False)
for path in stage.rglob('*'):
    if path.is_file():
        try: text=path.read_text()
        except UnicodeDecodeError: continue
        text=text.replace('/etc/apache2',str(stage))
        text=re.sub(r'(<VirtualHost\s+)([^>]+)',lambda m:m[1]+m[2].replace(':443',':18443').replace(':80',':18086'),text)
        path.write_text(text)
(stage/'ports.conf').write_text('Listen 127.0.0.1:18086\nListen 127.0.0.1:18443\n')
for p in (stage/'mods-enabled').glob('mpm_prefork.*'):p.unlink()
shutil.copy2(stage/'mods-available/mpm_event.load',stage/'mods-enabled/mpm_event.load')
shutil.copy2(root/'mpm_event_tyerschem.conf',stage/'mods-enabled/mpm_event.conf')
for name in ('run','lock','log'):(root/name).mkdir(exist_ok=True)
env=dict(os.environ,APACHE_RUN_DIR=str(root/'run'),APACHE_LOCK_DIR=str(root/'lock'),
         APACHE_PID_FILE=str(root/'run/apache2.pid'),APACHE_LOG_DIR=str(root/'log'),
         APACHE_RUN_USER='www-data',APACHE_RUN_GROUP='www-data')
(root/'env.json').write_text(json.dumps({k:v for k,v in env.items() if k.startswith('APACHE_')}))
args=['/usr/sbin/apache2','-d',str(stage),'-f',str(stage/'apache2.conf')]
subprocess.run(args+['-t'],env=env,check=True)
subprocess.run(args+['-k','start'],env=env,check=True)
print('Loopback event staging started on 18086 / 18443')
