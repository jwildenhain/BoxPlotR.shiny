"""Bounded Shiny protocol regression; synthetic data only, real public TLS/WS."""
import asyncio, json, pathlib, secrets, time, argparse, urllib.request, urllib.parse
import websockets

async def main(base, validate, handshake_only=False):
    req=urllib.request.Request(base,headers={'User-Agent':'TyersChem-availability-validation/shiny'})
    with urllib.request.urlopen(req,timeout=15) as r: assert r.status==200
    token_prefix=''
    try:
        treq=urllib.request.Request(urllib.parse.urljoin(base,'__token__'),headers={'User-Agent':'TyersChem-availability-validation/shiny'})
        with urllib.request.urlopen(treq,timeout=10) as tr:
            tok=tr.read().decode('utf-8').strip()
            if tok: token_prefix='t='+tok+'/'
    except Exception:
        pass
    url=base.replace('https://','wss://').replace('http://','ws://')+'__sockjs__/'+token_prefix+'000/'+secrets.token_hex(5)+'/websocket'
    inputs=json.loads((pathlib.Path(__file__).parent/'fixtures/default_inputs.json').read_text())
    inputs.update(pointSize=10,pointTransparency=50)
    for name in ['boxPlot','boxplotStatsTable','filetable','downloadPlotPDF','downloadPlotSVG','downloadPlotEPS']:
        inputs['.clientdata_output_'+name+'_hidden']=False
    inputs.update({'.clientdata_pixelratio':1,'.clientdata_output_boxPlot_width':750,
                   '.clientdata_output_boxPlot_height':550,'.clientdata_url_protocol':'https:',
                   '.clientdata_url_hostname':base.split('/')[2],'.clientdata_url_pathname':'/'})
    async with websockets.connect(url,origin=base.rstrip('/'),open_timeout=15,max_size=10_000_000) as ws:
        assert await asyncio.wait_for(ws.recv(),15)=='o'
        await ws.send(json.dumps(['0|o|']))
        if handshake_only:
            while True:
                raw=await asyncio.wait_for(ws.recv(),20)
                if not raw.startswith('a'):continue
                if any(entry.startswith('0|m|') and 'config' in json.loads(entry[4:]) for entry in json.loads(raw[1:])):
                    print('PASS Shiny WebSocket session established',base,flush=True)
                    await ws.send(json.dumps(['0|c|{}']))
                    return
        async def send(method,data):
            await ws.send(json.dumps(['0|m|'+json.dumps({'method':method,'data':data})]))
        seen={}
        async def result(expected=None):
            start=time.monotonic(); values={}; errors={}
            while time.monotonic()-start<25:
                raw=await asyncio.wait_for(ws.recv(),25)
                if not raw.startswith('a'):continue
                for entry in json.loads(raw[1:]):
                    if not entry.startswith('0|m|'):continue
                    message=json.loads(entry[4:])
                    values.update(message.get('values',{}));errors.update(message.get('errors',{}))
                    seen.update(message.get('values',{}))
                if expected and 'boxPlot' in errors:
                    assert expected in errors['boxPlot']['message'],errors
                    print('PASS validation:',expected,flush=True);return values
                if not expected and values.get('boxPlot') and values.get('boxplotStatsTable'):
                    assert not errors,errors
                    assert values['boxPlot'].get('src'),values['boxPlot']
                    print('PASS rendered plot and statistics',round(time.monotonic()-start,3),'seconds',flush=True)
                    return values
            raise AssertionError('no complete output')
        await send('init',inputs);await result()
        if validate:
            await send('update',{'dataInput':'3','myData':'A,B\n1,bad\n2,4','fileSepP':'1'})
            await result('Non-numeric')
            await send('update',{'myData':'A,B\n1,2\n2,4\n3,6\n4,8\n5,10','addMeans':True})
            v=await result();assert '3.00' in v['boxplotStatsTable'] and '6.00' in v['boxplotStatsTable']
            await send('update',{'plotEngine':'ggplot','showDataPoints':True,'myOrientation':'1'})
            # Stats may not update for a purely visual change: request both via data change.
            await send('update',{'myData':'A,B\n1,2\n2,4\n3,6\n4,8\n5,10\nNA,NA'})
            await result()
            await send('update',{'myData':'A,B\n1,NA\n2,NA'})
            await result('No observations in column')
            await send('update',{'myData':'A,B\n-100,10\n1,20\n3,30','logScale':True})
            await result('strictly positive')
            await send('update',{'logScale':False,'myData':'A,B\n-100,10\n1,20\n3,31'})
            await result()
            many_groups = 'Group,Value\n' + '\n'.join(f'G{i},1' for i in range(101))
            await send('update',{'myData':many_groups,'dataFormat':'long','longGroupCol':'Group','longValueCol':'Value'})
            await result('100 groups')
            await send('update',{'myData':'Group,Value\nA,1\nA,2\nB,3\nB,4'})
            await result()
            await send('update',{'dataInput':'1','sampleData':'3','logScale':True})
            await result()
            for name,signature in [('downloadPlotPDF',b'%PDF'),('downloadPlotSVG',b'<?xml')]:
                target=urllib.parse.urljoin(base,seen[name])
                def fetch():
                    req=urllib.request.Request(target,headers={'User-Agent':'TyersChem-availability-validation/export'})
                    with urllib.request.urlopen(req,timeout=20) as response:
                        assert response.status==200
                        return response.read()
                content=await asyncio.to_thread(fetch)
                assert content.startswith(signature),(name,content[:60])
                print('PASS export',name,len(content),'bytes',flush=True)
        await ws.send(json.dumps(['0|c|{}']))

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--base',default='https://boxplotr.chemgrid.org/');p.add_argument('--validate',action='store_true');p.add_argument('--handshake-only',action='store_true')
    a=p.parse_args();asyncio.run(main(a.base,a.validate,a.handshake_only))
