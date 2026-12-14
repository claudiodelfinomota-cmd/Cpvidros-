"use strict";
const assert=require("node:assert/strict"),{spawn}=require("node:child_process"),fs=require("node:fs"),os=require("node:os"),path=require("node:path"),{pathToFileURL}=require("node:url");
const chrome=process.env.CHROME_BIN||"/usr/bin/google-chrome";
const profile=fs.mkdtempSync(path.join(os.tmpdir(),"cp54-rc7-browser-"));
const file=path.resolve("CPVIDROS_V54_RC7_OFFLINE.html");
const child=spawn(chrome,["--headless=new","--no-sandbox","--disable-dev-shm-usage","--disable-background-networking","--disable-component-update","--disable-sync","--no-first-run","--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost","--remote-debugging-port=0","--user-data-dir="+profile,"about:blank"],{stdio:["ignore","ignore","pipe"]});
let chromeLog="",chromeError=null;child.stderr.on("data",d=>{chromeLog=(chromeLog+d).slice(-6000)});child.on("error",e=>{chromeError=e.message});
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
let ws;
async function main(){
 let port;for(let i=0;i<600;i++){if(chromeError||child.exitCode!==null)break;try{port=fs.readFileSync(path.join(profile,"DevToolsActivePort"),"utf8").split("\n")[0];break;}catch{await sleep(100);}}
 assert(port,"Chrome não iniciou: "+(chromeError||"exit="+child.exitCode)+" "+chromeLog);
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
  check(prefix+"arquivo RC7 carregado",await ev("document.title.includes('V5.4 RC7')"));
  check(prefix+"painel inicial",await ev("!el('inicio').hidden && el('corte').hidden"));
  check(prefix+"largura sem rolagem horizontal",await ev("document.documentElement.scrollWidth<=innerWidth+1"));
  check(prefix+"navegação por abas",await ev("el('nav-corte').click(); !el('corte').hidden && el('inicio').hidden && el('nav-corte').getAttribute('aria-pressed')==='true'"));
  check(prefix+"regressão 293/293",await ev("el('quick-tests').click(); el('summary').textContent.startsWith('293/293')"));
  for(const id of ["SUP PCR 200","SUP PCR 200A","SUP PGR 100","SUP PGR 200"]){
   check(prefix+id+" 7/7",await ev("el('sup-model').value="+JSON.stringify(id)+"; el('quick-demo').click(); el('quick-run').click(); el('int-out').textContent.startsWith('7/7') && el('int-out').textContent.includes('FABRICAÇÃO NÃO LIBERADA')"));
  }

  check(prefix+"RC2 gera ficha das quatro variantes",await ev("(()=>{el('nav-catalogo').click();for(const id of ['SUP PCR 200','SUP PCR 200A','SUP PGR 100','SUP PGR 200']){el('sup-model').value=id;el('rc2-template').click();const d=JSON.parse(el('rc2-data').value);if(d.variant!==id||d.rows.length!==(id.includes('PCR')?4:5)||d.rows.some(x=>x.observed!==null))return false;}return true;})()"));
  check(prefix+"RC2 ficha vazia não aprova",await ev("el('rc2-check').click();el('rc2-out').textContent.startsWith('0/5') && el('rc2-out').textContent.includes('NÃO LIBERADA')"));
  check(prefix+"RC2 nominal exato e bloqueio permanente",await ev("(()=>{const d=JSON.parse(el('rc2-data').value),r=rc2Nominal(...rc2Args());d.rows.forEach((x,i)=>{x.observed=r.rows[i].nominal;x.evidence='TESTE SINTÉTICO'});el('rc2-data').value=JSON.stringify(d);el('rc2-check').click();return el('rc2-out').textContent.startsWith('5/5')&&el('rc2-out').textContent.includes('NÃO LIBERADA');})()"));
  check(prefix+"RC2 rejeita divergência de 0,01 mm",await ev("(()=>{const d=JSON.parse(el('rc2-data').value);d.rows[0].observed=Math.round((d.rows[0].observed+0.01)*100)/100;el('rc2-data').value=JSON.stringify(d);el('rc2-check').click();return el('rc2-out').textContent.startsWith('4/5');})()"));
  check(prefix+"RC2 invalida resultado ao editar ficha",await ev("el('rc2-data').dispatchEvent(new Event('input'));el('rc2-out').textContent.includes('reconferir')"));
  check(prefix+"RC2 invalida ficha ao mudar dimensão",await ev("el('sup-l').value='1201';el('sup-l').dispatchEvent(new Event('input'));el('rc2-data').value===''&&el('rc2-out').textContent.includes('Pendente')"));
  check(prefix+"RC2 sem rolagem horizontal",await ev("document.documentElement.scrollWidth<=innerWidth+1"));
  await ev("el('quick-demo').click();el('quick-run').click()");

  check(prefix+"RC3 posições das quatro variantes",await ev("(()=>{el('nav-catalogo').click();for(const id of ['SUP PCR 200','SUP PCR 200A','SUP PGR 100','SUP PGR 200']){el('sup-model').value=id;el('quick-demo').click();el('rc3-template').click();const d=JSON.parse(el('rc3-data').value);if(d.variant!==id||d.slots.length!==(id.includes('PCR')?30:id==='SUP PGR 100'?16:29)||d.slots.some(x=>x.kind!==''))return false;}return true;})()"));
  check(prefix+"RC3 inventário vazio bloqueia",await ev("el('rc3-check').click();el('rc3-out').textContent.startsWith('0/29')&&el('rc3-out').textContent.includes('FABRICAÇÃO NÃO LIBERADA')"));
  check(prefix+"RC3 mudança de peça invalida",await ev("el('plan-rows').dispatchEvent(new Event('input'));el('rc3-out').textContent.includes('reconferir')"));
  check(prefix+"RC3 alteração de dimensão limpa ficha",await ev("el('sup-l').value='1201';el('sup-l').dispatchEvent(new Event('input'));el('rc3-data').value===''"));
  check(prefix+"RC3 sem rolagem horizontal",await ev("document.documentElement.scrollWidth<=innerWidth+1"));
  await ev("el('quick-demo').click();el('quick-run').click()");

  check(prefix+"RC4 fichas das quatro variantes",await ev("(()=>{el('nav-compatibilidade').click();for(const id of ['SUP PCR 200','SUP PCR 200A','SUP PGR 100','SUP PGR 200']){el('sup-model').value=id;el('quick-demo').click();el('rc4-template').click();const d=JSON.parse(el('rc4-data').value);if(d.variant!==id||d.leaves.length!==(id==='SUP PGR 100'?1:2)||d.leaves.some(x=>x.capacityKg!==null))return false;}return true;})()"));
  check(prefix+"RC4 ficha vazia bloqueia",await ev("el('rc4-check').click();el('rc4-out').textContent.includes('Conferência pendente')&&el('rc4-out').textContent.includes('FABRICAÇÃO NÃO LIBERADA')"));
  check(prefix+"RC4 cenário sintético não libera",await ev("(()=>{const d=rc4Fixture();const r=rc4Audit(d.id,d.L,d.H,d.p,d.rows,d.c);return r.complete&&!r.release&&r.leaves[0].glassKg===20})()"));
  check(prefix+"RC4 alteração invalida resultado",await ev("el('compat-data').dispatchEvent(new Event('input'));el('rc4-out').textContent.includes('reconferir')"));
  check(prefix+"RC4 dimensão limpa ficha",await ev("el('sup-l').value='1201';el('sup-l').dispatchEvent(new Event('input'));el('rc4-data').value===''"));
  check(prefix+"RC4 sem rolagem horizontal",await ev("document.documentElement.scrollWidth<=innerWidth+1"));
  await ev("el('quick-demo').click();el('quick-run').click()");

  check(prefix+"RC5 demonstração integrada carrega",await ev("el('nav-conferencia').click();el('rc5-demo').click();JSON.parse(el('rc5-data').value).panels.length===4&&el('rc5-out').textContent.includes('FICTÍCIA')"));
  check(prefix+"RC5 sete etapas digitais e sem baixa",await ev("el('rc5-run').click();el('rc5-out').textContent.startsWith('7/7')&&el('rc5-out').textContent.includes('apenas projeção')&&el('rc5-out').textContent.includes('RASCUNHO NÃO ENVIADO')&&el('rc5-out').textContent.includes('FABRICAÇÃO NÃO LIBERADA')"));
  check(prefix+"RC5 painel cotado visível",await ev("el('rc5-view').click();!!el('rc5-draw').querySelector('svg')&&el('rc5-draw').getBoundingClientRect().height>0"));
  check(prefix+"RC5 furo interno e desenho",await ev("(()=>{const d=JSON.parse(el('rc5-data').value);d.panels[0].machiningStatus='furos';d.panels[0].holes=[{id:'H01',x:100,y:100,diameter:20,evidence:'Teste sintético'}];el('rc5-data').value=JSON.stringify(d);el('rc5-data').dispatchEvent(new Event('input'));el('rc5-run').click();el('rc5-view').click();return el('rc5-out').textContent.startsWith('7/7')&&!!el('rc5-draw').querySelector('circle')&&el('rc5-draw-notes').textContent.includes('Ø 20');})()"));
  check(prefix+"RC5 furo fora bloqueia",await ev("(()=>{const d=JSON.parse(el('rc5-data').value);d.panels[0].holes[0].x=5;el('rc5-data').value=JSON.stringify(d);el('rc5-data').dispatchEvent(new Event('input'));el('rc5-run').click();return !el('rc5-out').textContent.startsWith('7/7')&&el('rc5-out').textContent.includes('borda');})()"));
  check(prefix+"RC5 alteração invalida resultado",await ev("el('plan-stock').dispatchEvent(new Event('input'));el('rc5-out').textContent.includes('reconferir')&&!el('rc5-draw').innerHTML"));
  check(prefix+"RC5 alteração dimensional limpa pedido",await ev("el('sup-l').value='1801';el('sup-l').dispatchEvent(new Event('input'));el('rc5-data').value===''"));
  check(prefix+"RC5 sem rolagem horizontal",await ev("document.documentElement.scrollWidth<=innerWidth+1"));
  await ev("el('quick-demo').click();el('quick-run').click()");

  check(prefix+"RC6 início simplificado",await ev("el('nav-inicio').click();document.body.classList.contains('rc6-compact')&&getComputedStyle(el('nav-corte')).display==='none'&&el('rc6-start').getBoundingClientRect().height>0"));
  check(prefix+"RC6 módulos avançados acessíveis",await ev("el('rc6-advanced').click();getComputedStyle(el('nav-corte')).display!=='none'&&el('rc6-advanced').getAttribute('aria-expanded')==='true'&&(()=>{el('rc6-advanced').click();return true})()"));
  check(prefix+"RC6 exemplo no fluxo simplificado",await ev("el('rc6-start').click();el('rc6-home-status').textContent.includes('fictício')"));
  check(prefix+"RC6 conferir pelo fluxo",await ev("el('rc6-review').click();!el('conferencia').hidden&&el('rc5-out').textContent.startsWith('7/7')"));
  check(prefix+"RC6 preparar PDF e mensagem",await ev("el('nav-inicio').click();el('rc6-deliver').click();!el('rc6-report').hidden&&!el('rc6-print').disabled&&!el('rc6-copy').disabled&&el('rc6-report').querySelectorAll('svg').length===4&&el('rc6-message').value.includes('NÃO TEMPERAR')"));
  check(prefix+"RC6 mensagem inclui quatro painéis",await ev("['F1-V1','F1-V2','F2-V1','F2-V2'].every(id=>el('rc6-message').value.includes(id))"));
  check(prefix+"RC6 botão PDF aciona impressão dedicada",await ev("(()=>{let ok=false;const old=window.print;window.print=()=>{ok=document.body.classList.contains('rc6-print')&&!el('rc6-report').hidden};el('rc6-print').click();window.print=old;return ok&&!document.body.classList.contains('rc6-print')})()"));
  await ev("document.body.classList.add('rc6-print')");
  await send("Emulation.setEmulatedMedia",{media:"print"});
  check(prefix+"RC6 impressão esconde controles e preserva relatório",await ev("getComputedStyle(el('rc6-prepare')).display==='none'&&getComputedStyle(el('rc6-report')).display!=='none'"));
  const pdf=await send("Page.printToPDF",{printBackground:true,preferCSSPageSize:true});
  const bytes=Buffer.from(pdf.data,"base64");
  check(prefix+"RC6 PDF real gerado",bytes.subarray(0,5).toString()==="%PDF-"&&bytes.length>10000);
  fs.mkdirSync("browser-results",{recursive:true});fs.writeFileSync("browser-results/rc7-"+c.name+".pdf",bytes);
  await send("Emulation.setEmulatedMedia",{media:"screen"});
  await ev("document.body.classList.remove('rc6-print')");
  check(prefix+"RC6 cópia sem envio externo",await ev("(async()=>{let copied='';Object.defineProperty(navigator,'clipboard',{configurable:true,value:{writeText:async v=>{copied=v}}});await el('rc6-copy').onclick();return copied===el('rc6-message').value&&el('rc6-status').textContent.includes('nenhum envio realizado')})()"));
  check(prefix+"RC6 seleção manual quando cópia indisponível",await ev("(async()=>{Object.defineProperty(navigator,'clipboard',{configurable:true,value:{writeText:async()=>{throw Error('Teste')}}});await el('rc6-copy').onclick();const m=el('rc6-message');return m.selectionStart===0&&m.selectionEnd===m.value.length&&el('rc6-status').textContent.includes('Copie manualmente')})()"));
  check(prefix+"RC6 alteração invalida exportação",await ev("el('plan-stock').dispatchEvent(new Event('input'));el('rc6-report').hidden&&el('rc6-message').value===''&&el('rc6-print').disabled&&el('rc6-copy').disabled"));
  check(prefix+"RC6 relatório incompleto bloqueado",await ev("(()=>{const d=JSON.parse(el('rc5-data').value);d.supplier='';el('rc5-data').value=JSON.stringify(d);el('rc6-prepare').click();return el('rc6-status').textContent.includes('bloqueado')&&el('rc6-message').value===''&&el('rc6-print').disabled})()"));
  check(prefix+"RC6 sem rolagem horizontal",await ev("document.documentElement.scrollWidth<=innerWidth+1"));
  await ev("el('quick-demo').click();el('quick-run').click()");

  check(prefix+"RC7 revisão exige dossiê completo",await ev("el('nav-conferencia').click();el('rc5-demo').click();el('rc5-data').value='{}';el('rc7-register').click();el('rc7-confirm').disabled&&el('rc7-status').textContent.includes('bloqueado')"));
  check(prefix+"RC7 registro sem liberar fabricação",await ev("el('rc5-demo').click();el('rc7-register').click();!el('rc7-confirm').disabled&&el('rc7-status').textContent.includes('RC7-')&&el('rc7-status').textContent.includes('FABRICAÇÃO NÃO LIBERADA')"));
  check(prefix+"RC7 checklist incompleto bloqueia",await ev("el('rc7-reviewer').value='REVISOR DEMO';el('rc7-confirm').click();el('rc7-status').textContent.includes('bloqueada')&&el('rc7-envelope').value===''"));
  check(prefix+"RC7 revisão completa gera contrato limitado",await ev("(()=>{for(const [k] of rc7ReviewFields())el('rc7-'+k).checked=true;el('rc7-confirm').click();const r=JSON.parse(el('rc7-envelope').value);return r.schema==='cpvidros.operational-review.v1'&&r.physicalApproval===false&&r.productionWrite===false&&r.automaticSend===false&&r.checks.length===6&&!el('rc7-envelope').value.includes('REVISOR DEMO')})()"));
  const browserContract=await ev("JSON.parse(el('rc7-envelope').value)");
  fs.mkdirSync("browser-results",{recursive:true});
  fs.writeFileSync("browser-results/rc7-contract-"+c.name+".json",JSON.stringify(browserContract)+"\n");
  check(prefix+"RC7 revisão modificada invalida contrato",await ev("el('rc7-pdf').click();el('rc7-envelope').value===''&&el('rc7-status').textContent.includes('reconferir')"));
  check(prefix+"RC7 alteração sem evento detectada na confirmação",await ev("(()=>{el('rc7-pdf').checked=true;const d=JSON.parse(el('rc5-data').value);d.revision='REV NOVA';el('rc5-data').value=JSON.stringify(d);el('rc7-confirm').click();return el('rc7-status').textContent.includes('Dossiê alterado')&&el('rc7-envelope').value===''})()"));
  check(prefix+"RC7 alteração de estoque invalida registro",await ev("el('rc5-demo').click();el('rc7-register').click();el('plan-stock').dispatchEvent(new Event('input'));el('rc7-confirm').disabled&&el('rc7-envelope').value===''&&rc7ReviewFields().every(([k])=>!el('rc7-'+k).checked)"));
  check(prefix+"RC7 revisão não persiste",await ev("localStorage.length===0&&sessionStorage.length===0"));
  check(prefix+"RC7 sem rolagem horizontal",await ev("document.documentElement.scrollWidth<=innerWidth+1"));
  await ev("el('quick-demo').click();el('quick-run').click()");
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
