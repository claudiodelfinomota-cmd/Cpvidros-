-- Laboratorio descartavel. Auth simulado, nao homologacao Supabase real.
\set ON_ERROR_STOP on
begin;
do $$
declare s public.cpvidros_app_state%rowtype; after_state public.cpvidros_app_state%rowtype;
 org uuid:='00000000-0000-4000-8000-000000000001';
 req uuid:='00000000-0000-4000-8000-000000000031';
begin
 select * into s from public.cpvidros_app_state where organization_id=org;
 if has_function_privilege('anon','private.cpvidros_v531_dispatch(uuid,uuid,timestamptz,text,text,jsonb,jsonb,text,bigint,text)','EXECUTE')
 or has_function_privilege('authenticated','private.cpvidros_v531_dispatch(uuid,uuid,timestamptz,text,text,jsonb,jsonb,text,bigint,text)','EXECUTE')
 or has_table_privilege('authenticated','private.cpvidros_v531_requests','SELECT,INSERT,UPDATE,DELETE')
 or has_table_privilege('anon','private.cpvidros_v531_requests','SELECT,INSERT,UPDATE,DELETE')
 or not (select relrowsecurity from pg_class where oid='private.cpvidros_v531_requests'::regclass)
 then raise exception 'Permissoes internas inseguras'; end if;
 perform set_config('request.jwt.claim.sub','',true);
 begin
  perform private.cpvidros_v531_dispatch(org,req,s.updated_at,'client','c1',s.payload->'clients'->0,'{"note":"indevida"}',null,null,null);
  raise exception 'Anonimo aceito';
 exception when sqlstate '42501' then null; end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000099',true);
 begin
  perform private.cpvidros_v531_dispatch(org,req,s.updated_at,'client','c1',s.payload->'clients'->0,'{"note":"indevida"}',null,null,null);
  raise exception 'Nao membro aceito';
 exception when sqlstate '42501' then null; end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',true);
 begin
  perform private.cpvidros_v531_dispatch('00000000-0000-4000-8000-000000000098',req,s.updated_at,'client','c1',s.payload->'clients'->0,'{"note":"indevida"}',null,null,null);
  raise exception 'Empresa externa aceita';
 exception when sqlstate '42501' then null; end;
 begin
  perform private.cpvidros_v531_dispatch(org,req,s.updated_at,'client','c1',s.payload->'clients'->0,'{"note":"temporaria"}',null,null,null);
  raise exception using errcode='Z0001',message='Rollback proposital';
 exception when sqlstate 'Z0001' then null; end;
 select * into after_state from public.cpvidros_app_state where organization_id=org;
 if after_state is distinct from s or exists(select 1 from private.cpvidros_v531_requests where organization_id=org and request_id=req)
 then raise exception 'Rollback incompleto'; end if;
end $$;
rollback;
select 'Isolamento, privilegios internos e rollback aprovados (Auth simulado)' as resultado;
