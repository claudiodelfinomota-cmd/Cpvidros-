#!/usr/bin/env bash
# SOMENTE Docker local. Não recebe URL, senha ou credencial de produção.
set -euo pipefail
if [[ $# -ne 0 ]]; then echo "Não informe credenciais ou parâmetros."; exit 2; fi
cd "$(dirname "$0")/../.."
command -v docker >/dev/null || { echo "Docker local não instalado."; exit 2; }
# Evita contexto Docker remoto. Exige socket Unix local.
unset DOCKER_HOST DOCKER_CONTEXT
endpoint=$(docker context inspect "$(docker context show)" --format '{{.Endpoints.docker.Host}}')
case "$endpoint" in unix://*) ;; *) echo "Contexto Docker não local; abortando."; exit 2;; esac
name="cpvidros-v531-lab-$$"
cleanup(){ docker rm -f "$name" >/dev/null 2>&1 || true; }
trap cleanup EXIT
docker run --rm -d --name "$name" --network none -e POSTGRES_HOST_AUTH_METHOD=trust -e POSTGRES_DB=cpvidros_v531_lab postgres:17 >/dev/null
for i in $(seq 1 60); do
 if docker exec "$name" pg_isready -U postgres -d cpvidros_v531_lab >/dev/null 2>&1; then break; fi
 sleep 1
done
psql_lab(){ docker exec -i "$name" psql -X -v ON_ERROR_STOP=1 -U postgres -d cpvidros_v531_lab "$@"; }
psql_lab < database/lab/v531_fixture.sql
# Somente neste banco fictício: troca o ROLLBACK final por COMMIT para
# permitir o teste. O arquivo original do repositório não é modificado.
sed 's/^rollback;$/commit;/' database/drafts/v531_write_dispatch_proposal.sql | psql_lab
psql_lab < database/lab/v531_smoke.sql
psql_lab < database/lab/v531_isolation.sql
rev=$(psql_lab -Atc "select updated_at::text from public.cpvidros_app_state")
# Duas sessões, mesma revisão e mesmo saldo inicial. Uma gravação deve vencer.
call(){
 psql_lab -v revision="$rev" -v request="$1" <<'SQL'
set request.jwt.claim.sub='00000000-0000-4000-8000-000000000002';
select private.cpvidros_v531_dispatch('00000000-0000-4000-8000-000000000001',:'request'::uuid,:'revision'::timestamptz,'stock','s1','{"id":"s1","unit":"barra","balance":2000}',null,'saida',1000,'Teste concorrente');
SQL
}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"; cleanup' EXIT
call 00000000-0000-4000-8000-000000000020 >"$tmp/a" 2>&1 & a=$!
call 00000000-0000-4000-8000-000000000021 >"$tmp/b" 2>&1 & b=$!
set +e; wait "$a"; sa=$?; wait "$b"; sb=$?; set -e
cat "$tmp/a" "$tmp/b"
[[ ( "$sa" -eq 0 && "$sb" -ne 0 ) || ( "$sb" -eq 0 && "$sa" -ne 0 ) ]]
grep -q 'Revisao alterada; sincronize' "$tmp/a" "$tmp/b"
[[ "$(psql_lab -Atc "select (payload->'stockItems'->0->>'balance')='1000' and jsonb_array_length(payload->'stockMoves')=1 from public.cpvidros_app_state")" == t ]]
echo "Concorrência local aprovada; container será removido."
