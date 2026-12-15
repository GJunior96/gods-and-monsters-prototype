# Regressões de sessão

Requisitos: Godot 4.5.1 e PowerShell no Windows. Na primeira execução de um clone limpo, abra o projeto no editor para importar os recursos e gerar o cache de classes. Também é possível fazer isso em headless, na raiz do projeto, com `godot --headless --path . --editor --quit`.

## Executar

Na raiz do projeto:

```powershell
.\tests\run_tests.ps1 -List
.\tests\run_tests.ps1
.\tests\run_tests.ps1 -Group enemies
.\tests\run_tests.ps1 -Test test_damage
.\tests\run_tests.ps1 -Test test_damage -Case pause
```

O executor resolve o projeto pelo diretório do próprio script. Para selecionar o executável, use `-Godot` ou defina `$env:GODOT_BIN`. Por padrão ele busca no PATH e na pasta Godot de Program Files. Use o executável principal do Godot.

Cada caso roda em um processo headless separado, a 60 FPS simulados e com semente fixa. Recargas da mesma partida permanecem no mesmo processo. Limites por processo: 14.400 frames e 60 segundos reais (ajustável com `-TimeoutSeconds`).

Consulte `$LASTEXITCODE`: zero indica sucesso. A execução falha em caso de erro, aviso do motor, vazamento, timeout, filtro sem correspondência, código de saída diferente de zero ou ausência de confirmação de término. Os diagnósticos de controles `misc2` ficam nos logs. Apenas `test_restart_failure` espera dois erros específicos ao recarregar sem cena atual. Os logs completos em `tests/logs/` são locais, ignorados pelo Git e substituídos a cada execução do caso. Execute uma bateria por vez.

## Cobertura

- `player` cobre dano, invulnerabilidade, pausa, remoção e encerramento com timer ativo.
- `enemies` cobre spawn, contato individual e com 200 inimigos, estados, registro, seleção de alvos e 180 segundos de progressão. A subclasse de teste conta chamadas a `take_damage()`, sem medir consultas internas à física.
- `session` cobre cenas isoladas, conexões, troca de cena, três reinícios consecutivos e falha de recarga. Verifica a limpeza de upgrades e modificadores sem depender da aplicação dos efeitos da F01.

Para complementar a bateria, execute a cena principal sem FPS fixo com `godot --headless --path . --verbose --quit-after 120` e repita com 900 frames. Valide também o gameplay visualmente.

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
