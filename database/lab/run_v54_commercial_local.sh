#!/usr/bin/env bash
# Nenhuma credencial, URL, volume externo ou conexao de producao.
set -euo pipefail
[[ $# -eq 0 ]] || { echo "Sem argumentos."; exit 2; }
cd "$(dirname "$0")/../.."
unset DOCKER_HOST DOCKER_CONTEXT
endpoint=$(docker context inspect "$(docker context show)" --format '{{.Endpoints.docker.Host}}')
case "$endpoint" in unix://*) ;; *) echo "Docker remoto proibido."; exit 2;; esac
name="cpvidros-v54-commercial-lab-$$"
tmp=$(mktemp -d)
cleanup(){ docker rm -f "$name" >/dev/null 2>&1 || true; rm -rf "$tmp"; }
trap cleanup EXIT
docker run --rm -d --name "$name" --network none -e POSTGRES_HOST_AUTH_METHOD=trust -e POSTGRES_DB=cpvidros_v531_lab postgres:17 >/dev/null
for i in $(seq 1 60); do
 if docker exec "$name" pg_isready -U postgres -d cpvidros_v531_lab >/dev/null 2>&1; then break; fi
 sleep 1
done
db=cpvidros_v531_lab
ps(){ docker exec -i "$name" psql -X -v ON_ERROR_STOP=1 -U postgres -d "$db" "$@"; }
sql(){ ps -qAtc "$1"; }
count=0
check(){ if [[ "$2" != t ]]; then echo "FALHA: $1 ($2)"; exit 1; fi; count=$((count+1)); echo "OK $count - $1"; }
equal(){ if [[ "$1" == "$2" ]]; then echo t; else echo f; fi; }
lab_sql(){ { echo "set cpvidros.lab_mode='v54-synthetic';"; cat "$1"; } | ps; }
ps < database/lab/v531_fixture.sql
ps < database/lab/v53_recovery_fixture.sql
ps < database/lab/v54_commercial_fixture.sql
# Inclui as protecoes reais do ramo, sobre as fixtures ficticias.
sed 's/^rollback;$/commit;/' database/drafts/v531_write_dispatch_proposal.sql | ps
ps < database/v53_recovery_guard.sql
ps < database/v53_critical_backups.sql
ps < database/v53_selective_recovery.sql
ps < database/v53_quote_recovery.sql
ps < database/v53_legacy_recovery_compat.sql

# O mesmo contrato produzido pela candidata RC7, sem dados comerciais.
node <<'JS' > "$tmp/contract.json"
const fs=require('node:fs');
const src=fs.readFileSync('CPVIDROS_V54_RC7_OFFLINE.html','utf8');
const js=src.slice(src.indexOf('<script>')+8,src.lastIndexOf('</script>')).split('const el=id=>')[0];
const result=new Function(js+'\nconst d=rc5Fixture(), b=rc7Snapshot(d); return rc7Envelope(d,b,{reviewer:"DEMO",checks:Object.fromEntries(rc7ReviewFields().map(([k])=>[k,true]))});')();
if(!result.ok || result.release || result.send || result.write) throw Error('Contrato RC7 invalido');
console.log(JSON.stringify(result.contract));
JS
if [[ "${CPVIDROS_FINAL_E2E:-}" == 1 ]]; then
 # Compara ambos os contratos da interface com o contrato gerado independentemente.
 node - "$tmp/contract.json" <<'JS'
const fs=require('node:fs'),assert=require('node:assert/strict');
const read=p=>JSON.parse(fs.readFileSync(p,'utf8'));
const reference=read(process.argv[2]),desktop=read('browser-results/rc7-contract-desktop.json'),mobile=read('browser-results/rc7-contract-celular.json');
assert.deepEqual(desktop,reference);assert.deepEqual(mobile,reference);
assert.equal(desktop.productionWrite,false);assert.equal(desktop.physicalApproval,false);assert.equal(desktop.automaticSend,false);
console.log('E2E: contratos do navegador desktop e celular identicos ao contrato de referencia.');
JS
 cp browser-results/rc7-contract-desktop.json "$tmp/contract.json"
 check "contrato real Chromium selecionado para integracao SQL" t
fi
contract=$(cat "$tmp/contract.json")
digest(){ sql "select encode(sha256(convert_to(jsonb_build_object('states',(select jsonb_agg(to_jsonb(s) order by organization_id) from public.cpvidros_app_state s),'members',(select jsonb_agg(to_jsonb(m) order by organization_id,user_id) from public.cpvidros_members m),'policies',(select jsonb_agg(to_jsonb(p) order by schemaname,tablename,policyname) from pg_policies p where tablename in ('cpvidros_app_state','cpvidros_members')))::text,'UTF8')),'hex')"; }
before=$(digest)
check "estrutura ficticia com 26 modulos auditados e chave futura" "$(sql "select jsonb_typeof(payload)='object' and (select count(*) from jsonb_object_keys(payload))=27 and jsonb_array_length(payload->'quotes')=4 and jsonb_array_length(payload->'products')=3 and jsonb_array_length(payload->'temperaOrders')=1 from public.cpvidros_app_state where organization_id='00000000-0000-4000-8000-000000000001'")"
lab_sql database/lab/v54_migration.sql
lab_sql database/lab/v54_commercial_bridge.sql
# Testes SQL de rejeicao e replay; assertivas abortam caso falhem.
ps -v contract="$contract" < database/lab/v54_commercial_test.sql > "$tmp/tests.log" 2>&1 || { cat "$tmp/tests.log"; exit 1; }
cat "$tmp/tests.log"
n=$(grep -c 'NOTICE:  OK ' "$tmp/tests.log")
check "15 verificacoes de contrato e autorizacao" "$(equal "$n" 15)"
check "integridade comercial apos registro e rejeicoes" "$(equal "$before" "$(digest)")"
rev=$(sql "select updated_at from public.cpvidros_app_state where organization_id='00000000-0000-4000-8000-000000000001'")
# Role authenticated real do PostgreSQL e auth.uid simulado pela fixture.
call(){
 ps -qAt -v contract="$contract" -v revision="$rev" <<'SQL'
begin;
set local role authenticated;
set local cpvidros.lab_mode='v54-synthetic';
set local request.jwt.claim.sub='00000000-0000-4000-8000-000000000002';
select private.cpvidros_v54_lab_register_review('00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000091',:'revision'::timestamptz,:'contract'::jsonb);
select pg_sleep(0.2);
commit;
SQL
}
call > "$tmp/a" 2>&1 & a=$!
call > "$tmp/b" 2>&1 & b=$!
wait "$a"; wait "$b"
cat "$tmp/a" "$tmp/b"
check "concorrencia: uma inclusao e um replay" "$(if [[ $(grep -h -c '"replay": false' "$tmp/a" "$tmp/b" | awk '{s+=$1}END{print s}') == 1 && $(grep -h -c '"replay": true' "$tmp/a" "$tmp/b" | awk '{s+=$1}END{print s}') == 1 ]]; then echo t; else echo f; fi)"
check "registro auxiliar sem duplicacao" "$(sql "select count(*)=2 and bool_and(not physical_approval and not production_write) from private.cpvidros_v54_lab_review")"
check "estado comercial integral permanece identico" "$(equal "$before" "$(digest)")"
# Testes de coexistencia com cliente legado e revogacao.
ps -v contract="$contract" < database/lab/v54_commercial_extended.sql > "$tmp/extended.log" 2>&1 || { cat "$tmp/extended.log"; exit 1; }
cat "$tmp/extended.log"
extra_n=$(grep -c 'NOTICE:  EXTRA OK ' "$tmp/extended.log")
check "13 verificacoes adicionais de coexistencia e seguranca" "$(equal "$extra_n" 13)"
check "rollback dos testes adicionais preserva estado integral" "$(equal "$before" "$(digest)")"
check "rollback dos testes adicionais preserva apenas dois registros auxiliares" "$(sql 'select count(*)=2 from private.cpvidros_v54_lab_review')"
# Reversao remove a funcao antes da tabela; nenhuma mudanca em public.
ps -c 'drop function private.cpvidros_v54_lab_register_review(uuid,uuid,timestamptz,jsonb);'
lab_sql database/lab/v54_rollback.sql
check "reversao elimina somente integracao auxiliar" "$(sql "select to_regclass('private.cpvidros_v54_lab_review') is null and to_regprocedure('private.cpvidros_v54_lab_register_review(uuid,uuid,timestamptz,jsonb)') is null")"
check "registros, revisoes, membros e politicas preservados na reversao" "$(equal "$before" "$(digest)")"
echo "INTEGRACAO COMERCIAL V54: 28 testes SQL e $count verificacoes do runner aprovados"
