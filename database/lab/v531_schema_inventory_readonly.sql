-- CONSULTA DE METADADOS, SOMENTE LEITURA. Nao executa funcoes do aplicativo,
-- nao le payload, clientes, orcamentos, senhas, tokens nem linhas comerciais.
-- Revisar em separado antes de usar em qualquer projeto.
begin read only;
select jsonb_build_object(
 'tables',(select coalesce(jsonb_agg(jsonb_build_object('schema',n.nspname,'table',c.relname,'rls',c.relrowsecurity,'force_rls',c.relforcerowsecurity) order by n.nspname,c.relname),'[]') from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname in ('public','private') and c.relname like 'cpvidros%' and c.relkind in ('r','p')),
 'columns',(select coalesce(jsonb_agg(to_jsonb(x) order by table_schema,table_name,ordinal_position),'[]') from (select table_schema,table_name,column_name,ordinal_position,data_type,is_nullable from information_schema.columns where table_schema in ('public','private') and table_name like 'cpvidros%') x),
 'policies',(select coalesce(jsonb_agg(to_jsonb(p) order by schemaname,tablename,policyname),'[]') from pg_policies p where schemaname in ('public','private') and tablename like 'cpvidros%'),
 'grants',(select coalesce(jsonb_agg(to_jsonb(g) order by table_schema,table_name,grantee,privilege_type),'[]') from (select table_schema,table_name,grantee,privilege_type from information_schema.table_privileges where table_schema in ('public','private') and table_name like 'cpvidros%' and grantee in ('anon','authenticated','PUBLIC')) g),
 'column_grants',(select coalesce(jsonb_agg(to_jsonb(g) order by table_schema,table_name,column_name,grantee,privilege_type),'[]') from (select table_schema,table_name,column_name,grantee,privilege_type from information_schema.column_privileges where table_schema in ('public','private') and table_name like 'cpvidros%' and grantee in ('anon','authenticated','PUBLIC')) g),
 'realtime',(select coalesce(jsonb_agg(to_jsonb(p) order by schemaname,tablename),'[]') from pg_publication_tables p where pubname='supabase_realtime' and tablename like 'cpvidros%'),
 'rpc',(select coalesce(jsonb_agg(jsonb_build_object('schema',n.nspname,'name',p.proname,'args',pg_get_function_identity_arguments(p.oid),'security_definer',p.prosecdef,'anon_execute',has_function_privilege('anon',p.oid,'EXECUTE'),'authenticated_execute',has_function_privilege('authenticated',p.oid,'EXECUTE')) order by n.nspname,p.proname),'[]') from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname in ('public','private') and p.proname like 'cpvidros%')
) as schema_inventory;
rollback;
