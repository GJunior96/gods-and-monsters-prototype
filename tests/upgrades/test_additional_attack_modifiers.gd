extends "res://tests/support/test_case.gd"

class RecordPattern extends AttackPattern:
	func execute(equipment, _player, attack: AttackData) -> void:
		equipment.get_meta("executed").append(attack.attack_id)


func make_attack(id: StringName, policy: HitPolicy, cooldown: float) -> AttackData:
	var attack := AttackData.new()
	attack.attack_id = id
	attack.damage = 10
	attack.cooldown = cooldown
	attack.pattern = RecordPattern.new()
	attack.hit_policy = policy
	return attack


func damage_bonus(value: int, multiply := false) -> DamageModifier:
	var mod := DamageModifier.new()
	mod.bonus_damage = value
	if multiply:
		mod.type = ModifierType.Type.MULTIPLICATIVE
	return mod


func _ready() -> void:
	var manager: UpgradeManager = $Player.upgrade_manager
	var equipment: EquipmentManager = $Player.equipment_manager
	var weapon := WeaponData.new()
	var shared := DamagePolicy.new()
	var base := make_attack(&"base", shared, 60.0)
	weapon.attacks.append(base)
	var extra := UpgradeAddAttack.new()
	extra.id = "extra"
	extra.attack = make_attack(&"extra", shared, 20.0)
	extra.attack.resource_path = "res://tests/upgrades/virtual_extra.tres"
	var push := UpgradeAddAttack.new()
	push.id = "push"
	push.attack = make_attack(&"push", KnockbackPolicy.new(), 40.0)
	var bonus := UpgradeAddModifier.new()
	bonus.id = "bonus"
	bonus.max_stacks = 2
	bonus.modifier = damage_bonus(7)
	var factor := UpgradeAddModifier.new()
	factor.id = "factor"
	factor.modifier = damage_bonus(2, true)
	var haste := UpgradeAddModifier.new()
	haste.id = "haste"
	var cooldown := CooldownModifier.new()
	cooldown.reduction = 0.5
	haste.modifier = cooldown

	UpgradeDatabase.get_available($Player, manager)
	var catalog := UpgradeDatabase.upgrades
	check(UpgradeDatabase._index_upgrades([extra, push, bonus, factor, haste]).is_empty(), "catalog")
	manager.apply_upgrade(bonus)
	manager.apply_upgrade(extra)
	var first := equipment.get_final_weapon_data(weapon)
	check(first.attacks[0].damage == 17 and first.attacks[1].damage == 17,
		"global +7 expected [17, 17], got %s" % [first.attacks.map(func(a): return a.damage)])

	weapon.modifiers.assign([damage_bonus(1), damage_bonus(3, true)])
	manager.apply_upgrade(factor)
	manager.apply_upgrade(push)
	manager.apply_upgrade(bonus)
	var node := WeaponBase.new()
	add_child(node)
	node.setup($Player, weapon)
	var executed := []
	node.set_meta("executed", executed)
	node.try_attack()
	check(executed == [&"base", &"extra", &"push"], "all ready in registration order")
	executed.clear()
	var previous := Time.get_ticks_msec() / 1000.0 - 15.0
	for id in node._attack_last_times:
		node._attack_last_times[id] = previous
	manager.apply_upgrade(haste)

	for i in 3:
		manager.rebuild()
		var attacks := equipment.get_final_weapon_data(weapon).attacks
		check(manager.extra_attacks.size() == 2 and manager.global_modifiers.size() == 4, "stable stacks")
		check(attacks.size() == 3 and weapon.attacks.size() == 1, "stable attack count")
		check(attacks[0].damage == 150, "base (10 + 1 + 14) * 3 * 2")
		check(attacks[1].damage == 48, "extra (10 + 14) * 2")
		check(attacks[2].damage == 10, "knockback ineligible for damage")
		check(attacks[0].cooldown == 30 and attacks[1].cooldown == 10 and attacks[2].cooldown == 20,
			"independent cooldowns")
		check(attacks[1] != extra.attack and manager.extra_attacks[0] == extra.attack, "external copy")
		check(base.damage == 10 and extra.attack.damage == 10 and extra.attack.cooldown == 20
			and push.attack.cooldown == 40 and base.hit_policy == shared and extra.attack.hit_policy == shared,
			"originals and shared policy preserved")
		check(first.attacks[1].damage == 17 and first.attacks[1].cooldown == 20, "previous composition isolated")

	node.try_attack()
	check(executed == [&"extra"], "only extra ready after haste")
	check(node._attack_last_times[&"base"] == previous and node._attack_last_times[&"push"] == previous,
		"history preserved")
	node.queue_free()
	manager.upgrades.clear()
	manager.rebuild()
	UpgradeDatabase._index_upgrades(catalog.duplicate())
	finish()
