-- LABORATORIO DESCARTAVEL. Nunca executar no SQL Editor comercial.
\set ON_ERROR_STOP on
begin;
do $$ begin
 if current_database()<>'cpvidros_v531_lab' or current_user<>'postgres'
 or current_setting('cpvidros.lab_mode',true) is distinct from 'v54-synthetic'
 or inet_server_addr() is not null then raise exception 'Somente laboratorio local'; end if;
end $$;
alter table private.cpvidros_v54_lab_review add column actor_id uuid not null, add column contract_hash bytea not null check(octet_length(contract_hash)=32);
create function private.cpvidros_v54_lab_register_review(p_org uuid,p_request uuid,p_revision timestamptz,p_contract jsonb)
returns jsonb language plpgsql security definer set search_path to '' as $fn$
declare
 actor uuid:=auth.uid(); member_role text; current_revision timestamptz;
 prior private.cpvidros_v54_lab_review%rowtype; h bytea;
begin
 if current_database()<>'cpvidros_v531_lab' or inet_server_addr() is not null
 or current_setting('cpvidros.lab_mode',true) is distinct from 'v54-synthetic'
 then raise exception 'Somente laboratorio local' using errcode='42501'; end if;
 if actor is null or p_org is null then raise exception 'Acesso negado' using errcode='42501'; end if;
 select role into member_role from public.cpvidros_members where organization_id=p_org and user_id=actor for share;
 if member_role is null or member_role not in ('owner','admin') then raise exception 'Acesso negado' using errcode='42501'; end if;
 if p_request is null or p_revision is null or jsonb_typeof(p_contract) is distinct from 'object' or octet_length(p_contract::text)>4096
 then raise exception 'Contrato invalido' using errcode='22023'; end if;
 if (p_contract - array['schema','candidate','mode','status','variant','fingerprint','checks','physicalApproval','productionWrite','automaticSend','authentication','note']) <> '{}'::jsonb
 or p_contract->>'schema' is distinct from 'cpvidros.operational-review.v1'
 or p_contract->>'candidate' is distinct from 'V5.4 RC7'
 or p_contract->>'mode' is distinct from 'laboratorio-offline'
 or p_contract->>'status' is distinct from 'revisao-digital-declarada'
 or p_contract->>'authentication' is distinct from 'nao-realizada'
 or p_contract->>'note' is distinct from 'Identificador de comparação não criptográfico; não é assinatura nem autorização.'
 or coalesce(p_contract->>'variant','') not in ('SUP PCR 200','SUP PCR 200A','SUP PGR 100','SUP PGR 200')
 or jsonb_typeof(p_contract->'fingerprint') is distinct from 'string'
 or coalesce(p_contract->>'fingerprint','') !~ '^RC7-[0-9A-F]{8}$'
 or p_contract->'checks' is distinct from '["cut","stock","glass","pdf","message","limits"]'::jsonb
 or p_contract->'physicalApproval' is distinct from 'false'::jsonb
 or p_contract->'productionWrite' is distinct from 'false'::jsonb
 or p_contract->'automaticSend' is distinct from 'false'::jsonb
 then raise exception 'Contrato invalido ou fora do escopo' using errcode='22023'; end if;
 h:=sha256(convert_to(jsonb_build_object('revision',extract(epoch from p_revision),'contract',p_contract)::text,'UTF8'));
 -- Serializa revisoes da mesma organizacao; nao altera payload nem updated_at.
 select updated_at into current_revision from public.cpvidros_app_state where organization_id=p_org for update;
 if not found then raise exception 'Estado ausente' using errcode='22023'; end if;
 select * into prior from private.cpvidros_v54_lab_review where organization_id=p_org and review_id=p_request;
 if found then
   if prior.actor_id<>actor or prior.contract_hash<>h then raise exception 'Colisao de pedido' using errcode='22023'; end if;
   return jsonb_build_object('replay',true,'request_id',p_request,'source_revision',prior.source_revision,'stale',current_revision<>prior.source_revision,'physicalApproval',false,'productionWrite',false,'automaticSend',false);
 end if;
 if p_revision<>current_revision then raise exception 'Revisao desatualizada' using errcode='40001'; end if;
 insert into private.cpvidros_v54_lab_review(organization_id,review_id,source_revision,fingerprint,status,actor_id,contract_hash)
 values(p_org,p_request,p_revision,p_contract->>'fingerprint','digital-review-only',actor,h);
 return jsonb_build_object('replay',false,'request_id',p_request,'source_revision',p_revision,'stale',false,'physicalApproval',false,'productionWrite',false,'automaticSend',false);
end;
$fn$;
revoke all on function private.cpvidros_v54_lab_register_review(uuid,uuid,timestamptz,jsonb) from public,anon,authenticated;
-- Apenas role local simulada; nunca publicar como RPC comercial.
grant execute on function private.cpvidros_v54_lab_register_review(uuid,uuid,timestamptz,jsonb) to authenticated;
commit;
