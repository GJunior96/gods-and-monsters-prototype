extends "res://tests/support/test_case.gd"

@onready var player: Player = $Player
@onready var manager: UpgradeManager = player.upgrade_manager


func _ready() -> void:
	for count in [3, 2, 1]:
		await select_upgrade(count)

	check(UpgradeDatabase.get_available(player, manager).is_empty(), "catalog exhausted")
	for paused in [false, true, false]:
		get_tree().paused = paused
		gain_level()
		check($UI.get_child_count() == 0, "no empty interface")
		check(get_tree().paused == paused, "empty offer preserves pause")
		check(manager.get_modifiers().size() == 3, "no extra reward")
		await frames(1)

	get_tree().paused = false
	manager.upgrades.clear()
	manager.rebuild()
	gain_level()
	var ui = $UI.get_child(-1)
	ui.queue_free()
	await frames(2)
	check(not is_instance_valid(ui), "removed interface destroyed")
	check(not get_tree().paused, "removing active UI releases its pause")
	get_tree().paused = false
	gain_level()
	GameManager.is_game_over = true
	var game_over_ui = $UI.get_child(-1)
	game_over_ui.buttons[0].pressed.emit()
	await frames(2)
	check(not is_instance_valid(game_over_ui), "upgrade interface destroyed after game over")
	check(get_tree().paused, "game over remains paused")
	check(manager.upgrades.is_empty(), "no selection after game over")
	finish()


func gain_level() -> void:
	var level := player.level
	player.gain_xp(player.xp_to_next_level - player.xp + 3)
	check(player.level == level + 1 and player.xp == 3, "level and XP overflow")


func select_upgrade(count: int) -> void:
	var available := UpgradeDatabase.get_available(player, manager)
	var already_paused := count == 2
	get_tree().paused = already_paused
	gain_level()
	check(get_tree().paused and $UI.get_child_count() == 1, "single paused offer")
	var ui = $UI.get_child(-1)
	check(ui.is_visible_in_tree() and ui.can_process(), "interactive while paused")
	check(ui.current_upgrades.size() == count, "offer count %d" % count)
	for i in ui.buttons.size():
		var button: Button = ui.buttons[i]
		check(button.visible == (i < count), "button visibility %d" % i)
		if i < count:
			var option: UpgradeData = ui.current_upgrades[i]
			check(option in available, "unique eligible option")
			available.erase(option)
			check(button.text == option.name + "\n" + option.description, "label matches option")
	var chosen: UpgradeData = ui.current_upgrades[count - 1]
	ui.buttons[count - 1].pressed.emit()
	ui.buttons[count - 1].pressed.emit()
	check(manager.get_stack(chosen.id) == 1 and manager.upgrades.size() == 4 - count, "one selection")
	check(get_tree().paused == already_paused, "restore previous pause")
	await frames(2)
	check($UI.get_child_count() == 0, "closed interface released")
	check(not is_instance_valid(ui), "UpgradeUI destroyed after selection with %d options" % count)
