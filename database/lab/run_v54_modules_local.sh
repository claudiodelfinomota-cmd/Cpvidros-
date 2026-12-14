#!/usr/bin/env bash
# Nenhuma credencial, URL, volume externo ou conexao de producao.
set -euo pipefail
[[ $# -eq 0 ]] || { echo "Sem argumentos."; exit 2; }
cd "$(dirname "$0")/../.."
unset DOCKER_HOST DOCKER_CONTEXT
endpoint=$(docker context inspect "$(docker context show)" --format '{{.Endpoints.docker.Host}}')
case "$endpoint" in unix://*) ;; *) echo "Docker remoto proibido."; exit 2;; esac
name="cpvidros-v54-modules-lab-$$"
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

digest(){ sql "select encode(sha256(convert_to(jsonb_build_object('states',(select jsonb_agg(to_jsonb(s) order by organization_id) from public.cpvidros_app_state s),'requests',(select coalesce(jsonb_agg(to_jsonb(r) order by organization_id,request_id),'[]'::jsonb) from private.cpvidros_v531_requests r))::text,'UTF8')),'hex')"; }
before=$(digest)
lab_sql database/lab/v54_modules_agenda.sql
ps < database/lab/v54_modules_agenda_test.sql > "$tmp/agenda.log" 2>&1 || { cat "$tmp/agenda.log"; exit 1; }
cat "$tmp/agenda.log"
check "16 testes agenda" "$(equal "$(grep -c 'NOTICE:  AGENDA OK ' "$tmp/agenda.log")" 16)"
check "rollback preserva estado e pedidos anteriores" "$(equal "$before" "$(digest)")"
echo "V54 MODULOS AGENDA: 18/18 verificacoes aprovadas"
