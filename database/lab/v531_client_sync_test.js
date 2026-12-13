// Executa as funcoes reais do index.html em VM, sem navegador, rede ou dados reais.
const fs=require("node:fs"),vm=require("node:vm"),assert=require("node:assert/strict");
const html=fs.readFileSync("index.html","utf8");
function take(start,end){const a=html.indexOf(start),b=html.indexOf(end,a+start.length);assert(a>=0&&b>a);return html.slice(a,b)}
const source=take("async function cloudWrite(){","document.getElementById('cloudLogin')")+take("function cloudEditProtected(){","function cloudMarkEdit(e)")+take("function cloudSetConflict(){","function cloudSend(topic");
let count=0;
function lab(){
 const original={quotes:[],cash:[],marker:"local"},remote={payload:{quotes:[],cash:[],marker:"remote"},updated_at:"rev2"};
 const calls=[],ctx={DB:original,cloudSession:{user:{id:"user1"}},cloudOrg:"org1",cloudVersion:"rev1",cloudBusy:false,cloudDirty:false,cloudConflict:false,cloudEmpty:false,cloudEditEpoch:0,cloudEditNode:null,cloudLastPoll:0,cloudStatus:{},cloudResolve:{hidden:true},navigator:{onLine:true},document:{hidden:false,activeElement:null},ui:{tab:"quotes",view:{kind:"list"}},cashForm:{},projectDraft:null,app:{contains:()=>false},teamAdmin:()=>true,cloudPath:()=>"/rest/v1/cpvidros_app_state?organization_id=eq.org1",cloudNormalize:p=>p,ensureProducts:()=>{},render:()=>{},cloudRecoveryVisibility:()=>{},cloudRequest:async(path,method,body)=>{calls.push({path,method,body});return path.includes("select=updated_at")?[{updated_at:"rev2"}]:[remote]}};
 vm.createContext(ctx);vm.runInContext(source,ctx);return {ctx,original,remote,calls}
}
async function test(label,fn){await fn();count++;console.log("OK:",label)}
(async()=>{
 await test("Atualizacao remota sem rascunho",async()=>{const {ctx,calls}=lab();await ctx.cloudTick(true);assert.equal(ctx.DB.marker,"remote");assert.equal(ctx.cloudVersion,"rev2");assert.equal(calls.length,2)});
 await test("Rascunho de orcamento preservado",async()=>{const {ctx,original,calls}=lab();ctx.ui.view.kind="edit";await ctx.cloudTick(true);assert.equal(ctx.DB,original);assert.equal(calls.length,1)});
 await test("Edicao iniciada durante resposta preservada",async()=>{const {ctx,original,remote}=lab();let n=0;ctx.cloudRequest=async()=>{if(++n===1)return [{updated_at:"rev2"}];ctx.cloudEditEpoch++;return [remote]};await ctx.cloudTick(true);assert.equal(ctx.DB,original);assert.equal(ctx.cloudVersion,"rev1")});
 await test("Projeto em andamento protegido",async()=>{const {ctx,original}=lab();ctx.ui.tab="projects";ctx.projectDraft={};await ctx.cloudTick(true);assert.equal(ctx.DB,original)});
 await test("Funcionario nao consulta estado",async()=>{const {ctx,calls}=lab();ctx.teamAdmin=()=>false;await ctx.cloudTick(true);assert.equal(calls.length,0)});
 await test("Offline mantem dados e nao envia",async()=>{const {ctx,calls,original}=lab();ctx.navigator.onLine=false;ctx.cloudDirty=true;await ctx.cloudWrite();assert.equal(ctx.DB,original);assert.equal(ctx.cloudDirty,true);assert.equal(calls.length,0)});
 await test("Conflito PATCH zero linhas bloqueia nova gravacao",async()=>{const {ctx,original}=lab();let n=0;ctx.cloudDirty=true;ctx.cloudRequest=async()=>{n++;return []};await ctx.cloudWrite();await ctx.cloudWrite();assert.equal(n,1);assert.equal(ctx.DB,original);assert.equal(ctx.cloudConflict,true);assert.equal(ctx.cloudDirty,true)});
 await test("Gravacao usa revisao esperada",async()=>{const {ctx,calls}=lab();ctx.cloudDirty=true;await ctx.cloudWrite();assert(calls[0].path.includes("updated_at=eq.rev1"));assert.equal(calls[0].method,"PATCH");assert.equal(ctx.cloudVersion,"rev2")});
 await test("Falha de rede preserva alteracoes pendentes",async()=>{const {ctx,original}=lab();ctx.cloudDirty=true;ctx.cloudRequest=async()=>{throw Error("rede")};await ctx.cloudWrite();assert.equal(ctx.DB,original);assert.equal(ctx.cloudDirty,true);assert.equal(ctx.cloudBusy,false)});
 await test("Mudanca de empresa durante consulta descarta resposta",async()=>{const {ctx,original}=lab();ctx.cloudRequest=async()=>{ctx.cloudOrg="org2";return [{updated_at:"rev2"}]};await ctx.cloudTick(true);assert.equal(ctx.DB,original)});
 console.log("INTEGRACAO CLIENTE: "+count+"/"+count+" verificacoes aprovadas (VM; rede simulada)");
})().catch(e=>{console.error(e);process.exitCode=1});
