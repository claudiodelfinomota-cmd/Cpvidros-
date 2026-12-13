# CPVIDROS V5.3.1 — candidata de publicação

Estado: homologação automatizada do laboratório aprovada; homologação operacional e publicação pendentes. Não mesclar até cumprir os critérios abaixo. Base comercial: 68352ad64fd8c717e902447c4da4961f40331fe0. Fonte testada: 974a6e3ccbdf0e6e49dcb56abc25f9c4f18ef9c8.

## Escopo
- Interface V5.3 com recuperação seletiva, arquivo crítico e central de segurança, identificada como V5.3.1 candidata. Não altera a chave de histórico de validação 5.3.
- Correção HTTP 409 de duas RPCs e seu rollback, sem execução automática. Pré-condições das duas funções conferidas em leitura no banco existente em 13/12/2026.
- Sem dispatcher de escrita V5.3.1 experimental, fixtures, migrações automáticas ou dados fictícios no banco comercial. Os SQLs V5.3 já presentes no servidor não são reaplicados.
- Deploy Vercel desativado para esta branch. Não abrir index.html para testar sem isolamento: contém configuração do aplicativo online.

## Evidências
- Auth/RLS/Setores: 70/70; Realtime confirmado, isolamento entre empresas. https://github.com/claudiodelfinomota-cmd/Cpvidros-/actions/runs/49178057280
- PostgreSQL, concorrência, recuperação 62/62 e integração VM 10/10. https://github.com/claudiodelfinomota-cmd/Cpvidros-/actions/runs/49178057316
- Produção: 12 tabelas com RLS; nenhum grant de tabela SELECT/INSERT/UPDATE/DELETE ao anon; ambas pré-condições SQL verdadeiras. Consulta apenas de metadados.

## Homologação nos aparelhos
1. Baixar homologacao.html desta branch e abrir no navegador do celular e computador, sem login. Rodar os 62 testes; registrar os totais e verificar impressão. A página possui CSP connect-src none e não usa armazenamento local. Não inserir registros comerciais.
2. Testar interface online completa somente em ambiente separado com Auth e dados fictícios; não apontar a candidata ao banco comercial durante testes de escrita. A página isolada não substitui o teste real de login, sessão, sincronização, permissões e recuperação seletiva.
3. Antes de publicar: conferir equivalência do esquema necessário, backup exportado verificável, revisão estável, plano de reversão do frontend e SQL, e autorização para implantação. Não aplicar SQL nem mesclar enquanto houver pendências.

## Implantação futura, sob autorização
O script de correção e rollback está em database/releases. A correção troca 40001 por PT409 em duas funções, com precondições e transação; não altera tabelas ou registros. O rollback reintroduz o comportamento de conflito anterior. Verificar novamente as precondições e permissões imediatamente antes de qualquer aplicação. Não testar com remoções de dados reais. Se houver divergência ou falha, interromper publicação.
