-- Fase comercial V5.4: agenda. Somente banco descartavel.
\set ON_ERROR_STOP on
begin;
do $$ begin
 if current_database()<>'cpvidros_v531_lab' or current_user<>'postgres' or inet_server_addr() is not null
 or current_setting('cpvidros.lab_mode',true) is distinct from 'v54-synthetic' then raise exception 'Somente laboratorio'; end if;
end $$;
create function private.cpvidros_v54_lab_agenda(p_org uuid,p_request uuid,p_revision timestamptz,p_action text,p_id uuid,p_expected jsonb,p_value jsonb)
returns jsonb language plpgsql security definer set search_path to '' as $fn$
declare
 actor uuid:=auth.uid(); member_role text; rev timestamptz; new_rev timestamptz;
 state jsonb; candidate jsonb; old_record jsonb; pos bigint; matches bigint;
 prior private.cpvidros_v531_requests%rowtype; h bytea; server_at timestamptz;
begin
 if current_database()<>'cpvidros_v531_lab' or inet_server_addr() is not null
 or current_setting('cpvidros.lab_mode',true) is distinct from 'v54-synthetic' then raise exception 'Somente laboratorio' using errcode='42501'; end if;
 if actor is null or p_org is null then raise exception 'Acesso negado' using errcode='42501'; end if;
 select role into member_role from public.cpvidros_members where organization_id=p_org and user_id=actor for share;
 if member_role is null or member_role not in ('owner','admin') then raise exception 'Acesso negado' using errcode='42501'; end if;
 if p_request is null or p_revision is null or p_id is null or p_action is null or p_action not in ('create','complete','cancel')
 or octet_length(coalesce(p_expected::text,''))>8192 or octet_length(coalesce(p_value::text,''))>8192 then raise exception 'Pedido invalido' using errcode='22023'; end if;
 h:=sha256(convert_to(jsonb_build_object('namespace','v54-agenda','action',p_action,'id',p_id,'revision',extract(epoch from p_revision),'expected',p_expected,'value',p_value)::text,'UTF8'));
 select payload,updated_at into state,rev from public.cpvidros_app_state where organization_id=p_org for update;
 if not found then raise exception 'Estado ausente' using errcode='22023'; end if;
 select * into prior from private.cpvidros_v531_requests where organization_id=p_org and request_id=p_request;
 if found then
  if prior.actor_id<>actor or prior.request_hash<>h then raise exception 'Colisao de pedido' using errcode='22023'; end if;
  return jsonb_build_object('replay',true,'applied_revision',prior.resulting_revision,'reload_required',true);
 end if;
 if rev<>p_revision then raise exception 'Revisao alterada' using errcode='40001'; end if;
 if jsonb_typeof(state) is distinct from 'object' or (state?'agenda' and jsonb_typeof(state->'agenda') is distinct from 'array') then raise exception 'Agenda invalida' using errcode='22023'; end if;
 select count(*),min(ordinality),jsonb_agg(value)->0 into matches,pos,old_record from jsonb_array_elements(coalesce(state->'agenda','[]'::jsonb)) with ordinality where value->>'id'=p_id::text;
 if p_action='create' then
  if matches<>0 or p_expected is not null or jsonb_typeof(p_value) is distinct from 'object'
  or p_value-array['id','title','date','time','type','work','person','note','status']<>'{}'::jsonb
  or not(p_value ?& array['id','title','date','time','type','work','person','note','status'])
  or exists(select 1 from jsonb_each(p_value) e where jsonb_typeof(e.value) is distinct from 'string')
  or p_value->>'id' is distinct from p_id::text or p_value->>'status' is distinct from 'agendado'
  or length(btrim(p_value->>'title')) not between 1 and 150 or length(p_value->>'person')>100 or length(p_value->>'note')>300
  or p_value->>'type' not in ('medicao','instalacao','visita','entrega','outro')
  or p_value->>'date' !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
  or p_value->>'time' !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
  then raise exception 'Compromisso invalido' using errcode='22023'; end if;
  begin
   if to_char((p_value->>'date')::date,'YYYY-MM-DD')<>p_value->>'date' then raise exception 'Data invalida' using errcode='22023'; end if;
  exception when datetime_field_overflow or invalid_datetime_format then raise exception 'Data invalida' using errcode='22023'; end;
  if p_value->>'work'<>'' and (select count(*) from jsonb_array_elements(case when jsonb_typeof(state->'works')='array' then state->'works' else '[]'::jsonb end) w where w->>'id'=p_value->>'work')<>1 then raise exception 'Obra ausente ou ambigua' using errcode='22023'; end if;
  candidate:=jsonb_set(state,'{agenda}',coalesce(state->'agenda','[]'::jsonb)||jsonb_build_array(p_value),true);
 else
  if matches<>1 or jsonb_typeof(p_expected) is distinct from 'object' or p_expected is distinct from old_record or p_value is not null or old_record->>'status' is distinct from 'agendado' then raise exception 'Transicao invalida' using errcode='22023'; end if;
  candidate:=jsonb_set(state,array['agenda',(pos-1)::text,'status'],to_jsonb(case when p_action='complete' then 'concluido'::text else 'cancelado'::text end),false);
 end if;
 if candidate is null or candidate=state or candidate-'agenda' is distinct from state-'agenda' then raise exception 'Alteracao fora do escopo' using errcode='22023'; end if;
 server_at:=greatest(clock_timestamp(),rev+interval '1 microsecond');
 update public.cpvidros_app_state set payload=candidate,updated_at=server_at,updated_by=actor where organization_id=p_org and updated_at=rev returning updated_at into new_rev;
 if not found or new_rev<=rev then raise exception 'Revisao alterada' using errcode='40001'; end if;
 insert into private.cpvidros_v531_requests(organization_id,request_id,actor_id,request_hash,resulting_revision) values(p_org,p_request,actor,h,new_rev);
 return jsonb_build_object('replay',false,'applied_revision',new_rev,'reload_required',true);
end;
$fn$;
revoke all on function private.cpvidros_v54_lab_agenda(uuid,uuid,timestamptz,text,uuid,jsonb,jsonb) from public,anon,authenticated;
-- Sem RPC publico; apenas permissao no ambiente descartavel.
grant execute on function private.cpvidros_v54_lab_agenda(uuid,uuid,timestamptz,text,uuid,jsonb,jsonb) to authenticated;
commit;
