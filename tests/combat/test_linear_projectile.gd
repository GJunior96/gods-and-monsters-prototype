extends "res://tests/support/test_case.gd"

const SHOGAR := "res://assets/characters/shogar"
const WIND := "res://assets/effects/wind/wind_blast/wind_blast_v5.tscn"
const SAMPLE := preload("res://tests/character_lab/effect_sample.tscn")
var actor: Player
var body: CharacterBodyAnimation
var action: AnimationConfig
var fx: AnimationEffect
var attack: AttackData
var weapon: WeaponBase
var active: AttackExecution
var signals_received := 0


func _ready() -> void:
	if scenario != "manual":
		await _test_limits()
	if not ResourceLoader.exists(CharacterFrames.config_path(SHOGAR)):
		print("SKIP Shogar assets unavailable")
		finish()
		return
	_setup_actor()
	if scenario == "manual":
		weapon.try_attack()
		return
	_test_invalid()
	await _test_flight()
	await _test_orientations()
	await _test_short_visual()
	await _test_repeats()
	actor.queue_free()
	await frames(2)
	finish()


func _test_limits() -> void:
	var data := AttackData.new()
	data.projectile_range = 80
	data.projectile_lifetime = 2
	var launch := Transform2D(PI / 2, Vector2(20, 30))
	var motion := AnimationEffect.new()
	motion.travel_speed = 100
	motion.travel_angle_degrees = -90
	for limit in [2.0, 0.2]:
		data.projectile_lifetime = limit
		var shot := LinearProjectile.new()
		shot.setup(self, launch, motion.travel_velocity(launch), 0, data)
		shot.sample(0.1)
		check(shot.global_position.is_equal_approx(Vector2(30, 30)), "relative launch angle")
		shot.sample(5)
		var expected := 100.0 if limit == 2 else 40.0
		check(shot.global_position.is_equal_approx(Vector2(expected, 30)), "clamp to first limit")
		check(shot.is_queued_for_deletion(), "release projectile")
	await frames(2)


func _setup_actor() -> void:
	actor = preload("res://scenes/player/player.tscn").instantiate()
	actor.rotation = PI
	actor.show_attack_debug = false
	body = CharacterBodyAnimation.new()
	body.name = "BodyAnimation"
	body.character_path = SHOGAR
	actor.add_child(body)
	add_child(actor)
	body.config = body.config.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
	action = body.config.get_animation("wind_blast")
	if not action:
		action = AnimationConfig.new()
		action.action_name = &"wind_blast"
		body.config.animations.append(action)
	action.base_fps = 60
	var hand := AnimationAnchor.new()
	hand.anchor_name = &"launch_test"
	hand.direction = "e"
	hand.position = Vector2(30, -54)
	action.anchors.append(hand)
	fx = AnimationEffect.new()
	fx.effect_id = &"test_blast"
	fx.placement = AnimationEffect.Placement.TRAVELING
	fx.anchor_name = hand.anchor_name
	fx.scene = load(WIND) if ResourceLoader.exists(WIND) else SAMPLE
	fx.offset = Vector2(5, 0)
	fx.start_frame = 5
	fx.travel_speed = 140
	fx.use_seconds = true
	fx.duration_seconds = 2
	fx.finish_independently = true
	action.effects.assign([fx])
	attack = AttackData.new()
	attack.attack_id = &"wind_test"
	attack.pattern = ProjectileAttack.new()
	attack.animation_action = action.action_name
	attack.projectile_effect_id = fx.effect_id
	attack.projectile_range = 210
	attack.projectile_lifetime = 3
	attack.cooldown = 2.5
	var data := WeaponData.new()
	data.attacks.append(attack)
	weapon = actor.equipment_manager.weapon_slot.equipments.front()
	weapon.setup(actor, data)
	actor.on_attack.connect(func(): signals_received += 1)
	weapon.execution_started.connect(func(execution: AttackExecution): active = execution)


func _test_invalid() -> void:
	for change in [[fx, "travel_speed", 0], [fx, "enabled", false], [fx, "anchor_name", &"missing"],
		[fx, "placement", AnimationEffect.Placement.DETACHED], [fx, "start_frame", 9999],
		[attack, "projectile_range", 0], [attack, "projectile_lifetime", -1]]:
		var old: Variant = change[0].get(change[1])
		change[0].set(change[1], change[2])
		weapon.data.emit_changed()
		weapon.try_attack()
		check(signals_received == 0 and weapon._attack_last_times.is_empty(), "reject " + change[1])
		change[0].set(change[1], old)
	weapon.data.emit_changed()


func _test_flight() -> void:
	weapon.try_attack()
	weapon.try_attack()
	check(signals_received == 1 and weapon._attack_last_times.has(attack.attack_id), "valid projectile cooldown")
	check(active.projectiles.is_empty(), "deferred launch")
	await physics_frames(12)
	var shot := active.projectiles[1] as LinearProjectile
	var visual: CharacterEffectPlayer.Instance = active.effects.instances[fx]
	var preview := CharacterPreview.new()
	check(shot.launch.origin.is_equal_approx(Vector2(35, -54)), "anchor in world space")
	check(visual.travel_source == shot and shot.global_transform.is_equal_approx(visual.root.global_transform), "single transform")
	var age := active.clock.elapsed - active.clock.frame_time(5)
	check(is_equal_approx(age, shot.age), "timeline controls age")
	check(shot.global_transform.is_equal_approx(preview._travel_pose(fx, shot.launch, age)), "preview parity")
	actor.global_position += Vector2(-32, 42)
	var frozen := shot.global_position
	get_tree().paused = true
	await physics_frames(3)
	check(shot.global_position == frozen and is_equal_approx(visual.last_age, age), "pause")
	get_tree().paused = false
	await physics_frames(41)
	check(not is_instance_valid(active) and body.current_action == "idle", "body ended")
	check(is_instance_valid(shot) and is_equal_approx(shot.age, visual.last_age), "handoff without extra step")
	check(shot.global_transform.is_equal_approx(preview._travel_pose(fx, shot.launch, visual.last_age)), "world trajectory after idle")
	preview.free()
	await physics_frames(48)
	check(not is_instance_valid(shot) and is_instance_valid(visual.root), "range ends before visual")
	check(visual.root.global_position.is_equal_approx(Vector2(245, -54)), "retain endpoint")
	if ResourceLoader.exists(WIND):
		var animator := visual.visual.get_node("AnimationPlayer") as AnimationPlayer
		check(is_equal_approx(animator.current_animation_position, visual.last_age), "internal animation independent")
	await physics_frames(30)
	check(not is_instance_valid(visual.root), "visual expires on own schedule")


func _test_orientations() -> void:
	var north := AnimationAnchor.new()
	north.anchor_name = fx.anchor_name
	north.direction = "n"
	north.rotation_degrees = -90
	action.anchors.append(north)
	fx.rotation_degrees = 15
	fx.travel_angle_degrees = -15
	fx.start_frame = 1
	actor.attack_direction = Vector2.UP
	var first := attack.pattern.start_linked(actor, attack)
	actor.attack_direction = Vector2.RIGHT
	var second := attack.pattern.start_linked(actor, attack)
	var a := first.projectiles[1] as LinearProjectile
	var b := second.projectiles[1] as LinearProjectile
	check(a.velocity.distance_to(Vector2.UP * 140) < 0.0001 and b.velocity.distance_to(Vector2.RIGHT * 140) < 0.0001,
		"anchor, effect and relative angles once: %s, %s" % [a.velocity, b.velocity])
	check(a.launch.origin.is_equal_approx(actor.global_position + Vector2.UP * 5), "rotated offset")
	await physics_frames(3)
	check(a != b and first.effects.instances[fx].travel_source == a and second.effects.instances[fx].travel_source == b, "one source per execution")
	first.queue_free()
	await physics_frames(2)
	check(not is_instance_valid(a) and is_instance_valid(b), "cancel only one execution")
	second.queue_free()
	await frames(2)
	fx.rotation_degrees = 0
	fx.travel_angle_degrees = 0


func _test_short_visual() -> void:
	fx.duration_seconds = 0.1
	fx.start_frame = 1
	attack.projectile_lifetime = 0.35
	var run := attack.pattern.start_linked(actor, attack)
	var shot := run.projectiles[1] as LinearProjectile
	await physics_frames(10)
	check(run.effects.instances.is_empty() and is_instance_valid(shot), "flight survives visual")
	await physics_frames(15)
	check(not is_instance_valid(shot) and run.projectiles.is_empty(), "lifetime before range")
	run.queue_free()
	await frames(2)


func _test_repeats() -> void:
	var segment := AnimationSegment.new()
	segment.end_frame = 3
	segment.repeat_count = 3
	segment.start_speed = 2
	action.segments.assign([segment])
	fx.allow_overlap = true
	fx.duration_seconds = 0.005
	var run := attack.pattern.start_linked(actor, attack)
	run.effects.visible = false
	run.clock.set_speed(6)
	await physics_frames(2)
	check(run.projectiles.size() == 3 and run.effects.instances.is_empty(), "crossed launches independent of rendering")
	var first := run.projectiles[1] as LinearProjectile
	var last := run.projectiles[3] as LinearProjectile
	check(first != last and is_equal_approx(first.age - last.age, 0.05), "independent launch times")
	run.queue_free()
	await frames(2)
	check(not is_instance_valid(first) and not is_instance_valid(last), "cancel cleans live shots")
	fx.allow_overlap = false
	run = attack.pattern.start_linked(actor, attack)
	run.clock.set_speed(6)
	await physics_frames(2)
	check(run.projectiles.size() == 1 and run.projectiles.has(3), "replace without overlap")
	run.queue_free()
	await frames(2)
	for policy in [AnimationEvent.RepeatPolicy.FIRST_PASS_ONLY, AnimationEvent.RepeatPolicy.LAST_PASS_ONLY]:
		fx.repeat_policy = policy
		run = attack.pattern.start_linked(actor, attack)
		run.clock.set_speed(6)
		await physics_frames(2)
		var expected := 1 if policy == AnimationEvent.RepeatPolicy.FIRST_PASS_ONLY else 3
		check(run.projectiles.size() == 1 and run.projectiles.has(expected), "selected passage only")
		run.queue_free()
		await frames(2)
