\set ON_ERROR_STOP on
-- Apenas fixtures. O contrato e produzido pelo JS RC7 real.
select set_config('cpvidros.lab_mode','v54-synthetic',false);
select set_config('cpvidros.test.contract',:'contract',false);
do $$
declare
 org uuid:='00000000-0000-4000-8000-000000000001';
 req uuid:='00000000-0000-4000-8000-000000000090';
 rev timestamptz; c jsonb:=current_setting('cpvidros.test.contract')::jsonb; r jsonb;
begin
 select updated_at into rev from public.cpvidros_app_state where organization_id=org;
 if has_function_privilege('anon','private.cpvidros_v54_lab_register_review(uuid,uuid,timestamptz,jsonb)','EXECUTE')
 or not has_function_privilege('authenticated','private.cpvidros_v54_lab_register_review(uuid,uuid,timestamptz,jsonb)','EXECUTE')
 or has_table_privilege('authenticated','private.cpvidros_v54_lab_review','SELECT,INSERT,UPDATE,DELETE')
 then raise exception 'Privilegios incorretos'; end if;
 raise notice 'OK privilegios';
 perform set_config('request.jwt.claim.sub','',true);
 begin perform private.cpvidros_v54_lab_register_review(org,req,rev,c); raise exception 'Anonimo aceito'; exception when sqlstate '42501' then null; end;
 raise notice 'OK anonimo negado';
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000003',true);
 begin perform private.cpvidros_v54_lab_register_review(org,req,rev,c); raise exception 'Funcionario aceito'; exception when sqlstate '42501' then null; end;
 raise notice 'OK funcionario negado';
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000052',true);
 begin perform private.cpvidros_v54_lab_register_review(org,req,rev,c); raise exception 'Outra organizacao aceita'; exception when sqlstate '42501' then null; end;
 raise notice 'OK outra organizacao negada';
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',true);
 begin perform private.cpvidros_v54_lab_register_review(org,req,rev-interval '1 second',c); raise exception 'Revisao antiga aceita'; exception when sqlstate '40001' then null; end;
 raise notice 'OK revisao antiga negada';
 begin perform private.cpvidros_v54_lab_register_review(org,req,rev,c||'{"productionWrite":true}'); raise exception 'Escrita aceita'; exception when sqlstate '22023' then null; end;
 raise notice 'OK escrita comercial negada';
 begin perform private.cpvidros_v54_lab_register_review(org,req,rev,c||'{"physicalApproval":true}'); raise exception 'Fabricacao aceita'; exception when sqlstate '22023' then null; end;
 raise notice 'OK fabricacao negada';
 begin perform private.cpvidros_v54_lab_register_review(org,req,rev,c||'{"automaticSend":true}'); raise exception 'Envio aceito'; exception when sqlstate '22023' then null; end;
 raise notice 'OK envio negado';
 begin perform private.cpvidros_v54_lab_register_review(org,req,rev,c||'{"payload":{}}'); raise exception 'Payload extra aceito'; exception when sqlstate '22023' then null; end;
 raise notice 'OK campo extra negado';
 begin perform private.cpvidros_v54_lab_register_review(org,req,rev,c-'checks'); raise exception 'Checklist ausente aceito'; exception when sqlstate '22023' then null; end;
 raise notice 'OK checklist ausente negado';
 begin perform private.cpvidros_v54_lab_register_review(org,req,rev,c||'{"checks":["cut"]}'); raise exception 'Checklist parcial aceito'; exception when sqlstate '22023' then null; end;
 raise notice 'OK checklist parcial negado';
 begin perform private.cpvidros_v54_lab_register_review(org,req,rev,c); raise exception using errcode='Z0001',message='Rollback proposital'; exception when sqlstate 'Z0001' then null; end;
 if exists(select 1 from private.cpvidros_v54_lab_review where review_id=req) then raise exception 'Rollback incompleto'; end if;
 raise notice 'OK rollback';
 r:=private.cpvidros_v54_lab_register_review(org,req,rev,c);
 if r->'replay'<>'false'::jsonb or r->'productionWrite'<>'false'::jsonb then raise exception 'Registro incorreto'; end if;
 raise notice 'OK contrato real RC7 aceito';
 r:=private.cpvidros_v54_lab_register_review(org,req,rev,c);
 if r->'replay'<>'true'::jsonb then raise exception 'Replay incorreto'; end if;
 raise notice 'OK replay';
 begin perform private.cpvidros_v54_lab_register_review(org,req,rev,c||'{"fingerprint":"RC7-00000000"}'); raise exception 'Colisao aceita'; exception when sqlstate '22023' then null; end;
 raise notice 'OK colisao negada';
end $$;
