const fs=require('fs'),vm=require('vm'),assert=require('assert');
const source=fs.readFileSync(require('path').join(__dirname,'../deploy/analytics/chemgrid-analytics.js'),'utf8');
function boot(host, options={}){
 const calls=[],listeners={},response={ok:true};
 const window={location:{hostname:host,origin:'https://'+host,pathname:options.path||'/',href:'https://'+host+'/',search:options.search||''},dataLayer:[],history:{pushState(){},replaceState(){}},addEventListener(){},setTimeout:fn=>fn(),fetch:()=>Promise.resolve(response)};
 const state={homeRendered:false,observer:null};
 const document={title:options.title||'',body:{},head:{appendChild(){}},createElement:()=>({}),addEventListener:(name,fn)=>{const previous=listeners[name];listeners[name]=event=>{if(previous)previous(event);fn(event);};},querySelector:()=>state.homeRendered?{}:null,querySelectorAll:()=>options.buttons||[]};
 window.MutationObserver=class { constructor(callback){state.observer=callback;} observe(){} };
 window.gtag=(...args)=>calls.push(args);
 vm.runInNewContext(source,{window,document,navigator:{userAgent:options.userAgent||'Browser'},Set,URL,URLSearchParams,Date});
 return {window,listeners,calls,response,state};
}
(async()=>{
 for(const app of ['boxplotr','growthcurve','checkerboardr']){
  const s=boot(app+'.chemgrid.org');
  assert.equal(s.calls.filter(c=>c[0]==='config').length,2);
  assert(s.calls.filter(c=>c[0]==='config').every(c=>c[2].app_name===app));
  for(const [id,fmt] of (app==='growthcurve'?[['wellPlotDownload','pdf'],['PlateParameterTableDownload','csv']]:[['downloadPlotPDF','pdf'],['downloadPlotSVG','svg'],['downloadMatrixCSV','csv']])){
   const link={id,classList:{contains:()=>false},getAttribute:n=>n==='href'?'/session/download':null};
   s.listeners.click({target:{closest:sel=>sel==='a.shiny-download-link'?link:null}});
   const e=s.calls.at(-1);assert.equal(e[1],'file_download');assert.equal(e[2].file_extension,fmt);assert.equal(e[2].app_name,app);assert.equal(e[2].interface,'web');assert(e[2].send_to.includes('G-LMCPLNFJPV'));assert.equal(e[2].send_to.length,2);
   assert(s.calls.some(c=>c[1]==='web_result_download'&&c[2].output_format===fmt));
  }
  const before=s.calls.length;
  s.listeners.change({target:{id:'upload',files:[],matches:()=>true}});assert.equal(s.calls.length,before);
  s.listeners.change({target:{id:'upload',files:[{name:'PRIVATE_FILENAME'}],matches:()=>true}});assert.equal(s.calls.at(-1)[1],'file_upload');assert(!JSON.stringify(s.calls).includes('PRIVATE_FILENAME'));
 }
 const s=boot('chemgrid.org');
 const actual=await s.window.fetch('/api/v1/compounds/search?q=PRIVATE_QUERY&field=name');assert.strictEqual(actual,s.response);
 await Promise.resolve();assert.equal(s.calls.at(-1)[1],'search');assert.equal(s.calls.at(-1)[2].search_type,'compound');
 await s.window.fetch('/api/v1/structures/search',{body:JSON.stringify({query:'PRIVATE_SMILES',mode:'similarity'})});await Promise.resolve();assert.equal(s.calls.at(-1)[2].search_method,'similarity');
 const before=s.calls.length;s.response.ok=false;await s.window.fetch('/api/v1/genes/search?q=PRIVATE_QUERY');await Promise.resolve();assert.equal(s.calls.length,before);
 await s.window.fetch('https://example.com/api/v1/genes/search?q=PRIVATE_QUERY');await Promise.resolve();assert.equal(s.calls.length,before);
 assert(!JSON.stringify(s.calls).includes('PRIVATE_'));
 const regnet=boot('regnetlab.chemgrid.org');
 assert.equal(regnet.calls.filter(c=>c[0]==='config').length,2);
 assert.equal(regnet.calls.find(c=>c[1]==='page_view')[2].app_name,'regnetlab');
 assert(regnet.calls.find(c=>c[1]==='page_view')[2].send_to.includes('G-WFGJEYXEF6'));

 const translated=boot('boxplotr.chemgrid.org',{title:'Translated title'});
 const titleIndex=translated.calls.findIndex(c=>c[0]==='set'&&c[1]==='page_title');
 assert(titleIndex>=0 && titleIndex<translated.calls.findIndex(c=>c[0]==='config'));
 assert.equal(translated.calls[titleIndex][2],'BoxPlotR');

 const homepage=boot('chemgrid.org');
 const events=(client,name)=>client.calls.filter(c=>c[0]==='event'&&c[1]===name);
 assert.equal(events(homepage,'app_entry').length,1);
 assert.equal(events(homepage,'homepage_view').length,0,'a shell load is not a rendered homepage');
 homepage.state.homeRendered=true;homepage.state.observer();homepage.state.observer();
 assert.equal(events(homepage,'homepage_view').length,1,'DOM changes must not duplicate views');
 assert.equal(events(homepage,'page_view')[0][2].page_path,'/home');
 assert.equal(events(homepage,'homepage_view')[0][2].tracking_version,'home_rendered_20261211');
 homepage.window.history.state={view:'compounds'};homepage.window.history.pushState();
 assert.equal(events(homepage,'homepage_view').length,1);
 homepage.window.history.state={view:'home'};homepage.window.history.pushState();
 assert.equal(events(homepage,'homepage_view').length,2,'returning home counts a new view');

 for(const [query,path] of [['?view=atlas','/atlas'],['?gene=PRIVATE_GENE','/genes/detail'],['?view=structure&smiles=PRIVATE_SMILES','/structure'],['?screen=PRIVATE_SCREEN&plot=1','/screens/plot']]){
  const direct=boot('chemgrid.org',{search:query});
  assert.equal(events(direct,'page_view')[0][2].page_path,path);
  assert.equal(events(direct,'homepage_view').length,0);
  assert(!JSON.stringify(direct.calls).includes('PRIVATE_'));
 }
 const unknown=boot('chemgrid.org',{path:'/unknown'});
 assert.equal(events(unknown,'page_view')[0][2].page_path,'/other');
 assert.equal(events(unknown,'homepage_view').length,0);

 const buttons=[0,1,2].map(()=>{const button={tagName:'BUTTON',closest:selector=>selector==='button, a[href]'?button:selector==='.introPage'||selector==='#start-research'?{}:null};return button;});
 const clicks=boot('chemgrid.org',{buttons});clicks.state.homeRendered=true;
 clicks.listeners.click({target:buttons[1]});
 assert.equal(events(clicks,'homepage_view').length,1);
 assert.equal(events(clicks,'homepage_start_screens').length,1);
 assert.equal(events(clicks,'homepage_start_screens')[0][2].homepage_version,'research_20261201');
 assert.equal(boot('chemgrid.org',{userAgent:'Googlebot'}).calls.length,0);
 console.log('PASS: export/upload privacy and routing, search categories, RegNetLab, translated titles, rendered-home deduplication, deep routes, structural CTA tracking and bot exclusion.');
})();
