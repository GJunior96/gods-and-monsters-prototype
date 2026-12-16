extends "res://tests/support/test_case.gd"


const SWORD := preload("res://data/equipment/weapons/sword_data.tres")


class WrongEquipment extends EquipmentData:
	func create_instance(_player) -> EquipmentBase:
		return EquipmentBase.new()


func _ready() -> void:
	var player: Player = preload("res://scenes/player/player.tscn").instantiate()
	player.starting_equipment_id = "missing"
	add_child(player)
	var slot: EquipmentSlot = player.equipment_manager.weapon_slot
	check(slot.equipments.is_empty(), "missing initial equipment")
	player.equip(SWORD)
	check(slot.equipments.size() == 1 and slot.equipments.front() is WeaponBase, "valid sword")
	var original := slot.equipments.front() as WeaponBase
	original.try_attack()
	var unsupported: WeaponData = SWORD.duplicate()
	unsupported.slot_type = SlotType.Type.DEFENSE
	var empty := WeaponData.new()
	empty.weapon_scene = PackedScene.new()
	var wrong := WeaponData.new()
	wrong.weapon_scene = PackedScene.new()
	var root := Node2D.new()
	check(wrong.weapon_scene.pack(root) == OK, "pack incompatible root")
	root.free()
	for invalid in [null, unsupported, EquipmentData.new(), WeaponData.new(), empty, wrong, WrongEquipment.new()]:
		player.equip(invalid)
		check(slot.equipments == [original] and not original.is_queued_for_deletion(), "keep original")
	await frames(2)
	check(slot.get_child_count() == 1 and original._attack_last_times.has(&"Slash"), "keep cooldown")
	finish()
