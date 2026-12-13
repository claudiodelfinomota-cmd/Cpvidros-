\set ON_ERROR_STOP on
create schema if not exists private;
create table public.cpvidros_members(organization_id uuid not null,user_id uuid not null references auth.users(id),role text not null,primary key(organization_id,user_id));
create table public.cpvidros_app_state(organization_id uuid primary key,payload jsonb not null,updated_at timestamptz not null,updated_by uuid);
revoke all on public.cpvidros_members,public.cpvidros_app_state from public,anon,authenticated;
-- Banco Supabase LOCAL. Auth real, politicas de base de laboratorio.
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

-- Proposta de laboratório; não executar no banco comercial sem comparar policies/grants.
-- A política restritiva impede que uma policy permissiva de membros libere todo o payload.
create policy lab_state_admin_read on public.cpvidros_app_state
 as restrictive for select to authenticated
 using (private.cpvidros_is_admin(organization_id));
