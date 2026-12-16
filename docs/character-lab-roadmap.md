# Character Lab — Roadmap de desenvolvimento

**Status** — Escopo e decisões arquiteturais aprovados. As etapas de implementação estão pendentes.

Este documento orienta o desenvolvimento do Character Lab como ferramenta interna de produção de personagens e animações no Godot 4.5.1. Shogar é a referência principal de validação.

## Objetivo e escopo

Permitir que a equipe configure, compare e valide personagens no Lab e utilize os mesmos Resources e a mesma reprodução no gameplay, sem alterar os sprites originais.

- Selecionar personagens, ações e direções, controlar velocidade, loop, reprodução, pausa e navegação por frames.
- Comparar personagens simultaneamente a 45 px/m, com chão comum, grade de pixels e Game Preview fiel à resolução e ao zoom do jogo.
- Editar segmentos com velocidades individuais, aceleração progressiva e repetições por quantidade ou duração.
- Editar âncoras direcionais com keyframes e interpolação, trilhas de efeitos e partículas em cenas Godot e eventos sincronizados.
- Editar visualmente colisões físicas, hurtboxes, hitboxes e janelas de ativação, com compartilhamento opcional de geometria.
- Carregar, editar e salvar configurações em Resources para uso direto no jogo.

## Ponto de partida

| Arquivos | O que já existe |
| --- | --- |
| `tools/character_lab/character_lab.gd` e `character_preview.gd` | Um preview, descoberta de personagens, ordenação natural dos PNGs, seleção de ação e direção, controles de reprodução, slider de frames e zoom livre. A reprodução usa diretamente o `AnimatedSprite2D`. |
| `scripts/resources/animation/` | `CharacterAnimationConfig` agrupa ações. `AnimationConfig` contém FPS, loop, segmentos, eventos e âncoras. `AnimationSegment` calcula curvas de velocidade e prevê repetição por quantidade. |
| `scripts/resources/animation/animation_anchor.gd` e `animation_event.gd` | Chaves por nome, direção e frame, rotação e camada. `AnimationConfig` interpola posições. Eventos já preveem efeitos, sons, sinais e políticas por passagem. |
| `scripts/resources/attacks/attack_data.gd` e `scripts/resources/shapes/` | `AttackData` contém duração, janela normalizada, `shape` e `hit_shape`. `ShapeData` e suas variantes de arco e cone geram geometria. |
| `effects/attacks/slash_attack.gd` e `scripts/systems/combat/attacks/attack_pattern_melee.gd` | Controle físico da janela, tratamento de janelas atravessadas em um único passo e registro de alvos por execução. |
| `scenes/player/player.tscn` e `scenes/enemies/` | Sprites estáticos, colisões de corpo e áreas de contato com formas nativas do Godot. |

Os Resources de animação já descrevem parte do comportamento desejado. O Lab ainda precisa interpretá-los, editá-los e persistir as mudanças. O gameplay ainda precisa consumir essa reprodução.

## Responsabilidades e decisões

| Componente | Responsabilidade |
| --- | --- |
| Character Lab | Seleção, controles, edição visual, comparação, cópias de trabalho e salvamento explícito. |
| `CharacterPreview` | Apresentar cada personagem no Lab, com sua própria instância de reprodução. |
| `CharacterAnimationPlayer` | Controlar tempo, segmentos, passagens, frames, avaliação de âncoras e eventos no Lab e no gameplay. `AnimatedSprite2D` apresenta o frame escolhido. |
| Resources | Guardar configurações persistentes. Tempo corrente, contadores, efeitos instanciados e alvos atingidos pertencem a cada execução. |
| Gameplay e combate | Selecionar a ação corporal e executar ataques. `AttackData`, `AttackPattern` e `HitPolicy` mantêm suas responsabilidades sobre configuração, execução e impactos. Dano, cooldowns e debuffs permanecem no combate. |

### Tempo e reprodução

- Usar frames de origem a partir de **1** na edição e nos Resources. Converter explicitamente para índices a partir de **0** na apresentação e fazer a conversão inversa ao exibir o frame. O primeiro frame corresponde ao índice 0.
- Usar o mesmo avanço temporal para pose, âncoras, eventos e janelas vinculadas. Considerar todos os intervalos atravessados, inclusive em alta velocidade e nas transições entre passagens.
- Permitir aceleração contínua entre repetições ou reiniciada a cada passagem. Na repetição por duração, concluir por padrão a passagem em curso quando o prazo for atingido.
- Navegar manualmente reconstrói o estado visual sem consequências de gameplay. Cada efeito reconstrói apenas o que suporta. Registrar limitações visuais conhecidas.
- Preservar a reprodução simples de ações sem configuração avançada e o comportamento dos ataques legados. Cada ataque usa **uma única fonte temporal**, a duração e janela legadas ou a timeline vinculada. A prioridade da pose corporal nunca bloqueia ataques simultâneos.

### Espaço, recursos e combate

- Carregar sprites sob demanda. Descobrir ações e direções sem carregar antecipadamente todas as texturas.
- Usar origem de chão configurável por personagem e coordenadas locais coerentes para sprites, âncoras, efeitos e colisões. Preservar a densidade de 45 px/m, a escala dos sprites e as convenções de renderização.
- Obter resolução e zoom do Game Preview das configurações efetivas do projeto e da câmera de gameplay. Manter o zoom livre de edição independente.
- Separar corpo físico, hurtbox que recebe acertos e hitbox que os produz. Reaproveitar formas nativas e `ShapeData` conforme o uso. Efeito e hitbox podem referenciar a mesma geometria ou formas independentes.
- Preservar identidade e cooldown por ataque, isolamento dos acertos por execução e aplicação de modificadores aos ataques elegíveis. Reconstruir dados efetivos sem acumular modificadores nem alterar Resources originais.

### Portabilidade futura

O Character Lab deve atender prioritariamente às necessidades de Gods and Monsters e preservar a possibilidade de extração futura como plugin independente para o Godot.

- Sempre que possível, manter o núcleo de reprodução, edição, configuração e visualização de animações independente dos sistemas específicos do jogo.
- Evitar dependências desnecessárias de autoloads, caminhos fixos, valores específicos do projeto e sistemas de combate.
- Manter as integrações de Gods and Monsters separadas das funcionalidades genéricas da ferramenta. Por exemplo, a integração com o jogo fornece as configurações reais de câmera e resolução ao Game Preview.

Não antecipar infraestrutura de plugins, abstrações adicionais ou mecanismos de extensão. A transformação em plugin só será considerada após a validação da ferramenta em Gods and Monsters.

## Etapas e critérios de conclusão

A ordem abaixo é a sequência de entrega. As dependências indicam quais capacidades precisam estar disponíveis. Cada etapa também deve cumprir os critérios transversais de persistência e validação descritos ao final.

### 1. `feat/character-lab-foundation`

**Dependências** — Lab e Resources atuais.

- O Lab usa o `CharacterAnimationPlayer` com estado independente por instância. Seletores, velocidade, loop, pausa, avanço, retorno e slider continuam funcionais.
- A seleção carrega as texturas necessárias sob demanda. Uma ação configurada respeita FPS e loop. Uma ação sem configuração continua reproduzível.
- Em Shogar, os frames 1 e 105 de `storm_eye` correspondem aos índices 0 e 104. A edição permite descartar ou salvar explicitamente e reabrir a configuração sem perder os segmentos existentes.

### 2. `feat/character-lab-preview`

**Dependência** — Etapa 1.

- Shogar e outro personagem aparecem simultaneamente sobre a mesma linha de chão, com origens configuráveis, grade de pixels e referência de 1 m equivalente a 45 pixels do mundo.
- Alterar o zoom de edição preserva escala e alinhamento. O Game Preview acompanha a resolução e o zoom efetivos do jogo quando essas configurações mudam.

### 3. `feat/character-lab-timeline`

**Dependência** — Etapa 1.

- É possível editar intervalos, velocidades, curvas e repetição por quantidade ou duração. Os dois modos de aceleração produzem progressões distintas e a duração expirada conclui a passagem atual por padrão.
- A configuração existente de `storm_eye` percorre 1–22, depois 23–102 três vezes e finalmente 103–105 uma vez, encerrando sem loop. A curva intermediária respeita Ease In e velocidade final de 6×.

### 4. `feat/character-lab-anchors`

**Dependências** — Etapas 2 e 3.

- É possível criar, mover e remover keyframes visualmente por nome e direção. A posição coincide com as chaves e interpola entre elas.
- Em duas direções de Shogar, editar uma preserva a outra. Pausar e navegar até o mesmo ponto reproduz a posição observada durante a execução.

### 5. `feat/character-lab-events`

**Dependência** — Etapa 3.

- Eventos acompanham velocidade, aceleração, repetição e loop. Um avanço que atravessa vários gatilhos preserva a ordem e evita perdas ou duplicações.
- No trecho repetido de `storm_eye`, um evento interno configurado para todas as passagens dispara três vezes. As políticas de primeira e última passagem disparam uma vez cada, na passagem correta.
- A navegação manual não executa sinais de gameplay nem aplica acertos.

### 6. `feat/character-lab-effects`

**Dependências** — Etapas 4 e 5.

- É possível configurar cenas de efeitos e partículas por âncora, deslocamento, escala, rotação, duração e camada visual, reutilizando os eventos de início e fim quando adequados.
- Em Shogar, direção, velocidade e repetição mantêm o efeito sincronizado. Encerrar ou trocar a ação libera os efeitos encerrados, sem duplicar instâncias ao navegar.
- A navegação restaura os efeitos conforme o suporte de cada cena. Limitações de reconstrução ficam identificadas.

### 7. `feat/character-lab-collisions`

**Dependências** — Etapas 2, 4 e 5. A verificação conjunta com efeitos utiliza a etapa 6.

- Corpo físico, hurtbox e hitbox podem ser editados e visualizados separadamente. A hitbox aparece ativa apenas nas janelas configuradas.
- Uma edição de geometria compartilhada se reflete no efeito e na hitbox. Com formas independentes, alterar uma preserva a outra.
- O preview permite inspecionar os limites das janelas e as passagens repetidas sem aplicar dano. Janelas curtas atravessadas em um passo ficam cobertas por regressão.

### 8. `feat/character-lab-integration`

**Dependências** — Etapas 1 a 7.

- O gameplay usa diretamente os Resources salvos e o mesmo `CharacterAnimationPlayer`. Shogar apresenta poses, âncoras, efeitos e janelas equivalentes aos do Lab para a mesma ação, direção e instante.
- Ataques legados continuam funcionais. Ataques vinculados seguem a timeline sem um segundo relógio concorrente. A seleção da pose corporal preserva a execução simultânea e os cooldowns independentes.
- O combate mantém isolamento de alvos, políticas de acerto e modificadores, inclusive com geometria compartilhada. A integração é validada em gameplay interativo.

## Persistência e validação incremental

**Persistência desde a primeira etapa.** Editar uma cópia de trabalho isolada, inclusive nos sub-recursos mutáveis. Preservar referências compartilhadas intencionais dentro da cópia. Descartar restaura o estado salvo. Salvar explicitamente e recarregar deve reproduzir os valores, vínculos e dados anteriores que a etapa ainda não edita. Nunca gravar estado de execução ou modificar PNGs.

**Referência principal.** Usar `assets/characters/shogar/config/shogar_animations.tres` e as oito direções de `storm_eye`. Exercitar também uma ação sem configuração avançada, como `idle`. Usar cópias ou arquivos temporários nos testes de gravação para preservar a referência original.

**A cada etapa**

1. Adicionar regressões para o comportamento introduzido e executar apenas os testes afetados. Incluir salvar, recarregar e descartar para cada novo dado editável.
2. Preservar `tests/character_lab/test_character_lab_maintenance.gd`. Ao tocar no combate, selecionar as regressões pertinentes em `tests/combat/` e `tests/upgrades/`, incluindo janelas, isolamento, simultaneidade, cooldowns e modificadores.
3. Usar Godot 4.5.1 para as verificações aplicáveis de editor e inicialização em modo headless. Registrar comandos, quantidade de verificações, falhas, código de saída e avisos inesperados.
4. Validar visualmente no Lab e, quando integrado, no gameplay. Registrar separadamente o que foi observado e o que permanece pendente. O desenvolvedor executa a suíte completa antes de commits e merges.

## Fora do escopo inicial

- Edição destrutiva de sprites, alterações no pipeline de exportação do Blender ou mudanças nas convenções de escala e renderização.
- Execução de dano, cooldowns, debuffs ou políticas de acerto dentro do Lab.
- Reconstrução temporal universal de partículas e cenas arbitrárias.
- Migração obrigatória de ataques legados ou substituição dos sistemas de combate, equipamentos e upgrades.
- Editor completo de áudio, criação interna de cenas de partículas ou ferramenta genérica de animação para outros usos.

## Checklist de progresso

Marcar uma etapa somente após cumprir seus critérios de conclusão e registrar as validações aplicáveis.

- [x] Levantamento arquitetural, escopo e roadmap aprovados
- [ ] 1. Fundação e reprodução compartilhada
- [ ] 2. Comparação e Game Preview
- [ ] 3. Timeline
- [ ] 4. Âncoras direcionais
- [ ] 5. Eventos sincronizados
- [ ] 6. Efeitos e partículas
- [ ] 7. Colisões e janelas de ativação
- [ ] 8. Integração com gameplay
