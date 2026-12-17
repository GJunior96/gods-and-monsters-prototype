extends "res://tests/support/test_case.gd"

const SHOGAR := "res://assets/characters/shogar"
const WIND := "res://assets/effects/wind/wind_blast/wind_blast_v5.tscn"
const SAMPLE := preload("res://tests/character_lab/effect_sample.tscn")
const Placement = AnimationEffect.Placement

var actor: Player
var body: CharacterBodyAnimation
var wind: AnimationConfig
var attached: AnimationEffect
var detached: AnimationEffect
var traveling: AnimationEffect
var bounded: AnimationEffect
var created: Array[CharacterEffectPlayer.Instance] = []


func _ready() -> void:
	if scenario != "manual":
		await _test_repeats()
	if not ResourceLoader.exists(CharacterFrames.config_path(SHOGAR)):
		print("SKIP Shogar assets unavailable")
		finish()
		return
	_setup_actor()
	if scenario == "manual":
		_run_manual()
		return
	await _test_execution()
	await _test_priority()
	await _test_directions()
	await _test_local()
	finish()


func _fx(id: StringName, placement: int) -> AnimationEffect:
	var fx := AnimationEffect.new()
	fx.effect_id = id
	fx.scene = SAMPLE
	fx.placement = placement
	fx.use_seconds = true
	fx.duration_seconds = 2
	fx.finish_independently = true
	return fx


func _test_repeats() -> void:
	var data := AnimationConfig.new()
	data.base_fps = 10
	var segment := AnimationSegment.new()
	segment.start_frame = 1
	segment.end_frame = 3
	segment.repeat_count = 3
	segment.start_speed = 2
	data.segments.append(segment)
	var fx := _fx(&"repeat", Placement.DETACHED)
	fx.allow_overlap = true
	data.effects.append(fx)
	var clock := CharacterAnimationPlayer.new()
	clock.start_timeline(3, data, "e")
	var effects := CharacterEffectPlayer.new()
	effects.instance_started.connect(created.append)
	clock.advance(0.5)
	effects.sync(self, clock, data)
	effects.sync(self, clock, data)
	check(created.size() == 3, "one instance per passage")
	effects.end_action(effects, clock.overflow_seconds)
	effects.advance_continuing(0.5, clock)
	check(effects.instances.is_empty() and effects.continuing.size() == 3, "transfer all occurrences")
	check(is_equal_approx(created[0].last_age, 0.2) and is_equal_approx(created[2].last_age, 0.5), "carry fractional step")
	check(created[0].materials[0] != created[1].materials[0], "materials isolated")
	await physics_frames(2)
	effects.advance_continuing(1.6, clock)
	check(effects.continuing.size() == 2, "independent expiry")
	effects.clear()
	await frames(2)
	check(not is_instance_valid(created[0].root), "clear survivors")


func _key(action: AnimationConfig, frame: int, position: Vector2) -> void:
	var key := AnimationAnchor.new()
	key.anchor_name = &"test_hand"
	key.direction = "e"
	key.frame = frame
	key.position = position
	action.anchors.append(key)


func _setup_actor() -> void:
	actor = preload("res://scenes/player/player.tscn").instantiate()
	body = CharacterBodyAnimation.new()
	body.name = "BodyAnimation"
	body.character_path = SHOGAR
	actor.show_attack_debug = false
	actor.add_child(body)
	add_child(actor)
	body.config = body.config.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
	wind = body.config.get_animation("wind_blast")
	if not wind:
		wind = AnimationConfig.new()
		wind.action_name = &"wind_blast"
		body.config.animations.append(wind)
	wind.base_fps = 60
	_key(wind, 1, Vector2(15, -50))
	_key(wind, 30, Vector2(44, -50))
	var idle := body.config.get_animation("idle")
	if not idle:
		idle = AnimationConfig.new()
		body.config.animations.append(idle)
	_key(idle, 1, Vector2(0, -80))
	attached = _fx(&"hand", Placement.ATTACHED)
	attached.anchor_name = &"test_hand"
	detached = _fx(&"gust", Placement.DETACHED)
	detached.anchor_name = &"test_hand"
	detached.start_frame = 5
	detached.offset = Vector2(50, 0)
	if ResourceLoader.exists(WIND):
		detached.scene = load(WIND)
	traveling = _fx(&"moving", Placement.TRAVELING)
	traveling.offset = Vector2(-40, -60)
	bounded = _fx(&"short", Placement.ATTACHED)
	bounded.finish_independently = false
	wind.effects.assign([attached, detached, traveling, bounded])


func _attack() -> AttackData:
	var attack := AttackData.new()
	attack.attack_id = &"test_wind"
	attack.animation_action = wind.action_name
	attack.pattern = MeleeAttack.new()
	attack.cooldown = 2.5
	return attack


func _run_manual() -> void:
	wind.effects.assign([attached, detached])
	var weapon: WeaponBase = actor.equipment_manager.weapon_slot.equipments.front()
	var data := WeaponData.new()
	data.attacks.append(_attack())
	weapon.setup(actor, data)
	weapon.try_attack()


func _test_execution() -> void:
	var execution := AttackExecution.launch(actor, _attack(), Vector2.RIGHT)
	var live := execution.effects
	var hand: CharacterEffectPlayer.Instance = live.instances[attached]
	var moving: CharacterEffectPlayer.Instance = live.instances[traveling]
	var short: CharacterEffectPlayer.Instance = live.instances[bounded]
	check(not live.instances.has(detached), "wait for trigger")
	var source := Node2D.new()
	add_child(source)
	source.global_transform = Transform2D(0.3, Vector2(40, 12))
	moving.follow_travel(source)
	await physics_frames(10)
	var blast: CharacterEffectPlayer.Instance = live.instances[detached]
	var launch := blast.root.global_transform
	check(launch.origin.is_equal_approx(Vector2(69, -50)), "captured launch anchor and offset")
	check(hand.root.position.x > 15, "attached follows interpolated anchor")
	check(moving.root.global_transform.is_equal_approx(source.global_transform), "external traveling pose")
	var frozen := blast.last_age
	get_tree().paused = true
	await physics_frames(4)
	check(blast.last_age == frozen, "pause active")
	get_tree().paused = false
	actor.position += Vector2(22, 18)
	source.position += Vector2(16, 0)
	await physics_frames(40)
	check(not is_instance_valid(execution) and body.current_action == "idle", "visual does not extend attack")
	check(live.instances.is_empty() and body.effects.continuing.size() == 3, "handoff exactly once")
	check(not is_instance_valid(short.root), "bounded visual ends with action")
	check(hand.root.position == Vector2(0, -80), "idle anchor takeover")
	check(blast.root.global_transform.is_equal_approx(launch) and blast.last_age > frozen, "detached survives movement")
	check(moving.root.global_transform.is_equal_approx(source.global_transform), "external movement continues")
	if ResourceLoader.exists(WIND):
		var animator := blast.visual.get_node("AnimationPlayer") as AnimationPlayer
		check(is_equal_approx(animator.current_animation_position, blast.last_age), "WindBlast V5 continuous internal animation")
	var final_pose := source.global_transform
	source.queue_free()
	frozen = blast.last_age
	get_tree().paused = true
	await physics_frames(3)
	check(blast.last_age == frozen, "pause after body")
	get_tree().paused = false
	await physics_frames(4)
	check(moving.root.global_transform.is_equal_approx(final_pose), "retain last external pose")
	await physics_frames(85)
	check(body.effects.continuing.is_empty() and not is_instance_valid(blast.root), "expire without new action")


func _test_priority() -> void:
	var first := AttackExecution.launch(actor, _attack(), Vector2.RIGHT)
	var higher := _attack()
	higher.pose_priority = 10
	var second := AttackExecution.launch(actor, higher, Vector2.RIGHT)
	var a: CharacterEffectPlayer.Instance = first.effects.instances[attached]
	var b: CharacterEffectPlayer.Instance = second.effects.instances[attached]
	await physics_frames(8)
	check(body.player == second.clock and a.last_age > 0 and a.visual != b.visual, "hidden timeline stays live")
	second.queue_free()
	await physics_frames(3)
	check(body.player == first.clock and first.effects.instances[attached] == a, "no recreation on priority change")
	check(not is_instance_valid(b.root), "cancel releases its own visual")
	first.queue_free()
	await physics_frames(3)
	check(body.effects.continuing.is_empty() and not is_instance_valid(a.root), "cancel does not hand off")


func _test_directions() -> void:
	var walk := AnimationConfig.new()
	walk.action_name = &"walk"
	var trail := _fx(&"trail", Placement.DETACHED)
	walk.effects.append(trail)
	body.config.animations.append(walk)
	body.update_movement(Vector2.RIGHT, 0.15)
	var item: CharacterEffectPlayer.Instance = body.effects.instances[trail]
	body.update_movement(Vector2.UP, 0.05)
	check(body.effects.instances[trail] == item and body.effects.continuing.is_empty(), "turn keeps occurrence")
	check(is_equal_approx(item.last_age, 0.2), "turn keeps age")
	body.update_movement(Vector2.ZERO, 0.01)
	check(body.effects.continuing.size() == 1, "leave walk once")
	body.effects.clear()
	await frames(2)


func _test_local() -> void:
	body.play_pose("wind_blast", Vector2.RIGHT)
	await physics_frames(50)
	check(body.current_action == "idle" and body.effects.continuing.size() == 3, "local one-shot continuation")
	var item := body.effects.continuing[0]
	actor.queue_free()
	await frames(3)
	check(not is_instance_valid(item.root), "actor removal clears visuals")
