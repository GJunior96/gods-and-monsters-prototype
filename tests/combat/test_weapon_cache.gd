extends "res://tests/support/test_case.gd"

const SWORD := preload("res://data/equipment/weapons/sword_data.tres")

var player: Player
var equipment: CountingEquipment
var upgrades: UpgradeManager


class CountingEquipment extends EquipmentManager:
	var count := 0

	func get_final_weapon_data(base_data: WeaponData) -> WeaponData:
		count += 1
		return super.get_final_weapon_data(base_data)


func _ready() -> void:
	player = preload("res://scenes/player/player.tscn").instantiate()
	player.get_node("EquipmentManager").set_script(CountingEquipment)
	add_child(player)
	equipment = player.equipment_manager
	upgrades = player.upgrade_manager
	var weapon: WeaponBase = equipment.weapon_slot.equipments[0]
	check(equipment.count == 0, "lazy equip")
	await test_active_slash(weapon)
	test_global_changes(weapon)
	await test_local_changes(weapon)
	check(SWORD.attacks.size() == 1 and SWORD.attacks[0].damage == 10
		and SWORD.attacks[0].hit_shape.radius == 50 and SWORD.modifiers.is_empty(), "sword unchanged")
	finish()


func test_active_slash(weapon: WeaponBase) -> void:
	var initial := weapon.get_runtime_data()
	var enemy: Enemy = preload("res://scenes/enemies/enemy.tscn").instantiate()
	enemy.position = Vector2.RIGHT * 35
	add_child(enemy)
	await frames(3)
	check(player._debug_points == initial.attacks[0].hit_shape.generate(), "initial debug geometry")
	for i in 120:
		weapon.try_attack()
	var slash := get_child(-1) as SlashAttack
	var fired := weapon._attack_last_times[&"Slash"]
	check(equipment.count == 1 and slash.data == initial.attacks[0], "cached attempts")
	for id in ["damage_upgrade", "speed_upgrade", "area_upgrade"]:
		upgrades.apply_upgrade(UpgradeDatabase.get_by_id(id))
	check(equipment.count == 1 and upgrades.weapon_revision == 3, "one revision per upgrade")
	player._update_attack_debug()
	var upgraded := weapon.get_runtime_data()
	var attack := upgraded.attacks[0]
	check(upgraded != initial and attack.damage == 12 and attack.hit_shape.radius == 55
		and is_equal_approx(attack.cooldown, 0.45), "combined upgrades")
	check(player._debug_points == attack.hit_shape.generate() and player._debug_range == upgraded.attack_range,
		"debug uses effective shape and weapon range")
	weapon.try_attack()
	check(weapon._attack_last_times[&"Slash"] == fired and get_child(-1) == slash, "cooldown retained")
	check(slash.data.damage == 10 and slash.data.shape.radius == 50, "active strike retains old values")
	await frames(15)
	check(enemy.life == 30, "impact uses original damage")
	check(equipment.count == 2, "debug and attack share one rebuild")
	enemy.queue_free()
	upgrades.rebuild()
	check(weapon.get_runtime_data() == upgraded and upgrades.weapon_revision == 3, "unchanged rebuild")


func test_global_changes(weapon: WeaponBase) -> void:
	var extra: AttackData = SWORD.attacks[0].duplicate(true)
	extra.attack_id = &"extra"
	upgrades.add_extra_attack(extra)
	var expanded := weapon.get_runtime_data()
	check(expanded.attacks.size() == 2 and expanded.attacks[1].damage == 12, "additional attack")
	var bonus := DamageModifier.new()
	bonus.bonus_damage = 3
	upgrades.add_modifier(bonus)
	upgrades.add_modifier(bonus)
	var stacked := weapon.get_runtime_data()
	check(stacked.attacks[0].damage == 18 and stacked.attacks[1].damage == 18, "direct stacks")
	check(expanded.attacks[1].damage == 12 and extra.damage == 10, "old snapshot and grant unchanged")
	upgrades.upgrades.clear()
	upgrades.rebuild()
	var reset := weapon.get_runtime_data()
	check(reset.attacks.size() == 1 and reset.attacks[0].damage == 10, "remove extras and bonuses")
	check(equipment.count == 5, "one composition per requested version")


func test_local_changes(old: WeaponBase) -> void:
	var base: WeaponData = SWORD.duplicate(true)
	var count := equipment.count
	player.equip(base)
	var first: WeaponBase = equipment.weapon_slot.equipments[0]
	var second := base.create_instance(player) as WeaponBase
	add_child(second)
	check(old.is_queued_for_deletion() and equipment.count == count, "lazy replacement")
	var a := first.get_runtime_data()
	var b := second.get_runtime_data()
	check(a != b and a.attacks[0] != b.attacks[0], "shared source, separate caches")
	var bonus := DamageModifier.new()
	bonus.bonus_damage = 4
	base.modifiers.append(bonus)
	base.emit_changed()
	base.emit_changed()
	check(first.get_runtime_data().attacks[0].damage == 14 and second.get_runtime_data().attacks[0].damage == 14,
		"shared source notifies both weapons")
	check(old.get_runtime_data().attacks[0].damage == 10 and equipment.count == count + 4,
		"unrelated cache unaffected and repeated notifications coalesced")
	bonus.bonus_damage = 5
	base.emit_changed()
	check(first.get_runtime_data().attacks[0].damage == 15 and a.attacks[0].damage == 10,
		"nested local edit with explicit notification")
	second.queue_free()
	await frames(3)
	check(not is_instance_valid(old) and base.changed.get_connections().size() == 1,
		"only equipped weapon still listening")
