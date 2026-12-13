#!/usr/bin/env bash
set -euo pipefail
# Ambiente completamente novo, sem projeto vinculado nem segredos remotos.
[[ $# -eq 0 ]] || exit 2
repo="$(cd "$(dirname "$0")/../.." && pwd)"
lab="$(mktemp -d)"
cd "$lab"
unset SUPABASE_ACCESS_TOKEN SUPABASE_DB_PASSWORD SUPABASE_PROJECT_ID PGHOST PGPORT PGDATABASE PGUSER PGPASSWORD PGSERVICE
cleanup(){ supabase stop --no-backup >/dev/null 2>&1 || true; rm -rf "$lab"; }
trap cleanup EXIT
supabase --version
supabase init --help >/dev/null
supabase start --help >/dev/null
supabase status --help >/dev/null
supabase init
supabase start > "$lab/start.log" 2>&1 || { echo 'Falha ao iniciar stack local'; tail -n 12 "$lab/start.log" | sed -E 's/(eyJ[A-Za-z0-9_.-]+|sb_[A-Za-z0-9_-]+)/[redacted]/g'; exit 1; }
supabase status -o env > "$lab/local.env"
set -a
source "$lab/local.env"
set +a
[[ "$API_URL" == "http://127.0.0.1:54321" || "$API_URL" == "http://localhost:54321" ]] || exit 3
[[ "$DB_URL" == "postgresql://postgres:postgres@127.0.0.1:54322/postgres" || "$DB_URL" == "postgresql://postgres:postgres@localhost:54322/postgres" ]] || exit 3
psql "$DB_URL" -X -v ON_ERROR_STOP=1 < "$repo/database/lab/v53_auth_fixture.sql"
for f in v53_recovery_guard v53_critical_backups v53_selective_recovery v53_quote_recovery v53_legacy_recovery_compat; do
 if [[ "$f" == "v53_recovery_guard" || "$f" == "v53_selective_recovery" ]]; then
  sed 's/PT409/40001/g' "$repo/database/$f.sql" | psql "$DB_URL" -X -v ON_ERROR_STOP=1
 else
  psql "$DB_URL" -X -v ON_ERROR_STOP=1 < "$repo/database/$f.sql"
 fi
done
# Aplica/reverte/reaplica SOMENTE no Supabase descartavel.
psql "$DB_URL" -X -v ON_ERROR_STOP=1 < "$repo/database/releases/v531_conflict_http409.sql"
psql "$DB_URL" -X -v ON_ERROR_STOP=1 < "$repo/database/releases/v531_conflict_http409_rollback.sql"
psql "$DB_URL" -X -v ON_ERROR_STOP=1 < "$repo/database/releases/v531_conflict_http409.sql"
echo "Patch pontual, reversao e reaplicacao executados no laboratorio."
psql "$DB_URL" -X -v ON_ERROR_STOP=1 < "$repo/database/lab/v53_auth_sectors.sql"
psql "$DB_URL" -X -v ON_ERROR_STOP=1 -c "notify pgrst, 'reload schema';"
python3 "$repo/database/lab/v53_auth_http.py"
