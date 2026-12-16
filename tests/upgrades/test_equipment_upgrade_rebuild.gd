extends "res://tests/support/test_case.gd"


const SWORD := preload("res://data/equipment/weapons/sword_data.tres")


func _ready() -> void:
	var player: Player = preload("res://scenes/player/player.tscn").instantiate()
	add_child(player)
	var manager: UpgradeManager = player.upgrade_manager
	var slot: EquipmentSlot = player.equipment_manager.weapon_slot
	var original: WeaponBase = slot.equipments[0]
	var equip := UpgradeAddEquipment.new()
	equip.id = "weapon"
	equip.equipment = SWORD.duplicate(true)
	var invalid := UpgradeAddEquipment.new()
	invalid.id = "invalid"
	invalid.equipment = WeaponData.new()
	var bonus := UpgradeDatabase.get_by_id("damage_upgrade")
	var catalog := UpgradeDatabase.upgrades
	UpgradeDatabase._index_upgrades([equip, invalid, bonus])
	manager.apply_upgrade(equip)
	var weapon: WeaponBase = slot.equipments[0]
	check(weapon != original and weapon.data == equip.equipment, "equip on acquisition")
	weapon.try_attack()
	var fired := weapon._attack_last_times[&"Slash"]
	var cached := weapon.get_runtime_data()
	manager.rebuild()
	manager.rebuild()
	check(slot.equipments == [weapon] and not weapon.is_queued_for_deletion(), "same weapon")
	check(weapon.get_runtime_data() == cached, "same cache")
	manager.apply_upgrade(invalid)
	check(slot.equipments == [weapon] and weapon.get_runtime_data() == cached, "invalid equipment rejected")
	manager.apply_upgrade(bonus)
	check(weapon.get_runtime_data() != cached and weapon.get_runtime_data().attacks[0].damage == 12, "bonus applied")
	weapon._physics_process(0.1)
	weapon.try_attack()
	check(weapon._attack_last_times[&"Slash"] == fired, "cooldown preserved")
	slot.is_multi = true
	manager.rebuild()
	manager.rebuild()
	await frames(2)
	check(slot.equipments == [weapon] and slot.get_child_count() == 1, "no duplicates")
	manager.upgrades.clear()
	manager.rebuild()
	UpgradeDatabase._index_upgrades(catalog)
	finish()
