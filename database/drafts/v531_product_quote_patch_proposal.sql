-- PROPOSTA NAO INSTALADA. Funcao pura, sem gravacao.
-- Integrar com autorizacao e revisao real (timestamp), bloqueio de linha,
-- atualizacao atomica, updatedAt do orcamento pelo servidor e auditoria.
-- Preco de catalogo nao altera itens dos orcamentos existentes.
-- Somente titulo/notas de rascunhos sem vinculos conhecidos; verificar
-- todos os demais tipos de vinculo antes de habilitar.
-- Nao substitui o fluxo PATCH atual ate migracao e homologacao completas.
begin;
create or replace function private.cpvidros_v531_product_quote_patch_candidate(
 p_current jsonb,p_module text,p_id text,p_expected jsonb,p_patch jsonb,
 p_revision bigint,p_expected_revision bigint
) returns jsonb language sql immutable security invoker set search_path to '' as $fn$
with matched as (
 select value as record, ordinality as pos
 from jsonb_array_elements(case when jsonb_typeof(p_current->p_module)='array' then p_current->p_module else '[]'::jsonb end) with ordinality
 where value->>'id'=p_id
), chosen as (select count(*) n,min(pos) pos,jsonb_agg(record)->0 record from matched),
validated as (
 select pos,record,case when
 jsonb_typeof(p_current)='object' and p_module in ('products','quotes')
 and p_id ~ '^[1-9][0-9]{0,13}$'
 and p_revision is not null and p_expected_revision is not null and p_revision=p_expected_revision
 and n=1 and jsonb_typeof(record)='object' and jsonb_typeof(record->'id')='number'
 and jsonb_typeof(p_expected)='object' and record=p_expected
 and jsonb_typeof(p_patch)='object' and p_patch<>'{}'::jsonb
 and record||p_patch<>record
 and case when p_module='products' then
   p_patch ? 'priceCents' and p_patch-'priceCents'='{}'::jsonb
   and jsonb_typeof(p_patch->'priceCents')='number'
   and (p_patch->>'priceCents') ~ '^[0-9]{1,12}$'
   and record->>'priceMode' in ('unit','m2')
   and jsonb_typeof(record->'priceCents')='number'
 else
   record->>'status'='rascunho' and record->'serviceDone'='false'::jsonb
   and record->'remainderPaid'='null'::jsonb
   and (not record ? 'approvedAt' or record->'approvedAt'='null'::jsonb)
   and jsonb_typeof(record->'title')='string' and jsonb_typeof(record->'notes')='string'
   and not exists(select 1 from jsonb_each(case when jsonb_typeof(p_patch)='object' then p_patch else '{}'::jsonb end) e(k,v)
     where k not in ('title','notes') or jsonb_typeof(v) is distinct from 'string' or length(v#>>'{}')>2000)
   and not exists(select 1 from jsonb_path_query(p_current-'quotes','$.**.quoteId') x where x#>>'{}'=p_id)
   and not exists(select 1 from jsonb_path_query(p_current-'quotes','$.**.quote.id') x where x#>>'{}'=p_id)
   and not exists(select 1 from jsonb_path_query(p_current-'quotes','$.**.quote') x where x#>>'{}'=p_id)
 end then true else false end allowed from chosen
)
select case when allowed then jsonb_set(p_current,array[p_module,(pos-1)::text],record||p_patch,false) else null end from validated;
$fn$;
revoke all on function private.cpvidros_v531_product_quote_patch_candidate(jsonb,text,text,jsonb,jsonb,bigint,bigint) from public,anon,authenticated;
rollback;
