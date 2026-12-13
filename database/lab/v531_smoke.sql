-- Executar somente apos fixture e dispatcher no container descartavel.
\set ON_ERROR_STOP on
set request.jwt.claim.sub='00000000-0000-4000-8000-000000000002';
do $$
declare org uuid:='00000000-0000-4000-8000-000000000001';
 s public.cpvidros_app_state%rowtype; r jsonb; prev timestamptz; req uuid;
begin
 select * into s from public.cpvidros_app_state where organization_id=org;
 prev:=s.updated_at;req:='00000000-0000-4000-8000-000000000010';
 r:=private.cpvidros_v531_dispatch(org,req,prev,'client','c1',s.payload->'clients'->0,'{"note":"nova"}',null,null,null);
 if r->>'replay'<>'false' then raise exception 'Cliente nao confirmado';end if;
 r:=private.cpvidros_v531_dispatch(org,req,prev,'client','c1',s.payload->'clients'->0,'{"note":"nova"}',null,null,null);
 if r->>'replay'<>'true' then raise exception 'Repeticao nao detectada';end if;
 begin
  perform private.cpvidros_v531_dispatch(org,req,prev,'client','c1',s.payload->'clients'->0,'{"note":"outra"}',null,null,null);
  raise exception 'Colisao nao bloqueada';
 exception when sqlstate '22023' then null;end;
 begin
  perform private.cpvidros_v531_dispatch(org,'00000000-0000-4000-8000-000000000011',prev,'product','1',s.payload->'products'->0,'{"priceCents":150}',null,null,null);
  raise exception 'Revisao antiga nao bloqueada';
 exception when sqlstate '40001' then null;end;
 select * into s from public.cpvidros_app_state where organization_id=org;
 perform private.cpvidros_v531_dispatch(org,'00000000-0000-4000-8000-000000000012',s.updated_at,'product','1',s.payload->'products'->0,'{"priceCents":150}',null,null,null);
 select * into s from public.cpvidros_app_state where organization_id=org;
 perform private.cpvidros_v531_dispatch(org,'00000000-0000-4000-8000-000000000013',s.updated_at,'quote','1',s.payload->'quotes'->0,'{"notes":"nova"}',null,null,null);
 select * into s from public.cpvidros_app_state where organization_id=org;
 perform private.cpvidros_v531_dispatch(org,'00000000-0000-4000-8000-000000000014',s.updated_at,'settle','f1',s.payload->'finEntries'->0,null,null,null,null);
 select * into s from public.cpvidros_app_state where organization_id=org;
 if s.payload->'cash'->0->'amountCents' is distinct from '15000'::jsonb or s.payload->'finEntries'->0->'cashId' is distinct from '1'::jsonb or jsonb_array_length(s.payload->'cash')<>1 then raise exception 'Baixa divergente';end if;
 begin
  perform private.cpvidros_v531_dispatch(org,'00000000-0000-4000-8000-000000000015',s.updated_at,'settle','f1',s.payload->'finEntries'->0,null,null,null,null);
  raise exception 'Baixa duplicada nao bloqueada';
 exception when sqlstate '22023' then null;end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000003',true);
 begin
  perform private.cpvidros_v531_dispatch(org,'00000000-0000-4000-8000-000000000016',s.updated_at,'stock','s1',s.payload->'stockItems'->0,null,'saida',1000,'Teste');
  raise exception 'Funcionario nao bloqueado';
 exception when sqlstate '42501' then null;end;
 if s.payload->'clients'->0->>'note' is distinct from 'nova' or s.payload->'products'->0->'priceCents' is distinct from '150'::jsonb or s.payload->'quotes'->0->>'notes' is distinct from 'nova' then raise exception 'Edicoes divergentes';end if;
end $$;
select 'Smoke test concluido' as resultado;
