-- Reversao EXCLUSIVA do laboratorio. Nao remove nenhuma tabela legada.
\set ON_ERROR_STOP on
begin;
do $$ begin
 if current_database() <> 'cpvidros_v531_lab' or current_user <> 'postgres'
 or current_setting('cpvidros.lab_mode',true) is distinct from 'v54-synthetic'
 or inet_server_addr() is not null then raise exception 'Somente banco descartavel local'; end if;
end $$;
drop table private.cpvidros_v54_lab_review;
commit;
