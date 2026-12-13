"""Auth real via HTTP exclusivamente no Supabase local, dados ficticios."""
import json, os, urllib.request, urllib.error, uuid, subprocess, time, secrets
from urllib.parse import urlencode
api=os.environ["API_URL"]
db=os.environ["DB_URL"]
anon=os.environ["ANON_KEY"]
service=os.environ["SERVICE_ROLE_KEY"]
assert api in ("http://127.0.0.1:54321","http://localhost:54321")
assert db in ("postgresql://postgres:postgres@127.0.0.1:54322/postgres","postgresql://postgres:postgres@localhost:54322/postgres")
def call(path, method="GET", body=None, token=None, key=None, prefer=None):
    headers={"apikey":key or anon,"Authorization":"Bearer "+(token or key or anon),"Content-Type":"application/json"}
    if prefer: headers["Prefer"]=prefer
    req=urllib.request.Request(api+path,data=None if body is None else json.dumps(body).encode(),headers=headers,method=method)
    try:
        with urllib.request.urlopen(req, timeout=20) as response:
            raw=response.read()
            return response.status,json.loads(raw) if raw else None
    except urllib.error.HTTPError as exc:
        raw=exc.read()
        try: detail=json.loads(raw)
        except (ValueError, UnicodeError): detail=None
        return exc.code,detail
def sql(statement):
    subprocess.run(["psql",db,"-X","-v","ON_ERROR_STOP=1","-q","-c",statement],check=True,stdout=subprocess.DEVNULL)
n=0
def check(label, condition):
    global n
    if not condition: raise AssertionError(label)
    n+=1
    print("OK:",label,flush=True)
org1=str(uuid.uuid4());org2=str(uuid.uuid4())
users={}; password=secrets.token_urlsafe(24)
for role in ("owner","admin","employee","other","outsider"):
    email=role+"@cpvidros-lab.example"
    code,data=call("/auth/v1/admin/users","POST",{"email":email,"password":password,"email_confirm":True},key=service)
    check("Cadastro Auth "+role,code in (200,201) and isinstance(data,dict) and "id" in data)
    uid=str(uuid.UUID(data["id"]))
    code,session=call("/auth/v1/token?grant_type=password","POST",{"email":email,"password":password})
    check("Login Auth "+role,code==200 and session["user"]["id"]==uid and bool(session["access_token"]))
    users[role]=(uid,session["access_token"],session["refresh_token"])
for role in ("owner","admin","employee","other"):
    org=org2 if role=="other" else org1
    actual="owner" if role=="other" else ("member" if role=="employee" else role)
    sql(f"insert into public.cpvidros_members values ('{org}','{users[role][0]}','{actual}')")
for org,cid in ((org1,"c1"),(org2,"c2")):
    payload=json.dumps({"clients":[{"id":cid,"name":"Cliente ficticio "+cid,"phone":"123","email":"","doc":"","address":"","note":""}],"quotes":[],"products":[]})
    sql(f"insert into public.cpvidros_app_state values ('{org}','{payload}'::jsonb,clock_timestamp(),null)")
    sql(f"update public.cpvidros_app_state set payload=jsonb_set(payload,'{{clients}}','[]') where organization_id='{org}'")
def rest(table,role=None,params=None,method="GET",body=None,prefer=None,token=None):
    return call("/rest/v1/"+table+("?" + urlencode(params) if params else ""),method,body,token or (users[role][1] if role else None),prefer=prefer)
def rows(table,role,expected):
    code,data=rest(table,role,{"select":"organization_id"})
    check(table+" visibilidade "+role,code==200 and sorted(x["organization_id"] for x in data)==sorted(expected))
# Aguarda apenas a recarga do schema, sem repetir as verificacoes.
for attempt in range(15):
    if rest("cpvidros_app_state","owner")[0]==200: break
    time.sleep(1)
for role in ("owner","admin"):
    rows("cpvidros_app_state",role,[org1])
rows("cpvidros_app_state","employee",[])
rows("cpvidros_app_state","other",[org2])
rows("cpvidros_app_state","outsider",[])
for role,expected in (("owner",[org1]),("other",[org2]),("admin",[]),("employee",[]),("outsider",[])):
    rows("cpvidros_critical_backups",role,expected)
check("Anonimo sem leitura do estado",rest("cpvidros_app_state")[0] in (401,403))
check("Anonimo sem leitura de backup",rest("cpvidros_critical_backups")[0] in (401,403))
check("JWT adulterado rejeitado",rest("cpvidros_app_state",token="invalid.jwt.token")[0] in (401,403))
code,_=call("/auth/v1/token?grant_type=password","POST",{"email":"owner@cpvidros-lab.example","password":"errada"})
check("Senha errada rejeitada",code in (400,401))
code,data=call("/auth/v1/user","PUT",{"data":{"role":"owner"}},token=users["employee"][1])
check("Metadata de usuario modificavel",code==200)
code,data=call("/auth/v1/token?grant_type=refresh_token","POST",{"refresh_token":users["employee"][2]})
check("Renovacao real de sessao",code==200 and bool(data["access_token"]))
users["employee"]=(users["employee"][0],data["access_token"],data["refresh_token"])
rows("cpvidros_critical_backups","employee",[])
rows("cpvidros_app_state","employee",[])
code,data=rest("cpvidros_app_state","employee",{"select":"payload,updated_at","organization_id":"eq."+org1})
check("Funcionario sem acesso direto ao payload mesmo com metadata owner",code==200 and data==[])
code,data=rest("cpvidros_members","employee",{"select":"organization_id,user_id,role"})
check("Funcionario conserva acesso ao proprio vinculo",code==200 and data==[{"organization_id":org1,"user_id":users["employee"][0],"role":"member"}])
code,data=rest("cpvidros_members","employee",{"user_id":"eq."+users["employee"][0]},"PATCH",{"role":"owner"},prefer="return=representation")
check("Funcionario nao pode promover seu proprio vinculo",code in (401,403))
for role,org in (("employee",org1),("outsider",org1),("other",org1),("owner",org2)):
    code,data=rest("cpvidros_app_state",role,{"organization_id":"eq."+org},"PATCH",{"payload":{"unauthorized":True}},prefer="return=representation")
    check("Gravacao indevida bloqueada "+role,code in (401,403) or (code==200 and data==[]))
code,state=rest("cpvidros_app_state","owner",{"organization_id":"eq."+org1})
check("Estado preservado",code==200 and state[0]["payload"]["clients"]==[])
code,backups=rest("cpvidros_critical_backups","owner")
check("Backup original disponivel",code==200 and len(backups)==1 and backups[0]["payload"]["clients"][0]["id"]=="c1")
args={"p_org":org1,"p_expected":state[0]["updated_at"],"p_backup":backups[0]["id"],"p_module":"clients","p_id":"c1","p_preview":True}
for role in ("admin","employee","other","outsider"):
    code,_=rest("rpc/cpvidros_recover_selective_v53",role,method="POST",body=args)
    check("RPC de recuperacao negada "+role,code in (401,403))
code,_=rest("rpc/cpvidros_recover_selective_v53",method="POST",body=args)
check("RPC anonima negada",code in (401,403,404))
code,preview=rest("rpc/cpvidros_recover_selective_v53","owner",method="POST",body=args)
check("Previa via JWT real",code==200 and preview["preview"] is True and len(preview["payload"]["clients"])==1)
code,unchanged=rest("cpvidros_app_state","owner",{"organization_id":"eq."+org1})
check("Previa nao grava",code==200 and unchanged==state)
args["p_preview"]=False
code,result=rest("rpc/cpvidros_recover_selective_v53","owner",method="POST",body=args)
check("Restauracao via JWT real",code==200 and result["preview"] is False and result["payload"]["clients"][0]["id"]=="c1")
code,error=rest("rpc/cpvidros_recover_selective_v53","owner",method="POST",body=args)
check("Revisao anterior rejeitada com SQLSTATE PT409",code==409 and isinstance(error,dict) and error.get("code")=="PT409")
code,error=rest("rpc/cpvidros_restore_v52","owner",method="POST",body={"p_org":org1,"p_expected":state[0]["updated_at"],"p_payload":result["payload"]})
check("Restauracao legada com revisao anterior retorna HTTP 409",code==409 and isinstance(error,dict) and error.get("code")=="PT409")
code,after=rest("cpvidros_app_state","owner",{"organization_id":"eq."+org1})
check("Conflitos preservam dados e revisao",code==200 and after[0]["payload"]==result["payload"] and after[0]["updated_at"]==result["updated_at"])
code,_=rest("cpvidros_critical_backups","owner",{"id":"eq."+backups[0]["id"]},"DELETE")
check("Backup imutavel para owner",code in (401,403))
# A mudança de papel precisa valer mesmo para um JWT já emitido.
sql(f"update public.cpvidros_members set role='member' where organization_id='{org1}' and user_id='{users['admin'][0]}'")
rows("cpvidros_app_state","admin",[])
code,data=rest("cpvidros_members","admin",{"select":"role"})
check("Rebaixamento imediato sem renovar JWT",code==200 and data==[{"role":"member"}])
sql(f"delete from public.cpvidros_members where organization_id='{org1}' and user_id='{users['admin'][0]}'")
rows("cpvidros_app_state","admin",[])
print(f"AUTH E RLS LOCAL: {n}/{n} verificacoes aprovadas")

# A fixture dos setores e uma proposta; reproduz os campos do aplicativo.
sql(f"insert into public.cpvidros_sector_access values ('{org1}','{users['employee'][0]}','producao')")
tasks={}
for sector in ("comercial","producao","instalacao"):
    code,data=rest("cpvidros_sector_tasks","owner",method="POST",body={"organization_id":org1,"sector":sector,"title":"Ficticio "+sector,"description":"Medida de teste","due_date":None},prefer="return=representation")
    check("Owner cria tarefa "+sector,code==201 and len(data)==1)
    tasks[sector]=data[0]["id"]
code,data=rest("cpvidros_sector_tasks","other",method="POST",body={"organization_id":org2,"sector":"producao","title":"Outra empresa"},prefer="return=representation")
check("Tarefa empresa externa criada",code==201 and len(data)==1)
other_task=data[0]["id"]
code,data=rest("cpvidros_sector_tasks","employee",{"select":"id,sector,cpvidros_sector_updates(actor_id,status,note,created_at)"})
check("Funcionario ve apenas setor autorizado",code==200 and len(data)==1 and data[0]["id"]==tasks["producao"])
code,data=rest("cpvidros_sector_access","employee",{"select":"sector"})
check("Funcionario consulta propria permissao de setor",code==200 and data==[{"sector":"producao"}])
code,data=rest("cpvidros_sector_tasks","outsider")
check("Nao membro nao ve tarefas",code==200 and data==[])
code,data=rest("cpvidros_sector_tasks","other")
check("Outra empresa nao ve tarefas locais",code==200 and [x["id"] for x in data]==[other_task])
code,_=rest("cpvidros_sector_tasks","employee",method="POST",body={"organization_id":org1,"sector":"producao","title":"Indevida"})
check("Funcionario nao cria tarefa",code in (401,403))
for tid,label in ((tasks["comercial"],"setor indevido"),(other_task,"empresa externa")):
    code,_=rest("cpvidros_sector_updates","employee",method="POST",body={"task_id":tid,"status":"andamento","note":"indevida"})
    check("Andamento bloqueado "+label,code in (401,403))
code,data=rest("cpvidros_sector_updates","employee",method="POST",body={"task_id":tasks["producao"],"status":"andamento","note":"Teste"},prefer="return=representation")
check("Andamento autorizado com ator real",code==201 and len(data)==1 and data[0]["actor_id"]==users["employee"][0])
code,_=rest("cpvidros_sector_updates","employee",method="POST",body={"task_id":tasks["producao"],"actor_id":users["owner"][0],"status":"andamento","note":"indevida"})
check("Ator falsificado bloqueado",code in (401,403))
code,data=rest("cpvidros_sector_tasks","employee",{"id":"eq."+tasks["producao"]},"PATCH",{"closed":True},prefer="return=representation")
check("Funcionario nao encerra tarefa",code in (401,403) or (code==200 and data==[]))
code,data=rest("cpvidros_sector_tasks","owner",{"id":"eq."+tasks["producao"]},"PATCH",{"closed":True},prefer="return=representation")
check("Owner encerra tarefa",code==200 and len(data)==1 and data[0]["closed"] is True)
code,_=rest("cpvidros_sector_updates","employee",method="POST",body={"task_id":tasks["producao"],"status":"concluido","note":"indevida"})
check("Tarefa encerrada bloqueia andamento",code in (401,403))
sql(f"delete from public.cpvidros_sector_access where organization_id='{org1}' and user_id='{users['employee'][0]}'")
code,data=rest("cpvidros_sector_tasks","employee")
check("Revogacao setor vale no JWT anterior",code==200 and data==[])
code,data=rest("cpvidros_sector_updates","employee")
check("Historico protegido apos revogacao",code==200 and data==[])
print(f"AUTH, RLS E SETORES LOCAL: {n}/{n} verificacoes aprovadas")
# Realtime usa tokens reais e a politica restritiva. Nenhuma credencial vai ao log.
subprocess.run(["node","--experimental-websocket",os.path.join(os.path.dirname(__file__),"v53_auth_realtime.js")],
 input=json.dumps({"api":api,"anon":anon,"org1":org1,"org2":org2,"tokens":{k:users[k][1] for k in ("owner","employee","other","outsider")}}),text=True,check=True)
