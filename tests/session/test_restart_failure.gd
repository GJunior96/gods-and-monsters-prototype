extends "res://tests/support/test_case.gd"

func _ready() -> void:
	var tree := get_tree()
	GameManager.time_survived = 72.0
	GameManager._on_game_over()
	# Força ERR_UNCONFIGURED. O executor exige os dois erros específicos desse caminho.
	tree.current_scene = null
	GameManager._on_restart_game()
	tree.current_scene = self
	check(tree.paused and GameManager.is_game_over and GameManager.time_survived == 72.0
		and not GameManager._restarting, "failed restart must preserve the session")
	finish()
