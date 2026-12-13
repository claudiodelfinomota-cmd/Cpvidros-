// Laboratorio: protocolo Realtime v1 identico ao utilizado no index.html.
const fs=require("node:fs"); const cfg=JSON.parse(fs.readFileSync(0,"utf8"));
if(!["http://localhost:54321","http://127.0.0.1:54321"].includes(cfg.api))throw Error("Endpoint nao local");
const sockets=[];
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
async function join(role,org){
 const topic="realtime:cpvidros-"+org;
 const ws=new WebSocket(cfg.api.replace(/^http:/,"ws:")+"/realtime/v1/websocket?apikey="+encodeURIComponent(cfg.anon)+"&vsn=1.0.0");
 sockets.push(ws); const events=[];
 await new Promise((resolve,reject)=>{
   const timer=setTimeout(()=>reject(Error("Timeout de assinatura: "+role)),20000);
   ws.addEventListener("open",()=>ws.send(JSON.stringify({topic,event:"phx_join",payload:{config:{broadcast:{ack:false,self:false},presence:{enabled:false},postgres_changes:[{event:"UPDATE",schema:"public",table:"cpvidros_app_state",filter:"organization_id=eq."+org}],private:false},access_token:cfg.tokens[role]},ref:"1",join_ref:"1"})));
   ws.addEventListener("message",e=>{const m=JSON.parse(e.data);
    if(m.event==="phx_reply"&&m.ref==="1"){clearTimeout(timer); if(m.payload.status==="ok"&&m.payload.response?.postgres_changes?.length)resolve();else reject(Error("Assinatura recusada: "+role));}
    if(m.event==="postgres_changes")events.push(m.payload);
   });
   ws.addEventListener("error",()=>{clearTimeout(timer);reject(Error("Erro WebSocket: "+role));},{once:true});
 });
 return {role,org,events};
}
async function patch(role,org,marker){
 const response=await fetch(cfg.api+"/rest/v1/cpvidros_app_state?organization_id=eq."+org,{method:"PATCH",headers:{apikey:cfg.anon,Authorization:"Bearer "+cfg.tokens[role],"Content-Type":"application/json",Prefer:"return=representation"},body:JSON.stringify({payload:{quotes:[],products:[],cash:[],clients:[],labMarker:marker}})});
 if(!response.ok||(await response.json()).length!==1)throw Error("Gravacao de teste falhou");
}
function marker(c){return c.events.map(e=>e.data?.record?.payload?.labMarker)}
async function main(){
 try{
 const [owner,employee,other,outsider]=await Promise.all([join("owner",cfg.org1),join("employee",cfg.org1),join("other",cfg.org2),join("outsider",cfg.org1)]);
 await sleep(2500);
 await patch("owner",cfg.org1,"org1");await patch("other",cfg.org2,"org2");
 for(let i=0;i<30&&(!marker(owner).includes("org1")||!marker(other).includes("org2"));i++)await sleep(500);
 await sleep(2000);
 if(!marker(owner).includes("org1")||!marker(other).includes("org2"))throw Error("Evento autorizado ausente");
 if(marker(owner).includes("org2")||marker(other).includes("org1")||employee.events.length||outsider.events.length)throw Error("Vazamento Realtime");
 console.log("REALTIME: duas empresas recebem apenas seus eventos; funcionario e nao membro bloqueados");
 }finally{for(const s of sockets)s.close();}
}
main().catch(e=>{console.error(e.message);process.exitCode=1;});
