-- Teste de decisao da central; somente dados sinteticos e SELECT.
with cases(label,p_role,p_operation,p_request,p_actor,p_org,p_seen,p_seen_actor,p_seen_hash,p_hash,p_revision,p_expected_revision,expected) as (
values
('proprietario','owner','client','req','u','org',false,null,null,'a',10,10,'apply'),
('administrador','admin','product','req','u','org',false,null,null,'a',10,10,'apply'),
('funcionario','employee','quote','req','u','org',false,null,null,'a',10,10,'denied'),
('sem vinculo',null,'stock','req','u','org',false,null,null,'a',10,10,'denied'),
('operacao desconhecida','owner','restore','req','u','org',false,null,null,'a',10,10,'invalid'),
('requisicao ausente','owner','client',null,'u','org',false,null,null,'a',10,10,'invalid'),
('ator ausente','owner','client','req',null,'org',false,null,null,'a',10,10,'invalid'),
('empresa ausente','owner','client','req','u',null,false,null,null,'a',10,10,'invalid'),
('revisao antiga','owner','quote','req','u','org',false,null,null,'a',11,10,'conflict'),
('revisao futura','owner','stock','req','u','org',false,null,null,'a',10,11,'conflict'),
('revisao ausente','owner','settle','req','u','org',false,null,null,'a',10,null,'conflict'),
('repeticao identica','owner','settle','req','u','org',true,'u','a','a',11,10,'replay'),
('repeticao outro ator','owner','settle','req','u','org',true,'v','a','a',11,10,'collision'),
('repeticao outro conteudo','owner','stock','req','u','org',true,'u','b','a',11,10,'collision'),
('repeticao sem permissao','employee','stock','req','u','org',true,'u','a','a',11,10,'denied'),
('segunda operacao apos sincronizar','owner','stock','req2','u','org',false,null,null,'b',11,11,'apply'),
('registro idempotente incompleto','owner','client','req','u','org',true,null,null,'a',10,10,'collision')
), result as (select label,expected,(case
 when p_role is null or p_role not in ('owner','admin') then 'denied'
 when p_operation is null or p_operation not in ('client','product','quote','stock','settle') or p_request is null or p_actor is null or p_org is null then 'invalid'
 when p_seen then case when p_seen_actor=p_actor and p_seen_hash=p_hash then 'replay' else 'collision' end
 when p_revision is null or p_expected_revision is null or p_revision<>p_expected_revision then 'conflict'
 else 'apply' end) actual from cases)
select label,expected,actual,expected=actual passed from result order by label;
