create or replace function private.cpvidros_v53_removed(p_old jsonb,p_new jsonb)
returns jsonb language sql immutable security invoker set search_path to '' as $fn$
 with arrays as (
 select k,v,case when jsonb_typeof(p_new->k)='array' then p_new->k else '[]'::jsonb end nv
 from jsonb_each(case when jsonb_typeof(p_old)='object' then p_old else '{}'::jsonb end) e(k,v)
 where jsonb_typeof(v)='array'
 ), old_counts as (
 select k,case when k<>'scrapHistory' and jsonb_typeof(r)='object' and r->>'id' is not null then jsonb_build_array('id',r->>'id') else jsonb_build_array('value',r) end ident,count(*) n
 from arrays cross join lateral jsonb_array_elements(v) r group by 1,2
 ), new_counts as (
 select k,case when k<>'scrapHistory' and jsonb_typeof(r)='object' and r->>'id' is not null then jsonb_build_array('id',r->>'id') else jsonb_build_array('value',r) end ident,count(*) n
 from arrays cross join lateral jsonb_array_elements(nv) r group by 1,2
 ), losses as (
 select o.k,sum(greatest(o.n-coalesce(n.n,0),0)) total from old_counts o left join new_counts n using(k,ident) group by o.k
 )
 select coalesce(jsonb_object_agg(k,total) filter(where total>0),'{}'::jsonb) from losses
$fn$;
create table public.cpvidros_critical_backups (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null,
 actor_id uuid,
 captured_at timestamptz not null default clock_timestamp(),
 previous_updated_at timestamptz not null,
 removed jsonb not null check(jsonb_typeof(removed)='object' and removed<>'{}'::jsonb),
 payload jsonb not null check(jsonb_typeof(payload)='object')
);
create index cpvidros_critical_backups_org_time on public.cpvidros_critical_backups(organization_id,captured_at desc,id);
alter table public.cpvidros_critical_backups enable row level security;
revoke all on public.cpvidros_critical_backups from public,anon,authenticated;
grant select on public.cpvidros_critical_backups to authenticated;
create policy cpvidros_critical_owner_read on public.cpvidros_critical_backups for select to authenticated using (exists(select 1 from public.cpvidros_members m where m.organization_id=cpvidros_critical_backups.organization_id and m.user_id=(select auth.uid()) and m.role='owner'));
create or replace function private.cpvidros_v53_archive_before_loss()
returns trigger language plpgsql security definer set search_path to '' as $fn$
declare losses jsonb;
begin
 if auth.uid() is not null and not private.cpvidros_is_admin(old.organization_id) then raise exception 'Acesso administrativo necessario' using errcode='42501'; end if;
 if new.organization_id is distinct from old.organization_id then raise exception 'Organizacao nao pode ser alterada'; end if;
 losses:=private.cpvidros_v53_removed(old.payload,new.payload);
 if losses<>'{}'::jsonb then
  insert into public.cpvidros_critical_backups(organization_id,actor_id,previous_updated_at,removed,payload)
  values(old.organization_id,auth.uid(),old.updated_at,losses,old.payload);
 end if;
 return new;
end $fn$;
revoke all on function private.cpvidros_v53_removed(jsonb,jsonb) from public,anon,authenticated;
revoke all on function private.cpvidros_v53_archive_before_loss() from public,anon,authenticated;
create trigger cpvidros_v53_archive_before_loss before update of payload on public.cpvidros_app_state for each row when (old.payload is distinct from new.payload) execute function private.cpvidros_v53_archive_before_loss();
