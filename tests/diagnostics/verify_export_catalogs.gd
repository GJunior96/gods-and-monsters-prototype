extends "res://tests/support/test_case.gd"
## F37. Usa a cena real e os catálogos da partida, sem carregar .tres diretamente.

const IDS := ["damage_upgrade", "speed_upgrade", "area_upgrade"]


func _ready() -> void:
	print("F37 template=", OS.has_feature("template"), " release=", OS.has_feature("release"))
	var player: Player = $Main/Player
	var sword := ItemDatabase.get_item("weapon_sword_basic") as WeaponData
	var equipped: Array = player.equipment_manager.weapon_slot.equipments
	check(sword != null, "sword catalog")
	check(equipped.size() == 1 and equipped[0].data == sword, "starting weapon")
	var available := UpgradeDatabase.get_available(player, player.upgrade_manager)
	for id in IDS:
		var upgrade := UpgradeDatabase.get_by_id(id)
		check(upgrade != null and upgrade in available, "catalog and offer: " + id)
	if failed:
		for folder in ["res://data/equipment/weapons", "res://data/upgrades"]:
			print("F37 ", folder, " ", DirAccess.get_files_at(folder))
		finish()
		return

	var weapon: WeaponBase = equipped[0]
	for id in IDS:
		player.gain_xp(player.xp_to_next_level)
		if $Main/UI.get_child_count() != 1:
			check(false, "missing offer: " + id)
			finish()
			return
		var menu = $Main/UI.get_child(0)
		var index: int = menu.current_upgrades.find(UpgradeDatabase.get_by_id(id))
		if index < 0:
			check(false, "missing choice: " + id)
			finish()
			return
		menu.buttons[index].pressed.emit()
		await frames(2)
		check(player.upgrade_manager.get_stack(id) == 1 and not get_tree().paused, "apply " + id)

	var attack := weapon.get_runtime_data().attacks[0]
	check(attack.damage == 12, "damage")
	check(is_equal_approx(attack.cooldown, 0.45), "cooldown")
	check(attack.shape.radius == 55 and attack.hit_shape.radius == 55, "area")
	EventBus.attack_requested.emit()
	var hits := $Main.get_children().filter(func(node): return node is SlashAttack)
	check(hits.size() == 1 and hits[0].data == attack, "upgraded Slash")
	print("F37 damage=", attack.damage, " cooldown=", attack.cooldown, " radius=", attack.hit_shape.radius)
	finish()
