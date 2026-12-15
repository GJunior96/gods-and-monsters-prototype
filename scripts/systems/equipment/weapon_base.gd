class_name WeaponBase
extends EquipmentBase

const USEC_PER_SECOND := 1_000_000

@export var auto_aim := true

var can_attack := true
var _runtime_data: WeaponData
var _attack_last_times: Dictionary[StringName, int] = {}
var _clock_usec := 0
var _fraction_usec := 0.0


func setup(player_node: Node2D, equipment_data: EquipmentData) -> void:
	super.setup(player_node, equipment_data)
	# O Player solicita o ataque de forma síncrona durante o passo de física.
	process_physics_priority = player_node.process_physics_priority - 1


func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return
	# Preserva a fração de microssegundo entre passos, inclusive a 60 Hz.
	var elapsed := delta * USEC_PER_SECOND + _fraction_usec
	var whole := roundi(elapsed)
	_clock_usec += whole
	_fraction_usec = elapsed - whole


func _process(_delta) -> void:
	if player:
		_update_pose()


func _update_pose() -> void:
	global_position = player.global_position
	if data and auto_aim:
		var direction: Vector2 = player.attack_direction
		if not direction.is_zero_approx():
			look_at(global_position + direction)


func try_attack() -> void:
	if get_tree().paused:
		return

	_runtime_data = player.equipment_manager.get_final_weapon_data(data)

	if _runtime_data == null:
		return

	var ready_attacks: Array[AttackData] = []

	for attack: AttackData in _runtime_data.attacks:
		if attack == null or attack.pattern == null:
			continue

		if _attack_last_times.has(attack.attack_id):
			var elapsed := _clock_usec - _attack_last_times[attack.attack_id]
			if elapsed < roundi(attack.cooldown * USEC_PER_SECOND):
				continue

		ready_attacks.append(attack)

	if ready_attacks.is_empty():
		return

	player.update_target()
	_update_pose()

	for attack: AttackData in ready_attacks:
		_attack_last_times[attack.attack_id] = _clock_usec
		print("Executing attack: ", attack.attack_id)
		attack.pattern.execute(self, player, attack)

	player.on_attack.emit()


func get_runtime_data() -> WeaponData:
	return _runtime_data
