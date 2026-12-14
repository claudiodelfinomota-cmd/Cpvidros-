\set ON_ERROR_STOP on
-- Testes adicionais: todas as alteracoes de fixtures revertidas nesta transacao.
begin;
select set_config('cpvidros.lab_mode','v54-synthetic',true);
select set_config('cpvidros.test.contract',:'contract',true);
do $$
declare
 org uuid:='00000000-0000-4000-8000-000000000001';
 other_org uuid:='00000000-0000-4000-8000-000000000041';
 owner_id uuid:='00000000-0000-4000-8000-000000000002';
 admin_id uuid:='00000000-0000-4000-8000-000000000043';
 req uuid:='00000000-0000-4000-8000-000000000090';
 new_req uuid:='00000000-0000-4000-8000-000000000092';
 rev timestamptz; new_rev timestamptz; other_rev timestamptz;
 c jsonb:=current_setting('cpvidros.test.contract')::jsonb; r jsonb;
 p jsonb;
begin
 select updated_at into rev from public.cpvidros_app_state where organization_id=org;
 select updated_at into other_rev from public.cpvidros_app_state where organization_id=other_org;
 perform set_config('request.jwt.claim.sub',owner_id::text,true);
 perform set_config('cpvidros.lab_mode','',true);
 begin perform private.cpvidros_v54_lab_register_review(org,new_req,rev,c); raise exception 'Sem marcador aceito'; exception when sqlstate '42501' then null; end;
 perform set_config('cpvidros.lab_mode','v54-synthetic',true);
 raise notice 'EXTRA OK guarda de execucao sem marcador';
 begin perform private.cpvidros_v54_lab_register_review(org,new_req,rev,c||'{"physicalApproval":"false"}'); raise exception 'Booleano textual aceito'; exception when sqlstate '22023' then null; end;
 raise notice 'EXTRA OK booleano textual rejeitado';
 begin perform private.cpvidros_v54_lab_register_review(org,new_req,rev,c||'{"variant":"SUP DESCONHECIDA"}'); raise exception 'Variante invalida aceita'; exception when sqlstate '22023' then null; end;
 raise notice 'EXTRA OK variante desconhecida rejeitada';
 begin perform private.cpvidros_v54_lab_register_review(org,new_req,rev,c||'{"fingerprint":"RC7-123"}'); raise exception 'Fingerprint invalido aceito'; exception when sqlstate '22023' then null; end;
 raise notice 'EXTRA OK fingerprint invalido rejeitado';
 begin perform private.cpvidros_v54_lab_register_review(org,new_req,rev,c||jsonb_build_object('note',repeat('x',5000))); raise exception 'Contrato grande aceito'; exception when sqlstate '22023' then null; end;
 raise notice 'EXTRA OK limite de tamanho';
 perform set_config('request.jwt.claim.sub',admin_id::text,true);
 r:=private.cpvidros_v54_lab_register_review(other_org,req,other_rev,c);
 if r->'replay' is distinct from 'false'::jsonb then raise exception 'Organizacao independente incorreta'; end if;
 if (select count(*) from private.cpvidros_v54_lab_review where review_id=req)<>2 then raise exception 'Chave nao isolada'; end if;
 raise notice 'EXTRA OK administrador em outra empresa com mesmo id';
 update public.cpvidros_members set role='employee' where organization_id=other_org and user_id=admin_id;
 begin perform private.cpvidros_v54_lab_register_review(other_org,req,other_rev,c); raise exception 'Replay apos revogacao aceito'; exception when sqlstate '42501' then null; end;
 raise notice 'EXTRA OK revogacao impede replay';
 perform set_config('request.jwt.claim.sub',owner_id::text,true);
 -- Alteracao legitima do sistema legado, apenas na fixture e na transacao.
 update public.cpvidros_app_state set payload=jsonb_set(payload,'{futureUnknown,retain}','false'::jsonb) where organization_id=org returning updated_at,payload into new_rev,p;
 if new_rev<=rev then raise exception 'Revisao nao avancou'; end if;
 raise notice 'EXTRA OK cliente legado altera revisao';
 r:=private.cpvidros_v54_lab_register_review(org,req,rev,c);
 if r->'replay' is distinct from 'true'::jsonb or r->'stale' is distinct from 'true'::jsonb then raise exception 'Replay nao marcado obsoleto'; end if;
 raise notice 'EXTRA OK replay obsoleto sinalizado';
 begin perform private.cpvidros_v54_lab_register_review(org,new_req,rev,c); raise exception 'Nova revisao obsoleta aceita'; exception when sqlstate '40001' then null; end;
 raise notice 'EXTRA OK nova solicitacao obsoleta rejeitada';
 r:=private.cpvidros_v54_lab_register_review(org,new_req,new_rev,c);
 if r->'replay' is distinct from 'false'::jsonb or r->'stale' is distinct from 'false'::jsonb then raise exception 'Revisao atual nao aceita'; end if;
 if (select payload from public.cpvidros_app_state where organization_id=org) is distinct from p then raise exception 'Ponte sobrescreveu mudanca legitima'; end if;
 raise notice 'EXTRA OK revisao atual preserva mudanca legitima';
end $$;
-- Teste real de privilegios da role (auth.uid continua simulado).
set local role authenticated;
do $$ begin
 begin perform 1 from private.cpvidros_v54_lab_review; raise exception 'Leitura direta aceita'; exception when sqlstate '42501' then null; end;
 raise notice 'EXTRA OK leitura direta negada';
 begin update private.cpvidros_v54_lab_review set status='digital-review-only'; raise exception 'Atualizacao direta aceita'; exception when sqlstate '42501' then null; end;
 raise notice 'EXTRA OK atualizacao direta negada';
end $$;
reset role;
rollback;
