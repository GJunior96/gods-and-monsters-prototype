extends "res://tests/support/combat_case.gd"

const SHOGAR := "res://assets/characters/shogar"
const SWORD := preload("res://data/equipment/weapons/sword_data.tres")

var executions: Array[AttackExecution] = []
var fired: Array[Dictionary] = []
var attack_signals := 0


func _ready() -> void:
	if scenario == "manual":
		if not ResourceLoader.exists(CharacterFrames.config_path(SHOGAR)):
			push_error("A validação interativa requer os assets de Shogar.")
			get_tree().quit(1)
			return
		await _test_gameplay()
		return
	_test_clock()
	await _test_missing()
	if ResourceLoader.exists(CharacterFrames.config_path(SHOGAR)):
		await _test_gameplay()
	else:
		print("SKIP Shogar assets unavailable")
	finish()


func _add_keys(action: AnimationConfig, direction: String) -> void:
	for i in [1, 5]:
		var key := AnimationAnchor.new()
		key.direction = direction
		key.frame = i
		key.position = Vector2(i * 10, 0)
		action.anchors.append(key)
	var event := AnimationEvent.new()
	event.event_name = &"release"
	event.anchor_name = &"right_hand"
	event.trigger_frame = 3
	action.events.append(event)


func _test_clock() -> void:
	var config := AnimationConfig.new()
	config.base_fps = 10
	var span := AnimationSegment.new()
	span.start_frame = 2
	span.end_frame = 4
	span.repeat_count = 3
	span.end_speed = 4
	span.interpolation = AnimationSegment.SpeedInterpolation.LINEAR
	config.segments.append(span)
	_add_keys(config, "n")
	var clock := CharacterAnimationPlayer.new()
	clock.event_triggered.connect(fired.append)
	clock.start_timeline(5, config, "n")
	check(clock.source_frame() == 1 and not clock.loop and config.loop, "one execution, source loop unchanged")
	clock.advance(0.05)
	check(clock.get_anchor(&"right_hand").position.is_equal_approx(Vector2(15, 0)), "interpolated anchor")
	clock.pause()
	clock.advance(1)
	check(clock.elapsed == 0.05, "paused without sprite")
	clock.play()
	clock.set_speed(3)
	clock.advance(0.02)
	check(is_equal_approx(clock.elapsed, 0.11), "execution rate")
	clock.advance(2)
	check(fired.size() == 3 and clock.source_frame() == 5, "all accelerated passages")
	for i in fired.size():
		check(fired[i].passage == i + 1 and fired[i].frame == 3, "ordered crossing")
		check(fired[i].anchor_pose.position == Vector2(30, 0), "anchor sampled at event frame")
	clock.seek(3)
	check(fired.size() == 3 and clock.source_frame() == 3, "silent seek")
	fired.clear()


func _linked(id: StringName, action: StringName, priority: int) -> AttackData:
	var attack := SWORD.attacks[0].duplicate(true) as AttackData
	attack.attack_id = id
	attack.animation_action = action
	attack.pose_priority = priority
	attack.attack_duration = 0.001
	attack.cooldown = 10
	return attack


func _test_missing() -> void:
	var actor := preload("res://scenes/player/player.tscn").instantiate() as Player
	add_child(actor)
	actor.on_attack.connect(_count_attack)
	var weapon: WeaponBase = actor.equipment_manager.weapon_slot.equipments.front()
	var data := WeaponData.new()
	data.attacks.append(_linked(&"invalid", &"missing", 1))
	weapon.setup(actor, data)
	weapon.try_attack()
	check(weapon._attack_last_times.is_empty() and attack_signals == 0, "missing presentation consumes nothing")
	actor.queue_free()
	await frames(2)


func _count_attack() -> void:
	attack_signals += 1


func _started(execution: AttackExecution) -> void:
	executions.append(execution)
	execution.clock.event_triggered.connect(fired.append)


func _test_gameplay() -> void:
	var actor := preload("res://scenes/player/player.tscn").instantiate() as Player
	var body := CharacterBodyAnimation.new()
	body.name = "BodyAnimation"
	body.character_path = SHOGAR
	body.attack_pose = "" if scenario == "manual" else "idle"
	actor.add_child(body)
	add_child(actor)
	actor.on_attack.connect(_count_attack)
	var original := body.config
	body.config = original.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
	var storm := body.config.get_animation("storm_eye")
	var before := original.get_animation("storm_eye").events.size()
	_add_keys(storm, "e")
	var wind := body.config.get_animation("wind_blast")
	if not wind:
		wind = AnimationConfig.new()
		wind.action_name = &"wind_blast"
		body.config.animations.append(wind)
	wind.base_fps = 60
	var weapon: WeaponBase = actor.equipment_manager.weapon_slot.equipments.front()
	var data := WeaponData.new()
	data.attacks.assign([_linked(&"slow", &"storm_eye", 1), _linked(&"fast", &"wind_blast", 2), SWORD.attacks[0]])
	if scenario != "manual":
		data.attacks.append(_linked(&"invalid", &"missing", 3))
	weapon.setup(actor, data)
	if scenario == "manual":
		actor.show_attack_debug = false
		weapon.execution_started.connect(_trace)
		weapon.try_attack()
		return
	weapon.execution_started.connect(_started)
	weapon.try_attack()
	check(executions.size() == 2 and slash_count == 1 and attack_signals == 1, "two linked and one legacy")
	check(weapon._attack_last_times.size() == 3 and not weapon._attack_last_times.has(&"invalid"), "only valid cooldowns")
	if executions.size() != 2:
		actor.queue_free()
		await frames(2)
		return
	var slow := executions[0]
	var fast := executions[1]
	check(body.player == fast.clock and body.current_action == "wind_blast", "higher priority")
	check(slow.clock != fast.clock and slow.direction == Vector2.RIGHT, "isolated clocks and captured aim")
	weapon.try_attack()
	check(executions.size() == 2 and attack_signals == 1, "cooldowns respected")
	await physics_frames(10)
	check(is_equal_approx(slow.clock.elapsed, fast.clock.elapsed) and fast.clock.elapsed > 0.1, "parallel time, no legacy timeout")
	check(body.sprite.frame + 1 == fast.clock.source_frame(), "pose advances once")
	check(fired.size() == 1 and fired[0].action == &"storm_eye", "hidden event delivered once")
	check(slow.clock.get_anchor(&"right_hand") != null, "hidden anchor")
	var frozen := slow.clock.elapsed
	get_tree().paused = true
	await physics_frames(3)
	check(slow.clock.elapsed == frozen and fast.clock.elapsed == frozen, "global pause freezes executions")
	get_tree().paused = false
	var retained := slow.attack
	data.emit_changed()
	check(weapon.get_runtime_data().attacks[0] != retained and slow.attack == retained, "active snapshot retained")
	await physics_frames(40)
	check(not is_instance_valid(fast) and body.player == slow.clock, "priority returns to surviving execution")
	check(body.sprite.frame + 1 == slow.clock.source_frame() and slow.clock.elapsed > 0.7, "resume at current frame")
	check(original.get_animation("storm_eye").events.size() == before and SWORD.attacks[0].animation_action == &"", "originals untouched")
	weapon._attack_last_times.erase(&"slow")
	actor.attack_direction = Vector2.UP
	weapon.try_attack()
	var second := executions.back() as AttackExecution
	check(second != slow and second.clock != slow.clock and second.direction == Vector2.UP, "same attack overlaps")
	check(body.player == slow.clock and slow.direction == Vector2.RIGHT, "oldest wins ties")
	slow.queue_free()
	await physics_frames(2)
	check(body.player == second.clock and body.current_direction == "n", "cancel releases pose")
	second.clock.set_speed(100)
	await physics_frames(6)
	check(not is_instance_valid(second) and body.current_action == "idle", "release after completion")
	var previous := slash_count
	var direct := retained.pattern.execute(weapon, actor, retained) as AttackExecution
	check(direct != null and body.player == direct.clock and slash_count == previous, "direct pattern also honors binding")
	actor.queue_free()
	await frames(2)
	check(not is_instance_valid(direct), "actor removal cleans active execution")


func _trace(execution: AttackExecution) -> void:
	var action := execution.attack.animation_action
	print(action, " iniciado")
	execution.clock.event_triggered.connect(func(event: Dictionary):
		print(action, " · ", event.event_name, " · frame ", event.frame))
	execution.clock.finished.connect(func(): print(action, " concluído"))
