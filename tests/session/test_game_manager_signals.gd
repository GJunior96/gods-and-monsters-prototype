extends "res://tests/support/test_case.gd"

var requests := 0


func _ready() -> void:
	var tree := get_tree()
	if scenario == "load":
		# Troca direta e recarga sem passar pela rotina de restart da F24.
		test_scene_changes.call_deferred()
		return
	process_mode = PROCESS_MODE_ALWAYS
	check(GameManager.request_game_over_screen.get_connections().is_empty(), "clean scene")
	var player := preload("res://scenes/player/player.tscn").instantiate()
	var ui := preload("res://scenes/ui/GameOverUI.tscn").instantiate()
	if tree.has_meta("restarted"):
		await tree.process_frame
		check(not tree.paused and not GameManager.is_game_over, "restart resumed")
		add_child(player)
		add_child(ui)
		check_connections(player, ui)
		finish()
		return

	var start := GameManager.time_survived
	await frames(5)
	check(GameManager.time_survived > start, "clock")
	if scenario == "ui":
		add_child(ui)
		GameManager.request_game_over_screen.emit(2.25)
		check(ui.visible and ui.time_label.text.contains("2.25"), "ui alone")
		add_child(player)
	else:
		add_child(player)
		check(player.game_over.is_connected(GameManager._on_game_over), "player alone")
		if scenario == "solo":
			ui.free()
			player.take_damage(100)
			check(tree.paused and GameManager.is_game_over, "no UI death")
			finish()
			return
		add_child(ui)

	for i in 3:
		GameManager.register_player(player.game_over)
		GameManager.register_game_over_ui(ui.restart_game, ui.display)
		check_connections(player, ui)
		remove_child(ui)
		remove_child(player)
		check(player.game_over.get_connections().is_empty() and ui.restart_game.get_connections().is_empty()
			and GameManager.request_game_over_screen.get_connections().is_empty(), "disconnected")
		player.game_over.emit()
		ui.restart_game.emit()
		check(not tree.paused and not GameManager.is_game_over, "inactive")
		add_child(player)
		add_child(ui)

	GameManager.request_game_over_screen.connect(func(_time): requests += 1)
	var time := GameManager.time_survived
	player.take_damage(100)
	player.take_damage(10)
	check(tree.paused and ui.visible and requests == 1 and ui.time_label.text == ("Tempo: %.2f" % time), "single game over")
	await frames(5)
	check(time == GameManager.time_survived, "clock frozen")
	tree.set_meta("restarted", true)
	ui.get_node("VBoxContainer/RESTART").pressed.emit()


func check_connections(player, ui) -> void:
	check(player.game_over.get_connections().size() == 1 and ui.restart_game.get_connections().size() == 1
		and GameManager.request_game_over_screen.get_connections().size() == 1, "unique signal connections")


func test_scene_changes() -> void:
	var tree := get_tree()
	if not has_node("Player"):
		check(GameManager.request_game_over_screen.get_connections().is_empty(), "empty scene")
		if tree.change_scene_to_file("res://tests/fixtures/main_signals.tscn") != OK:
			tree.quit(2)
		return

	check_connections($Player, $GameOverUi)
	if not tree.has_meta("reloaded"):
		tree.set_meta("reloaded", true)
		if tree.reload_current_scene() != OK:
			tree.quit(3)
		return

	$Player.take_damage(100)
	check(tree.paused and $GameOverUi.visible, "game over after direct reload")
	finish()
