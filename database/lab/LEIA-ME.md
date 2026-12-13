# Laboratório descartável V5.3.1

Não mesclar esta ramificação. O workflow utiliza apenas um runner Linux padrão de repositório público e um PostgreSQL fictício em Docker, sem portas publicadas, sem segredos, sem cache e sem artefatos. O deploy da Vercel está desabilitado nesta ramificação.

Verifica transações, revisão obsoleta, idempotência, concorrência, rollback e privilégios internos. A função auth.uid() é simulada. A homologação real do Supabase Auth, das políticas RLS de todas as tabelas e dos fluxos de recuperação permanece separada. Não utilizar credenciais nem registros comerciais.
