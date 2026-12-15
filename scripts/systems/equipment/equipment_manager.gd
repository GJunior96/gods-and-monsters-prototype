class_name EquipmentManager
extends Node

@onready var weapon_slot: EquipmentSlot = $WeaponSlot
#@onready var defense_slot: EquipmentSlot = $DefenseSlot
#@onready var magic_slot: EquipmentSlot = $MagicSlot
var player: Node2D
#var slots := {}
var slots: Dictionary[SlotType.Type, EquipmentSlot] = {}


func setup(_player: Node2D) -> void:
	player = _player


func _ready():
	EventBus.attack_requested.connect(_on_attack_requested)

	slots[SlotType.Type.WEAPON] = $WeaponSlot
	#slots["defense"] = $DefenseSlot
	#slots["magic"] = $MagicSlot


func equip(data: EquipmentData, _player) -> void:
	var equipment = data.create_instance(player)
	var slot = slots[data.slot_type]

	slot.equip(equipment)


func _on_attack_requested() -> void:
	var slot = slots[SlotType.Type.WEAPON]

	for eq in slot.equipments:
		if eq is WeaponBase:
			eq.try_attack()


func get_final_weapon_data(base_data: WeaponData) -> WeaponData:
	var final: WeaponData = base_data.duplicate(true)

	var local_additive := []
	var local_multiplicative := []
	var global_additive := []
	var global_multiplicative := []

	for mod in base_data.modifiers:
		if mod != null:
			_sort_modifiers(mod, local_additive, local_multiplicative)

	for mod in player.upgrade_manager.get_modifiers():
		_sort_modifiers(mod, global_additive, global_multiplicative)

	for mod in local_additive:
		mod.apply(final)

	var original_count := final.attacks.size()
	for atk in player.upgrade_manager.extra_attacks:
		final.attacks.append(atk.duplicate(true))

	for mod in global_additive:
		mod.apply(final)

	# Os multiplicadores locais só recebem os ataques originais, já com os bônus aditivos.
	if not local_multiplicative.is_empty():
		var extras := final.attacks.slice(original_count)
		final.attacks.resize(original_count)
		for mod in local_multiplicative:
			mod.apply(final)
		final.attacks.append_array(extras)

	for mod in global_multiplicative:
		mod.apply(final)

	return final


func _sort_modifiers(mod: Modifier, additive_mods: Array, multiplicative_mods: Array) -> void:
	if mod.type == ModifierType.Type.ADDITIVE:
		additive_mods.append(mod)
	elif mod.type == ModifierType.Type.MULTIPLICATIVE:
		multiplicative_mods.append(mod)
