-- RASCUNHO V5.3.1 - NAO EXECUTAR EM PRODUCAO.
-- Proposta de primeira barreira, testada como expressao SELECT no arquivo
-- database/v531_write_guard_prototype_test.sql.
-- A instalacao do trigger e a integracao com o aplicativo nao foram testadas.
-- Limite: preserva estrutura e contadores, mas nao identifica toda sobrescrita
-- de valores nem distingue restauracao integral de edicao normal.
-- Validar em PostgreSQL isolado, incluindo backup/recuperacao, antes de promover.
begin;
create or replace function private.cpvidros_v531_guard_write()
returns trigger language plpgsql security invoker set search_path to '' as $fn$
declare a jsonb := old.payload; b jsonb := new.payload; allowed boolean;
begin
 select (case
 when jsonb_typeof(a) is distinct from 'object' or jsonb_typeof(b) is distinct from 'object' then false
 when jsonb_typeof(b->'quotes') is distinct from 'array' or jsonb_typeof(b->'cash') is distinct from 'array' then false
 when exists(select 1 from jsonb_each(a) e(k,v) where jsonb_typeof(v)='array' and jsonb_typeof(b->k) is distinct from 'array') then false
 when exists(select 1 from unnest(array['nextQuote','nextItem','nextCash','nextProduct','nextProject']) t(k)
 where case
   when not (a ? k) and not (b ? k) then false
   when not (b ? k) then true
   when jsonb_typeof(b->k) is distinct from 'number' or (b->>k) !~ '^[1-9][0-9]{0,15}$' then true
   when (b->>k)::numeric>9007199254740991 then true
   when not (a ? k) then false
   when jsonb_typeof(a->k) is distinct from 'number' or (a->>k) !~ '^[1-9][0-9]{0,15}$' then true
   else (b->>k)::numeric < (a->>k)::numeric end) then false
 else true end) into allowed;
 if allowed is distinct from true then
   raise exception 'Protecao V5.3.1: estrutura ou contador de gravacao invalido' using errcode='22023';
 end if;
 return new;
end;
$fn$;
revoke all on function private.cpvidros_v531_guard_write() from public,anon,authenticated;
create trigger cpvidros_v531_guard_write before update of payload
 on public.cpvidros_app_state for each row
 when (old.payload is distinct from new.payload)
 execute function private.cpvidros_v531_guard_write();
-- Deliberadamente desfaz tudo mesmo em uma execucao acidental.
rollback;
