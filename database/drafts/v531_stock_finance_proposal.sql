-- PROPOSTA NAO INSTALADA. Funcao pura, nao grava dados.
-- Apenas movimento manual de estoque e baixa integral. Compras, producao,
-- estornos, cancelamentos e demais operacoes exigem regras especificas.
-- Integrar com auth.uid, horario e revisao reais do servidor, bloqueio de
-- linha, autorizacao por empresa, idempotencia e atualizacao atomica.
-- Nao confiar em ator/horario/revisao real recebidos do navegador.
begin;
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
rollback;
