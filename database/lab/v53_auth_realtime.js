// Laboratorio: protocolo Realtime v1 identico ao utilizado no index.html.
const fs=require("node:fs"); const cfg=JSON.parse(fs.readFileSync(0,"utf8"));
if(!["http://localhost:54321","http://127.0.0.1:54321"].includes(cfg.api))throw Error("Endpoint nao local");
const sockets=[]; const timers=[];
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
async function join(role,org){
 const topic="realtime:cpvidros-"+org;
 const ws=new WebSocket(cfg.api.replace(/^http:/,"ws:")+"/realtime/v1/websocket?apikey="+encodeURIComponent(cfg.anon)+"&vsn=1.0.0");
 sockets.push(ws); const events=[]; const status={joined:false,ready:false,error:false,closed:false};
 await new Promise((resolve,reject)=>{
   const timer=setTimeout(()=>reject(Error("Timeout de assinatura PostgreSQL: "+role+" join="+status.joined+" ready="+status.ready)),30000);
   const ready=()=>{if(status.joined&&status.ready){clearTimeout(timer);resolve();}};
   ws.addEventListener("open",()=>ws.send(JSON.stringify({topic,event:"phx_join",payload:{config:{broadcast:{ack:false,self:false},presence:{enabled:false},postgres_changes:[{event:"UPDATE",schema:"public",table:"cpvidros_app_state",filter:"organization_id=eq."+org}],private:false},access_token:cfg.tokens[role]},ref:"1",join_ref:"1"})));
   ws.addEventListener("message",e=>{const m=JSON.parse(e.data);
    if(m.event==="phx_reply"&&m.ref==="1"){if(m.payload.status==="ok"&&m.payload.response?.postgres_changes?.length){status.joined=true;ready();}else{clearTimeout(timer);status.error=true;reject(Error("Assinatura recusada: "+role));}}
    if(m.event==="system"){
      const p=m.payload||{};
      // Apenas estado e tipo conhecidos; nao registrar mensagens brutas, tokens ou dados.
      const extension=p.extension==="postgres_changes"?"postgres_changes":p.extension==="system"?"system":"other";
      const state=["ok","error","timeout"].includes(p.status)?p.status:"unknown";
      console.log("Realtime status:",role,extension,state);
      if(extension==="postgres_changes"&&state==="ok"){status.ready=true;ready();}
      if(state==="error"||state==="timeout"){status.error=true;clearTimeout(timer);reject(Error("Falha de assinatura Realtime: "+role+" "+extension+" "+state));}
    }
    if(m.event==="phx_error"||m.event==="phx_close"){status.error=true;clearTimeout(timer);reject(Error("Canal interrompido: "+role));}
    if(m.event==="postgres_changes")events.push(m.payload);
   });
   ws.addEventListener("error",()=>{status.error=true;clearTimeout(timer);reject(Error("Erro WebSocket: "+role));},{once:true});
   ws.addEventListener("close",()=>{status.closed=true;clearTimeout(timer);reject(Error("WebSocket fechado: "+role));},{once:true});
   let heartbeat=1;
   timers.push(setInterval(()=>{if(ws.readyState===WebSocket.OPEN)ws.send(JSON.stringify({topic:"phoenix",event:"heartbeat",payload:{},ref:String(++heartbeat)}));},10000));
 });
 return {role,org,events,status};
}
async function patch(role,org,marker){
 const response=await fetch(cfg.api+"/rest/v1/cpvidros_app_state?organization_id=eq."+org,{method:"PATCH",headers:{apikey:cfg.anon,Authorization:"Bearer "+cfg.tokens[role],"Content-Type":"application/json",Prefer:"return=representation"},body:JSON.stringify({payload:{quotes:[],products:[],cash:[],clients:[],labMarker:marker}})});
 if(!response.ok||(await response.json()).length!==1)throw Error("Gravacao de teste falhou");
}
function marker(c){return c.events.map(e=>e.data?.record?.payload?.labMarker)}
async function main(){
 try{
 const [owner,employee,other,outsider]=await Promise.all([join("owner",cfg.org1),join("employee",cfg.org1),join("other",cfg.org2),join("outsider",cfg.org1)]);
 console.log("Realtime: quatro assinaturas confirmadas pelo PostgreSQL");
 await patch("owner",cfg.org1,"org1");await patch("other",cfg.org2,"org2");
 for(let i=0;i<60&&(!marker(owner).includes("org1")||!marker(other).includes("org2"));i++)await sleep(500);
 await sleep(2000);
 for(const c of [owner,employee,other,outsider]){
   console.log("Realtime resumo:",c.role,"eventos="+c.events.length,"ready="+c.status.ready,"closed="+c.status.closed,"error="+c.status.error);
   if(c.status.error||c.status.closed)throw Error("Canal de teste interrompido: "+c.role);
 }
 if(!marker(owner).includes("org1")||!marker(other).includes("org2"))throw Error("Evento autorizado ausente: owner="+marker(owner).includes("org1")+" other="+marker(other).includes("org2"));
 if(marker(owner).includes("org2")||marker(other).includes("org1")||employee.events.length||outsider.events.length)throw Error("Vazamento Realtime");
 console.log("REALTIME: duas empresas recebem apenas seus eventos; funcionario e nao membro bloqueados");
 }finally{for(const timer of timers)clearInterval(timer);for(const s of sockets)s.close();}
}
main().catch(e=>{console.error(e.message);process.exitCode=1;});
