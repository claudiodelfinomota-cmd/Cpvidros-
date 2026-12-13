-- BANCO DESCARTAVEL LOCAL. Nunca executar no Supabase comercial.
\set ON_ERROR_STOP on
do $$ begin
 if current_database()<>'cpvidros_v531_lab' then raise exception 'Banco de laboratorio incorreto'; end if;
end $$;
create schema private;
create schema auth;
create role anon nologin;
create role authenticated nologin;
create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
create table public.cpvidros_members(organization_id uuid not null,user_id uuid not null,role text not null,primary key(organization_id,user_id));
create table public.cpvidros_app_state(organization_id uuid primary key,payload jsonb not null,updated_at timestamptz not null,updated_by uuid);
insert into public.cpvidros_members values
 ('00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000002','owner'),
 ('00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000003','employee');
insert into public.cpvidros_app_state values
 ('00000000-0000-4000-8000-000000000001',
 '{"clients":[{"id":"c1","note":"antiga","email":"","address":""}],"products":[{"id":1,"priceCents":100,"priceMode":"unit"}],"quotes":[{"id":1,"status":"rascunho","serviceDone":false,"remainderPaid":null,"title":"Demo","notes":"","updatedAt":1}],"stockItems":[{"id":"s1","unit":"barra","balance":2000}],"stockMoves":[],"finEntries":[{"id":"f1","kind":"receber","amount":15000,"cashId":null,"desc":"Parcela"}],"cash":[],"nextCash":1}',
 '2026-01-01T00:00:00Z',null);
