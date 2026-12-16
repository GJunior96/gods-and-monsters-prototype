class_name UpgradeManager
extends Node

var player
var upgrades := {} # id -> stacks
var global_modifiers: Array[Modifier] = []
var extra_attacks: Array[AttackData] = []
var weapon_revision := 0
var _rebuilding := false


func setup(p):
	player = p


func apply_upgrade(upgrade: UpgradeData):
	var current = upgrades.get(upgrade.id, 0)
	upgrades[upgrade.id] = current + 1

	# Equipar é um efeito da aquisição. Repeti-lo substituiria a instância e seus cooldowns.
	if upgrade is UpgradeAddEquipment:
		upgrade.apply(player, self)
	rebuild()


func rebuild():
	var previous_modifiers := global_modifiers.duplicate()
	var previous_attacks := extra_attacks.duplicate()
	_rebuilding = true
	# Clear all modifiers
	global_modifiers.clear()

	# Clear all extra attacks
	extra_attacks.clear()

	# reset base stats
	reset_player_stats()

	# Reaplica apenas efeitos reconstruíveis.
	for id in upgrades.keys():
		var upgrade = UpgradeDatabase.get_by_id(id)
		if upgrade and not upgrade is UpgradeAddEquipment:
			upgrade.apply(player, self)

	_rebuilding = false
	# A ordem e as repetições dos Resources representam composição e stacks.
	if previous_modifiers != global_modifiers or previous_attacks != extra_attacks:
		weapon_revision += 1


func reset_player_stats():
	player.speed = player.base_speed
	player.max_life = player.base_max_life


func get_stack(id: String) -> int:
	return upgrades.get(id, 0)


func add_modifier(modifier: Modifier) -> void:
	if modifier == null:
		GlobalLogger.log("UpgradeManager: ignorando modificador nulo.", GlobalLogger.LogLevel.WARN)
		return
	global_modifiers.append(modifier)
	if not _rebuilding:
		weapon_revision += 1


func get_modifiers() -> Array:
	return global_modifiers


func add_extra_attack(attack: AttackData) -> void:
	extra_attacks.append(attack)
	if not _rebuilding:
		weapon_revision += 1
