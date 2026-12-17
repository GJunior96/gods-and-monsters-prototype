class_name AttackHits
extends RefCounted

# Uma única lista de alvos para todas as formas, passagens e projéteis da execução.
var end_time := 0.0
var _attack: AttackData
var _source: WeakRef
var _ids: Dictionary[int, bool] = {}
var _shapes := {}
var _windows: Array[Dictionary] = []
var _moving: Array[AnimationCollision] = []


func _init(actor: Node2D, attack: AttackData, clock: CharacterAnimationPlayer,
		travel: AnimationEffect) -> void:
	_source = weakref(actor)
	_attack = attack
	var action := clock.action_config()
	var group := clock.hit_group(action)
	if not group or not attack.pattern or not attack.hit_policy:
		return
	for box in group.shapes:
		if not box or not box.enabled or not box.shape or box.windows.is_empty():
			continue
		if not _shapes.has(box.shape):
			_shapes[box.shape] = _parts(box)
		var fx := action.find_effect(box.effect_id) if box.effect_id else null
		if fx and fx.placement == AnimationEffect.Placement.TRAVELING:
			if fx == travel:
				_moving.append(box)
			continue
		for interval in clock.hit_intervals(box, action):
			interval.box = box
			interval.fx = fx
			_windows.append(interval)
			end_time = maxf(end_time, interval.end)


func _parts(box: AnimationCollision) -> Array[Shape2D]:
	var parts: Array[Shape2D] = []
	if box.shape is Shape2D:
		parts.append(box.shape)
	elif box.shape is ShapeData:
		# Preservar o interior vazado de arcos e partilhar a decomposição por geometria.
		var polygon := box.polygon()
		if polygon.size() >= 3:
			for points in Geometry2D.decompose_polygon_in_convex(polygon):
				var part := ConvexPolygonShape2D.new()
				part.points = points
				parts.append(part)
	return parts


func sample_body(body: CharacterBodyAnimation, clock: CharacterAnimationPlayer, previous: float) -> void:
	for interval in _windows:
		var fx: AnimationEffect = interval.fx
		if fx and not fx.follow and not interval.has("fixed") and clock.elapsed + 1e-10 >= interval.launch:
			interval.fixed = body.global_transform * CharacterEffectPlayer.local_pose(fx, clock.effect_anchor(fx))
		if clock.elapsed + 1e-10 < interval.begin:
			continue
		if clock.elapsed + 1e-10 >= interval.end and previous + 1e-10 >= interval.begin and previous > 0:
			continue
		if clock.elapsed <= previous and previous > 0:
			continue
		var box: AnimationCollision = interval.box
		var start := maxf(previous, interval.begin)
		var stop := minf(clock.elapsed, interval.end)
		# O fim é exclusivo. Uma janela inteiramente atravessada ainda tem uma pose válida.
		var time := (start + stop) * 0.5 if clock.elapsed >= interval.end else clock.elapsed
		var base := body.global_transform
		if fx and not fx.follow:
			base = interval.fixed
		elif fx:
			var pose := clock.anchor_at_time(fx.anchor_name, time)
			if time >= clock.cycle_duration() and body.player.get_anchor(fx.anchor_name):
				pose = body.player.get_anchor(fx.anchor_name)
			base *= CharacterEffectPlayer.local_pose(fx, pose)
		elif box.anchor_name:
			var pose := clock.anchor_at_time(box.anchor_name, time)
			if not pose:
				continue
			base *= Transform2D(deg_to_rad(pose.rotation_degrees), pose.position)
		_query(box, base, Vector2.ZERO)


func sample_projectile(launch: Transform2D, velocity: Vector2, previous: float, age: float) -> void:
	if age <= previous:
		return
	for box in _moving:
		for window in box.windows:
			if previous >= window.y or age + 1e-10 < window.x or window.y <= window.x:
				continue
			var start := maxf(previous, window.x)
			var stop := minf(age, window.y)
			var pose := launch
			pose.origin += velocity * start
			_query(box, pose, velocity * maxf(0.0, stop - start))


func _query(box: AnimationCollision, base: Transform2D, motion: Vector2) -> void:
	var actor := _source.get_ref() as Node2D
	if not actor or not actor.is_inside_tree() or actor.is_queued_for_deletion():
		return
	var space := actor.get_world_2d().direct_space_state
	var query := PhysicsShapeQueryParameters2D.new()
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.collision_mask = _attack.hit_mask
	query.transform = base * box.local_pose()
	query.motion = motion
	var targets: Array[Enemy] = []
	var excluded: Array[RID] = []
	for part in _shapes[box.shape]:
		query.shape = part
		# Uma consulta pode conter mais alvos do que o limite padrão do Godot.
		while true:
			query.exclude = excluded
			var found := space.intersect_shape(query, 32)
			for result in found:
				excluded.append(result.rid)
				var area := result.collider as Area2D
				if not area or area.is_queued_for_deletion() or not area.monitorable:
					continue
				var target := area.get_parent() as Enemy
				if target and not _ids.has(target.get_instance_id()):
					targets.append(target)
			if found.size() < 32:
				break
	if not targets.is_empty():
		_attack.pattern.apply_hits(targets, _attack, _source, _ids)
