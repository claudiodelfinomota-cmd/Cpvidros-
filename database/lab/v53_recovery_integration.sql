-- Exercita o trigger e a politica RLS reais de backup critico em fixture local.
-- Auth e politicas de base simulados; nao constitui homologacao Supabase.
\set ON_ERROR_STOP on
begin;
-- Cria uma perda na empresa externa como administrador do laboratorio.
update public.cpvidros_app_state set payload=jsonb_set(payload,'{clients}','[]') where organization_id='00000000-0000-4000-8000-000000000051';
set local role authenticated;
set local request.jwt.claim.sub='00000000-0000-4000-8000-000000000042';
do $$
declare org uuid:='00000000-0000-4000-8000-000000000041';
 s public.cpvidros_app_state%rowtype; b public.cpvidros_critical_backups%rowtype; r jsonb;
begin
 select * into s from public.cpvidros_app_state where organization_id=org;
 update public.cpvidros_app_state set payload=jsonb_set(payload,'{clients}','[]') where organization_id=org;
 select * into b from public.cpvidros_critical_backups where organization_id=org;
 if not found or b.payload is distinct from s.payload or b.removed is distinct from '{"clients":1}'::jsonb then raise exception 'Arquivo critico ausente ou divergente'; end if;
 if (select count(*) from public.cpvidros_critical_backups)<>1 then raise exception 'RLS expos empresa externa';end if;
 select * into s from public.cpvidros_app_state where organization_id=org;
 r:=public.cpvidros_recover_selective_v53(org,s.updated_at,b.id,'clients','recovery1',true);
 if r->'preview' is distinct from 'true'::jsonb or jsonb_array_length(r->'payload'->'clients')<>1 or (select payload from public.cpvidros_app_state where organization_id=org) is distinct from s.payload then raise exception 'Previa alterou estado';end if;
 r:=public.cpvidros_recover_selective_v53(org,s.updated_at,b.id,'clients','recovery1',false);
 if r->'preview' is distinct from 'false'::jsonb or jsonb_array_length(r->'payload'->'clients')<>1 or (select payload from public.cpvidros_app_state where organization_id=org) is distinct from r->'payload' then raise exception 'Recuperacao divergente';end if;
 begin
  perform public.cpvidros_recover_selective_v53(org,s.updated_at,b.id,'clients','recovery1',false);
  raise exception 'Revisao antiga aceita';
 exception when sqlstate 'PT409' then null; end;
 select * into s from public.cpvidros_app_state where organization_id=org;
 begin
  perform public.cpvidros_recover_selective_v53(org,s.updated_at,b.id,'clients','recovery1',false);
  raise exception 'Recuperacao duplicada aceita';
 exception when sqlstate '22023' then null; end;
 begin
  delete from public.cpvidros_critical_backups where id=b.id;
  raise exception 'Exclusao de arquivo aceita';
 exception when insufficient_privilege then null;end;
end $$;
set local request.jwt.claim.sub='00000000-0000-4000-8000-000000000043';
do $$ begin if exists(select 1 from public.cpvidros_critical_backups) then raise exception 'Admin leu arquivo exclusivo do owner';end if; end $$;
set local request.jwt.claim.sub='00000000-0000-4000-8000-000000000044';
do $$ begin if exists(select 1 from public.cpvidros_critical_backups) then raise exception 'Funcionario leu arquivo';end if; end $$;
set local request.jwt.claim.sub='00000000-0000-4000-8000-000000000052';
do $$ begin if (select count(*) from public.cpvidros_critical_backups)<>1 or exists(select 1 from public.cpvidros_critical_backups where organization_id<>'00000000-0000-4000-8000-000000000051') then raise exception 'RLS empresa externa falhou';end if; end $$;
set local request.jwt.claim.sub='00000000-0000-4000-8000-000000000043';
do $$ begin
 if (select count(*) from public.cpvidros_app_state)<>1 then raise exception 'Admin perdeu acesso ao estado';end if;
end $$;
set local request.jwt.claim.sub='00000000-0000-4000-8000-000000000044';
do $$ begin
 if exists(select 1 from public.cpvidros_app_state) then raise exception 'Funcionario leu estado comercial';end if;
 if (select count(*) from public.cpvidros_members where role='employee')<>1 then raise exception 'Funcionario perdeu proprio vinculo';end if;
end $$;
reset role;
update public.cpvidros_members set role='employee' where user_id='00000000-0000-4000-8000-000000000043';
set local role authenticated;
set local request.jwt.claim.sub='00000000-0000-4000-8000-000000000043';
do $$ begin
 if exists(select 1 from public.cpvidros_app_state) then raise exception 'Admin rebaixado manteve acesso';end if;
end $$;
reset role;
rollback;
select 'RLS restritiva: admin autorizado, funcionario bloqueado, vinculo e revogacao preservados' as resultado;
select 'Arquivo critico, RLS do arquivo, previa, restauracao e rejeicao de duplicacao aprovados' as resultado;
