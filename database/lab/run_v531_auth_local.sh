#!/usr/bin/env bash
# Apenas runner GitHub descartavel, sem projeto remoto ou segredos comerciais.
set -euo pipefail
[[ "${GITHUB_ACTIONS:-}" == true && "${GITHUB_REF_NAME:-}" == lab-v531-postgresql-gratuito ]] || { echo "Execute somente no CI do laboratorio."; exit 2; }
repo=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
cd "$work"
unset SUPABASE_ACCESS_TOKEN SUPABASE_DB_PASSWORD SUPABASE_PROJECT_ID SUPABASE_PROJECT_REF
cli(){ npx --yes supabase@3.4.0 "$@"; }
cleanup(){ cli stop --no-backup >/dev/null 2>&1 || true; rm -rf "$work"; }
trap cleanup EXIT
cli init
cli start > "$work/start.log" 2>&1 || { echo "Falha ao iniciar Supabase local; consulte diagnostico sem credenciais."; exit 1; }
# Os valores sao chaves locais descartaveis. Nunca imprimir ou persistir.
umask 077
cli status -o env > "$work/local.env"
set -a
source "$work/local.env"
set +a
[[ "${API_URL:-}" == http://127.0.0.1:* && "${DB_URL:-}" == postgresql://postgres:*@127.0.0.1:* ]] || { echo "Endpoint nao local; abortando."; exit 2; }
export LAB_REPO="$repo"
node --input-type=module <<'JS'
import {readFileSync} from 'node:fs';
import {spawnSync} from 'node:child_process';
import {randomUUID} from 'node:crypto';
const {API_URL,DB_URL,LAB_REPO}=process.env;
const ANON_KEY=process.env.PUBLISHABLE_KEY || process.env.ANON_KEY;
const SERVICE_ROLE_KEY=process.env.SECRET_KEY || process.env.SERVICE_ROLE_KEY;
if(!ANON_KEY || !SERVICE_ROLE_KEY) throw Error('Chaves locais ausentes');
const read=p=>readFileSync(LAB_REPO+'/'+p,'utf8');
const check=(b,label)=>{if(!b)throw Error(label);console.log('OK: '+label)};
function sql(input){
 const r=spawnSync('psql',[DB_URL,'-X','-v','ON_ERROR_STOP=1','-q'],{input,encoding:'utf8'});
 if(r.status!==0) throw Error('SQL local falhou: '+(r.stderr||r.error?.message||'').replaceAll(DB_URL,'[local-db]'));
}
async function req(path,key=ANON_KEY,token=key,method='GET',body){
 const r=await fetch(API_URL+path,{method,headers:{apikey:key,...((token!==key || key.startsWith('eyJ'))?{Authorization:'Bearer '+token}:{}),'Content-Type':'application/json',Prefer:'return=representation'},...(body!==undefined?{body:JSON.stringify(body)}:{})});
 const t=await r.text();let data;try{data=JSON.parse(t)}catch{data=t}
 return {status:r.status,ok:r.ok,data};
}
const users={};
for(const role of ['owner','admin','employee','external','nonmember']){
 const email=role+'@example.com',password='Lab-'+randomUUID()+'-aA9!';
 const created=await req('/auth/v1/admin/users',SERVICE_ROLE_KEY,SERVICE_ROLE_KEY,'POST',{email,password,email_confirm:true});
 check(created.ok&&/^[0-9a-f-]{36}$/.test(created.data.id),'cadastro Auth local '+role);
 const login=await req('/auth/v1/token?grant_type=password',ANON_KEY,ANON_KEY,'POST',{email,password});
 check(login.ok&&login.data.access_token&&login.data.user.id===created.data.id,'login Auth real '+role);
 users[role]={id:created.data.id,token:login.data.access_token};
}
const org='00000000-0000-4000-8000-000000000041',external='00000000-0000-4000-8000-000000000051';
let base=read('database/lab/v531_fixture.sql')
 .replace(/do \$\$ begin[\s\S]*?end \$\$;/,'')
 .replace(/create schema private;/,'create schema if not exists private;')
 .replace(/^create schema auth;\n|^create role (?:anon|authenticated) nologin;\n|^create function auth\.uid\(\).*\n/gm,'');
sql(base);
let fixture=read('database/lab/v53_recovery_fixture.sql');
for(const [suffix,role] of [['042','owner'],['043','admin'],['044','employee'],['052','external']]){
 fixture=fixture.replaceAll('00000000-0000-4000-8000-000000000'+suffix,users[role].id);
}
// A fixture fornece politicas de base de laboratorio; Auth e PostgREST reais.
sql(fixture);
sql(read('database/v53_recovery_guard.sql'));
sql(read('database/v53_critical_backups.sql'));
sql(read('database/v53_selective_recovery.sql'));
// Remove eventuais GRANTs automaticos do Supabase local que nao fazem parte da fixture.
sql('revoke all on public.cpvidros_members,public.cpvidros_app_state from public,anon,authenticated; grant select on public.cpvidros_members,public.cpvidros_app_state to authenticated; grant update(payload) on public.cpvidros_app_state to authenticated; notify pgrst, \'reload schema\';');
const state='/rest/v1/cpvidros_app_state?select=organization_id,payload';
// Aguarda atualizacao do cache de schema antes das assercoes.
for(let i=0;i<30;i++){
 const ready=await req(state,ANON_KEY,users.owner.token);
 if(ready.ok)break;
 if(i===29)throw Error('Data API indisponivel: HTTP '+ready.status+' '+(ready.data?.code||''));
 await new Promise(resolve=>setTimeout(resolve,1000));
}
const backups='/rest/v1/cpvidros_critical_backups?select=organization_id';
const as=(role,path,method='GET',body)=>req(path,ANON_KEY,users[role].token,method,body);
const rows=(r,n)=>r.ok&&Array.isArray(r.data)&&r.data.length===n;
for(const [role,expected] of [['owner',org],['admin',org],['external',external]]){
 const r=await as(role,state);check(rows(r,1)&&r.data[0].organization_id===expected,'RLS leitura isolada '+role);
}
for(const role of ['employee','nonmember'])check(rows(await as(role,state),0),'RLS bloqueia estado '+role);
const anon=await req(state);check(!anon.ok||rows(anon,0),'anon sem leitura');
const tampered=await req(state,ANON_KEY,users.owner.token.slice(0,-8)+'INVALID!');check(!tampered.ok,'token adulterado rejeitado');
const filter='/rest/v1/cpvidros_app_state?organization_id=eq.';
for(const role of ['owner','external']){
 const id=role==='owner'?org:external;
 const before=await as(role,state);
 const payload={...before.data[0].payload,clients:[]};
 check(rows(await as(role,filter+id,'PATCH',{payload}),1),'gravacao autorizada '+role);
}
check(rows(await as('owner',backups),1),'owner ve somente seu arquivo');
check(rows(await as('external',backups),1),'owner externo ve somente seu arquivo');
for(const role of ['admin','employee','nonmember'])check(rows(await as(role,backups),0),'arquivo bloqueado '+role);
const foreign=await as('owner',filter+external,'PATCH',{payload:{clients:[{id:'indevido'}]}});
check(!foreign.ok||rows(foreign,0),'PATCH empresa externa bloqueado');
const employee=await as('employee',filter+org,'PATCH',{payload:{clients:[{id:'indevido'}]}});
check(!employee.ok||rows(employee,0),'PATCH funcionario bloqueado');
const current=await as('owner',state);
check(rows(current,1)&&current.data[0].payload.clients.length===0,'estado preservado depois das tentativas');
sql("update public.cpvidros_members set role='employee' where user_id='"+users.admin.id+"';");
check(rows(await as('admin',state),0),'revogacao com token ainda valido');
console.log('AUTH REAL LOCAL: cadastro, login, JWT, RLS, arquivo critico e revogacao aprovados (politicas base de laboratorio).');
JS
