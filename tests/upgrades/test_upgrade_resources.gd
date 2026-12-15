extends "res://tests/support/test_case.gd"

const SWORD: WeaponData = preload("res://data/equipment/weapons/sword_data.tres")
const DAMAGE := "damage_upgrade"
const SPEED := "speed_upgrade"
const AREA := "area_upgrade"

@onready var manager: UpgradeManager = $Player.upgrade_manager
@onready var equipment: EquipmentManager = $Player.equipment_manager


func _ready() -> void:
	check_catalog()
	var movement: float = $Player.speed
	check_sword([], movement)
	for order in [[DAMAGE, SPEED, AREA], [DAMAGE, AREA, SPEED], [SPEED, DAMAGE, AREA],
			[SPEED, AREA, DAMAGE], [AREA, DAMAGE, SPEED], [AREA, SPEED, DAMAGE]]:
		var acquired := []
		for id in order:
			var upgrade := UpgradeDatabase.get_by_id(id)
			check(upgrade in UpgradeDatabase.get_available($Player, manager), "available " + id)
			manager.apply_upgrade(upgrade)
			acquired.append(id)
			check(manager.get_stack(id) == 1 and upgrade not in UpgradeDatabase.get_available($Player, manager),
				"offer limit " + id)
			check_sword(acquired, movement)
		for i in 3:
			manager.rebuild()
			check_sword(acquired, movement)
		manager.upgrades.clear()
		manager.rebuild()
		check_sword([], movement)
	check_independent_cooldowns()
	check_catalog()
	finish()


func check_catalog() -> void:
	var damage: UpgradeAddModifier = UpgradeDatabase.get_by_id(DAMAGE)
	var speed: UpgradeAddModifier = UpgradeDatabase.get_by_id(SPEED)
	var area: UpgradeAddModifier = UpgradeDatabase.get_by_id(AREA)
	for upgrade in [damage, speed, area]:
		check(upgrade.max_stacks == 1 and upgrade.rarity == 1 and upgrade.weight == 1.0, upgrade.id)
	check(damage.name == "Damage Upgrade" and damage.description == "Increases attack damage by 2.", DAMAGE)
	check(speed.name == "Attack Speed Upgrade" and speed.description == "Reduces attack cooldown by 10%.", SPEED)
	check(area.name == "Area Upgrade" and area.description == "Increases attack radius by 5 units.", AREA)
	check(damage.modifier is DamageModifier and damage.modifier.type == ModifierType.Type.ADDITIVE
		and damage.modifier.bonus_damage == 2, "additive damage")
	check(speed.modifier is CooldownModifier and speed.modifier.type == ModifierType.Type.MULTIPLICATIVE
		and is_equal_approx(speed.modifier.reduction, 0.9), "multiplicative cooldown")
	check(area.modifier is AreaModifier and area.modifier.type == ModifierType.Type.ADDITIVE
		and area.modifier.bonus_radius == 5, "additive radius")


func check_sword(acquired: Array, movement: float) -> void:
	var attack := equipment.get_final_weapon_data(SWORD).attacks[0]
	var radius := 55.0 if AREA in acquired else 50.0
	var label := str(acquired)
	check(attack.damage == (12 if DAMAGE in acquired else 10), "%s damage=%s" % [label, attack.damage])
	check(is_equal_approx(attack.cooldown, 0.45 if SPEED in acquired else 0.5),
		"%s cooldown=%s" % [label, attack.cooldown])
	check(attack.shape.radius == radius and attack.hit_shape.radius == radius,
		"%s radii=%s/%s" % [label, attack.shape.radius, attack.hit_shape.radius])
	check($Player.speed == movement and manager.get_modifiers().size() == acquired.size(), "movement and count " + label)
	var base := SWORD.attacks[0]
	check(base.damage == 10 and base.cooldown == 0.5 and base.shape.radius == 50
		and base.hit_shape.radius == 50, "original sword " + label)


func check_independent_cooldowns() -> void:
	var extra := AttackData.new()
	extra.attack_id = &"secondary"
	extra.cooldown = 2.0
	manager.apply_upgrade(UpgradeDatabase.get_by_id(SPEED))
	manager.add_extra_attack(extra)
	var attacks := equipment.get_final_weapon_data(SWORD).attacks
	check(attacks[0].attack_id == &"Slash" and is_equal_approx(attacks[0].cooldown, 0.45), "slash cooldown")
	check(attacks[1].attack_id == extra.attack_id and is_equal_approx(attacks[1].cooldown, 1.8)
		and extra.cooldown == 2.0, "secondary cooldown")
