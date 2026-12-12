"""One-time reviewed cutover; run only after stage and production-R tests pass."""
import pathlib,subprocess,shutil,hashlib,time,json,os
root=pathlib.Path('/var/lib/tyerschem-availability/event-20261207')
backup=root/'before';backup.mkdir(mode=0o700,exist_ok=True)
def run(*args):
    r=subprocess.run(args,capture_output=True,text=True)
    if r.returncode: raise RuntimeError(str(args)+': '+r.stdout+r.stderr)
    return r
app=pathlib.Path('/srv/shiny-server/boxplotr')
assert hashlib.sha256((app/'server.R').read_bytes()).hexdigest()=='03f296db41dc490b74dfcb8c88c0144a7d00d04c85c73734eb72e2a3a30e6b9c'
mods=run('apachectl','-M').stdout
assert 'mpm_prefork_module' in mods and 'php_module' not in mods
for src,name in [(app/'server.R','server.R'),(pathlib.Path('/etc/apache2/mods-enabled/mpm_prefork.conf'),'prefork.active.conf'),
                 (pathlib.Path('/etc/apache2/mods-available/mpm_event.conf'),'event.available.conf')]:
    if not (backup/name).exists(): shutil.copy2(src,backup/name)
assert not (app/'BoxPlotR_data.R').exists() or (app/'BoxPlotR_data.R').read_bytes()==(root/'input-fix/BoxPlotR_data.R').read_bytes()
before={s:run('systemctl','show',s,'-p','MainPID','--value').stdout.strip() for s in ('shiny-server','php8.5-fpm','boxplotr-shiny','apache2')}
(backup/'pids.json').write_text(json.dumps(before))
drop=pathlib.Path('/run/systemd/system/apache2.service.d/90-event-cutover.conf')
assert not drop.exists();drop.parent.mkdir(exist_ok=True,parents=True)
drop.write_text('[Service]\nTimeoutStopSec=10s\n')
run('systemctl','daemon-reload')
started=time.time()
try:
    enabled=pathlib.Path('/etc/apache2/mods-enabled')
    (enabled/'mpm_prefork.load').unlink()
    (enabled/'mpm_prefork.conf').unlink()
    shutil.copyfile(root/'mpm_event_tyerschem.conf','/etc/apache2/mods-available/mpm_event.conf')
    (enabled/'mpm_event.load').symlink_to('../mods-available/mpm_event.load')
    (enabled/'mpm_event.conf').symlink_to('../mods-available/mpm_event.conf')
    run('apachectl','configtest')
    # Stop the temporary listener to release its extra processes before cutover.
    env=dict(os.environ,**json.loads((root/'env.json').read_text()))
    if (root/'run/apache2.pid').exists():
        subprocess.run(['/usr/sbin/apache2','-d',str(root/'apache2'),'-f',str(root/'apache2/apache2.conf'),'-k','stop'],env=env,check=True)
    shutil.copyfile(root/'input-fix/BoxPlotR_data.R',app/'BoxPlotR_data.R')
    shutil.copyfile(root/'input-fix/server.R',app/'server.R')
    # The isolated BoxPlotR restart overlaps the single Apache maintenance window.
    bp=subprocess.Popen(['systemctl','restart','boxplotr-shiny'])
    assert bp.wait(timeout=35)==0
    # systemd Type=simple reports started before Node binds its socket.
    for attempt in range(15):
        warm=subprocess.run(['curl','-s','--max-time','5','-o','/dev/null','-w','%{http_code}','http://127.0.0.1:3839/boxplotr/'],capture_output=True,text=True)
        if warm.returncode==0 and warm.stdout=='200':break
        time.sleep(1)
    else:raise RuntimeError('BoxPlotR did not become ready')
    run('systemctl','restart','apache2')
    assert 'mpm_event_module' in run('apachectl','-M').stdout
    checks={}
    for host,path in [('boxplotr.chemgrid.org','/'),('checkerboardr.chemgrid.org','/'),('growthcurve.chemgrid.org','/'),
                      ('chemgrid.org','/api/v1/health/database'),('molclass.chemgrid.org','/'),('mcp.chemgrid.org','/health/boxplotr'),
                      ('shiny.chemgrid.org','/boxplotr/'),('medbase.chemgrid.org','/'),('regnetlab.chemgrid.org','/')]:
        code=run('curl','-sS','--max-time','20','-A','TyersChem-availability-validation/event-cutover','-o','/dev/null','-w','%{http_code}','https://'+host+path).stdout
        checks[host]=code
        assert code in ('200','302'),(host,code)
    for s in ('shiny-server','php8.5-fpm'):
        assert run('systemctl','show',s,'-p','MainPID','--value').stdout.strip()==before[s],s
    result={'elapsed_s':time.time()-started,'checks':checks,'before_pids':before}
    (root/'cutover-result.json').write_text(json.dumps(result,indent=2))
    print(json.dumps(result))
except Exception:
    shutil.copyfile(backup/'server.R',app/'server.R')
    for name in ('mpm_event.load','mpm_event.conf'): (enabled/name).unlink(missing_ok=True)
    if not (enabled/'mpm_prefork.load').exists(): (enabled/'mpm_prefork.load').symlink_to('../mods-available/mpm_prefork.load')
    shutil.copyfile(backup/'prefork.active.conf','/etc/apache2/mods-enabled/mpm_prefork.conf')
    shutil.copyfile(backup/'event.available.conf','/etc/apache2/mods-available/mpm_event.conf')
    run('apachectl','configtest');run('systemctl','restart','apache2');run('systemctl','restart','boxplotr-shiny')
    raise
finally:
    drop.unlink();run('systemctl','daemon-reload')
