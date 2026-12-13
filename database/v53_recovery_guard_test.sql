with draft as (select '{"id":"new","supplier":"s","supplierName":"Demo","ref":"Demo","glass":"Incolor","finish":"Lapidado","note":"Face","date":"2026-01-01","w":500,"h":600,"qty":1,"thickness":10,"holes":[],"history":[{"status":"rascunho","date":"2026-01-01"}],"status":"rascunho"}'::jsonb o),
base as (select jsonb_build_object('temperaOrders',jsonb_build_array(o||'{"id":"old"}'::jsonb),'suppliers','[{"id":"s","type":"tempera","name":"Demo"}]'::jsonb,'workFlows','[]'::jsonb,'quotes','[{"id":1}]'::jsonb) a,o from draft),
cases as (select a,o,a||jsonb_build_object('temperaOrders',(a->'temperaOrders')||jsonb_build_array(o)) b from base),
scenarios as (
 select 'append valid' label,a,b,true expected from cases
 union all select 'integral empty',a,a||'{"temperaOrders":[]}'::jsonb,false from cases
 union all select 'existing modified',a,jsonb_set(b,'{temperaOrders,0,ref}','"changed"'),false from cases
 union all select 'other module changed',a,b||'{"quotes":[]}'::jsonb,false from cases
 union all select 'duplicate id',a,jsonb_set(b,'{temperaOrders,1,id}','"old"'),false from cases
 union all select 'sent order',a,jsonb_set(b,'{temperaOrders,1,status}','"enviado"'),false from cases
 union all select 'linked order',a,jsonb_set(b,'{temperaOrders,1,quoteId}','1'),false from cases
 union all select 'supplier mismatch',a,jsonb_set(b,'{temperaOrders,1,supplierName}','"wrong"'),false from cases
 union all select 'bad dimensions',a,jsonb_set(b,'{temperaOrders,1,w}','-1'),false from cases
 union all select 'bad hole',a,jsonb_set(b,'{temperaOrders,1,holes}','[{"x":1,"y":1,"d":10}]'),false from cases
 union all select 'no change',a,a,false from cases
 union all select 'two additions',a,jsonb_set(b,'{temperaOrders}',(b->'temperaOrders')||jsonb_build_array(o||'{"id":"third"}')),false from cases
 union all select 'invalid payload',a,'null'::jsonb,false from cases
 union all select 'linked workflow',a||'{"workFlows":[{"tempera":["new"]}]}'::jsonb,b||'{"workFlows":[{"tempera":["new"]}]}'::jsonb,false from cases
)
select label,expected,private.cpvidros_v53_recovery_allowed(a,b) actual,expected=private.cpvidros_v53_recovery_allowed(a,b) passed from scenarios order by label;