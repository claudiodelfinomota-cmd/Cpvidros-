# CPVIDROS V5.4 — Plano de integração controlada (candidata final)
 
**Estado:** preparação em laboratório, não é release comercial nem autorização de fabricação.
**Base imutável:** RC7 no commit `7402382b715de8a4d48b64bafcb75dcf687c0a4c`, arquivo `CPVIDROS_V54_RC7_OFFLINE.html`, blob Git `77f9ef7907a47a8617ee16b6d246c6da1ab1610e`.
**Ramo:** `lab-v531-postgresql-gratuito`; deploy Vercel desativado neste ramo.
 
## Evidência anterior
- RC7: 293 testes de lógica, 136 verificações Chromium, 62 SQL recuperação, 10 sincronização, autenticação/RLS local.
- [Chromium RC7](https://github.com/claudiodelfinomota-cmd/Cpvidros-/actions/runs/49302043224)
- [PostgreSQL RC7](https://github.com/claudiodelfinomota-cmd/Cpvidros-/actions/runs/49302043016)
 
## Ensaio de migração
- `database/lab/v54_migration.sql`: cria somente tabela auxiliar privada no banco descartável; sem permissões de cliente; nenhum payload legado modificado. Não é proposta SQL pronta para produção.
- `database/lab/v54_rollback.sql`: remove somente a estrutura auxiliar fictícia. O descarte dos registros de revisão do laboratório é intencional.
- `database/lab/run_v54_migration_local.sh`: container PostgreSQL local sem rede, fixtures fictícias, backup pg_dump custom, SHA-256, migração, falha transacional, reversão, restauração em segundo banco, comparação de esquema e dados. Arquivos temporários e container removidos ao final.
- [Execução do ensaio](https://github.com/claudiodelfinomota-cmd/Cpvidros-/actions/runs/49302887340).
 
## Portões obrigatórios antes de qualquer futura implantação
1. Conferir os resultados do ensaio e fixar os commits aprovados. Não usar dados comerciais em CI público.
2. Inventariar em modo somente leitura o esquema real, políticas RLS, funções, triggers e versões da aplicação. As fixtures não substituem essa inspeção. Confirmar contrato de integração e autenticação do servidor; o fingerprint RC7 não é assinatura.
3. Elaborar migração de produção específica, revisada, preferencialmente aditiva, com verificação de compatibilidade do cliente antigo. Não executar os arquivos do laboratório no SQL Editor comercial.
4. Com autorização explícita posterior, preparar backup de produção criptografado e com acesso restrito, verificar checksum, abranger banco, objetos de armazenamento e configurações necessárias separadamente, e comprovar restauração em ambiente isolado. Não expor segredos. Verificar disponibilidade e custo antes de criar ambientes.
5. Definir janela de mudança, congelamento de escritas, responsáveis, critérios de sucesso e de reversão; preservar o commit comercial anterior. Somente após aprovação específica poderá ocorrer implantação.
6. Validar sincronização, permissões, integridade de orçamentos/estoque, ausência de duplicação e isolamento das organizações. Manter desativadas a fabricação e a têmpera até comprovação física e técnica.
 
## Plano de reversão futura (não executado em produção)
- Acionar diante de falhas de autenticação, perda/divergência de registros, duplicação, falha de sincronização, acesso entre organizações ou degradação impeditiva.
- Suspender novas escritas, registrar o incidente e preservar uma cópia do estado posterior à mudança antes de restaurar.
- Reverter a aplicação para o commit comercial anterior verificado. Para o banco, preferir reversão aditiva específica revisada quando preservar todos os dados; se necessária restauração, escolher ponto consistente, reconciliar alterações legítimas posteriores e obter aprovação do responsável.
- Validar contagens, conteúdo, revisões, permissões e fluxos críticos antes de reabrir o acesso. Não executar rollback cego nem sobrescrever dados posteriores.
 
## Limites
Nenhum backup de produção foi criado ou consultado. Nenhuma migração real, publicação comercial ou integração com servidor foi executada. O ensaio não certifica a segurança da configuração comercial. A compatibilidade física Alcoa, vidro de 10 mm e as medidas finais de fabricação continuam pendentes.
