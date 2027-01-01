import assert from 'node:assert/strict';
import {readFileSync,existsSync} from 'node:fs';
import {createServer} from 'node:http';
import {resolve,join,extname} from 'node:path';
const {chromium}=await import(process.env.COMMUNITY_PLAYWRIGHT_MODULE||'playwright-core');
const base=resolve('dist');
const routes=['/','/en/','/planes/','/en/plans/','/herramientas/','/en/features/','/demo/','/en/demo/','/descargas/','/en/downloads/','/comunidad/','/en/community/','/revista/','/en/journal/','/mapa/','/en/mapa/'];
for (const path of routes){
 const html=readFileSync(join(base,path,'index.html'),'utf8');
 assert.ok(!html.includes('checkout.stripe.com')&&!html.includes('static.cloudflareinsights.com/beacon'),path);
 assert.ok(html.includes('data-theme-toggle')||path.includes('mapa'),path);
 if(/community|comunidad|journal|revista/.test(path)){
   assert.ok(!html.includes('data-project')&&!html.includes('data-journal-create')&&!html.includes('data-community'),path);
   assert.ok(/COMING SOON|EN PREPARACIÓN/.test(html),path);
 }
}
const server=createServer((req,res)=>{try{let f=join(base,new URL(req.url,'http://localhost').pathname);if(!extname(f))f=join(f,'index.html');res.setHeader('content-type',({'.js':'text/javascript','.css':'text/css','.html':'text/html','.webp':'image/webp','.png':'image/png'})[extname(f)]||'application/octet-stream');res.end(readFileSync(f))}catch{res.writeHead(404);res.end()}});
await new Promise(r=>server.listen(0,'127.0.0.1',r));
const url='http://127.0.0.1:'+server.address().port;
const browser=await chromium.launch({executablePath:process.env.COMMUNITY_CHROMIUM||undefined,args:['--no-sandbox','--disable-dev-shm-usage']});const page=await browser.newPage();let count=0;
await page.route('**/*',r=>r.request().url().startsWith(url)?r.continue():r.abort());
for(const width of [320,390,1440]){
 await page.setViewportSize({width,height:850});
 for(const path of routes){
  await page.goto(url+path);assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1),true,path+' overflow '+width);
  if(path.startsWith('/en/')){
   const links=await page.locator('a[href^="/app/?acceso="]').evaluateAll(xs=>xs.map(x=>x.getAttribute('href')));
   assert.ok(links.every(x=>x.includes('lang=en')),path);
   assert.equal(await page.locator('a[href="/descargas/"]:not([lang])').count(),0,path);
  }
  count++;
 }
}
await page.goto(url+'/en/demo/');for(let n=0;n<4;n++)await page.getByRole('button',{name:'Next',exact:true}).click();
assert.ok(await page.getByRole('heading',{name:'Demo summary'}).isVisible());
assert.equal(await page.getByRole('link',{name:'Create trial account'}).getAttribute('href'),'/app/?acceso=registro&lang=en');
await page.goto(url+'/');assert.ok(await page.locator('[data-carousel-next]').first().isVisible());await page.locator('[data-carousel-next]').first().click();
await page.goto(url+'/en/downloads/');assert.ok(await page.getByText('Version 220288156').isVisible());
await browser.close();server.close();console.log('Public release:',count,'responsive route checks; ES/EN links, five-step Nala tour, carousel, current download, community and journal closed; no calls to outside services.');
