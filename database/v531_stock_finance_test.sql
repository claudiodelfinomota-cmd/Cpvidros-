-- Prototipo somente SELECT; nenhuma gravacao.
with demo as (select '{"stockItems":[{"id":"s1","unit":"barra","balance":2000},{"id":"s2","balance":1000}],"stockMoves":[{"id":"old","qty":1000}],"finEntries":[{"id":"f1","kind":"receber","amount":15000,"cashId":null,"desc":"Parcela","quoteId":1},{"id":"f2","kind":"pagar","amount":500,"cashId":null,"desc":"Conta"}],"cash":[{"id":1,"amountCents":500}],"quotes":[{"id":1}],"nextCash":2}'::jsonb a),
base as (select a,a->'stockItems'->0 s,a->'finEntries'->0 f,a->'finEntries'->1 g from demo),
cases(label,p_current,p_operation,p_id,p_expected,p_kind,p_amount,p_revision,p_expected_revision,expected) as (
select 'entrada de barra',a,'stock','s1',s,'entrada',1000::bigint,10,10,true from base
union all select 'saida de barra',a,'stock','s1',s,'saida',1000,10,10,true from base
union all select 'saida ate zero',a,'stock','s1',s,'saida',2000,10,10,true from base
union all select 'saldo insuficiente',a,'stock','s1',s,'saida',3000,10,10,false from base
union all select 'barra fracionada',a,'stock','s1',s,'entrada',500,10,10,false from base
union all select 'quantidade zero',a,'stock','s1',s,'entrada',0,10,10,false from base
union all select 'quantidade negativa',a,'stock','s1',s,'entrada',-1000,10,10,false from base
union all select 'saldo acima do limite',a,'stock','s1',s,'entrada',1000000000000,10,10,false from base
union all select 'tipo invalido',a,'stock','s1',s,'ajuste',1000,10,10,false from base
union all select 'estoque revisao antiga',a,'stock','s1',s,'entrada',1000,11,10,false from base
union all select 'estoque registro divergente',a,'stock','s1',s||'{"balance":1000}','entrada',1000,10,10,false from base
union all select 'estoque id duplicado',a||jsonb_build_object('stockItems',(a->'stockItems')||jsonb_build_array(s)),'stock','s1',s,'entrada',1000,10,10,false from base
union all select 'movimento repetido',a||'{"stockMoves":[{"id":"00000000-0000-4000-8000-000000000531"}]}','stock','s1',s,'entrada',1000,10,10,false from base
union all select 'historico ausente',a-'stockMoves','stock','s1',s,'entrada',1000,10,10,false from base
union all select 'recebimento',a,'settle','f1',f,null,null,10,10,true from base
union all select 'pagamento',a,'settle','f2',g,null,null,10,10,true from base
union all select 'baixa repetida',jsonb_set(a,'{finEntries,0,cashId}','1'),'settle','f1',f||'{"cashId":1}',null,null,10,10,false from base
union all select 'caixa ja vinculado',a||'{"cash":[{"id":1,"finId":"f1"}]}','settle','f1',f,null,null,10,10,false from base
union all select 'conta cancelada',jsonb_set(a,'{finEntries,0,cancelled}','true'),'settle','f1',f||'{"cancelled":true}',null,null,10,10,false from base
union all select 'valor invalido',jsonb_set(a,'{finEntries,0,amount}','-1'),'settle','f1',f||'{"amount":-1}',null,null,10,10,false from base
union all select 'conta revisao antiga',a,'settle','f1',f,null,null,11,10,false from base
union all select 'contador caixa em uso',a||'{"nextCash":1}','settle','f1',f,null,null,10,10,false from base
union all select 'contador ausente',a-'nextCash','settle','f1',f,null,null,10,10,false from base
union all select 'orcamento ausente',a||'{"quotes":[]}','settle','f1',f,null,null,10,10,false from base
union all select 'conta duplicada',a||jsonb_build_object('finEntries',(a->'finEntries')||jsonb_build_array(f)),'settle','f1',f,null,null,10,10,false from base
union all select 'vinculo caixa conflitante',jsonb_set(a,'{finEntries,1,cashId}','2'),'settle','f1',f,null,null,10,10,false from base
), results as (
select c.*,v.candidate from cases c cross join lateral (select '00000000-0000-4000-8000-000000000531'::uuid p_move_id,'00000000-0000-4000-8000-000000000532'::uuid p_actor,'2026-12-13 20:00:00-03'::timestamptz p_at,'Teste'::text p_note) args cross join lateral (with arrays as (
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
 else jsonb_set(jsonb_set(jsonb_set(p_current,array[module,(pos-1)::text,'cashId'],to_jsonb(cash_id),false),array[ledger],(p_current->ledger)||jsonb_build_array(jsonb_build_object('id',cash_id,'kind',case when r->>'kind'='receber' then 'entrada' else 'saida' end,'description',r->>'desc','amountCents',r->'amount','date',(p_at at time zone 'America/Fortaleza')::date,'quoteId',coalesce(r->'quoteId','null'::jsonb),'finId',p_id)),false),'{nextCash}',to_jsonb(cash_id+1),false) end from guarded) v(candidate)
)
select label,expected,candidate is not null as accepted,
case when not expected then candidate is null when p_operation='stock' then
 candidate-'stockItems'-'stockMoves'=p_current-'stockItems'-'stockMoves'
 and candidate->'stockItems'->1=p_current->'stockItems'->1
 and (candidate->'stockItems'->0->>'balance')::numeric=2000+case when p_kind='entrada' then p_amount else -p_amount end
 and (candidate->'stockMoves')-1=p_current->'stockMoves'
 and candidate->'stockMoves'->1->'qty'=to_jsonb(p_amount)
 else candidate-'finEntries'-'cash'-'nextCash'=p_current-'finEntries'-'cash'-'nextCash'
 and (candidate->'cash')-1=p_current->'cash' and candidate->'nextCash'='3'::jsonb
 and candidate->'cash'->1->'amountCents'=p_expected->'amount'
 and candidate->'cash'->1->>'finId'=p_id
 and candidate->'cash'->1->>'kind'=case when p_id='f1' then 'entrada' else 'saida' end
 and case when p_id='f1' then candidate->'finEntries'->0=p_expected||'{"cashId":2}' and candidate->'finEntries'->1=p_current->'finEntries'->1 else candidate->'finEntries'->1=p_expected||'{"cashId":2}' and candidate->'finEntries'->0=p_current->'finEntries'->0 end
 end as passed from results order by label;
