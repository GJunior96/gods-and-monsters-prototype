class_name AttackExecution
extends Node

## Vida de uma única execução vinculada. Não persiste estado no ataque ou no padrão.
var attack: AttackData
var direction: Vector2
var clock: CharacterAnimationPlayer
var effects := CharacterEffectPlayer.new()
var _body: CharacterBodyAnimation
var _hits: AttackHits
var _pose_done := false
var projectiles: Dictionary[int, LinearProjectile] = {}
var _travel: AnimationEffect
var _travel_factor := 1.0
var _next_launch := {}


static func launch(actor: Node2D, data: AttackData, aim: Vector2,
		travel: AnimationEffect = null) -> AttackExecution:
	var body := actor.get_node_or_null("BodyAnimation") as CharacterBodyAnimation
	if not body:
		return null
	var timeline := body.create_timeline(data.animation_action, aim)
	if not timeline:
		return null
	var first := {}
	var speed := 0.0
	if travel:
		first = timeline.effect_window(travel, false, 1)
		if first.is_empty() or (travel.anchor_name and not timeline.effect_anchor(travel)):
			return null
		speed = data.effective_projectile_speed(travel)
		if not is_finite(speed) or speed <= 0.0 or travel.travel_speed <= 0.0:
			return null
	var instance := AttackExecution.new()
	if travel:
		instance._travel_factor = speed / travel.travel_speed
		instance._travel = travel
		instance._next_launch = first
		instance.effects.instance_started.connect(instance._bind_projectile)
	instance.attack = data
	instance.direction = aim.normalized()
	instance.clock = timeline
	instance._body = body
	instance._hits = AttackHits.new(actor, data, timeline, travel)
	# Atualizar antes da apresentação do ator, inclusive quando outra pose tem prioridade.
	instance.process_physics_priority = actor.process_physics_priority - 1
	actor.add_child(instance)
	body.request_pose(timeline, data.pose_priority)
	instance._sync_action()
	instance._hits.sample_body(body, timeline, 0.0)
	return instance


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_body):
		queue_free()
		return
	var previous := clock.elapsed
	clock.advance(delta, null, _hits.end_time)
	if not _pose_done:
		_sync_action()
	_hits.sample_body(_body, clock, previous)
	if not _pose_done and clock.elapsed >= clock.cycle_duration():
		_pose_done = true
		_body.release_pose(clock)
		effects.end_action(_body.effects, clock.overflow_seconds)
		for shot in projectiles.values():
			if is_instance_valid(shot) and not shot.is_queued_for_deletion():
				shot.set_physics_process(true)
		projectiles.clear()
	if _pose_done and clock.elapsed >= _hits.end_time:
		queue_free()


func _sync_action() -> void:
	if _travel:
		# O lançamento não depende da visibilidade ou da duração da cena visual.
		while not _next_launch.is_empty() and clock.elapsed + 1e-10 >= _next_launch.begin:
			_launch_projectile()
		for passage in projectiles.keys():
			var shot := projectiles[passage]
			if not is_instance_valid(shot) or shot.is_queued_for_deletion():
				projectiles.erase(passage)
			else:
				shot.sample(clock.elapsed + clock.overflow_seconds - shot.launch_time)
	effects.sync(_body, clock, clock.action_config())


func _launch_projectile() -> void:
	var passage: int = _next_launch.passage
	if not _travel.allow_overlap:
		for previous in projectiles.values():
			if is_instance_valid(previous) and not previous.is_queued_for_deletion():
				previous.sample(_next_launch.begin - previous.launch_time)
		_clear_projectiles()
	var pose := _body.global_transform * CharacterEffectPlayer.local_pose(_travel, clock.effect_anchor(_travel))
	var shot := LinearProjectile.new()
	shot.hits = _hits
	shot.setup(get_parent(), pose, _travel.travel_velocity(pose) * _travel_factor, _next_launch.begin, attack)
	projectiles[passage] = shot
	_next_launch = clock.effect_window(_travel, false, passage + 1)
	if _next_launch.passage <= passage:
		_next_launch = {}


func _bind_projectile(item: CharacterEffectPlayer.Instance) -> void:
	if item.effect == _travel and projectiles.has(item.passage):
		item.follow_travel(projectiles[item.passage])


func _clear_projectiles() -> void:
	for shot in projectiles.values():
		if is_instance_valid(shot):
			shot.queue_free()
	projectiles.clear()


func _release() -> void:
	if not _pose_done and is_instance_valid(_body):
		_body.release_pose(clock)
	_body = null


func _exit_tree() -> void:
	_clear_projectiles()
	effects.clear()
	_release()
