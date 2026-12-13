create or replace function private.cpvidros_v53_selective_candidate(p_current jsonb,p_archive jsonb,p_module text,p_id text)
returns jsonb language plpgsql immutable security invoker set search_path to '' as $fn$
declare a jsonb; b jsonb; r jsonb; n integer; counter numeric; max_id numeric; key_norm text; phone_norm text; k text;
begin
 if p_module is null or p_module not in ('products','clients') or nullif(btrim(p_id),'') is null then raise exception 'Modulo ou identificacao invalida' using errcode='22023'; end if;
 if jsonb_typeof(p_current) is distinct from 'object' or jsonb_typeof(p_archive) is distinct from 'object' then raise exception 'Copia invalida' using errcode='22023'; end if;
 a:=coalesce(p_current->p_module,'[]'::jsonb); b:=p_archive->p_module;
 if jsonb_typeof(a) is distinct from 'array' or jsonb_typeof(b) is distinct from 'array' then raise exception 'Modulo invalido' using errcode='22023'; end if;
 select count(*) into n from jsonb_array_elements(b) x where x->>'id'=p_id;
 if n<>1 or exists(select 1 from jsonb_array_elements(a) x where x->>'id'=p_id) then raise exception 'Registro ausente, duplicado ou ja existente' using errcode='22023'; end if;
 select x into r from jsonb_array_elements(b) x where x->>'id'=p_id;
 if jsonb_typeof(r) is distinct from 'object' or jsonb_typeof(r->'name') is distinct from 'string' or nullif(btrim(r->>'name'),'') is null then raise exception 'Cadastro invalido' using errcode='22023'; end if;
 if p_module='products' then
  if jsonb_typeof(r->'id') is distinct from 'number' or p_id !~ '^[1-9][0-9]{0,14}$' or jsonb_typeof(r->'key') is distinct from 'string' or jsonb_typeof(r->'priceCents') is distinct from 'number' or (r->>'priceCents') !~ '^[0-9]{1,15}$' or r->>'priceMode' is null or r->>'priceMode' not in ('unit','m2') then raise exception 'Produto invalido' using errcode='22023'; end if;
  key_norm:=lower(regexp_replace(btrim(r->>'name'),'[[:space:]]+',' ','g'));
  if r->>'key'<>key_norm or exists(select 1 from jsonb_array_elements(a) x where lower(regexp_replace(btrim(x->>'name'),'[[:space:]]+',' ','g'))=key_norm or x->>'key'=key_norm) then raise exception 'Produto com nome ja cadastrado ou chave invalida' using errcode='22023'; end if;
  foreach k in array array['widthMm','heightMm'] loop
   if r->k is distinct from 'null'::jsonb and (jsonb_typeof(r->k) is distinct from 'number' or (r->>k) !~ '^[0-9]{1,9}$') then raise exception 'Medida invalida' using errcode='22023'; end if;
  end loop;
  if r->>'priceMode'='m2' and (coalesce((r->>'widthMm')::numeric,0)<=0 or coalesce((r->>'heightMm')::numeric,0)<=0) then raise exception 'Medidas por m2 invalidas' using errcode='22023'; end if;
  if exists(select 1 from jsonb_array_elements(a) x where jsonb_typeof(x->'id') is distinct from 'number' or (x->>'id') !~ '^[1-9][0-9]{0,14}$') then raise exception 'IDs atuais invalidos' using errcode='22023'; end if;
  select coalesce(max((x->>'id')::numeric),0) into max_id from jsonb_array_elements(a) x;
  if p_current ? 'nextProduct' and (jsonb_typeof(p_current->'nextProduct') is distinct from 'number' or (p_current->>'nextProduct') !~ '^[1-9][0-9]{0,15}$') then raise exception 'Contador invalido' using errcode='22023'; end if;
  counter:=greatest(coalesce((p_current->>'nextProduct')::numeric,1),max_id+1,p_id::numeric+1);
  p_current:=jsonb_set(p_current,'{nextProduct}',to_jsonb(counter),true);
 else
  if jsonb_typeof(r->'id') is distinct from 'string' then raise exception 'Identificacao de cliente invalida' using errcode='22023'; end if;
  foreach k in array array['phone','email','doc','address','note'] loop
   if jsonb_typeof(r->k) is distinct from 'string' then raise exception 'Cadastro de cliente incompleto' using errcode='22023'; end if;
  end loop;
  key_norm:=lower(btrim(r->>'name')); phone_norm:=regexp_replace(r->>'phone','[^0-9]','','g');
  if exists(select 1 from jsonb_array_elements(a) x where (lower(btrim(x->>'name'))=key_norm and regexp_replace(coalesce(x->>'phone',''),'[^0-9]','','g')=phone_norm) or (regexp_replace(r->>'doc','[^0-9]','','g')<>'' and regexp_replace(coalesce(x->>'doc',''),'[^0-9]','','g')=regexp_replace(r->>'doc','[^0-9]','','g'))) then raise exception 'Cliente possivelmente duplicado' using errcode='22023'; end if;
 end if;
 return jsonb_set(p_current,array[p_module],a||jsonb_build_array(r),true);
end $fn$;
revoke all on function private.cpvidros_v53_selective_candidate(jsonb,jsonb,text,text) from public,anon;
grant execute on function private.cpvidros_v53_selective_candidate(jsonb,jsonb,text,text) to authenticated;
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
revoke all on function public.cpvidros_recover_selective_v53(uuid,timestamptz,uuid,text,text,boolean) from public,anon;
grant execute on function public.cpvidros_recover_selective_v53(uuid,timestamptz,uuid,text,text,boolean) to authenticated;
