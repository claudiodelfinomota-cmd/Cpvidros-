create or replace function private.cpvidros_v53_recovery_allowed(p_old jsonb,p_new jsonb)
returns boolean language plpgsql immutable security invoker set search_path to '' as $fn$
declare a jsonb; b jsonb; o jsonb; s jsonb; h jsonb; n integer; k text; w numeric; ht numeric; d numeric; x numeric; y numeric; matches integer;
begin
 if jsonb_typeof(p_old) is distinct from 'object' or jsonb_typeof(p_new) is distinct from 'object' then return false; end if;
 if (p_old-'temperaOrders') is distinct from (p_new-'temperaOrders') then return false; end if;
 a:=p_old->'temperaOrders'; b:=p_new->'temperaOrders';
 if jsonb_typeof(a) is distinct from 'array' or jsonb_typeof(b) is distinct from 'array' then return false; end if;
 n:=jsonb_array_length(a);
 if jsonb_array_length(b)<>n+1 then return false; end if;
 o:=b->n;
 if (b-n) is distinct from a or jsonb_typeof(o) is distinct from 'object' then return false; end if;
 if jsonb_typeof(o->'id') is distinct from 'string' or nullif(btrim(o->>'id'),'') is null or exists(select 1 from jsonb_array_elements(a) r where r->>'id'=o->>'id') then return false; end if;
 if o->>'status' is distinct from 'rascunho' then return false; end if;
 foreach k in array array['glassProjectId','quoteId','workId','projectId'] loop
  if o ? k and o->k is distinct from 'null'::jsonb then return false; end if;
 end loop;
 if jsonb_typeof(p_old->'workFlows') is distinct from 'array' or jsonb_typeof(p_old->'suppliers') is distinct from 'array' then return false; end if;
 if exists(select 1 from jsonb_array_elements(p_old->'workFlows') f cross join lateral jsonb_array_elements(case when jsonb_typeof(f->'tempera')='array' then f->'tempera' else '[]'::jsonb end) l where l #>> '{}' = o->>'id') then return false; end if;
 select count(*) into matches from jsonb_array_elements(p_old->'suppliers') v where v->'id'=o->'supplier' and v->>'type'='tempera' and v->>'name'=o->>'supplierName';
 if matches<>1 then return false; end if;
 foreach k in array array['ref','glass','finish','note','date','supplierName'] loop
  if jsonb_typeof(o->k) is distinct from 'string' or nullif(btrim(o->>k),'') is null then return false; end if;
 end loop;
 foreach k in array array['w','h','qty','thickness'] loop
  if jsonb_typeof(o->k) is distinct from 'number' then return false; end if;
 end loop;
 w:=(o->>'w')::numeric; ht:=(o->>'h')::numeric;
 if w<=0 or w>10000 or ht<=0 or ht>10000 or (o->>'qty')::numeric not between 1 and 1000 or trunc((o->>'qty')::numeric)<>(o->>'qty')::numeric or (o->>'thickness')::numeric not in (4,5,6,8,10,12,15,19) then return false; end if;
 if jsonb_typeof(o->'history') is distinct from 'array' or jsonb_typeof(o->'holes') is distinct from 'array' then return false; end if;
 if jsonb_array_length(o->'history')<>1 or o->'history'->0->>'status' is distinct from 'rascunho' or jsonb_typeof(o->'history'->0->'date') is distinct from 'string' then return false; end if;
 if o ? 'notches' and o->'notches' is distinct from 'null'::jsonb and o->'notches' is distinct from '[]'::jsonb then return false; end if;
 for h in select value from jsonb_array_elements(o->'holes') loop
  foreach k in array array['x','y','d'] loop if jsonb_typeof(h->k) is distinct from 'number' then return false; end if; end loop;
  x:=(h->>'x')::numeric; y:=(h->>'y')::numeric; d:=(h->>'d')::numeric;
  if d<=0 or x-d/2<0 or y-d/2<0 or x+d/2>w or y+d/2>ht then return false; end if;
 end loop;
 return true;
end $fn$;
revoke all on function private.cpvidros_v53_recovery_allowed(jsonb,jsonb) from public,anon;
grant execute on function private.cpvidros_v53_recovery_allowed(jsonb,jsonb) to authenticated;
create or replace function public.cpvidros_restore_v52(p_org uuid,p_expected timestamptz,p_payload jsonb)
returns jsonb language plpgsql security invoker set search_path to '' as $fn$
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
end $fn$;
revoke all on function public.cpvidros_restore_v52(uuid,timestamptz,jsonb) from public,anon;
grant execute on function public.cpvidros_restore_v52(uuid,timestamptz,jsonb) to authenticated;
