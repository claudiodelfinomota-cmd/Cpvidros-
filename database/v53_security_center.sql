create or replace function public.cpvidros_security_summary_v53(p_org uuid)
returns jsonb language plpgsql stable security invoker set search_path to '' as $fn$
declare my_role text; out_data jsonb; critical_data jsonb; state_data jsonb; backup_data jsonb; audit_data jsonb; checks jsonb;
begin
 if auth.uid() is null or p_org is null then raise exception 'Acesso nao autorizado' using errcode='42501'; end if;
 select m.role::text into my_role from public.cpvidros_members m where m.organization_id=p_org and m.user_id=auth.uid();
 if my_role is null or my_role not in ('owner','admin') then raise exception 'Acesso administrativo necessario' using errcode='42501'; end if;
 select jsonb_build_object('revision',s.updated_at,'bytes',pg_column_size(s.payload)) into state_data from public.cpvidros_app_state s where s.organization_id=p_org;
 select jsonb_build_object('count',count(*),'latest',max(b.captured_at)) into backup_data from public.cpvidros_state_backups b where b.organization_id=p_org;
 select jsonb_build_object('count',count(*),'latest',max(a.occurred_at)) into audit_data from public.cpvidros_change_audit a where a.organization_id=p_org;
 if my_role='owner' then
  select jsonb_build_object('count',count(*),'latest',max(b.captured_at),'payload_bytes',coalesce(sum(pg_column_size(b.payload)),0)) into critical_data from public.cpvidros_critical_backups b where b.organization_id=p_org;
 end if;
 select jsonb_build_object(
 'rls', (select count(*)=4 and coalesce(bool_and(c.relrowsecurity),false) from pg_class c where c.oid in (to_regclass('public.cpvidros_members'),to_regclass('public.cpvidros_app_state'),to_regclass('public.cpvidros_state_backups'),to_regclass('public.cpvidros_critical_backups'))),
 'critical_trigger',exists(select 1 from pg_trigger t where t.tgrelid=to_regclass('public.cpvidros_app_state') and t.tgname='cpvidros_v53_archive_before_loss' and t.tgenabled in ('O','A')),
 'regular_trigger',exists(select 1 from pg_trigger t where t.tgrelid=to_regclass('public.cpvidros_app_state') and t.tgname='cpvidros_v50_backup_state' and t.tgenabled in ('O','A')),
 'archive_readonly',not has_table_privilege('anon','public.cpvidros_critical_backups','SELECT') and not has_table_privilege('authenticated','public.cpvidros_critical_backups','INSERT') and not has_table_privilege('authenticated','public.cpvidros_critical_backups','UPDATE') and not has_table_privilege('authenticated','public.cpvidros_critical_backups','DELETE') and not has_table_privilege('authenticated','public.cpvidros_critical_backups','TRUNCATE'),
 'recovery_no_anonymous',not has_function_privilege('anon','public.cpvidros_restore_v52(uuid,timestamptz,jsonb)','EXECUTE') and not has_function_privilege('anon','public.cpvidros_recover_selective_v53(uuid,timestamptz,uuid,text,text,boolean)','EXECUTE')
 ) into checks;
 return jsonb_build_object('role',my_role,'state',state_data,'backups',backup_data,'critical',critical_data,'audit',audit_data,'checks',checks,'checked_at',statement_timestamp());
end $fn$;
revoke all on function public.cpvidros_security_summary_v53(uuid) from public,anon;
grant execute on function public.cpvidros_security_summary_v53(uuid) to authenticated;
