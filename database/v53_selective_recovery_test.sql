begin;
create temporary table cp_v53_test_scope(x int) on commit drop;
create or replace function pg_temp.cp_v53_case(a jsonb,b jsonb,m text,i text,expected boolean) returns boolean language plpgsql as $t$
declare v jsonb;
begin
 begin v:=private.cpvidros_v53_selective_candidate(a,b,m,i); exception when sqlstate '22023' then return not expected; end;
 return expected and (v-m-'nextProduct')=(a-m-'nextProduct') and (v->m)- (jsonb_array_length(v->m)-1)=coalesce(a->m,'[]'::jsonb) and jsonb_array_length(v->m)=jsonb_array_length(coalesce(a->m,'[]'::jsonb))+1;
end $t$;
with d as (select '{"id":7,"name":"Vidro","key":"vidro","priceCents":100,"priceMode":"unit","widthMm":null,"heightMm":null}'::jsonb p,'{"id":"c1","name":"Demo","phone":"123","email":"","doc":"","address":"","note":""}'::jsonb c),
s as (select p,c,jsonb_build_object('products',jsonb_build_array(p),'clients',jsonb_build_array(c)) b,'{"products":[],"clients":[],"quotes":[{"id":1}],"nextProduct":3}'::jsonb a from d),
cases as (
select 'produto valido' label,a,b,'products' m,'7' i,true expected from s
union all select 'cliente valido',a,b,'clients','c1',true from s
union all select 'id ja existe',a||jsonb_build_object('products',jsonb_build_array(p)),b,'products','7',false from s
union all select 'nome produto duplicado',a||jsonb_build_object('products',jsonb_build_array(p||'{"id":8}')),b,'products','7',false from s
union all select 'cliente duplicado',a||jsonb_build_object('clients',jsonb_build_array(c||'{"id":"c2"}')),b,'clients','c1',false from s
union all select 'preco negativo',a,jsonb_set(b,'{products,0,priceCents}','-1'),'products','7',false from s
union all select 'sem origem',a,b,'products','99',false from s
union all select 'financeiro bloqueado',a,b,'cash','7',false from s
union all select 'orcamento bloqueado',a,b,'quotes','1',false from s
union all select 'modulo ausente atual',a-'clients',b,'clients','c1',true from s
union all select 'cliente incompleto',a,jsonb_set(b,'{clients,0}',c-'phone'),'clients','c1',false from s
union all select 'contador preservado',a||'{"nextProduct":100}',b,'products','7',true from s
)
select label,pg_temp.cp_v53_case(a,b,m,i,expected) passed from cases
union all select 'contador avanca', (private.cpvidros_v53_selective_candidate(a,b,'products','7')->>'nextProduct')::int=8 from s
union all select 'contador nao diminui', (private.cpvidros_v53_selective_candidate(a||'{"nextProduct":100}',b,'products','7')->>'nextProduct')::int=100 from s;
rollback;