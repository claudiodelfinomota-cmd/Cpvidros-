create or replace function private.cpvidros_v53_quote_candidate(p_current jsonb,p_archive jsonb,p_id text)
returns jsonb language plpgsql immutable security invoker set search_path to '' as $fn$
declare q jsonb; it jsonb; s jsonb; k text; v jsonb; ids text[]:='{}'; max_item numeric:=0; max_quote numeric:=0; subtotal numeric:=0; discount numeric; price numeric; qty numeric; w numeric; h numeric; counter numeric;
begin
 if jsonb_typeof(p_current) is distinct from 'object' or jsonb_typeof(p_archive) is distinct from 'object' or p_id is null or p_id !~ '^[1-9][0-9]{0,13}$' then raise exception 'Copia ou ID invalido' using errcode='22023'; end if;
 if jsonb_typeof(p_current->'quotes') is distinct from 'array' or jsonb_typeof(p_archive->'quotes') is distinct from 'array' then raise exception 'Modulo invalido' using errcode='22023'; end if;
 if (select count(*) from jsonb_array_elements(p_archive->'quotes') x where x->>'id'=p_id)<>1 or exists(select 1 from jsonb_array_elements(p_current->'quotes') x where x->>'id'=p_id) then raise exception 'Orcamento ausente ou duplicado' using errcode='22023'; end if;
 select x into q from jsonb_array_elements(p_archive->'quotes') x where x->>'id'=p_id;
 if jsonb_typeof(q->'id') is distinct from 'number' or q->>'status' is distinct from 'rascunho' or q->'serviceDone' is distinct from 'false'::jsonb or q->'remainderPaid' is distinct from 'null'::jsonb then raise exception 'Somente rascunho sem recebimento ou conclusao' using errcode='22023'; end if;
 if exists(select 1 from jsonb_object_keys(q) z where z not in ('id','clientName','clientPhone','title','notes','status','paymentTerms','creditInstallments','downPaymentCents','discountType','discountValue','discountCents','subtotalCents','serviceDone','remainderPaid','totalCents','items','createdAt','updatedAt','approvedAt')) or (q ? 'approvedAt' and q->'approvedAt' is distinct from 'null'::jsonb) then raise exception 'Campos ou vinculos incompatíveis' using errcode='22023'; end if;
 foreach s in array array[p_current,p_archive] loop
  if exists(select 1 from jsonb_path_query(s-'quotes','$.**.quoteId') x where x #>> '{}' = p_id) or exists(select 1 from jsonb_path_query(s-'quotes','$.**.quote.id') x where x #>> '{}' = p_id) then raise exception 'Orcamento com vinculo financeiro, tecnico ou comercial' using errcode='22023'; end if;
 end loop;
 foreach k in array array['clientName','clientPhone','title','notes'] loop if jsonb_typeof(q->k) is distinct from 'string' then raise exception 'Dados comerciais invalidos' using errcode='22023'; end if; end loop;
 if nullif(btrim(q->>'clientName'),'') is null then raise exception 'Cliente ausente' using errcode='22023'; end if;
 foreach k in array array['createdAt','updatedAt','subtotalCents','discountCents','totalCents'] loop if jsonb_typeof(q->k) is distinct from 'number' or (q->>k) !~ '^[0-9]{1,15}$' then raise exception 'Valor ou data invalida' using errcode='22023'; end if; end loop;
 if jsonb_typeof(q->'items') is distinct from 'array' or jsonb_array_length(q->'items')=0 then raise exception 'Itens invalidos' using errcode='22023'; end if;
 for it in select value from jsonb_array_elements(q->'items') loop
  if jsonb_typeof(it) is distinct from 'object' or jsonb_typeof(it->'id') is distinct from 'number' or (it->>'id') !~ '^[1-9][0-9]{0,13}$' or it->>'id'=any(ids) or jsonb_typeof(it->'description') is distinct from 'string' or nullif(btrim(it->>'description'),'') is null then raise exception 'Item ou ID invalido' using errcode='22023'; end if;
  if exists(select 1 from jsonb_object_keys(it) z where z not in ('id','description','widthMm','heightMm','quantity','priceMode','unitPriceCents')) then raise exception 'Item vinculado ou desconhecido' using errcode='22023'; end if;
  ids:=array_append(ids,it->>'id');max_item:=greatest(max_item,(it->>'id')::numeric);
  foreach k in array array['quantity','unitPriceCents'] loop if jsonb_typeof(it->k) is distinct from 'number' or (it->>k) !~ '^[0-9]{1,12}$' then raise exception 'Quantidade ou preco invalido' using errcode='22023'; end if; end loop;
  qty:=(it->>'quantity')::numeric;price:=(it->>'unitPriceCents')::numeric;
  if qty<1 or qty>100000 or it->>'priceMode' is null or it->>'priceMode' not in ('unit','m2') then raise exception 'Quantidade ou unidade invalida' using errcode='22023'; end if;
  foreach k in array array['widthMm','heightMm'] loop if it->k is distinct from 'null'::jsonb and (jsonb_typeof(it->k) is distinct from 'number' or (it->>k) !~ '^[0-9]{1,7}$') then raise exception 'Medida invalida' using errcode='22023'; end if; end loop;
  if it->>'priceMode'='m2' then w:=coalesce((it->>'widthMm')::numeric,0);h:=coalesce((it->>'heightMm')::numeric,0);if w<=0 or h<=0 then raise exception 'Medidas por m2 invalidas' using errcode='22023'; end if;price:=round(w*h*price/1000000);end if;
  subtotal:=subtotal+price*qty;
 end loop;
 if exists(select 1 from jsonb_array_elements(p_current->'quotes') x cross join lateral jsonb_array_elements(case when jsonb_typeof(x->'items')='array' then x->'items' else '[]'::jsonb end) y where y->>'id'=any(ids)) then raise exception 'ID de item ja utilizado' using errcode='22023'; end if;
 if q->>'discountType' is distinct from 'none' or q->'discountValue' is distinct from 'null'::jsonb or (q->>'discountCents')::numeric<>0 then raise exception 'Orcamento com desconto requer revisao manual' using errcode='22023'; end if;
 if subtotal<>(q->>'subtotalCents')::numeric or subtotal<>(q->>'totalCents')::numeric then raise exception 'Total divergente' using errcode='22023'; end if;
 if q->>'paymentTerms' is distinct from 'avista' or q->'creditInstallments' is distinct from 'null'::jsonb or q->'downPaymentCents' is distinct from 'null'::jsonb then raise exception 'Condicao de pagamento requer revisao manual' using errcode='22023'; end if;
 for v in select value from jsonb_array_elements(p_current->'quotes') loop
  if jsonb_typeof(v->'id') is distinct from 'number' or (v->>'id') !~ '^[1-9][0-9]{0,13}$' or jsonb_typeof(v->'items') is distinct from 'array' then raise exception 'Orcamentos atuais invalidos' using errcode='22023'; end if;
  max_quote:=greatest(max_quote,(v->>'id')::numeric);
  for it in select value from jsonb_array_elements(v->'items') loop
   if jsonb_typeof(it->'id') is distinct from 'number' or (it->>'id') !~ '^[1-9][0-9]{0,13}$' then raise exception 'IDs atuais invalidos' using errcode='22023'; end if;
   max_item:=greatest(max_item,(it->>'id')::numeric);
  end loop;
 end loop;
 foreach k in array array['nextQuote','nextItem'] loop
  if p_current ? k and (jsonb_typeof(p_current->k) is distinct from 'number' or (p_current->>k) !~ '^[1-9][0-9]{0,14}$') then raise exception 'Contador invalido' using errcode='22023'; end if;
  counter:=greatest(coalesce((p_current->>k)::numeric,1),case when k='nextQuote' then greatest(max_quote,p_id::numeric)+1 else max_item+1 end);
  p_current:=jsonb_set(p_current,array[k],to_jsonb(counter),true);
 end loop;
 return jsonb_set(p_current,'{quotes}',(p_current->'quotes')||jsonb_build_array(q),true);
end $fn$;
revoke all on function private.cpvidros_v53_quote_candidate(jsonb,jsonb,text) from public,anon;
grant execute on function private.cpvidros_v53_quote_candidate(jsonb,jsonb,text) to authenticated;
create or replace function private.cpvidros_v53_selective_candidate(p_current jsonb,p_archive jsonb,p_module text,p_id text)
returns jsonb language plpgsql immutable security invoker set search_path to '' as $fn$
declare a jsonb; b jsonb; r jsonb; n integer; counter numeric; max_id numeric; key_norm text; phone_norm text; k text;
begin
 if p_module='quotes' then return private.cpvidros_v53_quote_candidate(p_current,p_archive,p_id); end if;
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
