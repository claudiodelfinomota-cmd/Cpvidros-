"use strict";
const assert=require("node:assert/strict"),{spawn}=require("node:child_process"),fs=require("node:fs"),os=require("node:os"),path=require("node:path"),{pathToFileURL}=require("node:url");
const chrome=process.env.CHROME_BIN||"/usr/bin/google-chrome";
const profile=fs.mkdtempSync(path.join(os.tmpdir(),"cp54-browser-"));
const file=path.resolve("CPVIDROS_V54_RC1_OFFLINE.html");
const child=spawn(chrome,["--headless=new","--no-sandbox","--disable-dev-shm-usage","--disable-background-networking","--disable-component-update","--disable-sync","--no-first-run","--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost","--remote-debugging-port=0","--user-data-dir="+profile,"about:blank"],{stdio:"ignore"});
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
let ws;
async function main(){
 let port;for(let i=0;i<100;i++){try{port=fs.readFileSync(path.join(profile,"DevToolsActivePort"),"utf8").split("\n")[0];break;}catch{await sleep(100);}}
 assert(port,"Chrome não iniciou");
 const targets=await (await fetch("http://127.0.0.1:"+port+"/json/list")).json(),page=targets.find(x=>x.type==="page");assert(page);
 ws=new WebSocket(page.webSocketDebuggerUrl);
 await new Promise((res,rej)=>{ws.addEventListener("open",res,{once:true});ws.addEventListener("error",rej,{once:true});});
 const pending=new Map(),errors=[],requests=[];let seq=0;
 ws.addEventListener("message",e=>{const v=JSON.parse(e.data);if(v.id&&pending.has(v.id)){const p=pending.get(v.id);pending.delete(v.id);v.error?p.reject(Error(JSON.stringify(v.error))):p.resolve(v.result);}if(v.method==="Runtime.exceptionThrown")errors.push(v.params.exceptionDetails.text);if(v.method==="Network.requestWillBeSent")requests.push(v.params.request.url);});
 const send=(method,params={})=>new Promise((resolve,reject)=>{const id=++seq;pending.set(id,{resolve,reject});ws.send(JSON.stringify({id,method,params}));});
 const ev=async expression=>{const r=await send("Runtime.evaluate",{expression,returnByValue:true,awaitPromise:true});if(r.exceptionDetails)throw Error(JSON.stringify(r.exceptionDetails));return r.result.value;};
 await send("Page.enable");await send("Runtime.enable");await send("Network.enable");
 const cases=[{name:"desktop",width:1366,height:768,mobile:false},{name:"celular",width:360,height:800,mobile:true}];
 let count=0;
 const check=(name,value)=>{assert(value,name);count++;console.log("OK "+name);};
 for(const c of cases){
  await send("Emulation.setDeviceMetricsOverride",{width:c.width,height:c.height,deviceScaleFactor:1,mobile:c.mobile});
  await send("Page.navigate",{url:pathToFileURL(file).href});
  for(let i=0;i<100;i++){if(await ev("document.readyState==='complete' && typeof candidateOpen==='function'"))break;await sleep(100);}
  const prefix=c.name+" — ";
  check(prefix+"arquivo RC1 carregado",await ev("document.title.includes('V5.4 RC1')"));
  check(prefix+"painel inicial",await ev("!el('inicio').hidden && el('corte').hidden"));
  check(prefix+"largura sem rolagem horizontal",await ev("document.documentElement.scrollWidth<=innerWidth+1"));
  check(prefix+"navegação por abas",await ev("el('nav-corte').click(); !el('corte').hidden && el('inicio').hidden && el('nav-corte').getAttribute('aria-pressed')==='true'"));
  check(prefix+"regressão 123/123",await ev("el('quick-tests').click(); el('summary').textContent.startsWith('123/123')"));
  for(const id of ["SUP PCR 200","SUP PCR 200A","SUP PGR 100","SUP PGR 200"]){
   check(prefix+id+" 7/7",await ev("el('sup-model').value="+JSON.stringify(id)+"; el('quick-demo').click(); el('quick-run').click(); el('int-out').textContent.startsWith('7/7') && el('int-out').textContent.includes('FABRICAÇÃO NÃO LIBERADA')"));
  }
  check(prefix+"plano renderizado",await ev("el('nav-corte').click(); el('plan-out').textContent.includes('Barras novas') && document.documentElement.scrollWidth<=innerWidth+1"));
  check(prefix+"SVG 2D visível",await ev("el('nav-desenhos').click(); el('draw-mode').value='2d'; el('draw-run').click(); !!el('draw-out').querySelector('svg') && el('draw-out').getBoundingClientRect().height>0"));
  check(prefix+"SVG 3D diferente",await ev("(()=>{const a=el('draw-out').innerHTML;el('draw-mode').value='3d';el('draw-mode').dispatchEvent(new Event('change'));return a!==el('draw-out').innerHTML && !!el('draw-out').querySelector('svg')})()"));
  check(prefix+"desenho individual",await ev("el('draw-pieces').click();el('draw-id').value='P02';el('draw-piece').click();!!el('piece-out').querySelector('svg') && el('piece-notes').textContent.includes('45°')"));
  check(prefix+"invalidação de relatório",await ev("el('sup-l').value='100';el('sup-l').dispatchEvent(new Event('input'));el('int-out').textContent.includes('invalidado') && !el('draw-out').innerHTML"));
  check(prefix+"medida inválida bloqueada",await ev("el('quick-run').click();!el('int-out').textContent.startsWith('7/7')"));
  check(prefix+"sem armazenamento local",await ev("localStorage.length===0 && sessionStorage.length===0"));
  check(prefix+"CSP bloqueia conexão",await ev("document.querySelector('meta[http-equiv=\"Content-Security-Policy\"]').content.includes(\"connect-src 'none'\")"));
  check(prefix+"teste de impressão acionável",await ev("(()=>{let n=0;const original=window.print;window.print=()=>n++;el('print').click();window.print=original;return n===1})()"));
  await ev("el('nav-inicio').click();el('quick-demo').click()");
  const shot=await send("Page.captureScreenshot",{format:"png"});fs.mkdirSync("browser-results",{recursive:true});fs.writeFileSync("browser-results/"+c.name+".png",Buffer.from(shot.data,"base64"));
 }
 check("Nenhuma exceção JavaScript",errors.length===0);
 check("Nenhuma solicitação HTTP(S) da página",requests.every(u=>!/^https?:/i.test(u)));
 console.log("HOMOLOGACAO BROWSER: "+count+"/"+count+" aprovados");
}
main().catch(e=>{console.error(e);process.exitCode=1;}).finally(()=>{if(ws)ws.close();child.kill();setTimeout(()=>{try{fs.rmSync(profile,{recursive:true,force:true});}catch{}},1000).unref();});
