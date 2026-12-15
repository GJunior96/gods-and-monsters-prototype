extends Node

var time_survived := 0.0
var is_game_over := false
var _restarting := false

signal request_game_over_screen(time)


func register_player(game_over: Signal) -> void:
	if not game_over.is_connected(_on_game_over):
		game_over.connect(_on_game_over)


func unregister_player(game_over: Signal) -> void:
	if game_over.is_connected(_on_game_over):
		game_over.disconnect(_on_game_over)


func register_game_over_ui(restart_game: Signal, display: Callable) -> void:
	if not restart_game.is_connected(_on_restart_game):
		restart_game.connect(_on_restart_game)
	if not request_game_over_screen.is_connected(display):
		request_game_over_screen.connect(display)


func unregister_game_over_ui(restart_game: Signal, display: Callable) -> void:
	if restart_game.is_connected(_on_restart_game):
		restart_game.disconnect(_on_restart_game)
	if request_game_over_screen.is_connected(display):
		request_game_over_screen.disconnect(display)


func _process(delta):
	if is_game_over:
		return

	time_survived += delta


func get_difficulty_multiplier() -> float:
	var minutes = time_survived / 60.0
	return 1.0 + (minutes * 0.3)


func _on_game_over():
	is_game_over = true
	get_tree().paused = true
	GlobalLogger.log("Game Over! Tempo sobrevivido: %s" % time_survived)

	request_game_over_screen.emit(time_survived)


func pause_game():
	get_tree().paused = true


func resume_game():
	get_tree().paused = false


func _reset_session() -> void:
	is_game_over = false
	time_survived = 0.0


func _on_restart_game() -> void:
	if _restarting or not is_game_over:
		return

	_restarting = true
	var tree := get_tree()
	var error := tree.reload_current_scene()
	if error != OK:
		_restarting = false
		push_error("Failed to restart game: %s" % error_string(error))
		return

	# The new scene must see the initial difficulty before its first spawn.
	_reset_session()
	await tree.scene_changed
	_restarting = false
	if not is_game_over:
		resume_game()
