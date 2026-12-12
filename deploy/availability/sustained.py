#!/usr/bin/env python3
"""One minute at 50 req/s: slightly above retained logs' 46.3 req/s peak minute.

This is a mixed read-only HTTP workload, not 50 concurrent R calculations.
It cannot substitute for a GA-derived visitor mix or expensive query testing.
"""
import concurrent.futures,json,pathlib,time,urllib.request
from stress import get,memory,summary
from availability import ROOT,now,ENDPOINTS
URLS=[
 'https://chemgrid.org/api/v1/meta/search-fields',
 'https://chemgrid.org/api/v1/genes/search?q=WHI5',
 'https://chemgrid.org/api/v1/health/database',
 'https://chemgrid.org/compounds/',
 'https://boxplotr.chemgrid.org/shared/shiny.min.js',
 'https://checkerboardr.chemgrid.org/shared/shiny.min.js',
 'https://growthcurve.chemgrid.org/shared/shiny.min.js',
 'https://mcp.chemgrid.org/health/boxplotr',
]
def main():
 results=[];pending=set();dropped=0;minimum=memory();started=now()
 with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
  origin=time.monotonic()
  for i in range(3000):
   delay=origin+i/50-time.monotonic()
   if delay>0:time.sleep(delay)
   done={f for f in pending if f.done()}
   for f in done:
    result=f.result();results.append(result)
    assert result[0]==200,('HTTP safety stop',result)
   pending-=done
   if i%50==0:
    minimum=min(minimum,memory())
    assert minimum>650000,'memory safety stop'
   if len(pending)>=16:
    dropped+=1;continue
   pending.add(pool.submit(get,URLS[i%len(URLS)]))
   if i%500==499:print(json.dumps({'scheduled':i+1,'completed':len(results),'dropped':dropped,'available_kib':memory()}),flush=True)
  results.extend(f.result() for f in pending)
 duration=time.monotonic()-origin
 with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
  checks=dict(zip(ENDPOINTS,pool.map(get,ENDPOINTS.values())))
 output={'started':started,'finished':now(),'target_rps':50,'elapsed_s':duration,'requests':len(results),'skipped_at_concurrency_cap':dropped,'min_available_kib':minimum,**summary(results),'recovery_checks':checks,'scope':'Cached/light PHP and static Shiny assets; no heavy R/SONAR calculations'}
 path=ROOT/('sustained-'+now().replace(':','')+'.json');path.write_text(json.dumps(output,indent=2))
 print(json.dumps(output),flush=True)
 assert all(r[0]==200 for r in results) and all(r[0]==200 for r in checks.values())
 print('PASS '+str(path),flush=True)
if __name__=='__main__':main()
