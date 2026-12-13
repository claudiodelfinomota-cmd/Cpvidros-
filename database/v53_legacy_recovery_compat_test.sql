with d as (select '{"id":"new","supplier":"s","supplierName":"Demo","ref":"Demo","glass":"Incolor","finish":"Lapidado","note":"Face","date":"2026-01-01","w":500,"h":600,"qty":1,"thickness":10,"holes":[],"history":[{"status":"rascunho","date":"2026-01-01"}],"status":"rascunho"}'::jsonb o),
s as (select jsonb_build_object('temperaOrders','[]'::jsonb,'suppliers','[{"id":"s","type":"tempera","name":"Demo"}]'::jsonb,'quotes','[{"id":1}]'::jsonb) a,o from d),
p as (select a,a||jsonb_build_object('temperaOrders',jsonb_build_array(o),'workFlows','[]'::jsonb,'catalogRefs','[]'::jsonb) b from s)
select 'legado com modulos vazios' label,private.cpvidros_v53_recovery_allowed(a,b) passed from p
union all select 'nao insere dados em modulo ausente',not private.cpvidros_v53_recovery_allowed(a,b||'{"catalogRefs":[{"id":"x"}]}'::jsonb) from p
union all select 'nao apaga modulo existente',not private.cpvidros_v53_recovery_allowed(a,b-'quotes') from p
union all select 'nao aceita chave nova arbitraria',not private.cpvidros_v53_recovery_allowed(a,b||'{"unknown":[]}'::jsonb) from p
union all select 'nao substitui modulo existente',not private.cpvidros_v53_recovery_allowed(a||'{"catalogRefs":[{"id":"old"}]}'::jsonb,b) from p;