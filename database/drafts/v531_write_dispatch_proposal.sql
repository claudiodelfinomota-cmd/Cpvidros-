-- RASCUNHO INTEGRADO V5.3.1. NAO INSTALAR EM PRODUCAO.
-- Nao substitui ainda as gravacoes antigas. Termina em ROLLBACK.
-- Este arquivo combina as tres funcoes puras anteriormente testadas,
-- com um dispatcher transacional AINDA NAO EXECUTADO.
begin;
create or replace function private.cpvidros_v531_client_patch_candidate(
 p_current jsonb,p_id text,p_expected jsonb,p_patch jsonb,
 p_revision bigint,p_expected_revision bigint
) returns jsonb language sql immutable security invoker set search_path to '' as $fn$
with matched as (
 select value as record, ordinality as pos
 from jsonb_array_elements(case when jsonb_typeof(p_current->'clients')='array' then p_current->'clients' else '[]'::jsonb end) with ordinality
 where value->>'id'=p_id
), chosen as (select count(*) n, min(pos) pos, jsonb_agg(record)->0 as record from matched),
validated as (
 select pos,record, case when
 jsonb_typeof(p_current)='object' and jsonb_typeof(p_current->'clients')='array'
 and p_id is not null and length(btrim(p_id)) between 1 and 200
 and p_revision is not null and p_expected_revision is not null and p_revision=p_expected_revision
 and n=1 and jsonb_typeof(record)='object' and jsonb_typeof(record->'id')='string'
 and jsonb_typeof(p_expected)='object' and record=p_expected
 and jsonb_typeof(p_patch)='object' and p_patch<>'{}'::jsonb
 and not exists(select 1 from jsonb_each(case when jsonb_typeof(p_patch)='object' then p_patch else '{}'::jsonb end) as e(k,v)
 where k not in ('note','email','address') or jsonb_typeof(v) is distinct from 'string' or length(v#>>'{}')>2000)
 and record||p_patch<>record then true else false end as allowed
 from chosen
)
select case when allowed then jsonb_set(p_current,array['clients',(pos-1)::text],record||p_patch,false) else null end from validated;
$fn$;
revoke all on function private.cpvidros_v531_client_patch_candidate(jsonb,text,jsonb,jsonb,bigint,bigint) from public,anon,authenticated;
-- Rascunho deliberadamente revertido.

create or replace function private.cpvidros_v531_product_quote_patch_candidate(
 p_current jsonb,p_module text,p_id text,p_expected jsonb,p_patch jsonb,
 p_revision bigint,p_expected_revision bigint
) returns jsonb language sql immutable security invoker set search_path to '' as $fn$
with matched as (
 select value as record, ordinality as pos
 from jsonb_array_elements(case when jsonb_typeof(p_current->p_module)='array' then p_current->p_module else '[]'::jsonb end) with ordinality
 where value->>'id'=p_id
), chosen as (select count(*) n,min(pos) pos,jsonb_agg(record)->0 record from matched),
validated as (
 select pos,record,case when
 jsonb_typeof(p_current)='object' and p_module in ('products','quotes')
 and p_id ~ '^[1-9][0-9]{0,13}$'
 and p_revision is not null and p_expected_revision is not null and p_revision=p_expected_revision
 and n=1 and jsonb_typeof(record)='object' and jsonb_typeof(record->'id')='number'
 and jsonb_typeof(p_expected)='object' and record=p_expected
 and jsonb_typeof(p_patch)='object' and p_patch<>'{}'::jsonb
 and record||p_patch<>record
 and case when p_module='products' then
   p_patch ? 'priceCents' and p_patch-'priceCents'='{}'::jsonb
   and jsonb_typeof(p_patch->'priceCents')='number'
   and (p_patch->>'priceCents') ~ '^[0-9]{1,12}$'
   and record->>'priceMode' in ('unit','m2')
   and jsonb_typeof(record->'priceCents')='number'
 else
   record->>'status'='rascunho' and record->'serviceDone'='false'::jsonb
   and record->'remainderPaid'='null'::jsonb
   and (not record ? 'approvedAt' or record->'approvedAt'='null'::jsonb)
   and jsonb_typeof(record->'title')='string' and jsonb_typeof(record->'notes')='string'
   and not exists(select 1 from jsonb_each(case when jsonb_typeof(p_patch)='object' then p_patch else '{}'::jsonb end) e(k,v)
     where k not in ('title','notes') or jsonb_typeof(v) is distinct from 'string' or length(v#>>'{}')>2000)
   and not exists(select 1 from jsonb_path_query(p_current-'quotes','$.**.quoteId') x where x#>>'{}'=p_id)
   and not exists(select 1 from jsonb_path_query(p_current-'quotes','$.**.quote.id') x where x#>>'{}'=p_id)
   and not exists(select 1 from jsonb_path_query(p_current-'quotes','$.**.quote') x where x#>>'{}'=p_id)
 end then true else false end allowed from chosen
)
select case when allowed then jsonb_set(p_current,array[p_module,(pos-1)::text],record||p_patch,false) else null end from validated;
$fn$;
revoke all on function private.cpvidros_v531_product_quote_patch_candidate(jsonb,text,text,jsonb,jsonb,bigint,bigint) from public,anon,authenticated;

create or replace function private.cpvidros_v531_stock_finance_candidate(
 p_current jsonb,p_operation text,p_id text,p_expected jsonb,p_kind text,p_amount bigint,
 p_revision bigint,p_expected_revision bigint,p_move_id uuid,p_actor uuid,p_at timestamptz,p_note text
) returns jsonb language sql immutable security invoker set search_path to '' as $fn$
with arrays as (
 select case when p_operation='stock' then 'stockItems' else 'finEntries' end module,
 case when p_operation='stock' then 'stockMoves' else 'cash' end ledger
), matches as (
 select value r,ordinality pos from arrays,
 lateral jsonb_array_elements(case when jsonb_typeof(p_current->module)='array' then p_current->module else '[]'::jsonb end) with ordinality
 where value->>'id'=p_id
), chosen as (select count(*) n,min(pos) pos,jsonb_agg(r)->0 r from matches),
prepared as (
 select a.*,c.*,case when p_operation='stock' then
 case when jsonb_typeof(r->'balance')='number' and r->>'balance'~'^[0-9]{1,13}$'
 and p_amount between 1 and 1000000000000 then (r->>'balance')::numeric + case when p_kind='entrada' then p_amount else -p_amount end end
 else null end new_balance,
 case when p_operation='settle' and jsonb_typeof(p_current->'nextCash')='number' and p_current->>'nextCash'~'^[1-9][0-9]{0,14}$' then (p_current->>'nextCash')::bigint end cash_id
 from arrays a cross join chosen c
), guarded as (
 select *,case when
 jsonb_typeof(p_current)='object' and p_operation in ('stock','settle')
 and jsonb_typeof(p_current->module)='array' and jsonb_typeof(p_current->ledger)='array'
 and p_revision is not null and p_expected_revision is not null and p_revision=p_expected_revision
 and n=1 and jsonb_typeof(r->'id')='string' and r=p_expected
 and p_id is not null and btrim(p_id)<>'' and p_actor is not null and p_at is not null
 and case when p_operation='stock' then
   p_kind in ('entrada','saida') and p_amount>0 and new_balance between 0 and 1000000000000
   and (r->>'balance')::numeric between 0 and 1000000000000
   and jsonb_typeof(r->'unit')='string' and (r->>'unit' not in ('barra','un') or p_amount%1000=0)
   and p_move_id is not null and p_note is not null and length(btrim(p_note)) between 1 and 500
   and not exists(select 1 from jsonb_array_elements(p_current->ledger) x where x->>'id'=p_move_id::text)
 else
   r->>'kind' in ('receber','pagar') and r->'cashId'='null'::jsonb
   and (not r ? 'cancelled' or r->'cancelled'='false'::jsonb)
   and jsonb_typeof(r->'amount')='number' and r->>'amount'~'^[1-9][0-9]{0,11}$'
   and jsonb_typeof(r->'desc')='string' and length(btrim(r->>'desc'))>0
   and cash_id is not null and cash_id<9007199254740991
   and not exists(select 1 from jsonb_array_elements(p_current->ledger) x where x->>'finId'=p_id or x->>'id'=cash_id::text)
   and not exists(select 1 from jsonb_array_elements(p_current->module) x where x->>'cashId'=cash_id::text)
   and (r->'quoteId' is null or r->'quoteId'='null'::jsonb or
       (select count(*) from jsonb_array_elements(case when jsonb_typeof(p_current->'quotes')='array' then p_current->'quotes' else '[]'::jsonb end) q where q->'id'=r->'quoteId')=1)
 end then true else false end allowed from prepared
)
select case when not allowed then null
 when p_operation='stock' then jsonb_set(jsonb_set(p_current,array[module,(pos-1)::text,'balance'],to_jsonb(new_balance),false),array[ledger],(p_current->ledger)||jsonb_build_array(jsonb_build_object('id',p_move_id,'item',p_id,'kind',p_kind,'qty',p_amount,'note',p_note,'actor',p_actor,'date',p_at)),false)
 else jsonb_set(jsonb_set(jsonb_set(p_current,array[module,(pos-1)::text,'cashId'],to_jsonb(cash_id),false),array[ledger],(p_current->ledger)||jsonb_build_array(jsonb_build_object('id',cash_id,'kind',case when r->>'kind'='receber' then 'entrada' else 'saida' end,'description',r->>'desc','amountCents',r->'amount','date',(p_at at time zone 'America/Fortaleza')::date,'quoteId',coalesce(r->'quoteId','null'::jsonb),'finId',p_id)),false),'{nextCash}',to_jsonb(cash_id+1),false) end from guarded;
$fn$;
revoke all on function private.cpvidros_v531_stock_finance_candidate(jsonb,text,text,jsonb,text,bigint,bigint,bigint,uuid,uuid,timestamptz,text) from public,anon,authenticated;

create table private.cpvidros_v531_requests (
 organization_id uuid not null,
 request_id uuid not null,
 actor_id uuid not null,
 request_hash bytea not null check(octet_length(request_hash)=32),
 resulting_revision timestamptz not null,
 created_at timestamptz not null default clock_timestamp(),
 primary key (organization_id,request_id)
);
alter table private.cpvidros_v531_requests enable row level security;
revoke all on private.cpvidros_v531_requests from public,anon,authenticated;

create or replace function private.cpvidros_v531_dispatch(
 p_org uuid,p_request uuid,p_expected_revision timestamptz,p_operation text,
 p_id text,p_expected jsonb,p_patch jsonb,p_kind text,p_amount bigint,p_note text
) returns jsonb language plpgsql security definer set search_path to '' as $fn$
declare
 p_actor uuid := auth.uid(); p_role text;
 p_revision timestamptz; p_current jsonb; candidate jsonb;
 p_hash bytea; prior private.cpvidros_v531_requests%rowtype;
 p_seen boolean; p_seen_actor uuid; p_seen_hash bytea;
 decision text; resulting_revision timestamptz; server_at timestamptz;
 pos integer; old_quote_time bigint;
begin
 if p_actor is null or p_org is null then
  raise exception 'Acesso nao autorizado' using errcode='42501';
 end if;
 -- Bloqueia alteracao concorrente do vinculo de autorizacao.
 select m.role into p_role from public.cpvidros_members m
 where m.organization_id=p_org and m.user_id=p_actor for share;
 if p_role is null or p_role not in ('owner','admin') then
  raise exception 'Acesso administrativo necessario' using errcode='42501';
 end if;
 if p_operation is null or p_operation not in ('client','product','quote','stock','settle')
 or p_request is null or p_id is null or length(btrim(p_id)) not between 1 and 200
 or jsonb_typeof(p_expected) is distinct from 'object'
 or octet_length(p_expected::text)>65536 then
  raise exception 'Operacao ou identificacao invalida' using errcode='22023';
 end if;
 if p_operation in ('client','product','quote') then
  if jsonb_typeof(p_patch) is distinct from 'object' or octet_length(p_patch::text)>16384
  or p_kind is not null or p_amount is not null or p_note is not null then
   raise exception 'Parametros incompatíveis' using errcode='22023';
  end if;
 elsif p_operation='stock' then
  if p_patch is not null or p_kind is null or p_amount is null or p_note is null then
   raise exception 'Parametros incompatíveis' using errcode='22023';
  end if;
 elsif p_patch is not null or p_kind is not null or p_amount is not null or p_note is not null then
  raise exception 'Parametros incompatíveis' using errcode='22023';
 end if;
 -- Hash do pedido completo. Revisao real, ator e horario nao vêm do cliente.
 p_hash:=sha256(convert_to(jsonb_build_object('operation',p_operation,'id',p_id,
 'revision',extract(epoch from p_expected_revision),'expected',p_expected,
 'patch',p_patch,'kind',p_kind,'amount',p_amount,'note',p_note)::text,'UTF8'));
 -- Todos os pedidos da mesma empresa passam pelo mesmo bloqueio de linha.
 select s.payload,s.updated_at into p_current,p_revision
 from public.cpvidros_app_state s where s.organization_id=p_org for update;
 if not found then raise exception 'Estado ausente' using errcode='22023'; end if;
 select * into prior from private.cpvidros_v531_requests r
 where r.organization_id=p_org and r.request_id=p_request;
 p_seen:=found; p_seen_actor:=prior.actor_id; p_seen_hash:=prior.request_hash;
 decision:=case
 when p_role is null or p_role not in ('owner','admin') then 'denied'
 when p_operation is null or p_operation not in ('client','product','quote','stock','settle') or p_request is null or p_actor is null or p_org is null then 'invalid'
 when p_seen then case when p_seen_actor=p_actor and p_seen_hash=p_hash then 'replay' else 'collision' end
 when p_revision is null or p_expected_revision is null or p_revision<>p_expected_revision then 'conflict'
 else 'apply' end;
 if decision='replay' then
  return jsonb_build_object('request_id',p_request,'applied_revision',prior.resulting_revision,'replay',true,'reload_required',true);
 elsif decision='denied' then raise exception 'Acesso negado' using errcode='42501';
 elsif decision='conflict' then raise exception 'Revisao alterada; sincronize' using errcode='40001';
 elsif decision<>'apply' then raise exception 'Requisicao invalida ou reutilizada' using errcode='22023';
 end if;
 server_at:=clock_timestamp();
 -- A revisao temporal JA foi comparada sob bloqueio. Os argumentos numericos
 -- das funcoes puras ficam iguais somente por essa razao.
 case p_operation
 when 'client' then candidate:=private.cpvidros_v531_client_patch_candidate(p_current,p_id,p_expected,p_patch,1,1);
 when 'product' then candidate:=private.cpvidros_v531_product_quote_patch_candidate(p_current,'products',p_id,p_expected,p_patch,1,1);
 when 'quote' then
  candidate:=private.cpvidros_v531_product_quote_patch_candidate(p_current,'quotes',p_id,p_expected,p_patch,1,1);
  if candidate is not null then
   select (ordinality-1)::integer into pos from jsonb_array_elements(candidate->'quotes') with ordinality where value->>'id'=p_id;
   if jsonb_typeof(p_expected->'updatedAt') is distinct from 'number' or (p_expected->>'updatedAt') !~ '^[0-9]{1,15}$' then
    raise exception 'Data anterior invalida' using errcode='22023';
   end if;
   old_quote_time:=(p_expected->>'updatedAt')::bigint;
   candidate:=jsonb_set(candidate,array['quotes',pos::text,'updatedAt'],to_jsonb(greatest(old_quote_time+1,floor(extract(epoch from server_at)*1000)::bigint)),false);
  end if;
 when 'stock','settle' then candidate:=private.cpvidros_v531_stock_finance_candidate(p_current,p_operation,p_id,p_expected,p_kind,p_amount,1,1,p_request,p_actor,server_at,p_note);
 end case;
 if candidate is null or candidate=p_current then raise exception 'Operacao rejeitada' using errcode='22023'; end if;
 -- Auditoria e backups existentes continuam a ser acionados pelos triggers.
 update public.cpvidros_app_state s set payload=candidate,updated_at=server_at,updated_by=p_actor
 where s.organization_id=p_org and s.updated_at=p_revision returning s.updated_at into resulting_revision;
 if not found or resulting_revision is null or resulting_revision<=p_revision then
  raise exception 'Gravacao nao confirmada' using errcode='40001';
 end if;
 insert into private.cpvidros_v531_requests(organization_id,request_id,actor_id,request_hash,resulting_revision)
 values(p_org,p_request,p_actor,p_hash,resulting_revision);
 return jsonb_build_object('request_id',p_request,'applied_revision',resulting_revision,'replay',false,'reload_required',true);
end;
$fn$;
revoke all on function private.cpvidros_v531_dispatch(uuid,uuid,timestamptz,text,text,jsonb,jsonb,text,bigint,text) from public,anon,authenticated;
-- Nenhum GRANT ao navegador nesta etapa: sem endpoint publico antes da
-- homologacao. Planejar wrapper invoker, autorizacao, migracao de TODOS os
-- fluxos e retirada do PATCH direto numa mudanca coordenada.
-- A tabela de idempotencia precisa de politica de retencao antes da ativacao.
rollback;
