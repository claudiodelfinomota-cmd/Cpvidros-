-- CANDIDATO DE RELEASE. NAO EXECUTAR NO PROJETO COMERCIAL SEM AUTORIZACAO.
-- PT409 -> 40001; apenas duas funcoes publicas, sem DML, tabelas ou dados.
-- A reversao restaura o comportamento anterior, inclusive o problema de retry.
begin;
do $guard$
begin
 if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.cpvidros_restore_v52(uuid,timestamptz,jsonb)') and not p.prosecdef and p.proconfig=array['search_path=""'] and btrim(regexp_replace(p.prosrc,'[[:space:]]+',' ','g'))=btrim(regexp_replace($expected0$
declare old_payload jsonb; actual_revision timestamptz; result jsonb;
begin
 if auth.uid() is null or not exists(select 1 from public.cpvidros_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.role='owner') then raise exception 'Somente o proprietario pode restaurar' using errcode='42501'; end if;
 if p_expected is null or p_payload is null then raise exception 'Copia ou revisao invalida'; end if;
 select s.payload,s.updated_at into old_payload,actual_revision from public.cpvidros_app_state s where s.organization_id=p_org for update;
 if not found or actual_revision is distinct from p_expected then raise exception 'Revisao alterada; sincronize e confira novamente' using errcode='PT409'; end if;
 if not private.cpvidros_v53_recovery_allowed(old_payload,p_payload) then raise exception 'Protecao V5.3: somente a inclusao de um rascunho avulso e permitida' using errcode='22023'; end if;
 update public.cpvidros_app_state s set payload=p_payload where s.organization_id=p_org and s.updated_at=p_expected returning jsonb_build_object('payload',s.payload,'updated_at',s.updated_at) into result;
 if result is null then raise exception 'Restauracao nao efetuada' using errcode='PT409'; end if;
 return result;
end $expected0$,'[[:space:]]+',' ','g'))) then raise exception 'Precondicao falhou: cpvidros_restore_v52. Nenhuma alteracao autorizada.'; end if;
 if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.cpvidros_recover_selective_v53(uuid,timestamptz,uuid,text,text,boolean)') and not p.prosecdef and p.proconfig=array['search_path=""'] and btrim(regexp_replace(p.prosrc,'[[:space:]]+',' ','g'))=btrim(regexp_replace($expected1$
declare old_payload jsonb; actual_revision timestamptz; archive_payload jsonb; losses jsonb; candidate jsonb; result jsonb;
begin
 if auth.uid() is null or not exists(select 1 from public.cpvidros_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.role='owner') then raise exception 'Somente o proprietario pode recuperar' using errcode='42501'; end if;
 if p_expected is null or p_preview is null then raise exception 'Revisao ou modo invalido' using errcode='22023'; end if;
 select s.payload,s.updated_at into old_payload,actual_revision from public.cpvidros_app_state s where s.organization_id=p_org for update;
 if not found or actual_revision is distinct from p_expected then raise exception 'Revisao alterada; sincronize novamente' using errcode='PT409'; end if;
 select b.payload,b.removed into archive_payload,losses from public.cpvidros_critical_backups b where b.id=p_backup and b.organization_id=p_org;
 if not found or not coalesce(losses ? p_module,false) then raise exception 'Copia ou modulo indisponivel' using errcode='22023'; end if;
 candidate:=private.cpvidros_v53_selective_candidate(old_payload,archive_payload,p_module,p_id);
 if p_preview then return jsonb_build_object('payload',candidate,'updated_at',actual_revision,'preview',true); end if;
 update public.cpvidros_app_state s set payload=candidate where s.organization_id=p_org and s.updated_at=p_expected returning jsonb_build_object('payload',s.payload,'updated_at',s.updated_at,'preview',false) into result;
 if result is null then raise exception 'Recuperacao nao efetuada' using errcode='PT409'; end if;
 return result;
end $expected1$,'[[:space:]]+',' ','g'))) then raise exception 'Precondicao falhou: cpvidros_recover_selective_v53. Nenhuma alteracao autorizada.'; end if;
end $guard$;
create or replace function public.cpvidros_restore_v52(p_org uuid,p_expected timestamptz,p_payload jsonb)
returns jsonb language plpgsql security invoker set search_path to '' as $fn$
declare old_payload jsonb; actual_revision timestamptz; result jsonb;
begin
 if auth.uid() is null or not exists(select 1 from public.cpvidros_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.role='owner') then raise exception 'Somente o proprietario pode restaurar' using errcode='42501'; end if;
 if p_expected is null or p_payload is null then raise exception 'Copia ou revisao invalida'; end if;
 select s.payload,s.updated_at into old_payload,actual_revision from public.cpvidros_app_state s where s.organization_id=p_org for update;
 if not found or actual_revision is distinct from p_expected then raise exception 'Revisao alterada; sincronize e confira novamente' using errcode='40001'; end if;
 if not private.cpvidros_v53_recovery_allowed(old_payload,p_payload) then raise exception 'Protecao V5.3: somente a inclusao de um rascunho avulso e permitida' using errcode='22023'; end if;
 update public.cpvidros_app_state s set payload=p_payload where s.organization_id=p_org and s.updated_at=p_expected returning jsonb_build_object('payload',s.payload,'updated_at',s.updated_at) into result;
 if result is null then raise exception 'Restauracao nao efetuada' using errcode='40001'; end if;
 return result;
end $fn$;

create or replace function public.cpvidros_recover_selective_v53(p_org uuid,p_expected timestamptz,p_backup uuid,p_module text,p_id text,p_preview boolean)
returns jsonb language plpgsql security invoker set search_path to '' as $fn$
declare old_payload jsonb; actual_revision timestamptz; archive_payload jsonb; losses jsonb; candidate jsonb; result jsonb;
begin
 if auth.uid() is null or not exists(select 1 from public.cpvidros_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.role='owner') then raise exception 'Somente o proprietario pode recuperar' using errcode='42501'; end if;
 if p_expected is null or p_preview is null then raise exception 'Revisao ou modo invalido' using errcode='22023'; end if;
 select s.payload,s.updated_at into old_payload,actual_revision from public.cpvidros_app_state s where s.organization_id=p_org for update;
 if not found or actual_revision is distinct from p_expected then raise exception 'Revisao alterada; sincronize novamente' using errcode='40001'; end if;
 select b.payload,b.removed into archive_payload,losses from public.cpvidros_critical_backups b where b.id=p_backup and b.organization_id=p_org;
 if not found or not coalesce(losses ? p_module,false) then raise exception 'Copia ou modulo indisponivel' using errcode='22023'; end if;
 candidate:=private.cpvidros_v53_selective_candidate(old_payload,archive_payload,p_module,p_id);
 if p_preview then return jsonb_build_object('payload',candidate,'updated_at',actual_revision,'preview',true); end if;
 update public.cpvidros_app_state s set payload=candidate where s.organization_id=p_org and s.updated_at=p_expected returning jsonb_build_object('payload',s.payload,'updated_at',s.updated_at,'preview',false) into result;
 if result is null then raise exception 'Recuperacao nao efetuada' using errcode='40001'; end if;
 return result;
end $fn$;
commit;
