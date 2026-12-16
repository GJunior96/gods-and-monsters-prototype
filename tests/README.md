# Testes de regressão

Requisitos: Godot 4.5.1 e PowerShell no Windows. Na primeira execução de um clone limpo, abra o projeto no editor para importar os recursos e gerar o cache de classes. Também é possível fazer isso em headless, na raiz do projeto, com `godot --headless --path . --editor --quit`.

## Executar

Na raiz do projeto:

```powershell
.\tests\run_tests.ps1 -List
.\tests\run_tests.ps1
.\tests\run_tests.ps1 -Group enemies
.\tests\run_tests.ps1 -Group combat
.\tests\run_tests.ps1 -Test test_attack_identity
.\tests\run_tests.ps1 -Test test_attack_hit_isolation
.\tests\run_tests.ps1 -Test test_attack_hit_window
.\tests\run_tests.ps1 -Test test_attack_cooldowns
.\tests\run_tests.ps1 -Test test_attack_direction
.\tests\run_tests.ps1 -Test test_weapon_cache
.\tests\run_tests.ps1 -Group upgrades
.\tests\run_tests.ps1 -Test test_upgrade_availability
.\tests\run_tests.ps1 -Test test_damage
.\tests\run_tests.ps1 -Test test_damage -Case pause
```

O executor resolve o projeto pelo diretório do próprio script. Para selecionar o executável, use `-Godot` ou defina `$env:GODOT_BIN`. Por padrão ele busca no PATH e na pasta Godot de Program Files. Use o executável principal do Godot.

Cada caso roda em um processo headless separado, a 60 FPS simulados e com semente fixa. Recargas da mesma partida permanecem no mesmo processo. Limites por processo: 14.400 frames e 60 segundos reais (ajustável com `-TimeoutSeconds`).

Consulte `$LASTEXITCODE`: zero indica sucesso. A execução falha em caso de erro, aviso do motor, vazamento, timeout, filtro sem correspondência, código de saída diferente de zero ou ausência de confirmação de término. Os diagnósticos de controles `misc2` ficam nos logs. Apenas `test_restart_failure` espera dois erros específicos ao recarregar sem cena atual. Os logs completos em `tests/logs/` são locais, ignorados pelo Git e substituídos a cada execução do caso. Execute uma bateria por vez.

## F37 — catálogos no Windows Release

O preset `Windows F37` gera uma build de validação x86_64 do jogo. Inclui os catálogos descobertos dinamicamente, a cena principal e o diagnóstico. Deixa de fora os sprites locais do Character Lab e as suítes permanentes. O diagnóstico em `tests/diagnostics/verify_export_catalogs.tscn` fica fora da descoberta `test_*.tscn` e não altera a contagem da bateria completa.

Na raiz do projeto, crie `build/f37` e o arquivo vazio `build/.gdignore` antes de abrir o editor. Extraia `templates/windows_release_x86_64.exe` do pacote oficial de templates **Godot 4.5.1 stable** para `build/f37/windows_release_x86_64.exe`. O preset aponta para essa cópia local. A pasta `build/` é ignorada pelo Git.

```powershell
$godot = "C:\Program Files\Godot\Godot.exe"
& $godot --headless --path . --editor --quit | Out-Host
if ($LASTEXITCODE) { throw "Falha no editor" }
& $godot --headless --path . --export-release "Windows F37" build/f37/game.exe | Out-Host
if ($LASTEXITCODE) { throw "Falha na exportação" }
Push-Location build/f37
try {
    .\game.exe --headless --fixed-fps 60 --quit-after 300 res://tests/diagnostics/verify_export_catalogs.tscn 2>&1 | Tee-Object -Variable output
    if ($LASTEXITCODE -ne 0 -or !($output -match 'F37 template=true release=true') -or
        !($output -match '^TEST_DONE 12$') -or ($output -match 'TEST_FAIL|ERROR:|WARNING:')) {
        throw "F37 não confirmada"
    }
} finally {
    Pop-Location
}
```

A cena instancia `main.tscn` e usa os catálogos reais sem referências diretas aos arquivos de equipamento ou upgrades. Exige a espada inicial, as três ofertas por ID e a aplicação de cada escolha pela interface. O Slash resultante deve usar dano 12, cooldown de 0,45 s e raio visual e de colisão 55. O diagnóstico no editor serve como controle. Somente o executável com o PCK correspondente confirma a F37.

## Cobertura

- `player` cobre dano, invulnerabilidade, pausa, remoção e encerramento com timer ativo.
- `enemies` cobre spawn, contato individual e com 200 inimigos, estados, registro, seleção de alvos e 180 segundos de progressão. A subclasse de teste conta chamadas a `take_damage()`, sem medir consultas internas à física.
  - `test_spawner` verifica os limites de 0, 60 e 120 segundos, uma única instanciação de amostra por cena nas consultas repetidas (F21) e a liberação da vaga na morte antes da remoção física (F23).
  - `test_enemy_lifecycle` verifica a seleção do alvo mais próximo, inclusive sobreposição e desempate pela ordem de registro (F39).
- `session` cobre cenas isoladas, conexões, troca de cena, três reinícios consecutivos e falha de recarga. Verifica a limpeza de upgrades e modificadores sem depender da aplicação dos efeitos da F01.

### Character Lab

`test_character_lab_maintenance` exercita os controles da cena com animações sintéticas, sem depender de `assets/`. A F30 cobre ícone, tooltip, término sem loop, retomada, navegação manual, direções, velocidade, escala e zoom. A F31 usa arquivos temporários em `user://` para conferir a filtragem e a ordem natural de três sequências de 105 nomes, com e sem zeros à esquerda.

### Combate

As dez suítes de combate somam 453 verificações permanentes a 60 FPS simulados.

| Suíte | Verificações | Responsabilidade |
|---|---:|---|
| `test_equipment_validation` | 11 | F18 — equipamentos inválidos, preservação da arma e do cooldown |
| `test_unavailable_patterns` | 8 | F12 — projétil e giro indisponíveis, isolados e com Slash |
| `test_melee_attack` | 8 | Entrada manual, dano, knockback, eliminação e alcance da espada |
| `test_attack_execution` | 8 | Execuções simultâneas, expiração e recargas independentes |
| `test_attack_identity` | 20 | F06 — IDs originais e adicionais, duplicatas e reordenação |
| `test_attack_hit_isolation` | 24 | F11 — histórico por execução, reentrada e remoções |
| `test_attack_hit_window` | 41 | F10 — limites, passos longos, colisões, pausa e duração |
| `test_attack_cooldowns` | 40 | F07 — relógio de gameplay, pausas, upgrade e cadência |
| `test_attack_direction` | 270 | F09 — orientação, transformações e alinhamento da geometria |
| `test_weapon_cache` | 23 | F08 — invalidação, isolamento, depuração e golpes ativos |

Em `tests/support/`, `combat_case.gd` posiciona inimigos em coordenadas globais e observa a entrada de filhos diretos do tipo `SlashAttack`. Capture `last_slash` logo após o disparo. Para contar novas execuções, compare `slash_count` antes e depois. A referência pode ficar inválida após a expiração. `traced_slash.gd` registra transições da janela e `recording_weapon.gd` permite avançar o relógio da arma pelo método de física.

Use `physics_frames()` para passos de simulação e `frames()` para apresentação e liberação diferida. Preserve o disparo sem aquecimento visual na F10. Em repetições, confira os marcadores antes de iniciar a próxima rodada, pois o executor substitui os logs.

### Upgrades

| Suíte | Cobertura |
|---|---|
| `test_resource_loading` | F36 — retorno nulo simulado, Resource sem tipo e filtragem recursiva dos catálogos reais. |
| `test_multi_attack_validation` | F03 — modificador indisponível com arma vazia e com bônus de dano. |
| `test_upgrade_database` | F01 — indexação por ID, duplicatas em ordens distintas, IDs vazios ou ausentes e reconstrução. |
| `test_upgrade_add_modifier` | F02 — registro global por stack e reconstrução sem acúmulo. |
| `test_attack_modifiers` | F03 — modificadores concretos, elegibilidade, formas compartilhadas e cooldowns independentes. |
| `test_additional_attack_modifiers` | F13 — ordem e alcance dos bônus locais e globais em ataques originais e adicionais. |
| `test_modifier_contract` | F14 — classificação, rejeição de nulos e persistência do tipo de cooldown. |
| `test_upgrade_resources` | F15 — valores do catálogo e da espada reais, limites de oferta e seis ordens de aquisição. |
| `test_upgrade_availability` | F04 e F25 — três a zero opções, XP, pausa e destruição da interface após cada seleção sucessiva. |
| `test_player_stat_initialization` | F43 — valores iniciais, sobrescritas da cena e reconstrução após dano sem cura ou acúmulo. |
| `test_attack_upgrade_stacks` | F16 — desbloqueio único em três stacks, bônus global, cache e cooldowns independentes. |
| `test_equipment_upgrade_rebuild` | F17 — aquisição, equipamento inválido e preservação de instância, cache e cooldown em reconstruções. |
| `test_level_up_queue` | F26 — vários níveis, ofertas recalculadas, esgotamento, pausa contínua, remoção e game over. |

Os testes que substituem o catálogo em memória limpam os upgrades de teste e restauram o catálogo original. Os caminhos virtuais em `res://tests/upgrades/` simulam Resources externos em memória. A F14 grava e recarrega um arquivo próprio em `user://` e verifica sua remoção.

A F03 e a F13 usam `tests/support/recording_weapon.gd` para registrar os ataques executados por `WeaponBase` e simular tempo decorrido sem esperas reais. A F04 exercita uma escolha por vez. Level ups simultâneos (F26) ficam fora desse cenário.

Para conferir a contagem de uma suíte, procure o marcador `TEST_DONE` no log de cada caso. Cada chamada a `check()` conta uma vez, inclusive dentro de laços.

Para complementar a bateria, execute a cena principal sem FPS fixo com `godot --headless --path . --verbose --quit-after 120` e repita com 900 frames. Valide também o gameplay visualmente.

## Caracterização do combate

As cenas em `tests/diagnostics/` ficam fora da descoberta `test_*.tscn`. Execute na raiz com Godot 4.5.1. O marcador `TEST_DONE` atesta a conclusão das verificações de suporte. Os resultados das pendências são observações e podem mudar após as correções.

```powershell
godot --headless --path . --fixed-fps 60 --quit-after 1600 res://tests/diagnostics/characterize_combat.tscn
godot --headless --path . --max-fps 60 --quit-after 1600 res://tests/diagnostics/characterize_combat.tscn
godot --headless --path . --max-fps 60 --quit-after 1000 res://tests/diagnostics/benchmark_weapon_composition.tscn
```

- F06 usa o padrão gravador com IDs repetidos, um ID vazio e o controle independente `slow`. Cada passo simula 15 s de gameplay. A suíte permanente `test_attack_identity` cobre colisões, upgrades, reordenação e armas com Resources compartilhados. A primeira entrada com ID válido prevalece, na ordem dos originais seguida dos adicionais. Os avisos intencionais do GlobalLogger identificam a arma, a origem e o índice a partir de zero. Um adicional rejeitado continua disponível para outras armas.
- F07 aguarda pelo menos 600 ms reais com a árvore pausada. O resultado esperado é `clock_advance_us=0` e `immediate_new_slash=false`. A suíte `test_attack_cooldowns` verifica limites exatos, alterações de intervalo, pausas sucessivas, seleção de upgrade e disparo contínuo.
- F09 registra a mira, o eixo da arma, a base do golpe e as direções centrais do arco e da colisão na primeira amostra ativa. Compara dano à frente e atrás nas oito direções, na origem e com a transformação do Player em `main.tscn`. A suíte `test_attack_direction` também cobre escala não uniforme, espelhamento, Area Upgrade, knockback e troca, perda ou sobreposição de alvo. A inspeção visual em tela continua necessária.
- F10 instrumenta a janela em passos físicos manuais de 1/60 e 1/10 s. A suíte permanente `test_attack_hit_window` também usa colisões reais, pausa nas três fases, remoções e configurações inválidas. Os avisos do GlobalLogger para esses dados inválidos são intencionais.
- F11 compara duas cenas simultâneas contra o mesmo alvo. A suíte permanente `test_attack_hit_isolation` espera 20 de dano em dois golpes, inclusive com o mesmo padrão ou o mesmo `AttackData`. Também cobre múltiplas áreas do alvo, reentrada e remoções. Para testar contatos pendentes, complementa as colisões reais com emissões diretas do sinal durante a remoção.
- F08 usa entrada contínua, uma arma por vez, 30 passos de aquecimento e 120 passos de física por amostra. Espera uma composição no aquecimento de cada cenário e zero nas 120 solicitações seguintes. Cronometra somente a composição. Sem chamadas, a soma é zero e a média e a mediana ficam indefinidas. Repita três vezes sem FPS fixo para comparar com a referência da Etapa 0.

### Cache de armas (F08)

`test_weapon_cache` conta composições na arma equipada, incluindo consultas da depuração, upgrades durante um golpe e troca de equipamento. Use `WeaponBase.get_runtime_data()` para consultar a composição atual como somente leitura. O primeiro acesso após invalidação recompõe os dados.

- Para testar alterações locais em uma cópia de `WeaponData`, chame `emit_changed()` nessa cópia após editar arrays ou Resources internos. O Godot não propaga automaticamente essas alterações. Todas as armas que usam essa configuração recebem a notificação.
- Para alterações globais, use `add_modifier()`, `add_extra_attack()` ou `rebuild()` do UpgradeManager. Os Resources registrados são tratados como imutáveis. A revisão considera identidade, ordem e repetições nas listas. Editar listas diretamente ou mutar um Resource já registrado pode deixar dados obsoletos. Um `rebuild()` com as mesmas referências na mesma ordem mantém a revisão.
- A depuração pode fazer a primeira consulta. O disparo reutiliza a composição. A troca de arma cria outro cache. Durante uma reconstrução, o histórico por ID permanece na arma e os golpes ativos mantêm seus atributos anteriores.

Para reproduzir o benchmark, execute o comando de F08 acima três vezes em processos novos, na mesma máquina e com o mesmo executável, física a 60 Hz e `--max-fps 60`. Aguarde o término de cada processo e evite outras baterias simultâneas. Confira o código de saída zero e `TEST_DONE 9`. Registre `warmup_compositions_us` separadamente de `sum_us`. As linhas `sword`, `upgraded` e `four_upgraded` devem mostrar 120 solicitações e respectivamente 4, 4 e 16 execuções. O campo `wall_us` inclui a espera entre frames. A tabela da Etapa 0 é histórica.

### Cadência da arma

O argumento após `--` seleciona a frequência física da suíte (30, 60 ou 120 Hz). Para comparar com tempo real, substitua `--fixed-fps` por `--max-fps`. As linhas `CADENCE` mostram os instantes em microssegundos de gameplay. A arma dispara no primeiro passo disponível. Por exemplo, 450 ms correspondem a 14 passos a 30 Hz, 27 a 60 Hz e 54 a 120 Hz.

```powershell
foreach ($fps in 10,15,30,60,120) {
    foreach ($hz in 30,60,120) {
        godot --headless --path . --fixed-fps $fps --quit-after 2500 res://tests/combat/test_attack_cooldowns.tscn -- $hz
    }
}
```

### Diagnóstico de colisões da F10

Execute cada cenário em um processo novo. Após `--`, informe `cold` (sem preparação visual) ou `warm` (dois frames visuais prévios), a frequência da física em Hz e, opcionalmente, a duração em segundos para uma cópia do ataque. Os dois cenários aguardam dois passos físicos após criar o inimigo.

```powershell
godot --headless --path . --max-fps 60 res://tests/diagnostics/characterize_hit_window.tscn -- cold 60
godot --headless --path . --fixed-fps 10 res://tests/diagnostics/characterize_hit_window.tscn -- warm 60
godot --headless --path . --fixed-fps 60 res://tests/diagnostics/characterize_hit_window.tscn -- warm 30
godot --headless --path . --fixed-fps 60 res://tests/diagnostics/characterize_hit_window.tscn -- warm 60 0.02
```

`TRACE` registra fase, frame visual, passo físico, delta, progresso em segundos e monitoramento antes de atualizar o golpe. `WINDOW` informa contatos por execução e dano somado. O alvo dentro do cone deve receber dois impactos de 10. O código de saída confirma a conclusão do cenário. Confira os contatos separadamente.

No golpe de 20 ms a 60 Hz, a janela de 4 a 10 ms cabe inteira entre passos físicos. Somente nesse caso de travessia completa o ataque consulta a forma de colisão na pose central da janela, usando as posições atuais dos alvos. A abertura e o encerramento ocorrem no mesmo passo. A consulta não reconstrói trajetórias entre passos.

### Referência da Etapa 0 em `7790b26b`

Na execução headless a 60 FPS simulados, os IDs duplicados dividiram uma chave. A animação parou durante a pausa, mas outro golpe ficou disponível na retomada. A mira estava invertida e a base do golpe compensou a inversão. Em oito posições relativas, o alvo frontal recebeu 10 de dano e o traseiro recebeu zero. Após o fechamento da janela ocorreram quatro pares extras de ativação e desativação no ensaio manual a 60 Hz. Com dois contatos, padrões independentes causaram 20 de dano e o padrão compartilhado causou 10.

Cada amostra de F08 produziu 120 composições para 120 solicitações. Valores locais de referência, sem limite de aprovação por tempo de CPU.

| Configuração | Execuções por amostra | Média por composição (µs) | Medianas das três amostras (µs) | Tempo acumulado por amostra (ms) |
|---|---:|---:|---|---|
| Espada | 4 | 217,1 | 201,5 / 183 / 194 | 26,3 / 23,9 / 27,9 |
| Espada com três upgrades | 4 | 256,9 | 213,5 / 215,5 / 241 | 29,5 / 28,8 / 34,2 |
| Quatro ataques com três upgrades | 16 | 475,6 | 386,5 / 365 / 495,5 | 53,7 / 51,9 / 65,6 |

## Adicionar um teste

1. Crie `tests/<grupo>/test_<nome>.tscn` e um script de mesmo nome. Use um nome único, raiz Node2D e caminhos `res://`. Para integração, herde a cena real, como em `test_session_restart.tscn`.
2. Estenda o suporte comum e finalize explicitamente cada caminho de execução. Prefira verificações de comportamento e esperas limitadas por frames.

```gdscript
extends "res://tests/support/test_case.gd"

func _ready() -> void:
    await frames(2)
    check(not get_tree().paused, "partida iniciou pausada")
    finish()
```

3. O executor descobre a cena automaticamente. Para variantes isoladas, adicione os nomes em `$variants` no executor e leia `scenario` no script. Use `frames(n)` para processamento normal e `physics_frames(n)` para colisões. Evite sobrescrever `_enter_tree()` sem chamar o método da classe base.
4. Rode o novo teste individualmente e depois a bateria completa. Inclua os arquivos `.gd.uid` gerados pelo editor junto aos scripts.
