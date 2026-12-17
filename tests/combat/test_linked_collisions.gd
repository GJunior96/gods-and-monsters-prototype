extends "res://tests/support/combat_case.gd"

const Kind = AnimationCollisionSet.Kind
const SHOGAR := "res://assets/characters/shogar"
const WIND := "res://assets/effects/wind/wind_blast/wind_blast_v5.tscn"
const SAMPLE := preload("res://tests/character_lab/effect_sample.tscn")

var actor: Player
var body: CharacterBodyAnimation
var action: AnimationConfig
var group: AnimationCollisionSet
var attack: AttackData
var fx: AnimationEffect


func _ready() -> void:
	actor = preload("res://scenes/player/player.tscn").instantiate()
	actor.rotation = PI
	actor.show_attack_debug = false
	body = CharacterBodyAnimation.new()
	body.name = "BodyAnimation"
	body.character_path = SHOGAR
	actor.add_child(body)
	add_child(actor)
	if scenario != "manual":
		await _test_shapes()
		await _test_sweep()
	if not ResourceLoader.exists(CharacterFrames.config_path(SHOGAR)):
		print("SKIP Shogar assets unavailable")
		finish()
		return
	body.config = body.config.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
	action = AnimationConfig.new()
	action.action_name = &"wind_blast"
	action.base_fps = 60
	body.config.animations.push_front(action)
	group = _group(Kind.HIT)
	action.collisions.append(group)
	attack = _attack()
	attack.animation_action = action.action_name
	if scenario == "manual":
		await _flight()
		return
	await _test_melee()
	await _test_detached()
	await _flight()
	finish()


func _group(kind: int) -> AnimationCollisionSet:
	var result := AnimationCollisionSet.new()
	result.kind = kind
	return result


func _box(shape: Resource, offset := Vector2.ZERO) -> AnimationCollision:
	var result := AnimationCollision.new()
	result.shape = shape
	result.offset = offset
	result.windows.append(Vector2(1, 2))
	return result


func _attack() -> AttackData:
	var result := AttackData.new()
	result.pattern = MeleeAttack.new()
	result.attack_id = &"collision_test"
	result.hit_policy = DamagePolicy.new()
	return result


func _test_shapes() -> void:
	actor.set_physics_process(false)
	var config := body.config
	var original := body.current_action
	body.config = CharacterAnimationConfig.new()
	body.current_action = "idle"
	var physical := _group(Kind.BODY)
	physical.shapes.assign([_box(CapsuleShape2D.new(), Vector2(0, -40)), _box(RectangleShape2D.new())])
	var hurt := _group(Kind.HURT)
	hurt.shapes.append(_box(CircleShape2D.new(), Vector2(45, -40)))
	body.config.collisions.assign([physical, hurt])
	var state := AnimationConfig.new()
	state.action_name = &"idle"
	body.config.animations.append(state)
	var target := actor.get_node("HurtBox") as Area2D
	var shapes := actor._physical_shapes if actor._physical_shapes else CharacterCollisionShapes.new(actor)
	var vulnerable := actor._hurt_shapes if actor._hurt_shapes else CharacterCollisionShapes.new(target)
	shapes.sync(body, Kind.BODY)
	vulnerable.sync(body, Kind.HURT)
	check(shapes._slots.size() == 2 and actor.get_node("CollisionShape2D").disabled, "multiple body shapes")
	check(target.collision_layer == 8 and target.collision_mask == 16 and actor.collision_mask == 2, "masks preserved")
	check(vulnerable._slots[0].global_position.is_equal_approx(Vector2(45, -40)), "ground space under rotated actor")
	var wall := StaticBody2D.new()
	wall.collision_layer = 2
	wall.position = Vector2(19, -40)
	var obstacle := CollisionShape2D.new()
	obstacle.shape = CircleShape2D.new()
	obstacle.shape.radius = 3
	wall.add_child(obstacle)
	add_child(wall)
	var contact := place_enemy(Vector2(45, -40))
	await physics_frames(3)
	check(actor.test_move(actor.global_transform, Vector2(10, 0)), "offset body blocks movement")
	check(target.has_overlapping_areas(), "offset hurtbox detects enemy")
	var override := _group(Kind.HURT)
	override.direction = "e"
	state.collisions.append(override)
	body.current_direction = "e"
	vulnerable.sync(body, Kind.HURT)
	check(vulnerable._slots[0].disabled and target.get_node("CollisionShape2D").disabled, "explicit empty override")
	await physics_frames(3)
	check(not target.has_overlapping_areas(), "empty override prevents contact")
	contact.queue_free()
	wall.queue_free()
	body.current_direction = "s"
	vulnerable.sync(body, Kind.HURT)
	check(not vulnerable._slots[0].disabled, "restore inherited shapes")
	body.config.collisions.clear()
	shapes.sync(body, Kind.BODY)
	vulnerable.sync(body, Kind.HURT)
	check(not actor.get_node("CollisionShape2D").disabled and not target.get_node("CollisionShape2D").disabled, "fallback")
	body.config = config
	body.current_action = original
	actor.set_physics_process(true)
	await frames(2)


func _test_sweep() -> void:
	var data := AnimationConfig.new()
	var moving := AnimationEffect.new()
	moving.effect_id = &"fast"
	moving.placement = AnimationEffect.Placement.TRAVELING
	data.effects.append(moving)
	var hits := _group(Kind.HIT)
	data.collisions.append(hits)
	var box := _box(CircleShape2D.new())
	box.shape.radius = 2
	box.effect_id = moving.effect_id
	box.windows.assign([Vector2(0.004, 0.012)])
	hits.shapes.append(box)
	var clock := CharacterAnimationPlayer.new()
	clock.start_timeline(3, data, "e")
	var before := place_enemy(Vector2(15, -40))
	var middle := place_enemy(Vector2(80, -40))
	var after := place_enemy(Vector2(145, -40))
	var outside := place_enemy(Vector2(80, -70))
	await physics_frames(2)
	var resolver := AttackHits.new(actor, _attack(), clock, moving)
	resolver.sample_projectile(Transform2D(0, Vector2(0, -40)), Vector2(10000, 0), 0, 1.0 / 60)
	check(middle.life == 30, "sweep fast projectile through short window")
	check(before.life == 40 and after.life == 40 and outside.life == 40, "exclude outside active path")
	for enemy in [before, middle, after, outside]:
		enemy.queue_free()
	await frames(2)


func _test_melee() -> void:
	var key := AnimationAnchor.new()
	key.direction = "e"
	key.position = Vector2(40, -60)
	var end := key.duplicate() as AnimationAnchor
	end.frame = 5
	end.position.x = 120
	action.anchors.assign([key, end])
	var box := _box(RectangleShape2D.new())
	box.anchor_name = key.anchor_name
	box.windows.assign([Vector2(3, 4)])
	group.shapes.assign([box, box.duplicate(true)])
	var enemy := place_enemy(Vector2(90, -60))
	var wrong := place_enemy(Vector2(40, -60))
	await physics_frames(2)
	var a := AttackExecution.launch(actor, attack, Vector2.RIGHT)
	var b := AttackExecution.launch(actor, attack, Vector2.RIGHT)
	a.clock.set_speed(6)
	b.clock.set_speed(6)
	await physics_frames(3)
	check(enemy.life == 20 and wrong.life == 40, "two executions with overlapping forms and skipped anchor window")
	a.queue_free()
	b.queue_free()
	enemy.queue_free()
	wrong.queue_free()
	await frames(2)
	var arc := ArcShapeData.new()
	var shared := _box(arc, Vector2(0, -60))
	shared.windows.assign([Vector2(1, 10)])
	group.shapes.assign([shared])
	var edge := place_enemy(Vector2(46, -60))
	var inside := place_enemy(Vector2(0, -60))
	await physics_frames(2)
	var run := AttackExecution.launch(actor, attack, Vector2.RIGHT)
	await physics_frames(5)
	check(edge.life == 30 and inside.life == 40, "hollow arc and single impact")
	check(arc.radius == 50 and arc.thickness == 12, "original geometry intact")
	run.queue_free()
	edge.queue_free()
	inside.queue_free()
	await frames(2)


func _test_detached() -> void:
	fx = AnimationEffect.new()
	fx.scene = SAMPLE
	fx.effect_id = &"fixed"
	fx.placement = AnimationEffect.Placement.DETACHED
	fx.offset = Vector2(70, -50)
	fx.use_seconds = true
	fx.duration_seconds = 0.1
	fx.finish_independently = true
	action.effects.assign([fx])
	var box := _box(RectangleShape2D.new())
	box.effect_id = fx.effect_id
	box.windows.assign([Vector2(0.8, 0.9)])
	group.shapes.assign([box])
	var fixed := place_enemy(fx.offset)
	var wrong := place_enemy(fx.offset + Vector2(100, 0))
	AttackExecution.launch(actor, attack, Vector2.RIGHT)
	actor.position.x = 100
	await physics_frames(46)
	check(body.current_action == "idle" and fixed.life == 40, "idle before detached damage")
	await physics_frames(12)
	check(fixed.life == 30 and wrong.life == 40, "detached window survives visual and body")
	fixed.queue_free()
	wrong.queue_free()
	actor.position.x = 0
	await frames(2)


func _flight() -> void:
	fx = AnimationEffect.new()
	fx.scene = load(WIND) if ResourceLoader.exists(WIND) else SAMPLE
	fx.effect_id = &"gust"
	fx.placement = AnimationEffect.Placement.TRAVELING
	fx.offset = Vector2(35, -54)
	fx.start_frame = 5
	fx.travel_speed = 140
	fx.use_seconds = true
	fx.duration_seconds = 2
	fx.finish_independently = true
	action.effects.assign([fx])
	attack.pattern = ProjectileAttack.new()
	attack.projectile_effect_id = fx.effect_id
	attack.projectile_range = 210
	attack.projectile_lifetime = 3
	var box := _box(CircleShape2D.new())
	box.shape.radius = 7
	box.effect_id = fx.effect_id
	box.windows.assign([Vector2(0.45, 1.13)])
	group.shapes.assign([box, box.duplicate(true)])
	var before := place_enemy(Vector2(50, -54))
	var first := place_enemy(Vector2(120, -54))
	var second := place_enemy(Vector2(170, -54))
	var after := place_enemy(Vector2(225, -54))
	if scenario == "manual":
		attack.damage = 50
		await physics_frames(60)
	await physics_frames(2)
	actor.attack_direction = Vector2.RIGHT
	attack.pattern.start_linked(actor, attack)
	if scenario == "manual":
		return
	await physics_frames(48)
	check(body.current_action == "idle" and first.life == 30 and second.life == 40, "hit before idle")
	await physics_frames(40)
	check(second.life == 30 and first.life == 30, "projectile damage survives idle without duplicate hits")
	check(before.life == 40 and after.life == 40, "visual only outside damage window")
	await physics_frames(45)
