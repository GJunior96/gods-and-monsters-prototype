extends "res://tests/support/test_case.gd"


const RecordingWeapon := preload("res://tests/support/recording_weapon.gd")


func _ready() -> void:
	var player: Player = preload("res://scenes/player/player.tscn").instantiate()
	add_child(player)
	var manager: UpgradeManager = player.upgrade_manager
	var upgrade := UpgradeAddAttack.new()
	upgrade.id = "extra"
	upgrade.max_stacks = 3
	upgrade.attack = AttackData.new()
	upgrade.attack.attack_id = &"extra"
	upgrade.attack.pattern = RecordingWeapon.Pattern.new()
	upgrade.attack.hit_policy = DamagePolicy.new()
	upgrade.attack.cooldown = 2.0
	var bonus := UpgradeDatabase.get_by_id("damage_upgrade")
	var catalog := UpgradeDatabase.upgrades
	UpgradeDatabase._index_upgrades([bonus, upgrade])
	var weapon := RecordingWeapon.new()
	add_child(weapon)
	var data := WeaponData.new()
	var base: AttackData = upgrade.attack.duplicate(true)
	base.attack_id = &"base"
	base.cooldown = 1.0
	data.attacks.append(base)
	weapon.setup(player, data)
	manager.apply_upgrade(bonus)
	manager.apply_upgrade(upgrade)
	weapon.try_attack()
	check(weapon.executed == [&"base", &"extra"], "both ready")
	var effective := weapon.get_runtime_data()
	var revision := manager.weapon_revision
	for stacks in [2, 3]:
		manager.apply_upgrade(upgrade)
		manager.rebuild()
		check(manager.get_stack(upgrade.id) == stacks and manager.extra_attacks == [upgrade.attack], "one unlock")
		check(manager.weapon_revision == revision and weapon.get_runtime_data() == effective, "cache retained")
		check(effective.attacks[1].damage == 12 and upgrade.attack.damage == 10, "global bonus only on copy")
		weapon.simulate_elapsed(1.0)
		weapon.try_attack()
		var expected := [&"base"] if stacks == 2 else [&"base", &"extra"]
		check(weapon.executed == expected, "independent cooldowns")
	manager.upgrades.clear()
	manager.rebuild()
	UpgradeDatabase._index_upgrades(catalog)
	finish()
