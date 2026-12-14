-- Reproduz apenas nomes/tipos dos modulos auditados. Todos valores sinteticos.
update public.cpvidros_app_state set payload=payload||jsonb_build_object(
'agenda','[]'::jsonb,'costEstimates','[]'::jsonb,'cutScraps','[]'::jsonb,
'nextItem',9,'nextProduct',4,'nextProject',1,'nextQuote',5,'pixKey','',
'productionOrders','[]'::jsonb,'productsSeeded',true,'profiles','[]'::jsonb,
'projects','[]'::jsonb,'scrapHistory','[]'::jsonb,
'suppliers','[{"id":"demo-supplier","name":"FICTICIO","type":"tempera"}]'::jsonb,
'techCalculations','[]'::jsonb,'techModels','[]'::jsonb,
'temperaOrders','[{"id":"demo-order","supplier":"demo-supplier","status":"rascunho"}]'::jsonb,
'works','[]'::jsonb,'products','[{"id":1},{"id":2},{"id":3}]'::jsonb,
'quotes','[{"id":1},{"id":2},{"id":3},{"id":4}]'::jsonb,
'futureUnknown', '{"retain":true}'::jsonb)
where organization_id='00000000-0000-4000-8000-000000000001';
