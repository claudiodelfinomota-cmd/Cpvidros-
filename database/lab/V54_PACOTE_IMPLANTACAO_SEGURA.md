# CPVIDROS V5.4 — Pacote de preparação para implantação segura

**Candidata de laboratório. Não publicar nem executar no Supabase comercial.**

## 1. Versão fixada
Base imutável: commit `6209a2860c6726e12b98f502073832b102c61bf6` no ramo `lab-v531-postgresql-gratuito`.
Arquivo de demonstração: `CPVIDROS_V54_RC7_OFFLINE.html`.
Aplicativo comercial `main/index.html`: blob observado `8da22b499d9c56a2928b7e522e309ae889030067` (V5.2.1 no código). Não foi substituído.
O manifesto `V54_MANIFESTO_ENTREGA.json` fixa 14 arquivos centrais por Git blob; o commit base fixa o restante do repositório. Não é assinatura digital.

## 2. Evidências
- [Homologação unificada](https://github.com/claudiodelfinomota-cmd/Cpvidros-/actions/runs/49319617794): ponta a ponta e regressão aprovadas, 136 Chromium, 40 integração, 19 migração, 62 recuperação, 10 cliente e Auth/JWT/RLS local.
- 293 testes de lógica da candidata; 44 verificações sintéticas das quatro variantes, executadas separadamente antes do empacotamento.
- [Integração ampliada](https://github.com/claudiodelfinomota-cmd/Cpvidros-/actions/runs/49319236393), 39 verificações.
- [Migração simulada](https://github.com/claudiodelfinomota-cmd/Cpvidros-/actions/runs/49302887340), 19 verificações.
As contagens podem incluir regressões e não equivalem a ensaios físicos independentes.

## 3. Como conferir o pacote
Em clone de laboratório com histórico Git, sem credenciais de produção, executar a partir da raiz:
```sh
node database/lab/verify_v54_package.cjs
node database/lab/v54_final_variants_test.cjs
```
A homologação unificada é descrita em `.github/workflows/cpvidros-v54-final.yml`. O teste SQL usa PostgreSQL descartável; os testes Auth usam apenas Supabase local. Não rodar scripts contra servidores remotos. Os scripts de backup criam cópias de fixtures e as removem no fim; não são backups comerciais.

## 4. Portões de liberação (todos bloqueados por padrão)
- [ ] Revisar e completar a integração de todos os fluxos de gravação comerciais; remover o PATCH direto somente em migração coordenada e testada.
- [ ] Validar políticas, autenticação, isolamento, compatibilidade e reversão contra o esquema comercial, sem transferir dados reais ao CI público.
- [ ] Resolver ou aceitar formalmente o alerta de senhas comprometidas; confirmar custos antes de habilitar recursos.
- [ ] Autorizar separadamente backup de produção, armazená-lo com acesso restrito e verificar restauração isolada de banco, objetos e configurações necessárias.
- [ ] Autorizar separadamente janela de mudança, implantação e eventual reversão. Registrar versão anterior, critérios de interrupção, reconciliação de novas escritas e validação pós-mudança.
- [ ] Comprovar fisicamente perfis, encaixes, ferragens, usinagens e vidro de 10 mm para cada configuração antes de fabricar ou enviar à têmpera.

## 5. Reversão
Consultar `database/lab/V54_PLANO_INTEGRACAO_REVERSAO.md`. Os SQL do laboratório não são scripts de produção. Não restaurar sobre dados comerciais sem backup, reconciliação e autorização específica.
A ponte RC7 registra somente revisão digital declarada em tabela auxiliar fictícia. Não certifica o dossiê, não substitui autenticação real do aplicativo comercial e não envia pedidos.
