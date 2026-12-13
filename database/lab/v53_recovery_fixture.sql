-- Banco local ficticio. As politicas de base e auth.uid sao simuladas.
\set ON_ERROR_STOP on
create function private.cpvidros_is_admin(p_org uuid) returns boolean
language sql stable security definer set search_path to '' as $$
select exists(select 1 from public.cpvidros_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.role in ('owner','admin'))
$$;
revoke all on function private.cpvidros_is_admin(uuid) from public,anon;
grant usage on schema private,auth to authenticated;
grant execute on function private.cpvidros_is_admin(uuid) to authenticated;
grant select on public.cpvidros_members,public.cpvidros_app_state to authenticated;
grant update(payload) on public.cpvidros_app_state to authenticated;
alter table public.cpvidros_members enable row level security;
alter table public.cpvidros_app_state enable row level security;
create policy lab_members on public.cpvidros_members for select to authenticated using (user_id=auth.uid());
create policy lab_state_read on public.cpvidros_app_state for select to authenticated using (exists(select 1 from public.cpvidros_members m where m.organization_id=cpvidros_app_state.organization_id and m.user_id=auth.uid()));
create policy lab_state_write on public.cpvidros_app_state for update to authenticated using (private.cpvidros_is_admin(organization_id)) with check (private.cpvidros_is_admin(organization_id));
create function private.lab_revision() returns trigger language plpgsql set search_path to '' as $$
begin new.updated_at:=greatest(clock_timestamp(),old.updated_at+interval '1 microsecond');new.updated_by:=auth.uid();return new;end $$;
create trigger lab_revision before update of payload on public.cpvidros_app_state for each row execute function private.lab_revision();
insert into public.cpvidros_members values
 ('00000000-0000-4000-8000-000000000041','00000000-0000-4000-8000-000000000042','owner'),
 ('00000000-0000-4000-8000-000000000041','00000000-0000-4000-8000-000000000043','admin'),
 ('00000000-0000-4000-8000-000000000041','00000000-0000-4000-8000-000000000044','employee'),
 ('00000000-0000-4000-8000-000000000051','00000000-0000-4000-8000-000000000052','owner');
insert into public.cpvidros_app_state(organization_id,payload,updated_at) values
 ('00000000-0000-4000-8000-000000000041','{"clients":[{"id":"recovery1","name":"Demo ficticio","phone":"123","email":"","doc":"","address":"","note":""}],"quotes":[],"products":[]}',clock_timestamp()),
 ('00000000-0000-4000-8000-000000000051','{"clients":[{"id":"recovery2","name":"Outro ficticio","phone":"456","email":"","doc":"","address":"","note":""}],"quotes":[],"products":[]}',clock_timestamp());

-- Politica adicional exclusivamente no laboratorio.
create policy lab_state_admin_read on public.cpvidros_app_state as restrictive for select to authenticated using (private.cpvidros_is_admin(organization_id));
