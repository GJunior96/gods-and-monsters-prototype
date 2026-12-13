class_name WeaponBase
extends EquipmentBase

@export var auto_aim := true

var can_attack := true
var _runtime_data: WeaponData
var _attack_last_times: Dictionary[StringName, float] = {}

func _process(_delta) -> void:
	if player:
		global_position = player.global_position
		
	if not data:
		return

	if auto_aim:
		var dir = player.attack_direction
		if dir:
			look_at(dir)


# func try_attack() -> void:
# 	if not can_attack:
# 		return
# 	_runtime_data = player.equipment_manager.get_final_weapon_data(data)

# 	var now = Time.get_ticks_msec() / 1000.0

# 	#var attack = _runtime_data.attacks[0] # TODO: select attack based on pattern

# 	for attack in _runtime_data.attacks:
# 		if now - attack.last_attack_time < attack.cooldown:
# 			continue

# 		attack.pattern.execute(self, player, attack)

# 		attack.last_attack_time = now


# 	#_runtime_data.attack_pattern.execute(self, player, attack)


# 	player.update_target()
# 	player.on_attack.emit()

# 	can_attack = false
# 	print("runtime_data: ", _runtime_data.attacks[0].cooldown)
# 	await get_tree().create_timer(_runtime_data.cooldown).timeout

# 	can_attack = true

func try_attack() -> void:
	_runtime_data = player.equipment_manager.get_final_weapon_data(data)

	if _runtime_data == null:
		return

	var now: float = Time.get_ticks_msec() / 1000.0
	var ready_attacks: Array[AttackData] = []

	for attack: AttackData in _runtime_data.attacks:
		if attack == null or attack.pattern == null:
			continue

		if attack.attack_id == &"":
			push_warning("Ataque sem attack_id configurado.")
			continue

		var last_time: float = _attack_last_times.get(
			attack.attack_id,
			-INF
		)

		if now - last_time < attack.cooldown:
			continue

		ready_attacks.append(attack)

	if ready_attacks.is_empty():
		return

	player.update_target()

	for attack: AttackData in ready_attacks:
		_attack_last_times[attack.attack_id] = now
		print("Executing attack: ", attack.attack_id)
		attack.pattern.execute(self, player, attack)

	player.on_attack.emit()


func get_runtime_data() -> WeaponData:
	return _runtime_data
