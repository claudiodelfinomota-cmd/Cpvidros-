-- MODELO DE LABORATORIO, derivado dos campos usados pelo index.html.
-- Nao instalar em producao. O esquema real das tarefas nao foi recuperado.
create table public.cpvidros_sector_access(
 organization_id uuid not null,user_id uuid not null,sector text not null check(sector in ('comercial','producao','instalacao')),
 primary key(organization_id,user_id,sector),
 foreign key(organization_id,user_id) references public.cpvidros_members(organization_id,user_id) on delete cascade
);
create table public.cpvidros_sector_tasks(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,sector text not null check(sector in ('comercial','producao','instalacao')),
 title text not null check(length(btrim(title)) between 1 and 160),description text not null default '' check(length(description)<=3000),
 due_date date,closed boolean not null default false,created_at timestamptz not null default clock_timestamp()
);
create table public.cpvidros_sector_updates(
 id uuid primary key default gen_random_uuid(),task_id uuid not null references public.cpvidros_sector_tasks(id),
 actor_id uuid not null default auth.uid(),status text not null check(status in ('recebido','andamento','impedido','concluido')),
 note text not null default '' check(length(note)<=2000),created_at timestamptz not null default clock_timestamp()
);
alter table public.cpvidros_sector_access enable row level security;
alter table public.cpvidros_sector_tasks enable row level security;
alter table public.cpvidros_sector_updates enable row level security;
revoke all on public.cpvidros_sector_access,public.cpvidros_sector_tasks,public.cpvidros_sector_updates from public,anon,authenticated;
grant select on public.cpvidros_sector_access,public.cpvidros_sector_tasks,public.cpvidros_sector_updates to authenticated;
grant insert(organization_id,sector,title,description,due_date),update(closed) on public.cpvidros_sector_tasks to authenticated;
grant insert(task_id,status,note) on public.cpvidros_sector_updates to authenticated;
create policy lab_access_read on public.cpvidros_sector_access for select to authenticated using (user_id=auth.uid() or private.cpvidros_is_admin(organization_id));
create policy lab_tasks_read on public.cpvidros_sector_tasks for select to authenticated using (
 private.cpvidros_is_admin(organization_id) or exists(select 1 from public.cpvidros_sector_access a where a.organization_id=cpvidros_sector_tasks.organization_id and a.sector=cpvidros_sector_tasks.sector and a.user_id=auth.uid())
);
create policy lab_tasks_insert on public.cpvidros_sector_tasks for insert to authenticated with check(private.cpvidros_is_admin(organization_id));
create policy lab_tasks_close on public.cpvidros_sector_tasks for update to authenticated using(private.cpvidros_is_admin(organization_id)) with check(private.cpvidros_is_admin(organization_id));
create policy lab_updates_read on public.cpvidros_sector_updates for select to authenticated using (exists(select 1 from public.cpvidros_sector_tasks t where t.id=task_id));
create policy lab_updates_insert on public.cpvidros_sector_updates for insert to authenticated with check(actor_id=auth.uid() and exists(select 1 from public.cpvidros_sector_tasks t where t.id=task_id and not t.closed));
-- Garante que fechamento e registro concorrentes sejam ordenados, sem ampliar acesso.
create function private.lab_update_open_guard() returns trigger language plpgsql security definer set search_path to '' as $$
declare t public.cpvidros_sector_tasks%rowtype;
begin
 select * into t from public.cpvidros_sector_tasks where id=new.task_id for share;
 if not found or t.closed or auth.uid() is null or new.actor_id is distinct from auth.uid() or not (private.cpvidros_is_admin(t.organization_id) or exists(select 1 from public.cpvidros_sector_access a where a.organization_id=t.organization_id and a.sector=t.sector and a.user_id=auth.uid())) then
  raise exception 'Tarefa indisponivel' using errcode='42501';
 end if;
 return new;
end $$;
revoke all on function private.lab_update_open_guard() from public,anon,authenticated;
create trigger lab_update_open_guard before insert on public.cpvidros_sector_updates for each row execute function private.lab_update_open_guard();
alter publication supabase_realtime add table public.cpvidros_app_state;
