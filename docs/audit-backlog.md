# Encerramento da auditoria técnica — Gods and Monsters

**Auditoria encerrada em 16/12/2026** — 19 de 19 pendências técnicas concluídas nas seis branches aprovadas. A próxima prioridade após o encerramento é finalizar o Character Lab, antes de retomar novas funcionalidades de gameplay.

A referência é a auditoria original F01–F43 reconciliada com a `main` em `f180ad64`, após `fix/game-session`, `fix/upgrade-system` e `refactor/attack-runtime`. Os identificadores P01–P17 já foram reconciliados e não constituem uma segunda fila.

## Inventário F01–F43

A coluna Etapa aponta para o roadmap. Um traço indica que o item não integra as 19 pendências. As descrições identificam o problema original ou a parcela que resta corrigir.

| ID | Apontamento | Situação atual | Etapa |
|---|---|---|---|
| F01 | Índice de upgrades por ID | Resolvido | — |
| F02 | Registro de modificadores pelo UpgradeManager | Resolvido | — |
| F03 | Acesso a atributos inexistentes em WeaponData. Parcela residual de MultiAttackModifier | Proteção técnica concluída | 1 |
| F04 | Pausa sem opções de upgrade | Resolvido | — |
| F05 | Registro do Player antes da inicialização da cena | Resolvido | — |
| F06 | IDs duplicados compartilham cooldown | Resolvido | — |
| F07 | Cooldowns avançam durante a pausa | Resolvido | — |
| F08 | Recomposição da arma em toda tentativa de ataque | Resolvido | — |
| F09 | Compensações na direção de ataque | Resolvido | — |
| F10 | Reativação da janela de impacto | Resolvido | — |
| F11 | Histórico de impactos compartilhado entre execuções | Resolvido | — |
| F12 | Projétil e giro incompletos. Escopo limitado à proteção contra execução inválida ou silenciosa | Proteção técnica concluída | 1 |
| F13 | Bônus globais ausentes em ataques adicionais | Resolvido | — |
| F14 | Classificação dos modificadores pela propriedade type | Resolvido | — |
| F15 | Resources de upgrades incompletos | Resolvido | — |
| F16 | Ataque adicional desaparece após o primeiro stack | Resolvido | 2 |
| F17 | Rebuild reequipa itens adquiridos | Resolvido | 2 |
| F18 | Equipamentos incompatíveis aceitos pelo manager | Resolvido | 1 |
| F19 | EnemyFast e EnemyTank sem state_set | Resolvido | — |
| F20 | Referências inválidas no EnemyManager | Resolvido | — |
| F21 | Instanciação descartável de variantes a cada seleção | Resolvido | 3 |
| F22 | Spawn durante a pausa | Resolvido | — |
| F23 | Contagem e seleção de inimigos usam fontes diferentes | Resolvido | 3 |
| F24 | Estado da sessão preservado no reinício | Resolvido | — |
| F25 | Acúmulo de telas de upgrade após seleção | Resolvido | — |
| F26 | Escolhas concorrentes ao ganhar vários níveis | Resolvido | 2 |
| F27 | Eventos sem uso ou com responsabilidades sobrepostas | Resolvido | 4 |
| F28 | Integração do Character Lab com Resources de animação | Funcionalidade ainda não implementada | — |
| F29 | Diferença de índices entre frames de origem e reprodução | Risco condicionado à integração | — |
| F30 | Botão de reprodução desatualizado ao término natural | Resolvido | 5 |
| F31 | Ordenação lexicográfica dos PNGs | Resolvido | 5 |
| F32 | Filtragem e ordenação repetidas de âncoras | Otimização condicionada à medição | — |
| F33 | Estado legado can_attack em WeaponBase | Resolvido | 4 |
| F34 | Timestamp last_attack_time em AttackData | Resolvido | 4 |
| F35 | Debug de ataque desatualizado e irrestrito | Resolvido | — |
| F36 | Carregamento sem validar Resource e tipo | Resolvido | 1 |
| F37 | Descoberta de Resources na build exportada | Falha corrigida e retestada | 6 |
| F38 | Redundâncias no acesso ao slot e no parâmetro _player de equip() | Resolvido | 4 |
| F39 | Distância completa para comparar alvos | Resolvido | 3 |
| F40 | Condição de grupo duplicada no inimigo. Trecho removido | Obsoleto | — |
| F41 | Impressão direta residual por ataque em WeaponBase | Resolvido | 4 |
| F42 | Execução de crítico, encadeamento e divisão | Funcionalidade ainda não implementada | — |
| F43 | Atributos iniciais do Player ignoram sobrescritas do Inspector | Resolvido | 2 |

## Lista definitiva e roadmap

A lista abaixo fixa o escopo de cada etapa. Marque cada ID somente após validar sua parcela técnica. São 10 correções, 8 itens de manutenção e desempenho e 1 validação de hipótese.

### 1. `fix/combat-resource-validation`

- [x] F03 — Eliminar o acesso inválido de `MultiAttackModifier` a `WeaponData.extra_attacks`, sem criar a mecânica.
- [x] F12 — Impedir que projétil e giro indisponíveis sejam executados com erro ou sem indicação de indisponibilidade.
- [x] F18 — Rejeitar Resource, cena, instância ou slot incompatível com diagnóstico controlado, sem interromper a inicialização.
- [x] F36 — Tratar falhas de carregamento e tipos incompatíveis antes de acessar `res.TYPE`.

**Encerramento.** Exercitar configurações inválidas e confirmar que as válidas continuam carregando. Preservar ataques e modificadores funcionais, sem implementar padrões futuros.

### 2. `fix/upgrade-progression`

Depende de F18 nos cenários de aquisição de equipamentos.

- [x] F16 — Manter o ataque desbloqueado após stacks adicionais e reconstruções.
- [x] F17 — Preservar instâncias e cooldowns sem duplicar ou substituir equipamentos durante o rebuild.
- [x] F26 — Apresentar uma escolha por vez, recalculando as opções disponíveis após cada seleção.
- [x] F43 — Inicializar velocidade, vida máxima e vida atual com os valores finais do Inspector.

**Encerramento.** Verificar reconstruções repetidas, cooldowns independentes e valores sobrescritos na cena. Ganhar vários níveis de uma vez deve conceder todas as escolhas disponíveis, manter uma única tela ativa e restaurar a pausa corretamente, inclusive quando as opções acabarem.

### 3. `perf/enemy-management`

Independente das etapas 1 e 2. Preservar F20 e F22.

- [x] F21 — Selecionar variantes sem instanciar inimigos descartáveis a cada tentativa.
- [x] F23 — Usar critérios consistentes de população ativa para o limite de spawn e a seleção de alvos.
- [x] F39 — Comparar distâncias ao quadrado mantendo a seleção do inimigo mais próximo.

**Encerramento.** Confirmar limite de população, remoção e seleção de alvos. Os tempos de desbloqueio, a progressão de dificuldade e a pausa devem manter o comportamento validado.

### 4. `chore/audit-cleanup`

Preferencialmente após as etapas 1 e 2, que alteram arquivos em comum.

- [x] F27 — Regularizar somente os eventos existentes apontados na auditoria. Cada sinal mantido deve ter finalidade identificável.
- [x] F33 — Remover o estado legado `can_attack`.
- [x] F34 — Remover `last_attack_time` de `AttackData`, mantendo o relógio na arma.
- [x] F38 — Tratar as redundâncias de `weapon_slot`, `slots` e `_player` sem prejudicar consumidores atuais.
- [x] F41 — Eliminar a impressão direta temporária a cada execução de ataque.

**Encerramento.** Conferir referências e consumidores, confirmar ausência dos resíduos apontados e executar as regressões existentes sem mudança indevida de comportamento. Solicitar aprovação antes de alterar APIs públicas.

### 5. `fix/character-lab-maintenance`

Independente das etapas anteriores. Abrange apenas o preview existente.

- [x] F30 — Sincronizar o botão com o término natural de uma animação sem loop.
- [x] F31 — Garantir ordem numérica em sequências com e sem zeros à esquerda.

**Encerramento.** Verificar visualmente reprodução, pausa, término e repetição. Conferir sequências com mais de dez frames e preservar direções, escala, FPS e convenções de renderização. A integração F28 fica para a etapa posterior à auditoria.

### 6. `test/audit-closure`

Depende da conclusão das cinco etapas anteriores.

- [x] F37 — Confirmar em build exportada que a espada e os upgrades do catálogo são descobertos, carregados e utilizáveis. Corrigir o carregamento apenas se houver falha comprovada e repetir a validação.

**Encerramento global.** Registrar evidências para os 19 IDs e concluir as verificações abaixo.

- Validar editor e inicialização no Godot 4.5.1 sem erros inesperados.
- Executar as suítes existentes e as regressões adicionadas, conforme [procedimentos de teste](../tests/README.md).
- Confirmar as invariantes de combate do [AGENTS.md](../AGENTS.md), incluindo simultaneidade, identidade, cooldowns, isolamento de impactos e preservação dos Resources.
- Registrar o resultado da build exportada e das validações manuais de gameplay e Character Lab. Execução headless não substitui inspeção visual.
- Confirmar que as correções anteriores permanecem funcionais e que nenhuma ampliação sem aprovação entrou no escopo.

### Evidências para o encerramento

**F37 confirmada e corrigida.** O mesmo template Windows Release executou os dois pacotes. No original, `DirAccess` enumerou arquivos `.tres.remap` e o filtro `.tres` omitiu a espada e os três upgrades. A única alteração de produção foi usar `ResourceLoader.list_directory()` em `scripts/global/resource_loader.gd` para enumerar os caminhos lógicos, mantendo a recursão e a validação de tipos.

A [validação exportada](../tests/README.md#f37--catálogos-no-windows-release) confirmou a espada equipada, as três escolhas de upgrade pela interface e o Slash com dano 12, cooldown de 0,45 s e raio 55. A cena principal também iniciou por 120 frames no executável sem diagnóstico. O teste exportado é separado das 1.350 verificações permanentes.

| Critério | Evidência disponível | Estado |
|---|---|---|
| Escopo das cinco primeiras etapas | `004571f7`, `a7dfad9f`, `a37f07dd`, `1233e85d` e `1a493930`. Resultados por ID no histórico abaixo. | 18 itens validados nas etapas anteriores |
| Editor e inicialização | Godot 4.5.1 headless, editor e 120 frames após a correção de descoberta | Aprovados |
| Regressões direcionadas da F37 | `test_resource_loading`, `test_equipment_validation`, `test_upgrade_database` e `test_upgrade_resources` | 316 verificações, zero falhas, saída 0 |
| Escopo final | 19 IDs concluídos nas seis etapas. Funcionalidades futuras, limitações aceitas e exclusões preservadas. | Encerrado |
| Character Lab | F30 e F31, regressão sintética e inspeção das capturas da caminhada nas oito direções | Aprovado no escopo da auditoria |
| Regressão completa | Desenvolvedor executou `tests/run_tests.ps1` e informou 33 suítes, 44 cenários, 1.350 verificações aprovadas e zero suítes com falha. O resumo não inclui o valor de `$LASTEXITCODE`. | Aprovada pelo desenvolvedor |
| Gameplay manual | O desenvolvedor confirmou todas as verificações abaixo em 16/12/2026. | Concluído |

**Cobertura das invariantes.** As referências abaixo identificam testes existentes para conferência na bateria completa. Os resultados históricos e os testes direcionados não substituem essa execução.

| Invariantes do AGENTS.md | Suítes de referência |
|---|---|
| 1–3 e 8. Cooldowns independentes, simultaneidade, IDs e continuidade após upgrades | `test_attack_execution`, `test_attack_cooldowns`, `test_attack_identity`, `test_equipment_upgrade_rebuild` |
| 4–6. Resources originais, bônus globais e reconstrução sem acúmulo | `test_attack_modifiers`, `test_additional_attack_modifiers`, `test_upgrade_resources`, `test_weapon_cache` |
| 7 e 9. Isolamento de impactos e funcionamento dos ataques existentes | `test_attack_hit_isolation`, `test_attack_hit_window`, `test_melee_attack`, `test_attack_direction` |
| 10. Configuração por Resources | `test_resource_loading`, `test_equipment_validation` e F37. A edição pelo Inspector permanece parte da conferência manual. |

**Conferência manual de gameplay concluída pelo desenvolvedor**

- Conferir valores do Inspector na inicialização, espada inicial, troca de arma e preservação da arma válida após rejeição de equipamento incompatível.
- Observar mira, impactos, direção, cadência e continuidade dos ataques ao aplicar upgrades.
- Ganhar níveis consecutivos e conferir uma escolha por vez, atualização das opções, pausa e retomada.
- Conferir spawn, limite populacional, desbloqueios em 60 e 120 segundos e troca de alvo após morte.
- Conferir game over, reinício e limpeza da progressão e dos inimigos.

## Funcionalidades e decisões futuras

| Referência | Destino após a auditoria |
|---|---|
| F28 | Finalizar o Character Lab com integração de configurações por ação, FPS, loop e preview de segmentos, eventos e âncoras. Preservar o carregamento por pastas. |
| F29 | Na integração, converter explicitamente frames de origem iniciados em 1 para índices do AnimatedSprite2D iniciados em 0. Conferir primeiro e último frames. |
| F32 | Avaliar otimização das âncoras somente após integração e medição de custo real. |
| F03 e F12 | Reservar para gameplay futuro o multiataque por modificador, os projéteis funcionais e o giro. |
| F18 | Adiar a implementação de equipamentos de defesa e magia. |
| F42 | Adiar a execução de crítico, encadeamento e divisão de ataques. |

## Limitações conhecidas e aceitas

- **F08.** Resources globais registrados são tratados como imutáveis. Usar os métodos do UpgradeManager para alterar a composição. Alterações internas locais exigem `emit_changed()` na configuração da arma. Reconstruir com as mesmas referências na mesma ordem preserva a revisão. Mutações diretas podem deixar o cache desatualizado.
- **F10.** Quando um passo físico atravessa toda a janela de impacto, a consulta usa a pose central e as posições atuais dos alvos. Não reconstrói trajetórias entre passos.
- **F35.** O debug representa o primeiro ataque efetivo. Visualização simultânea de vários ataques está fora do escopo.

## Controle de escopo e atualização

1. Manter os 19 IDs e as seis branches como referência aprovada, inclusive os itens de baixa prioridade. Não reabrir correção validada sem regressão comprovada.
2. Registrar descobertas separadamente com evidência reproduzível, impacto, relação com a auditoria e justificativa. Exigir aprovação explícita antes de ampliar a lista ou implementar trabalho adicional.
3. Permanecem fora do escopo P10, P11, P16 e P17, bem como as ampliações genéricas de P06, P12 e P15. Não incluir refatorações por preferência arquitetural.
4. Ao concluir uma correção, atualizar a situação no inventário, marcar o ID na etapa correspondente, atualizar o progresso no topo e registrar data, referência da revisão, testes, resultados e validações manuais. Manter os IDs originais e o histórico.
5. Enquanto faltar validação exigida, registrar o que falta e manter a etapa aberta. Para F03 e F12, registrar o encerramento apenas da parcela técnica. Para F37, registrar se a hipótese foi descartada ou se a falha foi corrigida e retestada.

## Histórico de acompanhamento

| Data | Etapa ou IDs | Referência | Resultado e evidências |
|---|---|---|---|
| 15/12/2026 | Escopo inicial | `f180ad64` | Reconciliação aprovada. As seis etapas aguardam execução. |
| 16/12/2026 | F03, F12, F18, F36 | `fix/combat-resource-validation` sobre `f180ad64` | Godot 4.5.1 headless, editor e 120 frames sem falhas. 1.225 verificações anteriores e 33 novas aprovadas. F03 e F12 limitadas à proteção técnica. F36 simulou retorno nulo de load(). Pendente para validação manual global conferir equipamento inicial, ataques, upgrades e rejeição de configurações inválidas em jogo. |
| 16/12/2026 | F16, F17, F26, F43 | `fix/upgrade-progression` sobre `e3f4b4b4` | Godot 4.5.1 headless, editor e 120 frames sem falhas. 612 verificações direcionadas aprovadas, incluindo 52 novas. Pendente a bateria completa pelo desenvolvedor antes do commit e merge. Conferir em jogo atributos iniciais, equipamentos, ataques após upgrades e pausa entre escolhas. |
| 16/12/2026 | F21, F23, F39 | `perf/enemy-management` sobre `a7dfad9f` | Godot 4.5.1 headless, editor e 120 frames sem falhas. 465 verificações direcionadas aprovadas, incluindo 19 novas. Conferidos cache por cena, desbloqueios, população ativa e mira. Pendentes a bateria completa pelo desenvolvedor e a conferência visual de spawn e seleção de alvos. |
| 16/12/2026 | F27, F33, F34, F38, F41 | `chore/audit-cleanup` sobre `a37f07dd` | Godot 4.5.1 headless, editor e 120 frames sem falhas. 197 verificações direcionadas aprovadas. Sem referências residuais nos scripts, cenas e Resources ou impressão por ataque nos testes de execução e cooldown. Pendentes a bateria completa pelo desenvolvedor e a conferência visual de ataques, equipamentos e escolhas de upgrade. |
| 16/12/2026 | F37 e encerramento | `test/audit-closure` sobre `1a493930` | Windows Release x86_64, Godot 4.5.1. Pacote anterior com cinco falhas de descoberta e equipamento, saída 1. Após a correção, 12 verificações aprovadas, saída 0. Bateria completa e conferências manuais confirmadas pelo desenvolvedor. Auditoria encerrada sem ampliação de escopo. |
| 16/12/2026 | F30, F31 | `fix/character-lab-maintenance` sobre `1233e85d` | Godot 4.5.1, 21 verificações aprovadas, editor e 120 frames sem falhas. Ordenação conferida com 315 nomes. Inspeção visual de capturas renderizadas da caminhada de Shogar nas oito direções, término em 43/43, retomada, pausa, loop, zoom e velocidade. Bateria completa pendente pelo desenvolvedor. |
