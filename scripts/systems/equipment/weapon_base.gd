class_name WeaponBase
extends EquipmentBase

signal execution_started(execution: AttackExecution)

const USEC_PER_SECOND := 1_000_000

@export var auto_aim := true

var _runtime_data: WeaponData
var _weapon_revision := -1
var _attack_last_times: Dictionary[StringName, int] = {}
var _reported_unavailable: Dictionary[StringName, bool] = {}
var _clock_usec := 0
var _fraction_usec := 0.0


func setup(player_node: Node2D, equipment_data: EquipmentData) -> void:
	if data and data.changed.is_connected(_invalidate_runtime_data):
		data.changed.disconnect(_invalidate_runtime_data)
	super.setup(player_node, equipment_data)
	data.changed.connect(_invalidate_runtime_data)
	_invalidate_runtime_data()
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

	var effective := get_runtime_data()
	if effective == null:
		return

	var ready_attacks: Array[AttackData] = []

	for attack: AttackData in effective.attacks:
		if attack == null or attack.pattern == null:
			continue
		# Mantém os dados para os modificadores sem consumir cooldown ou emitir on_attack.
		if attack.pattern is AttackPatternSpin or (attack.pattern is ProjectileAttack and not attack.animation_action):
			if not _reported_unavailable.has(attack.attack_id):
				_reported_unavailable[attack.attack_id] = true
				GlobalLogger.log("Ataque indisponível: %s" % attack.attack_id, GlobalLogger.LogLevel.WARN)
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

	var fired := false
	for attack: AttackData in ready_attacks:
		if attack.animation_action:
			var execution := attack.pattern.start_linked(player, attack)
			if not execution:
				if not _reported_unavailable.has(attack.attack_id):
					_reported_unavailable[attack.attack_id] = true
					GlobalLogger.log("Vínculo indisponível: %s / %s" % [attack.attack_id, attack.animation_action], GlobalLogger.LogLevel.WARN)
				continue
			_attack_last_times[attack.attack_id] = _clock_usec
			execution_started.emit(execution)
		else:
			_attack_last_times[attack.attack_id] = _clock_usec
			attack.pattern.execute(self, player, attack)
		fired = true

	if fired:
		player.on_attack.emit()


func _invalidate_runtime_data() -> void:
	_runtime_data = null


func get_runtime_data() -> WeaponData:
	if not data or not is_instance_valid(player):
		return null
	var revision: int = player.upgrade_manager.weapon_revision
	if _runtime_data == null or _weapon_revision != revision:
		# Substitui a composição inteira. Golpes ativos mantêm os AttackData anteriores.
		_runtime_data = player.equipment_manager.get_final_weapon_data(data)
		_weapon_revision = revision
	return _runtime_data
