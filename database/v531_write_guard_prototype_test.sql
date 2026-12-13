-- V5.3.1: prova de conceito de invariantes de gravacao.
-- Somente SELECT; dados ficticios. Nao instala funcoes, triggers ou migracoes.
with base as (select '{"quotes":[{"id":1}],"cash":[],"clients":[{"id":"c"}],"future":[],"nextQuote":2,"nextItem":4}'::jsonb a),
cases as (
select 'edicao normal' label,a,jsonb_set(a,'{quotes,0,name}','"Demo"') b,true expected from base
union all select 'inclusao normal',a,jsonb_set(a,'{quotes}',a->'quotes'||'[{"id":2}]'::jsonb)||'{"nextQuote":3}',true from base
union all select 'exclusao individual preserva modulo',a,a||'{"quotes":[]}',true from base
union all select 'modulo clientes omitido',a,a-'clients',false from base
union all select 'modulo futuro omitido',a,a-'future',false from base
union all select 'modulo nulo',a,a||'{"clients":null}',false from base
union all select 'caixa omitido',a,a-'cash',false from base
union all select 'contador retrocede',a,a||'{"nextQuote":1}',false from base
union all select 'contador omitido',a,a-'nextItem',false from base
union all select 'contador texto',a,a||'{"nextItem":"5"}',false from base
union all select 'contador fracionario',a,a||'{"nextItem":4.5}',false from base
union all select 'contador negativo',a,a||'{"nextItem":-1}',false from base
union all select 'contador acima do limite JS',a,a||'{"nextItem":9007199254740992}',false from base
union all select 'normalizacao legada',a-'nextItem',a,true from base
union all select 'estado inicial','{}'::jsonb,a,true from base
union all select 'raiz invalida',a,'[]'::jsonb,false from base
union all select 'contador legado invalido',a||'{"nextQuote":"2"}',a,false from base
union all select 'sobrescrita mantendo estrutura (limite conhecido)',a,a||'{"quotes":[{"id":1,"name":"OUTRO"}]}',true from base
), results as (select label,expected,(case
 when jsonb_typeof(a) is distinct from 'object' or jsonb_typeof(b) is distinct from 'object' then false
 when jsonb_typeof(b->'quotes') is distinct from 'array' or jsonb_typeof(b->'cash') is distinct from 'array' then false
 when exists(select 1 from jsonb_each(a) e(k,v) where jsonb_typeof(v)='array' and jsonb_typeof(b->k) is distinct from 'array') then false
 when exists(select 1 from unnest(array['nextQuote','nextItem','nextCash','nextProduct','nextProject']) t(k)
 where case
   when not (a ? k) and not (b ? k) then false
   when not (b ? k) then true
   when jsonb_typeof(b->k) is distinct from 'number' or (b->>k) !~ '^[1-9][0-9]{0,15}$' then true
   when (b->>k)::numeric>9007199254740991 then true
   when not (a ? k) then false
   when jsonb_typeof(a->k) is distinct from 'number' or (a->>k) !~ '^[1-9][0-9]{0,15}$' then true
   else (b->>k)::numeric < (a->>k)::numeric end) then false
 else true end) actual from cases)
select label,expected,actual,expected=actual as passed from results order by label;
