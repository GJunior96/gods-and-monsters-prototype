extends "res://tests/support/test_case.gd"

func _ready() -> void:
	var tree := get_tree()
	var cycle: int = tree.get_meta("round", 0)
	var player: Player = $Player
	var ui = $GameOverUi
	var upgrades = player.upgrade_manager
	var slot = player.equipment_manager.weapon_slot
	var weapon = slot.equipments[0]
	check(GameManager.time_survived == 0 and not GameManager.is_game_over
		and GameManager.get_difficulty_multiplier() == 1.0, "initial difficulty")
	check(player.life == 100 and player.level == 1 and player.xp == 0 and player.xp_to_next_level == 20
		and player.can_take_damage and player.get_node("DamageTimer").is_stopped(), "player")
	check(slot.equipments.size() == 1 and weapon.data.id == "weapon_sword_basic"
		and weapon._attack_last_times.is_empty(), "equipment")
	check(weapon._clock_usec == 0, "new session starts with a fresh weapon clock")
	check(weapon._runtime_data == null and upgrades.weapon_revision == 0, "fresh weapon cache")
	check(upgrades.upgrades.is_empty() and upgrades.global_modifiers.is_empty()
		and upgrades.extra_attacks.is_empty(), "upgrades")
	check(not ui.visible and player.game_over.get_connections().size() == 1
		and ui.restart_game.get_connections().size() == 1
		and GameManager.request_game_over_screen.get_connections().size() == 1, "signals")
	check(EventBus.attack_requested.get_connections().size() == 1
		and EventBus.level_up_requested.get_connections().size() == 1, "bus")
	if cycle > 0:
		check(tree.paused and EnemyManager.enemies.is_empty(), "paused before first spawn")
		check(tree.get_meta("old").all(func(id): return not is_instance_id_valid(id)), "old objects freed")
		check(tree.get_meta("item") == ItemDatabase.get_item(player.starting_equipment_id).get_instance_id()
			and tree.get_meta("catalog") == UpgradeDatabase.upgrades[0].get_instance_id(), "catalogs")
	await frames(4)
	check(not tree.paused and GameManager.time_survived > 0
		and GameManager.get_difficulty_multiplier() > 1.0, "clock and difficulty")
	check(EnemyManager.enemies.size() == 1 and EnemyManager.enemies[0].target == player
		and EnemyManager.enemies[0].damage == 20 and not $EnemySpawner/SpawnTimer.is_stopped(), "first spawn")
	if cycle == 3 or failed:
		finish()
		return

	weapon.try_attack()
	check(weapon._attack_last_times.has(&"Slash"), "weapon history populated before restart")
	player.gain_xp(25)
	var menu = $UI.get_child(0)
	var upgrade = menu.current_upgrades[0]
	menu.buttons[0].pressed.emit()
	check(player.level == 2 and player.xp == 5 and upgrades.get_stack(upgrade.id) == 1
		and not tree.paused, "progression")
	# Exercita a limpeza de dados de sessão independentemente da aplicação de efeitos (F01).
	upgrades.add_modifier(Modifier.new())
	upgrades.add_extra_attack(AttackData.new())
	tree.set_meta("item", ItemDatabase.get_item(player.starting_equipment_id).get_instance_id())
	tree.set_meta("catalog", UpgradeDatabase.upgrades[0].get_instance_id())
	var ids := [player, weapon, upgrades, ui, $EnemySpawner, $EnemySpawner/SpawnTimer,
		player.get_node("DamageTimer")].map(func(node): return node.get_instance_id())
	ids.append(weapon.get_runtime_data().get_instance_id())
	while not GameManager.is_game_over:
		await tree.process_frame
	var end := GameManager.time_survived
	ids.append_array(EnemyManager.enemies.map(func(enemy): return enemy.get_instance_id()))
	tree.set_meta("old", ids)
	await frames(4)
	check(end > 5 and end == GameManager.time_survived and tree.paused
		and ui.visible and ui.time_label.text == ("Tempo: %.2f" % end), "game over")
	tree.set_meta("round", cycle + 1)
	ui.get_node("VBoxContainer/RESTART").pressed.emit()
	GameManager._on_restart_game() # Uma segunda solicitação não deve recarregar outra vez.
