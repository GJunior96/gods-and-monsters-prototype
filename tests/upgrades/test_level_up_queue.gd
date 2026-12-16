extends "res://tests/support/test_case.gd"

@onready var player: Player = $Player
@onready var manager: UpgradeManager = player.upgrade_manager


func _ready() -> void:
	var weapon: WeaponBase = player.equipment_manager.weapon_slot.equipments[0]
	weapon.try_attack()
	var clock := weapon._clock_usec
	player.gain_xp(140)
	check(player.level == 3 and player.xp == 8, "two levels and overflow")
	check($UI.get_child_count() == 1 and get_tree().paused, "one paused menu")
	var ui = $UI.get_child(0)
	for remaining in [3, 2, 1]:
		check(ui.visible and ui.current_upgrades.size() == remaining, "fresh offer")
		for option in ui.current_upgrades:
			check(manager.get_stack(option.id) == 0, "exhausted upgrades excluded")
		if remaining == 2:
			# Mais duas solicitações durante a segunda escolha. Só resta uma após ela.
			player.gain_xp(player.xp_to_next_level)
			player.gain_xp(player.xp_to_next_level)
		ui.buttons[0].pressed.emit()
		ui.buttons[0].pressed.emit()
		check(manager.upgrades.size() == 4 - remaining, "one reward per selection")
		if remaining > 1:
			check(get_tree().paused, "no pause gap")
			await frames(2)
			check(get_tree().paused and $UI.get_child_count() == 1, "one menu between offers")
			check(weapon._clock_usec == clock, "cooldown clock remains paused")
	await frames(2)
	check(not is_instance_valid(ui) and not get_tree().paused, "empty pool releases pause")
	check(player.level == 5 and player.xp == 8, "no XP lost")

	manager.upgrades.clear()
	manager.rebuild()
	get_tree().paused = true
	queue_two()
	for i in 2:
		$UI.get_child(0).buttons[0].pressed.emit()
		await frames(2)
	check(get_tree().paused and $UI.get_child_count() == 0, "external pause retained")
	get_tree().paused = false
	manager.upgrades.clear()
	manager.rebuild()
	queue_two()
	$UI.get_child(0).queue_free()
	await frames(2)
	check(not get_tree().paused and $UI.get_child_count() == 0, "external removal cancels queue")
	player.gain_xp(player.xp_to_next_level)
	$UI.get_child(0).buttons[0].pressed.emit()
	await frames(2)
	check(not get_tree().paused and $UI.get_child_count() == 0, "no stale pending levels")

	queue_two()
	ui = $UI.get_child(0)
	player.game_over.emit()
	ui.buttons[0].pressed.emit()
	await frames(2)
	check(not is_instance_valid(ui) and get_tree().paused, "game over cancels queue without resuming")
	check(manager.upgrades.size() == 1, "no reward after game over")
	finish()


func queue_two() -> void:
	player.gain_xp(player.xp_to_next_level)
	player.gain_xp(player.xp_to_next_level)
	check($UI.get_child_count() == 1 and get_tree().paused, "queued while active")
