#!/usr/bin/env bash
# Nenhuma credencial, URL, volume externo ou conexao de producao.
set -euo pipefail
[[ $# -eq 0 ]] || { echo "Sem argumentos."; exit 2; }
cd "$(dirname "$0")/../.."
unset DOCKER_HOST DOCKER_CONTEXT
endpoint=$(docker context inspect "$(docker context show)" --format '{{.Endpoints.docker.Host}}')
case "$endpoint" in unix://*) ;; *) echo "Docker remoto proibido."; exit 2;; esac
name="cpvidros-v54-final-lab-$$"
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
# Inclui as protecoes reais do ramo, sobre as fixtures ficticias.
sed 's/^rollback;$/commit;/' database/drafts/v531_write_dispatch_proposal.sql | ps
ps < database/v53_recovery_guard.sql
ps < database/v53_critical_backups.sql
ps < database/v53_selective_recovery.sql
ps < database/v53_quote_recovery.sql
ps < database/v53_legacy_recovery_compat.sql
# Digest abrange payload integral, revisoes, membros e politicas legadas.
digest(){ sql "select md5(jsonb_build_object('states',(select jsonb_agg(to_jsonb(s) order by organization_id) from public.cpvidros_app_state s),'members',(select jsonb_agg(to_jsonb(m) order by organization_id,user_id) from public.cpvidros_members m),'policies',(select jsonb_agg(to_jsonb(p) order by schemaname,tablename,policyname) from pg_policies p where tablename in ('cpvidros_app_state','cpvidros_members')))::text)"; }
schema_dump(){ docker exec "$name" pg_dump -U postgres --schema-only "$db" | sed -E '/^\\(un)?restrict /d'; }
before=$(digest)
schema_dump > "$tmp/schema-before.sql"
check "fixture multi-organizacao" "$(sql 'select count(*)=3 from public.cpvidros_app_state')"
# Backup PostgreSQL real em formato custom, apenas em arquivo temporario.
docker exec "$name" pg_dump -U postgres -Fc "$db" > "$tmp/backup.dump"
(cd "$tmp"; sha256sum backup.dump > backup.sha256; sha256sum -c backup.sha256)
check "backup nao vazio" "$(if [[ -s "$tmp/backup.dump" ]]; then echo t; else echo f; fi)"
docker exec -i "$name" pg_restore -l < "$tmp/backup.dump" > "$tmp/backup.list"
check "backup inclui estado legado" "$(if grep -q 'TABLE DATA public cpvidros_app_state' "$tmp/backup.list"; then echo t; else echo f; fi)"
cp "$tmp/backup.dump" "$tmp/tampered.dump"
printf 'alteracao' >> "$tmp/tampered.dump"
check "alteracao do backup detectada pelo SHA-256" "$(if [[ "$(sha256sum "$tmp/backup.dump" | cut -d' ' -f1)" != "$(sha256sum "$tmp/tampered.dump" | cut -d' ' -f1)" ]]; then echo t; else echo f; fi)"
# Guardas devem impedir execucao sem marcador local.
if ps < database/lab/v54_migration.sql > "$tmp/guard.log" 2>&1; then echo "Guarda falhou"; exit 1; fi
check "guarda sem marcador impede migracao" "$(sql "select to_regclass('private.cpvidros_v54_lab_review') is null")"
lab_sql database/lab/v54_migration.sql
check "migracao aditiva preserva todos os dados legados" "$(equal "$before" "$(digest)")"
check "RLS na tabela nova" "$(sql "select relrowsecurity from pg_class where oid='private.cpvidros_v54_lab_review'::regclass")"
check "sem privilegios de cliente" "$(sql "select not has_table_privilege('authenticated','private.cpvidros_v54_lab_review','SELECT') and not has_table_privilege('authenticated','private.cpvidros_v54_lab_review','INSERT') and not has_table_privilege('anon','private.cpvidros_v54_lab_review','SELECT') and not has_table_privilege('anon','private.cpvidros_v54_lab_review','UPDATE')")"
ps -c "insert into private.cpvidros_v54_lab_review(organization_id,review_id,source_revision,fingerprint,status) select organization_id,'00000000-0000-4000-8000-000000000099',updated_at,'RC7-1234ABCD','digital-review-only' from public.cpvidros_app_state"
check "somente revisoes ficticias sem liberacao" "$(sql 'select count(*)=3 and bool_and(not physical_approval and not production_write) from private.cpvidros_v54_lab_review')"
if ps -c 'update private.cpvidros_v54_lab_review set production_write=true' > "$tmp/denied.log" 2>&1; then echo "Restricao falhou"; exit 1; fi
check "bloqueio de liberacao persistente" "$(sql 'select bool_and(not production_write) from private.cpvidros_v54_lab_review')"
# Simula falha no meio de uma transacao. O psql encerra e o PostgreSQL reverte.
if ps <<'SQL'
begin;
update public.cpvidros_app_state set payload='{}';
select 1/0;
commit;
SQL
then echo "Falha injetada nao ocorreu"; exit 1; fi
check "falha transacional nao altera dados" "$(equal "$before" "$(digest)")"
# Reversao aditiva: remove somente a tabela nova de laboratorio.
lab_sql database/lab/v54_rollback.sql
check "reversao remove somente estrutura nova" "$(sql "select to_regclass('private.cpvidros_v54_lab_review') is null")"
check "reversao preserva dados e permissoes" "$(equal "$before" "$(digest)")"
schema_dump > "$tmp/schema-after.sql"
check "esquema legado identico apos reversao" "$(if cmp -s "$tmp/schema-before.sql" "$tmp/schema-after.sql"; then echo t; else echo f; fi)"
# Restaura backup em outro banco do MESMO container, nunca no original.
docker exec "$name" createdb -U postgres cpvidros_v54_restore_lab
db=cpvidros_v54_restore_lab
docker exec -i "$name" pg_restore -U postgres --exit-on-error -d "$db" < "$tmp/backup.dump"
check "restauracao preserva dados, revisoes, membros e RLS" "$(equal "$before" "$(digest)")"
check "restauracao nao introduz estrutura nova" "$(sql "select to_regclass('private.cpvidros_v54_lab_review') is null")"
schema_dump > "$tmp/schema-restored.sql"
check "esquema restaurado identico" "$(if cmp -s "$tmp/schema-before.sql" "$tmp/schema-restored.sql"; then echo t; else echo f; fi)"
if { echo "set cpvidros.lab_mode='v54-synthetic';"; cat database/lab/v54_migration.sql; } | ps > "$tmp/wrong-db.log" 2>&1; then echo "Guarda de banco falhou"; exit 1; fi
check "guarda impede migracao no banco de restauracao" "$(sql "select to_regclass('private.cpvidros_v54_lab_review') is null")"
db=cpvidros_v531_lab
check "banco original de laboratorio preservado" "$(equal "$before" "$(digest)")"
echo "MIGRACAO BACKUP REVERSAO V54: $count/$count aprovados"
