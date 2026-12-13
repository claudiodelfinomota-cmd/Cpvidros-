-- PROPOSTA, NAO INSTALADA. Funcao pura: nao grava registros nem eleva privilegios.
-- null significa rejeicao. Deve ser chamada por uma operacao autorizada
-- que leia o registro e a revisao reais sob bloqueio, valide a empresa,
-- aplique a alteracao e atualize a revisao atomicamente.
-- Nao usar revisoes fornecidas pelo cliente como revisao real.
-- Antes de publicar: migrar demais gravacoes e remover PATCH direto do payload.
begin;
create or replace function private.cpvidros_v531_client_patch_candidate(
 p_current jsonb,p_id text,p_expected jsonb,p_patch jsonb,
 p_revision bigint,p_expected_revision bigint
) returns jsonb language sql immutable security invoker set search_path to '' as $fn$
with matched as (
 select value as record, ordinality as pos
 from jsonb_array_elements(case when jsonb_typeof(p_current->'clients')='array' then p_current->'clients' else '[]'::jsonb end) with ordinality
 where value->>'id'=p_id
), chosen as (select count(*) n, min(pos) pos, jsonb_agg(record)->0 as record from matched),
validated as (
 select pos,record, case when
 jsonb_typeof(p_current)='object' and jsonb_typeof(p_current->'clients')='array'
 and p_id is not null and length(btrim(p_id)) between 1 and 200
 and p_revision is not null and p_expected_revision is not null and p_revision=p_expected_revision
 and n=1 and jsonb_typeof(record)='object' and jsonb_typeof(record->'id')='string'
 and jsonb_typeof(p_expected)='object' and record=p_expected
 and jsonb_typeof(p_patch)='object' and p_patch<>'{}'::jsonb
 and not exists(select 1 from jsonb_each(case when jsonb_typeof(p_patch)='object' then p_patch else '{}'::jsonb end) as e(k,v)
 where k not in ('note','email','address') or jsonb_typeof(v) is distinct from 'string' or length(v#>>'{}')>2000)
 and record||p_patch<>record then true else false end as allowed
 from chosen
)
select case when allowed then jsonb_set(p_current,array['clients',(pos-1)::text],record||p_patch,false) else null end from validated;
$fn$;
revoke all on function private.cpvidros_v531_client_patch_candidate(jsonb,text,jsonb,jsonb,bigint,bigint) from public,anon,authenticated;
-- Rascunho deliberadamente revertido.
rollback;
