-- Somente SELECT, com dados ficticios. Nao grava dados comerciais.
with demo as (select '{"products":[{"id":1,"name":"Vidro","priceCents":100,"priceMode":"m2"},{"id":2,"priceCents":200}],"quotes":[{"id":1,"title":"Porta","notes":"antiga","status":"rascunho","serviceDone":false,"remainderPaid":null,"items":[{"id":1,"unitPriceCents":100}],"totalCents":100},{"id":2,"title":"Janela"}],"cash":[],"nextProduct":3,"nextQuote":3}'::jsonb a),
base as (select a,a->'products'->0 p,a->'quotes'->0 q from demo),
cases(label,p_current,p_module,p_id,p_expected,p_patch,p_revision,p_expected_revision,expected) as (
select 'produto preco valido',a,'products','1',p,'{"priceCents":150}'::jsonb,10,10,true from base
union all select 'produto preco zero',a,'products','1',p,'{"priceCents":0}',10,10,true from base
union all select 'produto negativo',a,'products','1',p,'{"priceCents":-1}',10,10,false from base
union all select 'produto fracionario',a,'products','1',p,'{"priceCents":1.5}',10,10,false from base
union all select 'produto texto',a,'products','1',p,'{"priceCents":"150"}',10,10,false from base
union all select 'produto excede limite',a,'products','1',p,'{"priceCents":1000000000000}',10,10,false from base
union all select 'produto troca id',a,'products','1',p,'{"id":3,"priceCents":150}',10,10,false from base
union all select 'produto troca unidade',a,'products','1',p,'{"priceMode":"unit"}',10,10,false from base
union all select 'produto revisao antiga',a,'products','1',p,'{"priceCents":150}',11,10,false from base
union all select 'produto registro divergente',a,'products','1',p||'{"priceCents":99}','{"priceCents":150}',10,10,false from base
union all select 'produto duplicado',a||jsonb_build_object('products',(a->'products')||jsonb_build_array(p)),'products','1',p,'{"priceCents":150}',10,10,false from base
union all select 'orcamento titulo valido',a,'quotes','1',q,'{"title":"Porta nova"}',10,10,true from base
union all select 'orcamento nota valida',a,'quotes','1',q,'{"notes":"nova"}',10,10,true from base
union all select 'orcamento limpar nota',a,'quotes','1',q,'{"notes":""}',10,10,true from base
union all select 'orcamento altera total',a,'quotes','1',q,'{"totalCents":1}',10,10,false from base
union all select 'orcamento altera itens',a,'quotes','1',q,'{"items":[]}',10,10,false from base
union all select 'orcamento altera status',a,'quotes','1',q,'{"status":"aprovado"}',10,10,false from base
union all select 'orcamento aprovado',jsonb_set(a,'{quotes,0,status}','"aprovado"'),'quotes','1',q||'{"status":"aprovado"}','{"notes":"nova"}',10,10,false from base
union all select 'orcamento concluido',jsonb_set(a,'{quotes,0,serviceDone}','true'),'quotes','1',q||'{"serviceDone":true}','{"notes":"nova"}',10,10,false from base
union all select 'orcamento pago',jsonb_set(a,'{quotes,0,remainderPaid}','true'),'quotes','1',q||'{"remainderPaid":true}','{"notes":"nova"}',10,10,false from base
union all select 'orcamento vinculo caixa',a||'{"cash":[{"quoteId":1}]}','quotes','1',q,'{"notes":"nova"}',10,10,false from base
union all select 'orcamento vinculo apresentacao',a||'{"presentations":[{"quote":{"id":1}}]}','quotes','1',q,'{"notes":"nova"}',10,10,false from base
union all select 'orcamento vinculo crm',a||'{"crmRecords":[{"quote":1}]}','quotes','1',q,'{"notes":"nova"}',10,10,false from base
union all select 'orcamento nota invalida',a,'quotes','1',q,'{"notes":null}',10,10,false from base
union all select 'orcamento nota extensa',a,'quotes','1',q,jsonb_build_object('notes',repeat('x',2001)),10,10,false from base
union all select 'orcamento revisao antiga',a,'quotes','1',q,'{"notes":"nova"}',11,10,false from base
union all select 'orcamento id ausente',a,'quotes','9',q,'{"notes":"nova"}',10,10,false from base
union all select 'orcamento duplicado',a||jsonb_build_object('quotes',(a->'quotes')||jsonb_build_array(q)),'quotes','1',q,'{"notes":"nova"}',10,10,false from base
union all select 'modulo proibido',a,'cash','1',q,'{"notes":"nova"}',10,10,false from base
union all select 'patch vazio',a,'quotes','1',q,'{}',10,10,false from base
), results as (select c.*, v.candidate from cases c cross join lateral (with matched as (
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
select case when allowed then jsonb_set(p_current,array[p_module,(pos-1)::text],record||p_patch,false) else null end from validated) v(candidate))
select label,expected,candidate is not null as accepted,case when expected then candidate is not null and candidate-p_module=p_current-p_module and candidate->p_module->1=p_current->p_module->1 and candidate->p_module->0=p_expected||p_patch and jsonb_array_length(candidate->p_module)=jsonb_array_length(p_current->p_module) else candidate is null end as passed from results order by label;
