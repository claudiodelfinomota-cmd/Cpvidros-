-- Testes exclusivamente de leitura; dados ficticios.
with demo as (select '{"clients":[{"id":"c1","name":"Demo","phone":"123","note":"antiga","email":"","address":""},{"id":"c2","name":"Outro"}],"quotes":[{"id":1}],"cash":[],"nextQuote":2}'::jsonb a),
base as (select a,a->'clients'->0 e,'{"note":"nova"}'::jsonb p from demo),
cases(label,p_current,p_id,p_expected,p_patch,p_revision,p_expected_revision,expected) as (
select 'edicao de nota',a,'c1',e,p,10,10,true from base
union all select 'email e endereco',a,'c1',e,'{"email":"x@example.invalid","address":"Demo"}',10,10,true from base
union all select 'limpar nota',a,'c1',e,'{"note":""}',10,10,true from base
union all select 'revisao obsoleta',a,'c1',e,p,11,10,false from base
union all select 'revisao ausente',a,'c1',e,p,10,null,false from base
union all select 'registro alterado',jsonb_set(a,'{clients,0,note}','"concorrente"'),'c1',e,p,10,10,false from base
union all select 'registro esperado incompleto',a,'c1','{"id":"c1"}',p,10,10,false from base
union all select 'id inexistente',a,'c9',e,p,10,10,false from base
union all select 'id duplicado',a||jsonb_build_object('clients',(a->'clients')||jsonb_build_array(e)),'c1',e,p,10,10,false from base
union all select 'tentativa trocar id',a,'c1',e,'{"id":"c9"}',10,10,false from base
union all select 'tentativa trocar nome',a,'c1',e,'{"name":"Outro"}',10,10,false from base
union all select 'tentativa trocar telefone',a,'c1',e,'{"phone":"999"}',10,10,false from base
union all select 'tentativa alterar outro modulo',a,'c1',e,'{"quotes":[]}',10,10,false from base
union all select 'campo permitido com campo proibido',a,'c1',e,'{"note":"nova","doc":"x"}',10,10,false from base
union all select 'patch nulo',a,'c1',e,'null',10,10,false from base
union all select 'patch array',a,'c1',e,'[]',10,10,false from base
union all select 'patch vazio',a,'c1',e,'{}',10,10,false from base
union all select 'nota numerica',a,'c1',e,'{"note":4}',10,10,false from base
union all select 'nota nula',a,'c1',e,'{"note":null}',10,10,false from base
union all select 'nota muito longa',a,'c1',e,jsonb_build_object('note',repeat('x',2001)),10,10,false from base
union all select 'sem alteracao',a,'c1',e,'{"note":"antiga"}',10,10,false from base
union all select 'modulo ausente',a-'clients','c1',e,p,10,10,false from base
union all select 'modulo corrompido',a||'{"clients":null}','c1',e,p,10,10,false from base
union all select 'id de tipo invalido',jsonb_set(a,'{clients,0,id}','1'),'1',e,p,10,10,false from base
), results as (
select c.*, v.candidate from cases c cross join lateral (with matched as (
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
select case when allowed then jsonb_set(p_current,array['clients',(pos-1)::text],record||p_patch,false) else null end from validated) v(candidate)
)
select label,expected,candidate is not null as accepted,
case when expected then candidate is not null and candidate-'clients'=p_current-'clients'
 and candidate->'clients'->1=p_current->'clients'->1
 and candidate->'clients'->0=p_expected||p_patch
 and jsonb_array_length(candidate->'clients')=jsonb_array_length(p_current->'clients')
 else candidate is null end as passed from results order by label;
