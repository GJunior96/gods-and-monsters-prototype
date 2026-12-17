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

## Direção visual da interface

Os mockups orientam a organização da ferramenta a longo prazo. A partir da etapa 2, priorizar a área de trabalho, a legibilidade e o acesso aos controles existentes. As imagens não fixam dimensões, valores, quantidade de personagens ou funcionalidades. Evitar reproduzi-las pixel por pixel.

| Modo e referência | Organização do trabalho |
| --- | --- |
| [Edit](mockups/character-lab/edit-mode.png) | Selecionar personagem, animação e direção à esquerda. Editar o personagem no centro e mostrar no Inspector à direita as propriedades da seleção. |
| [Compare](mockups/character-lab/compare-mode.png) | Identificar cada preview na lista e no viewport com a mesma letra e destaque visual. Exibir os personagens lado a lado sobre chão e régua comuns. Distinguir ajustes individuais das opções gerais de visualização no Inspector. |
| [Game Preview](mockups/character-lab/game-preview-mode.png) | Manter a seleção à esquerda, destacar o enquadramento do jogo no centro e informar resolução e zoom efetivos à direita. Os valores ilustrados não substituem as configurações reais do gameplay. |

Manter a barra de modos no topo, com o modo ativo destacado. Preservar o viewport central livre de sobreposições dos painéis e a barra de reprodução imediatamente abaixo dele. Usar painéis redimensionáveis com componentes nativos do Godot, como `HSplitContainer` e `VSplitContainer`, quando adequados. Em janelas menores, permitir recolher ou rolar o conteúdo lateral sem bloquear os controles de reprodução e zoom.

Adotar tema escuro, compacto e consistente, com contraste e áreas de interação suficientes. Exibir somente ações funcionais. A timeline inferior entra na etapa 3, sem reservar espaço vazio na etapa 2. Adicionar trilhas e ferramentas contextuais conforme cada etapa for implementada. Reservar o refinamento estético para a integração final.

### Janela, renderização e apresentação

Abrir o Lab maximizado em janela redimensionável, com a interface na resolução disponível do monitor, independente da resolução interna do jogo. Usar containers responsivos e painéis redimensionáveis. Renderizar fontes, ícones e controles diretamente na interface. Isolar os personagens preferencialmente em um `SubViewport` exibido por um `SubViewportContainer`, com filtragem Nearest Neighbor para os sprites. Aplicar os ajustes de janela somente ao Lab, preservando as configurações globais e a portabilidade.

Em Edit e Compare, aproveitar toda a área central e permitir zoom livre da câmera. Em Game Preview, renderizar internamente com a resolução, a câmera e as configurações efetivas do gameplay. O zoom da câmera determina o enquadramento no mundo. A ampliação de apresentação afeta somente a imagem pronta, sempre com proporção preservada.

| Apresentação | Comportamento |
| --- | --- |
| Actual Size | Um pixel renderizado por pixel de tela. |
| Integer Scale | Maior fator inteiro que cabe na área disponível, com mínimo de 1×. |
| Fit to Viewport | Ajuste proporcional à área disponível, inclusive com redução ou escala fracionária. |

Quando 1× não couber, permitir percorrer a imagem em Actual Size e Integer Scale. Em Fit to Viewport, manter o quadro inteiro visível.

## Etapas e critérios de conclusão

A ordem abaixo é a sequência de entrega. As dependências indicam quais capacidades precisam estar disponíveis. Cada etapa também deve cumprir os critérios transversais de persistência e validação descritos ao final.

### 1. `feat/character-lab-foundation`

**Dependências** — Lab e Resources atuais.

- O Lab usa o `CharacterAnimationPlayer` com estado independente por instância. Seletores, velocidade, loop, pausa, avanço, retorno e slider continuam funcionais.
- A seleção carrega as texturas necessárias sob demanda. Uma ação configurada respeita FPS e loop. Uma ação sem configuração continua reproduzível.
- Em Shogar, os frames 1 e 105 de `storm_eye` correspondem aos índices 0 e 104. A edição permite descartar ou salvar explicitamente e reabrir a configuração sem perder os segmentos existentes.

### 2. `feat/character-lab-preview`

**Dependência** — Etapa 1.

- O Lab abre maximizado e redimensionável. A interface permanece nítida e independente do jogo. Edit e Compare ocupam a área central disponível. Em Game Preview, alternar entre Actual Size, Integer Scale e Fit to Viewport ou redimensionar painéis mantém a resolução interna, o zoom da câmera e a proporção da imagem. Validar também áreas menores que a resolução interna, filtragem dos sprites e ausência de alterações globais.
- A barra superior alterna entre Edit, Compare e Game Preview. Os painéis laterais são redimensionáveis. A barra abaixo do viewport mantém play/pausa, navegação por frames, loop e velocidade. FPS, zoom livre, salvar e descartar permanecem acessíveis.
- Em Edit, o painel esquerdo seleciona personagem, ação e direção. O Inspector permite ajustar a origem de chão por personagem. Salvar, reabrir e descartar preservam o comportamento das cópias de trabalho.
- Em Compare, é possível adicionar, selecionar, posicionar horizontalmente e remover previews. Cada um mantém personagem, ação, direção e estado de reprodução independentes com seu próprio `CharacterAnimationPlayer`. A barra controla o preview ativo. Trocar a seleção não reinicia os demais. Carregar texturas sob demanda apenas para as combinações em uso.
- Shogar e outro personagem aparecem simultaneamente sobre a mesma linha de chão, com origens configuráveis, grade de pixels e referência de 1 m equivalente a 45 pixels do mundo.
- Grade, chão e régua em metros e pixels podem ser alternados. Dimensões e margens transparentes dos PNGs não determinam a escala dos personagens. Manter densidade, diretório de personagens e referência da câmera configuráveis na integração do projeto.
- O Game Preview acompanha mudanças na resolução do projeto e no zoom da câmera de gameplay. Redimensionar os painéis preserva a proporção do enquadramento. Voltar à edição restaura o zoom livre, sem alterar escala, alinhamento ou estado de reprodução.
- Validar seleção e reprodução independentes, carregamento sob demanda, persistência da origem, alinhamento com PNGs de tamanhos distintos e alternância de modos. Conferir visualmente os três modos, inclusive com painéis estreitos. Enquanto só houver Shogar, usar duas instâncias e texturas sintéticas e registrar como pendente a comparação visual com outro personagem.

**Comportamento implementado na etapa 2**

- Edit grava FPS, loop e origem de chão na cópia de trabalho. Compare e Game Preview permitem experimentar FPS e loop por instância. Voltar a Edit restaura os valores configurados da ação. A origem de chão pertence ao personagem e é compartilhada entre previews dele.
- Quando não há origem salva, o Lab usa a base visível do primeiro frame da ação inicial, preferindo `idle`. O valor é relativo ao centro do sprite e pode ser corrigido no Inspector antes de salvar. Sombras ou acessórios abaixo dos pés podem afetar a estimativa.
- Em Edit e Compare, usar a roda para zoom, arrastar com o botão central para deslocar a câmera e clicar duas vezes com esse botão para recentralizar. Em Game Preview, arrastar com o botão esquerdo para percorrer uma imagem maior que o painel.

**Validação da etapa 2** — No Godot 4.5.1, as três suítes do Lab passaram em 86 verificações, incluindo 34 da etapa 2. Editor e inicialização headless concluídos. Capturas renderizadas confirmaram os três modos, duas instâncias de Shogar e a separação entre janela e resolução interna. A abertura maximizada foi verificada em 2512 × 1417 e o redimensionamento em 1200 × 720 e 640 × 360. Permanecem pendentes a avaliação interativa dos controles e a comparação visual com um segundo personagem real.

### 3. `feat/character-lab-timeline`

**Dependência** — Etapa 1.

- É possível editar intervalos, velocidades, curvas e repetição por quantidade ou duração. Os dois modos de aceleração produzem progressões distintas e a duração expirada conclui a passagem atual por padrão.
- A configuração existente de `storm_eye` percorre 1–22, depois 23–102 três vezes e finalmente 103–105 uma vez, encerrando sem loop. A curva intermediária respeita Ease In e velocidade final de 6×.

**Comportamento implementado na etapa 3**

- Em Edit, abrir ou recolher o painel inferior pelo botão Timeline. Clicar na régua pausa a reprodução e posiciona o indicador no frame de origem. Selecionar um bloco abre suas propriedades no Inspector. O botão de criação usa o intervalo livre a partir do indicador ou o primeiro espaço disponível. Para inserir em uma ação já coberta, reduzir ou remover um bloco. Lacunas rodam a 1×.
- A régua usa frames de origem a partir de 1. O indicador retorna ao início do segmento em cada passagem, enquanto o tempo efetivo do ciclo continua avançando. Buscar dentro do mesmo segmento conserva a passagem atual. Entrar em outro segmento pela régua seleciona a primeira passagem.
- Original usa a sequência natural no FPS base. Configurada aplica os segmentos. As durações representam um ciclo a 1×, sem o multiplicador temporário do preview. Compare oculta o painel e Game Preview permite consultar a trilha sem editar segmentos.
- O `CharacterAnimationPlayer` integra a curva de velocidade no tempo para calcular o avanço e a duração. Por padrão, a quantidade indica o total de passagens e a curva reinicia em cada uma. No modo contínuo por duração, a velocidade final permanece até a passagem em curso terminar. As edições usam a cópia de trabalho e exigem salvamento explícito.

**Validação da etapa 3** — No Godot 4.5.1, as quatro suítes do Lab passaram em 163 verificações, incluindo 77 da timeline. Editor e inicialização headless concluídos. Em `storm_eye`, a 24 FPS, foram confirmadas 265 ocorrências de frames, duração original de 4,375 s e efetiva de aproximadamente 4,792 s. Capturas renderizadas em 1200 × 720 e 640 × 360 permitiram revisar o painel e o layout compacto. A avaliação manual da navegação, fluidez e edição no Inspector permanece pendente.

### 4. `feat/character-lab-anchors`

**Dependências** — Etapas 2 e 3.

- É possível criar, mover e remover keyframes visualmente por nome e direção. A posição coincide com as chaves e interpola entre elas.
- Em duas direções de Shogar, editar uma preserva a outra. Pausar e navegar até o mesmo ponto reproduz a posição observada durante a execução.

**Comportamento implementado na etapa 4**

- Em Edit, criar uma âncora pelo nome no painel esquerdo. A primeira chave nasce na origem de chão do personagem, no frame e direção ativos. Arrastar o marcador ou editar posição, rotação ou camada pelo Inspector pausa a reprodução e cria uma chave quando necessário. As coordenadas são locais, em pixels do mundo, com X positivo à direita e Y positivo para baixo.
- Na mesma ação, selecionar uma âncora em outra direção e usar **+ Chave aqui** para configurar essa direção. Renomear e excluir uma âncora afetam todas as direções da ação. Excluir uma chave afeta só a direção atual. Para apagar a última chave da âncora, usar a exclusão completa com confirmação. Salvar e descartar seguem o fluxo de cópias de trabalho.
- A timeline agrupa as linhas de âncoras no botão **Âncoras**. Os losangos indicam frames de origem e permitem navegar até as chaves. A repetição de segmentos reutiliza as mesmas chaves. Ocultar marcadores é uma preferência visual da sessão. Compare e Game Preview permitem visualização sem edição, com marcadores ocultos por padrão em Game Preview.
- `CharacterAnimationPlayer.get_anchor(nome)` fornece posição, rotação em graus e camada para o instante atual, ou `null` quando faltam chaves nessa direção. A posição interpola linearmente, a rotação segue o menor caminho angular e a camada muda na chave seguinte. Fora do intervalo, permanece a pose da chave mais próxima.

**Validação da etapa 4** — No Godot 4.5.1, as cinco suítes do Lab passaram em 223 verificações, incluindo 60 da etapa 4. Editor e inicialização headless concluídos. Foram testadas as três passagens de `storm_eye`, as direções sul e leste, o arraste com câmera deslocada, a edição na timeline e a persistência temporária. Capturas em 1200 × 720 e 640 × 360 permitiram revisar a disposição dos controles. A avaliação manual de precisão, fluidez e legibilidade permanece pendente.

### 5. `feat/character-lab-events`

**Dependência** — Etapa 3.

- Eventos acompanham velocidade, aceleração, repetição e loop. Um avanço que atravessa vários gatilhos preserva a ordem e evita perdas ou duplicações.
- No trecho repetido de `storm_eye`, um evento interno configurado para todas as passagens dispara três vezes. As políticas de primeira e última passagem disparam uma vez cada, na passagem correta.
- A navegação manual não executa sinais de gameplay nem aplica acertos.

**Comportamento implementado na etapa 5**

- Em Edit, usar **+ Evento aqui** no painel esquerdo para criar um evento no frame de origem atual. No Inspector, editar identificador único por ação, frame, tipo, política, habilitação e parâmetros como objeto JSON. Salvar e descartar usam a cópia de trabalho. O tipo identifica a intenção do evento. A emissão não instancia cenas nem executa áudio, colisões ou combate.
- Na timeline, o botão **Eventos** alterna a trilha de triângulos. Ao passar o mouse, aparecem os identificadores do frame. Cliques sucessivos no mesmo marcador alternam entre os eventos coincidentes. A emissão destaca temporariamente os marcadores.
- Na barra superior, **Eventos** abre o histórico do preview selecionado em Edit, Compare e Game Preview. O contador inclui todos os disparos desde a última limpeza ou troca de personagem. A lista mantém os 100 mais recentes. Limpar o histórico não reinicia as políticas de emissão.
- O sinal local `CharacterAnimationPlayer.event_triggered` informa identificador, tipo, parâmetros, ação, direção, frame de origem, segmento, passagem, ciclo e instante no ciclo. O avanço natural inclui os gatilhos de chegada e exclui os de saída. Eventos no mesmo frame seguem a ordem de configuração. O frame 1 dispara no primeiro avanço positivo e ao entrar em um novo ciclo.
- As políticas abrangem toda passagem, primeira passagem, última passagem, uma vez por ciclo e uma vez por reprodução. O loop inicia outro ciclo. Pausa e navegação preservam os registros de disparo único. Reiniciar a reprodução limpa esses registros. Buscar um frame ou alterar a configuração não dispara eventos retroativos.

**Validação da etapa 5** — No Godot 4.5.1, as seis suítes do Lab passaram em 282 verificações, incluindo 59 de eventos. Editor e inicialização headless concluídos. Em cópias de `storm_eye`, os testes verificaram ordem e políticas a 10, 30, 60 e 120 Hz, múltiplos ciclos em um avanço e as 265 ocorrências de frames a 6× e 10 Hz com as duas formas de aceleração. Capturas em 1200 × 720 e 640 × 360 permitiram revisar a interface. A avaliação manual da navegação, edição e legibilidade dos disparos permanece pendente.

### 6. `feat/character-lab-effects`

**Dependências** — Etapas 4 e 5.

- Efeitos com duração possuem intervalos próprios em `AnimationConfig.effects`. Eventos pontuais continuam independentes. Não é preciso criar pares de eventos para abrir e fechar cada intervalo.
- Em Shogar, direção, velocidade e repetição mantêm o efeito sincronizado. Encerrar ou trocar a ação libera os efeitos encerrados, sem duplicar instâncias ao navegar.
- A navegação restaura os efeitos conforme o suporte de cada cena. Limitações de reconstrução ficam identificadas.

**Funcionalidades concluídas na etapa 6**

- Criar, selecionar, editar e remover efeitos por ação, com identificador único, cena `PackedScene`, trilha individual na timeline e Inspector contextual. Salvar, recarregar e descartar preservam os dados da configuração e mantêm o estado de execução separado por preview.

- Em Edit, pausar no frame desejado e usar **+ Efeito aqui**. Escolher uma cena visual confiável com raiz `Node2D` (.tscn ou .scn), sem corpos, áreas, câmeras, viewports ou CanvasLayer. Scripts da cena podem executar ao instanciar. Selecionar pela lista ou pela trilha **FX** e editar no Inspector. **Habilitado** integra a cópia de trabalho e o salvamento explícito. **Ver efeitos** e **Visível no preview** afetam apenas a visualização local.
- `CharacterAnimationPlayer` calcula o intervalo a partir do frame de origem (base 1), incluindo o início e excluindo o fim. A duração em frames acompanha a curva e conta os frames de cada passagem. Em segundos, acompanha o tempo efetivo do player. A velocidade global e a pausa afetam ambas. O Inspector mostra a duração efetiva da ocorrência e a passagem de início.
- As cinco políticas de eventos determinam os inícios elegíveis. Por padrão, uma nova ocorrência substitui a anterior e o fim da ação encerra os intervalos. Um avanço que atravessa o intervalo inteiro não cria uma instância atrasada. A navegação consulta o estado visual sem emitir eventos.
- Cada preview tem seu `CharacterEffectPlayer`. O efeito segue a origem de chão ou a âncora interpolada, com offset local, escala, rotação e camada. O modo Detached fixa a pose inicial no mundo. A ausência da âncora na direção atual suspende o efeito. Renomear a âncora atualiza os vínculos.
- Ao navegar, sprites animados usam os pesos dos frames e clips atribuídos ao `AnimationPlayer` usam busca temporal. Partículas reiniciam de forma aproximada. Shaders podem receber o parâmetro local `effect_time` em segundos. O relógio global do shader e scripts arbitrários não têm reconstrução garantida.

**Validação da etapa 6** — Godot 4.5.1, sete suítes do Lab, 333 verificações, incluindo 51 de efeitos, zero falhas. Editor e inicialização headless concluídos. A cópia temporária de `storm_eye` cobriu as passagens aceleradas, o trecho final, vínculos, edição e persistência. Capturas automatizadas permitiram revisar Edit e Game Preview. A reconstrução de partículas de GPU continua aproximada.

#### 6.1. Efeitos independentes

- **Attached** acompanha a origem ou âncora. **Detached** captura a pose de lançamento. **Traveling** usa essa pose e simula deslocamento linear em px/s, com ângulo relativo à orientação inicial. O Lab calcula a posição pela idade em segundos efetivos, inclusive ao navegar para trás. O movimento real continua reservado ao sistema de projéteis. Resources antigos com `follow = false` são lidos como Detached.
- **Concluir após ação** permite que efeitos em segundos terminem após o corpo. **Sobrepor passagens** mantém instâncias simultâneas da mesma configuração, com idades e poses próprias. As duas opções são independentes e desativadas por padrão.
- O preview dura até o fim do corpo ou da última ocorrência persistente elegível, o que vier por último. A régua mantém os frames de origem e acrescenta **Após ação** em segundos. Em previews estendidos, o slider percorre o tempo efetivo completo, incluindo repetições. O loop respeita o fim do preview. Reiniciar limpa instâncias e políticas de disparo único. Trocar manualmente de ação ou personagem encerra a sessão anterior.
- Na extensão, o Lab mostra `idle` sem emitir eventos nem substituir a ação editada. Sem idle, mantém o último frame. Attached usa a âncora correspondente do idle quando disponível e conserva a última pose corporal nos demais casos.

**Validação da etapa 6.1** — Godot 4.5.1, oito suítes do Lab, 367 verificações, incluindo 34 de efeitos independentes, zero falhas. Editor e inicialização headless concluídos. Em cópia de Shogar, WindBlast V5 de 2 s iniciado no frame 103 de `storm_eye` prolongou o preview em 1,875 s. Capturas em Edit e Game Preview permitiram conferir a extensão e o idle. A validação prática com WindBlast V5 de Shogar confirmou o funcionamento do preview estendido. A cobertura manual de partículas de GPU e de todas as combinações nos três modos não foi registrada.

**Compatibilidade da etapa 6** — O Lab originalmente salvava `preview_speed` e `preview_angle_degrees`. A etapa 8.4 preserva a leitura desses campos e compartilha os parâmetros de Traveling com o gameplay.

### 7. `feat/character-lab-collisions`

**Dependências** — Etapas 2, 4 e 5. A verificação conjunta com efeitos utiliza a etapa 6.

- Corpo físico, hurtbox e hitbox podem ser editados e visualizados separadamente. A hitbox aparece ativa apenas nas janelas configuradas.
- Permitir que a hitbox acompanhe a trajetória simulada de cada ocorrência de um efeito móvel, inclusive após o fim da ação corporal. A posição deve coincidir ao reproduzir, pausar e navegar até o mesmo instante.
- Configurar a janela ativa de dano independentemente da duração visual. Validar com o WindBlast V5 ainda visível e em movimento após a desativação da hitbox.
- Uma edição de geometria compartilhada se reflete no efeito e na hitbox. Com formas independentes, alterar uma preserva a outra.
- O preview permite inspecionar os limites das janelas e as passagens repetidas sem aplicar dano. Janelas curtas atravessadas em um passo ficam cobertas por regressão.

**Implementação da etapa 7**

- Em Edit, criar e nomear múltiplas formas, arrastar o centro e redimensionar pela alça. O Inspector permite ajuste numérico e rotação. Compare e Game Preview permitem inspeção. A visibilidade de cada categoria é independente da habilitação salva.
- Corpo e hurtbox aceitam círculo, retângulo e cápsula. O padrão do personagem pode ser substituído por animação e depois por direção, por categoria. Restaurar a herança remove a substituição local. Hitboxes começam na animação e também aceitam arco e cone.
- A trilha Áreas usa intervalos com início inclusivo e fim exclusivo. Origem e âncora usam frames de origem a partir de 1. Efeitos usam segundos desde cada lançamento. Ao desvincular um efeito, uma janela inteiramente posterior à ação passa para o último frame, com aviso.
- A hitbox acompanha a transformação do efeito mesmo com a visualização oculta. Para efeitos independentes em segundos, o preview cobre também o fim da última janela. O WindBlast V5 mantém geometria própria. O compartilhamento opcional de `ShapeData` atende a arcos e cones com cena visual de raiz `Polygon2D`.
- Validação no Godot 4.5.1 com `--headless --path .`, editor (`--editor --quit`), inicialização (`--quit-after 120`) e nove cenas de testes do Character Lab (`--fixed-fps 60 --quit-after 300`). Foram 404 verificações, incluindo 37 de colisões, zero falhas e saída 0. Capturas de Edit e Game Preview conferidas com Shogar e WindBlast V5.

### 8. `feat/character-lab-integration`

**Dependências** — Etapas 1 a 7.

- Refinar o tema, a hierarquia visual, os espaçamentos e a consistência entre os três modos com base nos mockups e na validação de uso.
- O gameplay usa diretamente os Resources salvos e o mesmo `CharacterAnimationPlayer`. Shogar apresenta poses, âncoras, efeitos e janelas equivalentes aos do Lab para a mesma ação, direção e instante.
- Estabelecer uma única fonte de verdade para a velocidade e a direção compartilhadas. Reaproveitar os valores configurados no Lab sem manter cópias concorrentes em `AnimationEffect` e `AttackData`. O Lab simula a trajetória e o sistema de projéteis executa o deslocamento real no gameplay, uma única vez.
- Tratar separadamente duração visual, tempo de vida do projétil, alcance e janela de dano. Conforme a configuração do ataque, permitir que o efeito continue após o fim da animação corporal ou da janela de dano, sem prolongar a possibilidade de acerto.
- Aplicar modificadores e upgrades aos valores efetivos de movimento, preservando os Resources originais. Validar com WindBlast V5 que um aumento de velocidade altera a trajetória sem acelerar a animação interna do vento nem alterar sua duração, salvo configuração explícita.
- Ataques legados continuam funcionais. Ataques vinculados seguem a timeline sem um segundo relógio concorrente. A seleção da pose corporal preserva a execução simultânea e os cooldowns independentes.
- O combate mantém isolamento de alvos, políticas de acerto e modificadores, inclusive com geometria compartilhada. A integração é validada em gameplay interativo.

#### Plano aprovado de integração

Manter as oito subetapas na mesma branch, com commits separados. Validar cada entrega antes de iniciar a próxima. Preservar a portabilidade do Lab e as responsabilidades de `AttackPattern`, `HitPolicy`, `EquipmentManager` e `UpgradeManager`. Não adicionar gerenciadores globais.

| Subetapa | Depende de | Entrega e critério de validação |
|---|---|---|
| 8.1 Reprodução compartilhada | 1–7 | Usar o mesmo carregador direcional sob demanda, Resources e relógio do Lab. Conferir chão, escala, FPS, frames, aceleração, repetições e transições de idle, caminhada e pose de ataque. A apresentação deve servir ao protagonista, inimigos e deuses. A cena escolhe o personagem. |
| 8.2 Execuções independentes | 8.1 | Vincular opcionalmente `AttackData` à ação. Cada execução avalia sua timeline, âncoras e eventos mesmo sem prioridade corporal. Validar simultaneidade, identidade estável por arma, cooldowns independentes e caminho legado. |
| 8.3 Continuidade visual | 8.2 | Reutilizar `CharacterEffectPlayer` com Attached, Detached e vínculo de Traveling ao movimento externo. Verificar transições, sobreposição, políticas de repetição e liberação por instância. |
| 8.4 Movimento e projétil linear | 8.3 | Renomear `preview_speed` e `preview_angle_degrees` ao promover os parâmetros a dados compartilhados, mantendo a leitura dos Resources antigos. Validar pose de lançamento, trajetória única, alcance e tempos independentes. Padrões indisponíveis continuam sem consumir cooldown ou emitir ataque. |
| 8.5 Colisões físicas | 8.1, 8.2, 8.4 | Aplicar corpo, hurtbox e hitboxes com herança, formas compartilhadas ou próprias, vínculos e fallback legado. Preservar máscaras, histórico de alvos por execução e políticas de acerto. Testar janelas atravessadas e trajetórias rápidas entre passos físicos. |
| 8.6 Modificadores e upgrades | 8.4, 8.5 | Compor valores efetivos sem alterar os originais ou execuções iniciadas. Testar ataques adicionais elegíveis, modificadores globais e locais, reconstrução sem acúmulo e preservação de cooldowns. |
| 8.7 Wind Burst completo | 8.1–8.6 | Reaproveitar as configurações disponíveis do WindBlast V5 de Shogar. Validar lançamento, hitbox móvel, impacto, retorno a idle, upgrade de velocidade, múltiplas rajadas e Slash simultâneo nas oito direções. Preservar `storm_eye`. |
| 8.8 Acabamento do Lab | 8.7 | Conferir os três modos com os mockups, revisar hierarquia, espaçamento, redimensionamento, Inspector, trilhas, vínculos e avisos de configuração. Preservar resolução independente e controles funcionais. |

**Validação temporária da 8.1.** Em `main.tscn`, o nó opcional `Player/BodyAnimation` seleciona Shogar. A pose `storm_eye` acompanha o sinal de ataque para validar a reprodução corporal. O Slash mantém seus próprios tempos e efeitos. Sem apresentação configurada ou sem sprites, o jogador mantém o visual anterior. O Lab e o gameplay usam a mesma convenção de frames de origem a partir de 1 e índices internos a partir de 0.

**Verificações da 8.1.** Godot 4.5.1 com `--headless --path .`, editor (`--editor --quit`) e inicialização (`--quit-after 120`). As dez cenas do Lab, execução e direção de ataques e inicialização dos atributos do jogador somaram 765 verificações, zero falhas e saída 0. Com `--fixed-fps 60`, usar `--quit-after 300` nas cenas de teste e 900 para direção de ataques, que excedeu o limite inicial. A comparação com Shogar incluiu textura, frame, progresso e passagem em cinco instantes nas oito direções. Capturas da cena principal conferidas em 640 × 360. Validação manual concluída pelo desenvolvedor.

**Execuções da 8.2.** Em `AttackData`, deixar `animation_action` vazio mantém a execução legada. Com um vínculo válido, `MeleeAttack` inicia uma `AttackExecution` por disparo, com direção capturada e um `CharacterAnimationPlayer` independente do sprite. Cada execução completa um ciclo com todas as passagens configuradas. O maior `pose_priority` escolhe a apresentação e o empate favorece a execução mais antiga. As demais continuam avaliando tempo, âncoras e eventos. O corpo volta a exibir a execução sobrevivente no frame corrente.

Um vínculo indisponível não consome cooldown nem conta como disparo. A arma expõe `execution_started` para acompanhar o relógio de cada execução. O caminho vinculado ainda é temporal. Não instancia a cena legada de dano. Efeitos e hitboxes vinculados entram nas subetapas 8.3 e 8.5. A espada original permanece sem vínculo.

**Verificações da 8.2.** Godot 4.5.1 com `--headless --path .`, editor (`--editor --quit`), inicialização (`--quit-after 120`) e 24 cenas relacionadas (`--fixed-fps 60 --quit-after 900`). Foram 1.015 verificações, incluindo 33 do novo teste, zero falhas e saída 0. Os avisos de vínculo ausente são esperados nos casos negativos.

Para validação interativa, executar `res://tests/combat/test_linked_attacks.tscn -- manual` com os assets de Shogar. A cena usa cópias em memória. Conferir o Slash legado, a pose curta de `wind_blast`, o evento de `storm_eye` no frame 3 enquanto oculto e a retomada dessa ação até voltar à locomoção. A sequência foi verificada em modo headless e validada manualmente pelo desenvolvedor.

**Continuidade visual da 8.3.** Cada execução vinculada sincroniza seu próprio `CharacterEffectPlayer`, mesmo quando outra pose está visível. A apresentação local também reproduz as trilhas de locomoção e poses avulsas. Ao terminar a ação, somente efeitos em segundos com `finish_independently` continuam até o fim da duração visual. A mesma instância conserva a idade, inclusive a fração do passo que ultrapassou o fim da ação. Cancelar uma execução libera seus efeitos ativos. Remover o personagem libera também os visuais remanescentes.

Attached acompanha a âncora da ação e pode seguir a âncora de mesmo nome na pose seguinte. Detached mantém a transformação mundial de lançamento. Traveling aceita uma transformação externa por ocorrência com `follow_travel`. Sem fonte conserva a pose inicial e, ao perder a fonte, mantém a última transformação recebida. O deslocamento do projétil pertence à 8.4.

**Verificações da 8.3.** Godot 4.5.1 com `--headless --path .`, editor (`--editor --quit`), inicialização (`--quit-after 120`) e 15 cenas relacionadas (`--fixed-fps 60 --quit-after 900`). Foram 616 verificações, incluindo 30 novas, zero falhas e saída 0. Capturas em 640 × 360 confirmaram a continuidade do WindBlast V5 após o retorno a idle e o desaparecimento ao final. Para conferir interativamente, executar `res://tests/combat/test_attack_effects.tscn -- manual` com os assets de Shogar. A demonstração configura as trilhas em memória e permite repetir o ataque após 2,5 s. Validação manual concluída pelo desenvolvedor.

**Movimento e projétil linear da 8.4.** Configurar a trilha Traveling no Lab. `AnimationEffect.travel_speed` (px/s) e `travel_angle_degrees` (relativo à orientação inicial) são a fonte comum. A leitura aceita os nomes anteriores. O salvamento explícito usa somente os novos nomes. O Lab simula a trajetória sem aplicar limites específicos do ataque.

Em `AttackData`, selecionar `ProjectileAttack`, informar `animation_action`, `projectile_effect_id`, `projectile_range` (px) e `projectile_lifetime` (s). Velocidade, alcance e vida devem ser positivos. O lançamento captura a pose mundial da âncora, offset e rotação. A direção do ataque seleciona os sprites e as âncoras direcionais, sem somar novamente o ângulo de mira. As passagens seguem a política da trilha, inclusive quando o passo atravessa um lançamento. Sem sobreposição, o próximo lançamento substitui o anterior.

Durante a ação o projétil usa o tempo da timeline. Depois continua em física até atingir o alcance ou o limite de vida, o que ocorrer primeiro. A cena visual pode acabar antes ou permanecer na última pose durante a dissipação. Colisões e modificadores pertencem às subetapas 8.5 e 8.6.

**Verificações da 8.4.** Godot 4.5.1 com `--headless --path .`, editor (`--editor --quit`), inicialização (`--quit-after 120`) e 18 cenas relacionadas a 60 FPS fixos, com limite de 300 frames para efeitos independentes e 900 para as demais. Foram 786 verificações, incluindo 39 do projétil, zero falhas e saída 0. Capturas em 640 × 360 conferidas antes e depois do retorno a idle, no limite de alcance e após a dissipação. Para validação interativa, executar `res://tests/combat/test_linear_projectile.tscn -- manual` com os assets de Shogar. A demonstração usa cópias em memória, 140 px/s, alcance de 210 px, vida máxima de 3 s e visual de 2 s. Esses valores servem apenas ao teste. Validação manual concluída pelo desenvolvedor.

**Colisões físicas da 8.5.** Corpo e hurtbox seguem a pose apresentada, com herança por personagem, animação e direção. A ausência de configuração mantém as formas originais da cena. Um grupo vazio desativa a categoria. As máscaras do personagem são preservadas.

Cada execução vinculada resolve suas hitboxes pelo próprio relógio e compartilha o histórico de alvos entre formas, repetições e projéteis da execução. O combate aplica a política de acerto com a máscara definida em `AttackData.hit_mask`. As janelas usam frames de origem ou segundos desde o lançamento do efeito. Janelas corporais atravessadas entre passos usam uma pose intermediária. O projétil linear consulta o trecho percorrido dentro da janela ativa, limitado pelo alcance e pela vida física. O retorno ao idle e o fim do visual podem ocorrer antes do último acerto.

**Verificações da 8.5.** Godot 4.5.1 em modo headless, editor, inicialização e 20 cenas relacionadas a 60 FPS fixos. Foram 948 verificações, incluindo 19 de colisões vinculadas, zero falhas e saída 0. Para validação manual com Shogar, executar `res://tests/combat/test_linked_collisions.tscn -- manual`. A cena configura o WindBlast V5 em memória. Apenas os dois alvos centrais devem cair, o segundo após o retorno ao idle.

**Modificadores e upgrades da 8.6.** `ProjectileSpeedModifier` aplica bônus em px/s e multiplicadores aos projéteis vinculados. A composição efetiva de `AttackData` guarda apenas os ajustes. A velocidade-base vem de `AnimationEffect.travel_speed`. O ataque fixa o fator ao iniciar, inclusive para lançamentos posteriores da mesma execução. Modificadores locais afetam os ataques originais da arma. Os globais também afetam os adicionais elegíveis. O movimento respeita alcance e vida máxima sem acelerar a timeline, a animação interna ou as janelas de dano.

**Verificações da 8.6.** Godot 4.5.1 em modo headless, editor, inicialização e 11 cenas a 60 FPS fixos. Foram 262 verificações, incluindo 22 da nova cena, zero falhas e saída 0. Para comparar as rajadas, executar `res://tests/upgrades/test_projectile_speed.tscn -- manual` com Shogar. O upgrade de teste é aplicado após o início da primeira execução e antes do lançamento. As rajadas percorrem 210 px a 140 e 280 px/s, respectivamente, mantendo o visual por 2 s. O Resource de teste fica fora do catálogo de progressão do jogo.

**Wind Burst da 8.7.** `scenes/player/shogar_validation.tscn` equipa uma cópia da espada com o Slash original e `data/combat/wind_burst.tres`. A ação é `wind_blast`, com trilha Traveling `wind_blast_v5`. A montagem prioriza a ação salva no Lab. Na validação, o arquivo de Shogar continha apenas `storm_eye`, então a cena acrescenta `data/combat/shogar_wind_blast.tres` a uma cópia em memória quando falta a ação. A cena principal, a espada inicial e os arquivos em assets permanecem inalterados.

A referência usa a cena WindBlast V5, oito orientações do anchor `launch`, lançamento no frame de origem 9 e hitbox na frente da rajada entre 0,13 e 1,15 s desde o lançamento. A velocidade inicial é 140 px/s, o alcance é 175 px, a vida máxima é 2,5 s e o visual dura 2 s. São valores para validação. O upgrade dobra a velocidade apenas na segunda execução de cada par.

**Verificações da 8.7.** Godot 4.5.1, editor, inicialização, dez regressões headless e cenário integrado com renderização em 640 × 360. Foram 701 verificações, incluindo 139 no cenário integrado, zero falhas e saída 0. Conferidas capturas da origem, sobreposição e trajetórias verticais. Para repetir, executar `res://tests/combat/test_wind_burst.tscn -- manual` sem tocar nos controles durante os primeiros 27 s. Em cada direção, o Slash elimina um alvo próximo por disparo. O alvo distante recebe o primeiro impacto após o retorno a idle e cai com o segundo. Ao final, a câmera volta ao centro e o controle continua disponível. Para automação a 60 FPS fixos, usar limite de 2100 frames sem o argumento manual.

**Acabamento e usabilidade da 8.8.** Manter as entregas na branch de integração e validar cada uma antes da próxima. Implementar o histórico antes da edição direta para que cada arraste possa ser cancelado ou desfeito como uma única operação.

**8.8.1 — Seletor de direções.** Em Edit, Compare e Game Preview, o painel esquerdo usa a mesma grade 3 × 3 com centro vazio. As setas indicam as oito direções, com Norte acima, seleção azul e direções indisponíveis desabilitadas. O tooltip identifica nome e sigla. A seleção acompanha o preview ativo. Em janelas baixas com a timeline aberta, rolar o painel esquerdo para acessar a grade.

**Verificações da 8.8.1.** Godot 4.5.1, editor e inicialização headless. Manutenção, preview e fundação somaram 117 verificações, zero falhas e saída 0. Cliques simulados e capturas em 1200 × 720 e 640 × 360 confirmaram a seleção nos três modos.

**8.8.2 — Estado de reprodução.** Mudar a direção preserva o tempo efetivo (limitado à duração disponível), a passagem e o ciclo sem repetir eventos. A apresentação é reconstruída inclusive durante efeitos após o retorno a idle. Trocar de ação ou personagem volta ao início mantendo Play/Pause e a direção, com preferência por Sul e depois pela primeira direção disponível quando necessário. O carregamento de personagem prioriza idle. Seleção de âncoras, eventos, efeitos e colisões e mudanças de zoom não deslocam o relógio. A régua e o Frame Slider continuam disponíveis para navegação explícita. O descarte mantém a reinicialização da reprodução.

**Verificações da 8.8.2.** Godot 4.5.1 headless, editor, inicialização e dez cenas do Lab a 60 FPS fixos. Foram 531 verificações, zero falhas e saída 0 após corrigir a retomada no descarte. Cobertura com Shogar em passagem acelerada de `storm_eye`, extensão de efeito móvel, seleção nos editores, políticas de eventos e direções ausentes em dados de teste. O ambiente possui apenas Shogar. A troca entre personagens distintos ainda requer validação com outro conjunto de sprites.

**8.8.3 — Navegação temporal.** Em Edit e Game Preview, a régua usa segundos efetivos em toda a composição, incluindo as extensões de efeitos e hitboxes. As divisões internas dos segmentos indicam passagens. Marcadores e intervalos acompanham as curvas, repetições e políticas configuradas. O Frame Slider percorre exclusivamente os frames de origem, mesmo em composições estendidas. A seleção nas trilhas continua separada da navegação.

Clicar ou arrastar na régua suspende o avanço durante o gesto e reconstrói a apresentação sem emitir eventos. Ao soltar, o preview retoma o estado anterior. No fim de uma composição sem loop, permanece no último instante. Snap aproxima o cursor do limite de frame mais próximo durante a ação corporal. Após a ação, a navegação continua livre. Usar os botões − e + ou Ctrl + roda para zoom temporal, Shift + roda ou a barra horizontal para rolar e Enquadrar para ver toda a composição. A régua permanece visível ao rolar as trilhas verticalmente.

**Verificações da 8.8.3.** Godot 4.5.1 com `--headless --path .`, editor, inicialização e dez cenas do Lab com `--fixed-fps 60 --quit-after 300`. Foram 550 verificações, zero falhas e saída 0. Capturas em 1200 × 720 e 640 × 360 com `storm_eye` e efeitos temporários confirmaram o enquadramento, os indicadores e a régua fixa. A edição direta das barras e marcadores permanece na 8.8.5.

**8.8.4 — Histórico e atalhos.** O Lab usa `UndoRedo` do Godot com até 100 operações por cópia de trabalho. Slots do mesmo personagem compartilham o histórico e a configuração, mantendo relógios independentes. Ao trocar de personagem, o histórico anterior permanece disponível enquanto outro slot usar aquela cópia. Descartar ou recarregar cria um histórico novo. Salvar com sucesso marca o ponto limpo sem apagar a pilha. Desfazer além desse ponto volta a indicar mudanças pendentes.

O histórico reúne edições de chão, FPS, loop persistente, segmentos, âncoras, eventos, efeitos e colisões. Arrastes são agrupados até soltar o botão. As versões preservam as referências compartilhadas de geometria. Selecionar, navegar, trocar direção, ajustar o zoom e controlar a reprodução são operações temporárias. Os botões na barra superior permitem desfazer e refazer sem usar o teclado.

Com o foco fora dos controles que tratam as teclas localmente, usar Espaço para Play/Pause, ← e → para frames, Home e End para os extremos da composição, Ctrl + S para salvar, Ctrl + Z para desfazer e Ctrl + Shift + Z ou Ctrl + Y para refazer. Escape cancela o arraste de âncora, colisão ou playhead, ou reverte a edição de texto ativa no Inspector. Campos de texto e numéricos preservam os atalhos locais.

**Verificações da 8.8.4.** Godot 4.5.1 headless, editor, inicialização e 11 cenas do Lab a 60 FPS fixos, com limite de 300 frames. Foram 591 verificações, incluindo 41 de histórico, zero falhas e saída 0. Cliques simulados em 640 × 360 confirmaram o acesso aos botões e a transição entre estados limpo e pendente. Validar interativamente operações contínuas, o foco dos campos e a edição em múltiplos slots.

**8.8.5 — Edição direta na timeline.** Em Edit, arrastar um marcador de evento ou chave de anchor altera o frame de origem em todas as passagens. A seleção simples preserva o relógio. A edição pausa o preview e mostra frame, tempo efetivo, passagem e duração quando aplicável. Esc cancela e restaura a reprodução anterior. Cada arraste confirmado ocupa um passo no histórico.

O centro das barras move o intervalo. As bordas ajustam segmentos e janelas de hitbox. Nos efeitos, a borda direita altera a duração na unidade configurada. Para prolongar o visual além do corpo, usar segundos e término independente. As janelas vinculadas permanecem relativas ao lançamento. Os segmentos respeitam os vizinhos e mantêm a aceleração e as repetições. A escala temporal do início do gesto orienta o arraste até soltar. Os Inspectors continuam disponíveis para ajustes precisos.

**Verificações da 8.8.5.** Godot 4.5.1 headless, editor e inicialização com saída 0. As 12 cenas do Lab somaram 614 verificações, incluindo 23 de edição direta. Colisões vinculadas somaram outras 19, sem falhas. Validar manualmente as alças com zoom, as passagens de `storm_eye`, os efeitos e as janelas do Wind Burst, Esc e Undo/Redo.

**8.8.6 — Proteção e acabamento.** O título indica alterações pendentes em qualquer slot e o seletor identifica as cópias afetadas. Salvar e Descartar permanecem acessíveis no rodapé lateral. Descartar pede confirmação para o personagem ativo e afeta seus slots compartilhados. Fechar a janela do Lab independente pede confirmação para todos os personagens pendentes. Cancelar preserva a edição e o histórico. A proteção depende do pedido normal de fechamento da janela e não cobre encerramento forçado pelo editor ou pelo sistema.

Os três modos compartilham o destaque do modo ativo, os avisos e as dicas de uso. A timeline destaca a linha selecionada e seu nome. O painel informa o resultado da gravação, problemas de configuração e efeitos ativos sem cena na ação atual.

**Verificações da 8.8.6.** Godot 4.5.1 headless, editor, inicialização do jogo e abertura do Lab. As 13 cenas do Lab somaram 629 verificações, incluindo 15 novas, zero falhas e saída 0. Capturas em 1200 × 720 e 640 × 360 verificaram a organização visual. Validar manualmente o fechamento normal, o descarte entre slots, o redimensionamento e o destaque das trilhas.

**Limite da etapa 8.** O mínimo jogável inclui o projétil linear do Wind Burst, acerto isolado por execução e um upgrade de velocidade. Trajetórias guiadas, ricochetes, perfuração avançada, pooling, migração geral do elenco, balanceamento e editor de projéteis ficam para o desenvolvimento futuro.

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
- [x] 1. Fundação e reprodução compartilhada
- [x] 2. Comparação e Game Preview
- [x] 3. Timeline
- [x] 4. Âncoras direcionais
- [x] 5. Eventos sincronizados
- [x] 6. Efeitos, partículas e continuidade após a ação (6.1) — implementação e regressões concluídas, validação prática com WindBlast V5 de Shogar
- [x] 7. Colisões e janelas de ativação
- [ ] 8. Integração com gameplay
  - [x] 8.1 Reprodução compartilhada
  - [x] 8.2 Execuções independentes
  - [x] 8.3 Continuidade visual
  - [x] 8.4 Movimento e projétil linear
  - [x] 8.5 Colisões físicas — validação manual concluída
  - [x] 8.6 Modificadores e upgrades — validação manual concluída
  - [ ] 8.7 Wind Burst completo — implementação e regressões concluídas, validação manual pendente
  - [ ] 8.8 Acabamento do Lab
    - [x] 8.8.1 Grid de direções — validação manual concluída
    - [x] 8.8.2 Preservação do estado de reprodução e da direção nas trocas de seleção — validação manual concluída
    - [x] 8.8.3 Navegação em tempo efetivo, playhead, zoom temporal, rolagem, enquadramento e snap opcional — validação manual concluída
    - [x] 8.8.4 Undo/Redo por configuração de trabalho e atalhos locais respeitando o foco — validação manual concluída
    - [x] 8.8.5 Edição direta de keyframes, eventos, efeitos, janelas e segmentos na timeline — validação manual concluída
    - [ ] 8.8.6 Proteção contra perda de alterações, feedback e acabamento visual dos três modos — implementação e regressões concluídas, validação manual pendente
