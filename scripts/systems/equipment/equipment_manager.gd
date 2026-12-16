class_name EquipmentManager
extends Node

@onready var weapon_slot: EquipmentSlot = $WeaponSlot
#@onready var defense_slot: EquipmentSlot = $DefenseSlot
#@onready var magic_slot: EquipmentSlot = $MagicSlot
var player: Node2D
#var slots := {}
var slots: Dictionary[SlotType.Type, EquipmentSlot] = {}
var _reported_attack_issues: Dictionary[String, bool] = {}


func setup(_player: Node2D) -> void:
	player = _player


func _ready():
	EventBus.attack_requested.connect(_on_attack_requested)

	slots[SlotType.Type.WEAPON] = $WeaponSlot
	#slots["defense"] = $DefenseSlot
	#slots["magic"] = $MagicSlot


func equip(data: EquipmentData, _player) -> void:
	if data == null:
		GlobalLogger.log("Equipamento ausente.", GlobalLogger.LogLevel.WARN)
		return
	var slot: EquipmentSlot = slots.get(data.slot_type)
	if not is_instance_valid(slot) or slot.is_queued_for_deletion():
		GlobalLogger.log("Slot indisponível para %s" % data.id, GlobalLogger.LogLevel.WARN)
		return
	var equipment := data.create_instance(player)
	if equipment == null or (slot == weapon_slot and not equipment is WeaponBase):
		if equipment != null:
			equipment.free()
		GlobalLogger.log("Instância incompatível para %s" % data.id, GlobalLogger.LogLevel.WARN)
		return
	slot.equip(equipment)


func _on_attack_requested() -> void:
	var slot = slots[SlotType.Type.WEAPON]

	for eq in slot.equipments:
		if eq is WeaponBase:
			eq.try_attack()


func get_final_weapon_data(base_data: WeaponData) -> WeaponData:
	var final: WeaponData = base_data.duplicate(true)
	var accepted: Dictionary[StringName, bool] = {}
	var originals := final.attacks
	final.attacks = []
	for i in originals.size():
		if _accept_attack(originals[i], accepted, base_data, "original", i):
			final.attacks.append(originals[i])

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
	var extras: Array[AttackData] = player.upgrade_manager.extra_attacks
	for i in extras.size():
		if _accept_attack(extras[i], accepted, base_data, "adicional", i):
			final.attacks.append(extras[i].duplicate(true))

	for mod in global_additive:
		mod.apply(final)

	# Os multiplicadores locais só recebem os ataques originais, já com os bônus aditivos.
	if not local_multiplicative.is_empty():
		var effective_extras := final.attacks.slice(original_count)
		final.attacks.resize(original_count)
		for mod in local_multiplicative:
			mod.apply(final)
		final.attacks.append_array(effective_extras)

	for mod in global_multiplicative:
		mod.apply(final)

	return final


func _accept_attack(attack: AttackData, accepted: Dictionary[StringName, bool],
		weapon: WeaponData, origin: String, index: int) -> bool:
	var reason: String
	if attack == null:
		reason = "ataque nulo"
	elif String(attack.attack_id).strip_edges().is_empty():
		reason = "attack_id vazio"
	elif accepted.has(attack.attack_id):
		reason = "attack_id duplicado '%s'" % attack.attack_id
	else:
		accepted[attack.attack_id] = true
		return true

	# A composição pode se repetir a cada tick enquanto o disparo estiver pressionado.
	var label := weapon.id if not weapon.id.is_empty() else str(weapon.get_instance_id())
	var message := "Arma %s, ataque %s[%d] ignorado: %s" % [label, origin, index, reason]
	if not _reported_attack_issues.has(message):
		_reported_attack_issues[message] = true
		GlobalLogger.log(message, GlobalLogger.LogLevel.WARN)
	return false


func _sort_modifiers(mod: Modifier, additive_mods: Array, multiplicative_mods: Array) -> void:
	if mod.type == ModifierType.Type.ADDITIVE:
		additive_mods.append(mod)
	elif mod.type == ModifierType.Type.MULTIPLICATIVE:
		multiplicative_mods.append(mod)
