extends "res://tests/support/test_case.gd"

# Exercita WeaponBase sem criar efeitos visuais ou depender de alvos na cena.
class RecordPattern extends AttackPattern:
	func execute(equipment, _player, attack: AttackData) -> void:
		equipment.get_meta("executed").append(attack.attack_id)


func _ready() -> void:
	test_composition()
	test_eligibility()
	test_shapes()
	test_cooldown_history()
	finish()


func make_weapon() -> WeaponData:
	var weapon := WeaponData.new()
	var melee := AttackData.new()
	melee.attack_id = &"melee"
	melee.pattern = MeleeAttack.new()
	melee.damage = 10
	melee.cooldown = 1.0
	var composite := CompositeHitPolicy.new()
	composite.policies.assign([KnockbackPolicy.new(), DamagePolicy.new()])
	melee.hit_policy = composite

	var projectile := AttackData.new()
	projectile.attack_id = &"projectile"
	projectile.pattern = ProjectileAttack.new()
	projectile.damage = 20
	projectile.cooldown = 2.0
	projectile.hit_policy = DamagePolicy.new()
	weapon.attacks.assign([melee, projectile])
	return weapon


func test_composition() -> void:
	var manager: UpgradeManager = $Player.upgrade_manager
	var equipment: EquipmentManager = $Player.equipment_manager
	var weapon := make_weapon()
	var external := weapon.attacks[1]
	external.resource_path = "res://tests/upgrades/virtual_attack.tres"
	var damage_factor := DamageModifier.new()
	damage_factor.type = ModifierType.Type.MULTIPLICATIVE
	damage_factor.bonus_damage = 2
	var cooldown_offset := CooldownModifier.new()
	cooldown_offset.type = ModifierType.Type.ADDITIVE
	cooldown_offset.reduction = -0.25
	weapon.modifiers.assign([damage_factor, cooldown_offset])

	var bonus := UpgradeAddModifier.new()
	bonus.id = "test_damage_stacks"
	bonus.max_stacks = 2
	var damage := DamageModifier.new()
	damage.bonus_damage = 3
	bonus.modifier = damage
	var haste := UpgradeAddModifier.new()
	haste.id = "test_haste"
	var cooldown := CooldownModifier.new()
	cooldown.reduction = 0.5
	haste.modifier = cooldown

	UpgradeDatabase.get_available($Player, manager)
	var catalog := UpgradeDatabase.upgrades
	check(UpgradeDatabase._index_upgrades([bonus, haste]).is_empty(), "test catalog")
	manager.apply_upgrade(bonus)
	manager.apply_upgrade(haste)
	manager.apply_upgrade(bonus)
	var sword: WeaponData = load("res://data/equipment/weapons/sword_data.tres")
	var original := sword.attacks[0].damage
	var upgraded := equipment.get_final_weapon_data(sword)
	check(upgraded.attacks[0].damage == original + 6, "sword receives both damage stacks")
	check(sword.attacks[0].damage == original, "sword resource unchanged")
	for i in 3:
		manager.rebuild()
		var effective := equipment.get_final_weapon_data(weapon)
		var melee := effective.attacks[0]
		var projectile := effective.attacks[1]
		check(melee.attack_id == &"melee" and projectile.attack_id == &"projectile", "stable IDs")
		check(melee.damage == 32 and projectile.damage == 52, "two additive stacks before multiplication")
		check(melee.cooldown == 0.375 and projectile.cooldown == 0.875, "individual cooldowns")
		check(projectile != external and external.damage == 20 and external.cooldown == 2, "external attack unchanged")
		check(weapon.attacks[0].damage == 10 and weapon.attacks[0].cooldown == 1, "base attack unchanged")
	check(damage.bonus_damage == 3 and cooldown.reduction == 0.5, "modifier resources unchanged")
	manager.upgrades.clear()
	manager.rebuild()
	UpgradeDatabase._index_upgrades(catalog.duplicate())


func test_eligibility() -> void:
	# Aplicação direta para isolar os modificadores sem type da classificação no EquipmentManager.
	var weapon := make_weapon()
	var utility := AttackData.new()
	utility.attack_id = &"push"
	utility.hit_policy = KnockbackPolicy.new()
	utility.cooldown = 0
	weapon.attacks.append(utility)
	weapon.attacks.append(null)
	var effective: WeaponData = weapon.duplicate(true)
	var damage := DamageModifier.new()
	damage.bonus_damage = 4
	var crit := CritModifier.new()
	crit.chance = 0.125
	crit.multiplier = 1.5
	var chain := ChainModifier.new()
	chain.chains = 3
	var split := SplitModifier.new()
	split.count = 4
	split.angle = 30.0
	for i in 2:
		for modifier in [damage, crit, chain, split, CooldownModifier.new()]:
			modifier.apply(effective)

	var melee := effective.attacks[0]
	var projectile := effective.attacks[1]
	var push := effective.attacks[2]
	check(melee.damage == 18 and projectile.damage == 28, "direct and composite damage policies")
	check(push.damage == utility.damage and push.cooldown == 0, "knockback only and no cooldown")
	check(push.crit_chance == 0 and push.crit_multiplier == 1, "no crit on knockback")
	for attack in [melee, projectile]:
		check(attack.crit_chance == 0.25 and attack.crit_multiplier == 2.25, "crit stacks")
	# Chain e Split mantêm a semântica de atribuição dos valores configurados.
	check(projectile.chain_count == 3 and projectile.split_count == 4 and projectile.split_angle == 30,
		"projectile properties")
	check(melee.chain_count == 0 and melee.split_count == 0 and push.split_count == 0, "non-projectiles")
	check(weapon.attacks[1].chain_count == 0 and weapon.attacks[1].split_count == 0
		and weapon.attacks[1].crit_chance == 0, "original properties unchanged")
	check(effective.attacks[3] == null, "empty slot")


func test_shapes() -> void:
	var weapon := make_weapon()
	var arc := ArcShapeData.new()
	var cone := ConeShapeData.new()
	cone.resource_path = "res://tests/upgrades/virtual_cone.tres"
	weapon.attacks[0].shape = arc
	weapon.attacks[0].hit_shape = cone
	weapon.attacks[1].shape = cone
	weapon.attacks[1].hit_shape = cone
	var other := AttackData.new()
	other.shape = ShapeData.new()
	weapon.attacks.append(other)
	var area := AreaModifier.new()
	area.bonus_radius = 5.0
	for i in 2:
		var effective: WeaponData = weapon.duplicate(true)
		area.apply(effective)
		area.apply(effective)
		check(effective.attacks[0].shape.radius == arc.radius + 10, "visual radius")
		var hit := effective.attacks[0].hit_shape
		check(hit.radius == cone.radius + 10 and hit == effective.attacks[1].shape
			and hit == effective.attacks[1].hit_shape, "one bonus per shared shape per stack")
		check(effective.attacks[2].hit_shape == null and not "radius" in effective.attacks[2].shape,
			"missing and unsupported shapes")
		check(arc.radius == 50 and cone.radius == 50, "internal and external shapes unchanged")


func test_cooldown_history() -> void:
	var weapon := make_weapon()
	weapon.attacks[0].cooldown = 20.0
	weapon.attacks[1].cooldown = 60.0
	for attack in weapon.attacks:
		attack.pattern = RecordPattern.new()
	var node := WeaponBase.new()
	add_child(node)
	node.setup($Player, weapon)
	var executed := []
	node.set_meta("executed", executed)
	node.try_attack()
	check(executed == [&"melee", &"projectile"], "both ready on first attack")
	executed.clear()

	# Com o bônus, os intervalos passam a 10 s e 30 s.
	var previous := Time.get_ticks_msec() / 1000.0 - 15.0
	for attack in weapon.attacks:
		node._attack_last_times[attack.attack_id] = previous
	var haste := CooldownModifier.new()
	haste.reduction = 0.5
	$Player.upgrade_manager.add_modifier(haste)
	node.try_attack()
	check(executed == [&"melee"], "only the shorter cooldown is ready")
	check(node._attack_last_times[&"projectile"] == previous, "long cooldown history preserved")
	node.try_attack()
	check(executed.size() == 1, "recomposition does not reset cooldowns")
	node.queue_free()
