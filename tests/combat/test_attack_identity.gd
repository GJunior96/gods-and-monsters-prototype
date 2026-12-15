extends "res://tests/support/test_case.gd"

const RecordingWeapon := preload("res://tests/support/recording_weapon.gd")

@onready var equipment: EquipmentManager = $Player.equipment_manager
@onready var upgrades: UpgradeManager = $Player.upgrade_manager


func attack(id: StringName, cooldown: float) -> AttackData:
	var result := AttackData.new()
	result.attack_id = id
	result.cooldown = cooldown
	result.pattern = RecordingWeapon.Pattern.new()
	return result


func equip_probe(data: WeaponData) -> RecordingWeapon:
	var probe := RecordingWeapon.new()
	add_child(probe)
	probe.setup($Player, data)
	return probe


func _ready() -> void:
	test_originals()
	test_history()
	test_upgrades()
	finish()


func test_originals() -> void:
	var base := WeaponData.new()
	base.id = "identity_originals"
	var first := attack(&"same", 10)
	var duplicate := attack(&"same", 30)
	base.attacks.assign([null, attack(&"", 1), first, duplicate, attack(&"  ", 2), attack(&"Same", 30)])
	var probe := equip_probe(base)
	probe.try_attack()
	check(probe.executed == [&"same", &"Same"], "first wins, case preserved, invalid IDs rejected")
	check(probe._attack_last_times.size() == 2, "only accepted IDs have history")
	var effective := probe.get_runtime_data()
	check(effective.attacks.size() == 2 and effective.attacks[0].cooldown == 10, "first cooldown retained")
	probe.simulate_elapsed(15)
	probe.try_attack()
	check(probe.executed == [&"same"], "only first attack ready after 15 s")
	probe.simulate_elapsed(15)
	probe.try_attack()
	check(probe.executed == [&"same", &"Same"], "independent slow attack ready after 30 s")
	check(base.attacks.size() == 6 and first.attack_id == duplicate.attack_id
		and duplicate.cooldown == 30 and base.attacks[4].attack_id == &"  ", "no source edits")
	probe.queue_free()


func test_upgrades() -> void:
	var base := WeaponData.new()
	base.id = "identity_upgrades"
	base.attacks.append(attack(&"base", 10))
	var grants := []
	for id in [&"base", &"extra", &"extra", &""]:
		var grant := UpgradeAddAttack.new()
		grant.id = "grant_%d" % grants.size()
		grant.attack = attack(id, 20 + grants.size())
		grants.append(grant)
	UpgradeDatabase.get_available($Player, upgrades)
	var catalog := UpgradeDatabase.upgrades
	check(UpgradeDatabase._index_upgrades(grants).is_empty(), "upgrade catalog")
	for grant in grants:
		upgrades.apply_upgrade(grant)
	var probe := equip_probe(base)
	probe.try_attack()
	check(probe.executed == [&"base", &"extra"], "one simultaneous execution per unique ID")
	var previous := probe._attack_last_times[&"extra"]
	probe.simulate_elapsed(15)
	for i in 3:
		upgrades.rebuild()
		var effective := equipment.get_final_weapon_data(base)
		check(effective.attacks.size() == 2 and effective.attacks[0].cooldown == 10
			and effective.attacks[1].cooldown == 21, "original then first eligible grant")
	probe.try_attack()
	check(probe.executed == [&"base"] and probe._attack_last_times[&"extra"] == previous,
		"upgrade rebuild preserves extra cooldown")
	var other := WeaponData.new()
	other.id = "other"
	var other_data := equipment.get_final_weapon_data(other)
	check(other_data.attacks.size() == 2 and other_data.attacks[0].cooldown == 20,
		"rejected grant remains usable on another weapon")
	check(upgrades.extra_attacks.size() == 4 and upgrades.extra_attacks[2] == grants[2].attack
		and grants[2].attack.attack_id == &"extra", "upgrade resources preserved")
	upgrades.add_extra_attack(null)
	check(equipment.get_final_weapon_data(base).attacks.size() == 2, "null grant ignored")
	probe.queue_free()
	upgrades.upgrades.clear()
	upgrades.rebuild()
	UpgradeDatabase._index_upgrades(catalog.duplicate())


func test_history() -> void:
	var base := WeaponData.new()
	base.attacks.assign([attack(&"fast", 10), attack(&"slow", 30)])
	var a := equip_probe(base)
	var b := equip_probe(base)
	a.try_attack()
	check(b._attack_last_times.is_empty(), "shared data, independent history")
	var previous := a._attack_last_times[&"slow"]
	a.simulate_elapsed(15)
	base.attacks.reverse()
	base.emit_changed()
	a.try_attack()
	check(a.get_runtime_data().attacks[0].attack_id == &"slow", "cached order updated")
	check(a.executed == [&"fast"] and a._attack_last_times[&"slow"] == previous, "history follows ID")
	b.try_attack()
	check(b.executed == [&"slow", &"fast"], "second weapon ready in new order")
	a.executed.clear()
	a.try_attack()
	check(a.executed.is_empty(), "recomposition does not reset cooldowns")
	a.queue_free()
	b.queue_free()
