#!/usr/bin/env python3
"""Bounded, read-only production stress validation. Never exhaust all 128 slots."""
import collections, concurrent.futures, json, pathlib, re, socket, time, urllib.request, urllib.error
from availability import ROOT, ENDPOINTS, now

UA={'User-Agent':'TyersChem-availability-validation/stress'}
def memory():
    return int(re.search(r'MemAvailable:\s+(\d+)',pathlib.Path('/proc/meminfo').read_text())[1])
def get(url):
    t=time.monotonic()
    try:
        with urllib.request.urlopen(urllib.request.Request(url,headers=UA),timeout=10) as r:
            r.read();code=r.status
    except urllib.error.HTTPError as e:code=e.code
    return code,round(time.monotonic()-t,4)
def summary(rows):
    lat=sorted(r[1] for r in rows)
    return {'statuses':dict(collections.Counter(r[0] for r in rows)), 'max_s':max(lat),'p95_s':lat[int((len(lat)-1)*.95)]}
def main():
    results={'started':now(),'tests':[]}
    sockets=[]
    try:
        assert memory()>850000,'insufficient initial memory'
        for i in range(96):
            s=socket.create_connection(('127.0.0.1',80),timeout=2)
            sockets.append(s)
            s.sendall(b'GET / HTTP/1.1\r\nHost: chemgrid.org\r\nUser-Agent: TyersChem-availability-validation/stress\r\n')
            time.sleep(.07)
            assert memory()>650000,'memory safety stop'
        with urllib.request.urlopen('http://127.0.0.1/server-status?auto',timeout=5) as r: state=r.read().decode()
        busy=int(re.search(r'BusyWorkers: (\d+)',state)[1])
        with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
            checks=dict(zip(ENDPOINTS,pool.map(get,ENDPOINTS.values())))
        result={'test':'96 held HTTP connections','busy_workers':busy,'available_kib':memory(),'checks':checks}
        results['tests'].append(result);print(json.dumps(result),flush=True)
        assert busy>48 and all(r[0]==200 for r in checks.values())
    finally:
        for s in sockets:s.close()
    urls=['https://chemgrid.org/api/v1/health/database','https://chemgrid.org/api/v1/genes/search?q=WHI5','https://chemgrid.org/api/v1/meta/search-fields']
    for concurrency in [4,8,16]:
        assert memory()>650000,'memory safety stop'
        t=time.monotonic()
        with concurrent.futures.ThreadPoolExecutor(max_workers=concurrency) as pool:
            rows=list(pool.map(get,[urls[i%3] for i in range(64)]))
        result={'test':'PHP API requests','concurrency':concurrency,'requests':64,'duration_s':round(time.monotonic()-t,3),**summary(rows)}
        results['tests'].append(result);print(json.dumps(result),flush=True)
        assert all(r[0]==200 for r in rows)
    # A single requester is intentionally throttled; existing sessions and
    # other clients were independently checked before public deployment.
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        rows=list(pool.map(get,[ENDPOINTS['boxplotr']]*40))
    result={'test':'BoxPlotR 40 homepage requests, concurrency 4',**summary(rows)}
    results['tests'].append(result);print(json.dumps(result),flush=True)
    assert all(r[0] in (200,429) for r in rows) and any(r[0]==429 for r in rows)
    # Canonical and legacy checks share the real requester IP. Restore at
    # least two tokens (one per five seconds) before checking both routes.
    time.sleep(12)
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        checks=dict(zip(ENDPOINTS,pool.map(get,ENDPOINTS.values())))
    results.update(finished=now(),final_checks=checks,available_kib=memory())
    path=ROOT/('stress-'+now().replace(':','')+'.json')
    path.write_text(json.dumps(results,indent=2))
    assert all(r[0]==200 for r in checks.values()),checks
    print('PASS saved '+str(path),flush=True)
if __name__=='__main__':main()
