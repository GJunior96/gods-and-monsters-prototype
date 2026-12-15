extends "res://tests/support/test_case.gd"


func _ready() -> void:
	test_catalog()
	test_classification()
	test_composition()
	finish()


func test_catalog() -> void:
	var manager: UpgradeManager = $Player.upgrade_manager
	var equipment: EquipmentManager = $Player.equipment_manager
	var sword: WeaponData = load("res://data/equipment/weapons/sword_data.tres")
	var damage: UpgradeAddModifier = UpgradeDatabase.get_by_id("damage_upgrade")
	var speed := UpgradeDatabase.get_by_id("speed_upgrade")
	manager.apply_upgrade(damage)
	manager.apply_upgrade(speed)
	manager.rebuild()
	check(manager.get_modifiers().has(damage.modifier), "damage survives rebuild")
	check(not manager.get_modifiers().has(null), "no null after damage and speed")
	equipment.get_final_weapon_data(sword)
	manager.upgrades.clear()
	manager.rebuild()
	manager.apply_upgrade(UpgradeDatabase.get_by_id("area_upgrade"))
	equipment.get_final_weapon_data(sword)
	manager.upgrades.clear()
	manager.rebuild()


func test_classification() -> void:
	for mod in [DamageModifier.new(), AreaModifier.new(), CritModifier.new(),
			ChainModifier.new(), SplitModifier.new(), MultiAttackModifier.new()]:
		check(mod.get("type") == ModifierType.Type.ADDITIVE, mod.get_script().get_global_name())
	var cooldown := CooldownModifier.new()
	check(cooldown.type == ModifierType.Type.MULTIPLICATIVE, "cooldown default")
	cooldown.type = ModifierType.Type.ADDITIVE
	check(cooldown.duplicate().type == ModifierType.Type.ADDITIVE, "explicit cooldown type")
	var path := "user://test_cooldown_%d.tres" % OS.get_process_id()
	var saved := ResourceSaver.save(cooldown, path)
	check(saved == OK, "save explicit cooldown type")
	if saved == OK:
		var restored := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as CooldownModifier
		var removed := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		check(removed == OK and not FileAccess.file_exists(path), "remove temporary cooldown resource")
		check(restored != null and restored.type == ModifierType.Type.ADDITIVE, "reload additive cooldown")
	var damage := DamageModifier.new()
	damage.type = ModifierType.Type.MULTIPLICATIVE
	check(damage.duplicate().type == ModifierType.Type.MULTIPLICATIVE, "explicit damage type")


func test_composition() -> void:
	var manager: UpgradeManager = $Player.upgrade_manager
	var weapon := WeaponData.new()
	var attack := AttackData.new()
	attack.attack_id = &"original"
	attack.pattern = ProjectileAttack.new()
	attack.hit_policy = DamagePolicy.new()
	attack.hit_shape = ConeShapeData.new()
	weapon.attacks.append(attack)
	var extra: AttackData = attack.duplicate(true)
	extra.attack_id = &"extra"
	manager.add_extra_attack(extra)
	var local := AreaModifier.new()
	local.bonus_radius = 3
	weapon.modifiers.assign([null, local])
	var global := AreaModifier.new()
	global.bonus_radius = 5
	var crit := CritModifier.new()
	crit.chance = 0.25
	for mod in [global, null, crit, ChainModifier.new(), SplitModifier.new()]:
		manager.add_modifier(mod)
	check(manager.get_modifiers().size() == 4 and not manager.get_modifiers().has(null), "reject null")
	var result: WeaponData = $Player.equipment_manager.get_final_weapon_data(weapon)
	check(result.attacks[0].hit_shape.radius == attack.hit_shape.radius + 8, "local and global area")
	check(result.attacks[1].hit_shape.radius == extra.hit_shape.radius + 5, "global area only")
	for current in result.attacks:
		check(current.crit_chance == 0.25 and current.crit_multiplier == 2, "crit")
		check(current.chain_count == 2 and current.split_count == 2, "chain and split")
