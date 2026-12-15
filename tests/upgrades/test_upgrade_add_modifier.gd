extends "res://tests/support/test_case.gd"

# Isola o contrato de registro dos modificadores concretos e dos recursos do catálogo.
class TestBonus extends Modifier:
	var bonus := 0.0

	func apply(data: WeaponData) -> void:
		for attack in data.attacks:
			attack.damage += bonus


func make_upgrade(id: String, amount: float) -> UpgradeAddModifier:
	var modifier := TestBonus.new()
	modifier.bonus = amount
	var upgrade := UpgradeAddModifier.new()
	upgrade.id = id
	upgrade.max_stacks = 2
	upgrade.modifier = modifier
	return upgrade


func _ready() -> void:
	var player: Player = $Player
	var manager: UpgradeManager = player.upgrade_manager
	UpgradeDatabase.get_available(player, manager)
	var original_catalog := UpgradeDatabase.upgrades
	var first := make_upgrade("test_first", 2.0)
	var second := make_upgrade("test_second", 3.0)
	check(UpgradeDatabase._index_upgrades([first, second]).is_empty(), "test catalog")

	first.apply(player, manager)
	check(manager.get_modifiers().is_empty(), "zero stacks")
	manager.apply_upgrade(first)
	check(manager.get_modifiers() == [first.modifier], "global registration")
	manager.apply_upgrade(first)
	check(manager.get_modifiers().count(first.modifier) == 2, "one modifier per stack")
	manager.apply_upgrade(second)
	for i in 3:
		manager.rebuild()
		var modifiers := manager.get_modifiers()
		check(modifiers.size() == 3 and modifiers.count(first.modifier) == 2
			and modifiers.count(second.modifier) == 1, "rebuild without accumulation")

	var weapon := WeaponData.new()
	for id in [&"primary", &"secondary"]:
		var attack := AttackData.new()
		attack.attack_id = id
		attack.damage = 10.0
		weapon.attacks.append(attack)

	for i in 2:
		var effective: WeaponData = player.equipment_manager.get_final_weapon_data(weapon)
		check(effective != weapon and effective.attacks.size() == 2, "effective weapon")
		for attack in effective.attacks:
			check(attack.damage == 17.0, "global bonus on " + str(attack.attack_id))
		for attack in weapon.attacks:
			check(attack.damage == 10.0, "base damage unchanged")
	check(first.modifier.bonus == 2.0 and second.modifier.bonus == 3.0, "modifier resources unchanged")
	manager.upgrades.clear()
	manager.rebuild()
	UpgradeDatabase._index_upgrades(original_catalog.duplicate())
	finish()
