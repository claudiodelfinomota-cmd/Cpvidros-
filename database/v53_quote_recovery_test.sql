begin;
create temporary table cp_v53_quote_scope(x int) on commit drop;
create or replace function pg_temp.cp_quote_case(a jsonb,b jsonb,expected boolean) returns boolean language plpgsql as $t$
declare v jsonb;
begin
 begin v:=private.cpvidros_v53_quote_candidate(a,b,'7'); exception when sqlstate '22023' then return not expected; end;
 return expected and (v-'quotes'-'nextQuote'-'nextItem')=(a-'quotes'-'nextQuote'-'nextItem') and (v->'quotes')-(jsonb_array_length(v->'quotes')-1)=a->'quotes';
end $t$;
with d as (select '{"id":7,"clientName":"Demo","clientPhone":"","title":"Porta","notes":"","status":"rascunho","paymentTerms":"avista","creditInstallments":null,"downPaymentCents":null,"discountType":"none","discountValue":null,"discountCents":0,"subtotalCents":2000,"serviceDone":false,"remainderPaid":null,"totalCents":2000,"items":[{"id":8,"description":"Vidro","widthMm":1000,"heightMm":2000,"quantity":1,"priceMode":"m2","unitPriceCents":1000}],"createdAt":1,"updatedAt":1}'::jsonb q),
s as (select q,jsonb_build_object('quotes',jsonb_build_array(q),'cash','[]'::jsonb) b,'{"quotes":[],"cash":[],"nextQuote":3,"nextItem":4}'::jsonb a from d),
cases as (
select 'rascunho valido' label,a,b,true expected from s
union all select 'duplicado',a||jsonb_build_object('quotes',jsonb_build_array(q)),b,false from s
union all select 'aprovado',a,jsonb_set(b,'{quotes,0,status}','"aprovado"'),false from s
union all select 'concluido',a,jsonb_set(b,'{quotes,0,serviceDone}','true'),false from s
union all select 'pagamento registrado',a,jsonb_set(b,'{quotes,0,remainderPaid}','true'),false from s
union all select 'caixa atual vinculado',a||'{"cash":[{"quoteId":7}]}'::jsonb,b,false from s
union all select 'caixa antigo vinculado',a,b||'{"cash":[{"quoteId":"7"}]}'::jsonb,false from s
union all select 'producao vinculada',a||'{"productionOrders":[{"quoteId":7}]}'::jsonb,b,false from s
union all select 'apresentacao vinculada',a,b||'{"presentations":[{"quote":{"id":7}}]}'::jsonb,false from s
union all select 'ficha tecnica',a,jsonb_set(b,'{quotes,0,techCostId}','"t"'),false from s
union all select 'total divergente',a,jsonb_set(b,'{quotes,0,totalCents}','1'),false from s
union all select 'parcelado',a,jsonb_set(b,'{quotes,0,paymentTerms}','"cartao"'),false from s
union all select 'desconto',a,jsonb_set(b,'{quotes,0,discountType}','"percent"'),false from s
union all select 'item duplicado',a,jsonb_set(b,'{quotes,0,items}',(q->'items')||(q->'items')),false from s
union all select 'item em uso',a||jsonb_build_object('quotes',jsonb_build_array(q||'{"id":2}')),b,false from s
union all select 'contadores altos',a||'{"nextQuote":100,"nextItem":200}',b,true from s
)
select label,pg_temp.cp_quote_case(a,b,expected) passed from cases
union all select 'contadores avancam',(private.cpvidros_v53_quote_candidate(a,b,'7')->>'nextQuote')::int=8 and (private.cpvidros_v53_quote_candidate(a,b,'7')->>'nextItem')::int=9 from s
union all select 'contadores nao diminuem',(private.cpvidros_v53_quote_candidate(a||'{"nextQuote":100,"nextItem":200}',b,'7')->>'nextQuote')::int=100 and (private.cpvidros_v53_quote_candidate(a||'{"nextQuote":100,"nextItem":200}',b,'7')->>'nextItem')::int=200 from s;
rollback;