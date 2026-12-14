-- CPVIDROS V5.4 — PROPOSTA DE MIGRACAO EXCLUSIVA DO LABORATORIO.
-- Nao executar em Supabase/SQL Editor de producao.
\set ON_ERROR_STOP on
begin;
do $$ begin
 if current_database() <> 'cpvidros_v531_lab' or current_user <> 'postgres'
 or current_setting('cpvidros.lab_mode',true) is distinct from 'v54-synthetic'
 or inet_server_addr() is not null then raise exception 'Somente banco descartavel local'; end if;
end $$;
-- Estrutura auxiliar, sem alterar o payload, revisao, clientes, estoque ou orcamentos.
create table private.cpvidros_v54_lab_review (
 organization_id uuid not null references public.cpvidros_app_state(organization_id),
 review_id uuid not null,
 source_revision timestamptz not null,
 fingerprint text not null check (fingerprint ~ '^RC7-[0-9A-F]{8}$'),
 status text not null check (status='digital-review-only'),
 physical_approval boolean not null default false check (not physical_approval),
 production_write boolean not null default false check (not production_write),
 primary key(organization_id,review_id)
);
alter table private.cpvidros_v54_lab_review enable row level security;
revoke all on private.cpvidros_v54_lab_review from public,anon,authenticated;
commit;
