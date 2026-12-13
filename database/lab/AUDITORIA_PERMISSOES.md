# Revisão de autorização — laboratório V5.3.1
- O index.html mostra o estado agregado apenas ao owner/admin; funcionários usam cpvidros_sector_tasks, cpvidros_sector_access e cpvidros_sector_updates.
- A fixture anterior permitia SELECT do estado a todos os membros. Uma política restritiva de SELECT no laboratório exige owner/admin mesmo quando outra política é permissiva.
- O código de produção e suas políticas reais não foram consultados no Supabase. Não é evidência de vulnerabilidade em produção.
- A estrutura SQL original de equipe, tarefas, grants, publicação Realtime e políticas de produção não está disponível na main do GitHub. Antes de implantar, comparar metadados de esquema e validar tarefas/realtime e a escrita do aplicativo completo em ambiente isolado.
- Não aplicar este arquivo de teste nem a fixture no banco comercial. Não mesclar a ramificação de laboratório.
