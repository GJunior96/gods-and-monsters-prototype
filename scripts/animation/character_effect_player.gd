class_name CharacterEffectPlayer
extends RefCounted

signal instance_started(item: Instance)


class Instance:
	var root: Node2D
	var visual: Node2D
	var effect: AnimationEffect
	var launch: Transform2D
	var travel_source: Node2D
	var handoff_tick := -1

	var elapsed_seconds := 0.0
	var passage: int
	var cycle: int
	var sprites: Array[AnimatedSprite2D] = []
	var animations: Array[AnimationPlayer] = []
	var particles: Array[Node] = []
	var materials: Array[ShaderMaterial] = []
	var rates := {}
	var last_age := -1.0

	# A trajetória pertence à fonte externa. Sem ela, preservar a pose de lançamento.
	func follow_travel(source: Node2D) -> void:
		if effect.placement == AnimationEffect.Placement.TRAVELING:
			travel_source = source
			_sync_travel()

	func _sync_travel() -> void:
		if is_instance_valid(root) and is_instance_valid(travel_source) and travel_source.is_inside_tree():
			root.global_transform = travel_source.global_transform

	func dispose() -> void:
		if is_instance_valid(root) and not root.is_queued_for_deletion():
			root.hide()
			root.process_mode = Node.PROCESS_MODE_DISABLED
			root.queue_free()

	func prepare(node: Node) -> void:
		if node is AnimatedSprite2D and node.sprite_frames:
			sprites.append(node)
			rates[node] = node.speed_scale
			node.pause()
		elif node is AnimationPlayer and node.assigned_animation:
			animations.append(node)
			node.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		elif node is GPUParticles2D or node is CPUParticles2D:
			particles.append(node)
			rates[node] = node.speed_scale
		if node is CanvasItem and node.material is ShaderMaterial and node.material.shader:
			for uniform in node.material.shader.get_shader_uniform_list():
				if uniform.name == "effect_time":
					node.material = node.material.duplicate()
					materials.append(node.material)
					break
		for child in node.get_children():
			prepare(child)

	func sample(age: float, rate: float) -> void:
		_sync_travel()
		root.process_mode = Node.PROCESS_MODE_INHERIT if rate > 0 else Node.PROCESS_MODE_DISABLED
		for emitter in particles:
			if not is_instance_valid(emitter):
				continue
			if age < last_age or (rate == 0 and age != last_age):
				emitter.restart()
			emitter.speed_scale = rates[emitter] * rate
		if last_age == age:
			return
		last_age = age
		for material in materials:
			material.set_shader_parameter("effect_time", age)
		for animator in animations:
			if not is_instance_valid(animator) or not animator.assigned_animation:
				continue
			var clip := animator.get_animation(animator.assigned_animation)
			var time := age * animator.speed_scale
			if clip.loop_mode == Animation.LOOP_LINEAR:
				time = fposmod(time, clip.length)
			animator.seek(minf(time, clip.length), true, true)
		for sprite in sprites:
			if not is_instance_valid(sprite) or not sprite.sprite_frames:
				continue
			var frames := sprite.sprite_frames
			var id := sprite.animation
			var count := frames.get_frame_count(id)
			if count == 0:
				continue
			var units: float = age * frames.get_animation_speed(id) * rates[sprite]
			if frames.get_animation_loop(id):
				var total := 0.0
				for i in count:
					total += frames.get_frame_duration(id, i)
				units = fposmod(units, total)
			for i in count:
				var duration := frames.get_frame_duration(id, i)
				if units < duration or i == count - 1:
					sprite.set_frame_and_progress(i, clampf(units / duration, 0, 1))
					break
				units -= duration


var instances := {}
var continuing: Array[Instance] = []
var visible := true
var hidden := {}
var _invalid := {}


# Somente cenas visuais confiáveis. Recusar corpos e áreas antes de entrar na árvore.
static func is_visual(node: Node) -> bool:
	if node is CollisionObject2D or node is Viewport or node is Camera2D or node is CanvasLayer:
		return false
	for child in node.get_children():
		if not is_visual(child):
			return false
	return true


func clear() -> void:
	for effect in instances.keys():
		_release(effect)
	for item in continuing:
		item.dispose()
	continuing.clear()
	_invalid.clear()


func _release(effect: Variant) -> void:
	var item: Instance = instances[effect]
	instances.erase(effect)
	item.dispose()


# Transferir só ocorrências já lançadas. O relógio da ação pode terminar sem
# estender cooldown, eventos ou a prioridade corporal pela duração do visual.
func end_action(destination: CharacterEffectPlayer, overflow := 0.0) -> void:
	for key in instances.keys():
		var item: Instance = instances[key]
		instances.erase(key)
		var fx := item.effect
		if not fx.use_seconds or not fx.finish_independently or item.elapsed_seconds + overflow >= fx.duration_seconds:
			item.dispose()
			continue
		item.handoff_tick = Engine.get_physics_frames()
		item.elapsed_seconds += overflow
		destination.continuing.append(item)


func advance_continuing(delta: float, pose_player: CharacterAnimationPlayer) -> void:
	for i in range(continuing.size() - 1, -1, -1):
		var item := continuing[i]
		var fx := item.effect
		if item.handoff_tick != Engine.get_physics_frames():
			item.elapsed_seconds += delta
		if not is_instance_valid(item.root) or not is_instance_valid(item.visual) or item.elapsed_seconds + 1e-10 >= fx.duration_seconds:
			item.dispose()
			continuing.remove_at(i)
			continue
		if fx.follow and fx.anchor_name:
			var pose := pose_player.get_anchor(fx.anchor_name)
			if pose:
				item.root.transform = local_pose(fx, pose)
				item.root.z_index = clampi(fx.z_index + pose.z_index, -4096, 4096)
		item.sample(item.elapsed_seconds, 1.0)


func sync(origin: Node2D, player: CharacterAnimationPlayer, action: AnimationConfig,
		idle: CharacterAnimationPlayer = null) -> void:
	if not action or not visible or not origin.is_visible_in_tree():
		if not instances.is_empty():
			clear()
		return
	var live := {}
	for effect in action.effects:
		if not effect or not effect.scene or _invalid.has(effect.scene) or hidden.has([action.action_name, effect.effect_id]):
			continue
		var pose := player.effect_anchor(effect)
		if effect.anchor_name and not pose:
			continue
		if idle and effect.follow and idle.get_anchor(effect.anchor_name):
			pose = idle.get_anchor(effect.anchor_name)
		for window in player.active_windows(effect):
			var key: Variant = effect
			if effect.allow_overlap:
				key = [effect, window.passage]
			live[key] = true
			_sync_one(origin, player, effect, pose, window, key)
	for key in instances.keys():
		if not live.has(key):
			_release(key)


static func local_pose(effect: AnimationEffect, pose: AnimationConfig.AnchorPose) -> Transform2D:
	var angle := deg_to_rad(pose.rotation_degrees) if pose else 0.0
	var offset := (pose.position if pose else Vector2.ZERO) + effect.offset.rotated(angle)
	return Transform2D(angle + deg_to_rad(effect.rotation_degrees), effect.scale, 0.0, offset)


func _sync_one(origin: Node2D, player: CharacterAnimationPlayer, effect: AnimationEffect,
		pose: AnimationConfig.AnchorPose, window: Dictionary, key: Variant) -> void:
	var item: Instance = instances.get(key)
	if item and (item.cycle != player.cycle or item.passage != window.passage):
		_release(key)
		item = null
	var fresh := item == null
	if fresh:
		var node := effect.scene.instantiate()
		if not node is Node2D or not is_visual(node):
			if node:
				node.free()
			_invalid[effect.scene] = true
			return
		item = Instance.new()
		item.cycle = player.cycle
		item.passage = window.passage
		item.root = Node2D.new()
		item.visual = node
		origin.add_child(item.root)
		instances[key] = item
		item.effect = effect
	if fresh or effect.follow:
		item.root.transform = local_pose(effect, pose)
		item.root.z_index = clampi(effect.z_index + (pose.z_index if pose else 0), -4096, 4096)
		if not effect.follow:
			var world := item.root.global_transform
			item.root.top_level = true
			item.root.global_transform = world
			item.launch = world
	if effect.visual_shape and is_instance_valid(item.visual) and item.visual is Polygon2D:
		item.visual.polygon = effect.visual_shape.generate()
	if fresh:
		item.root.add_child(item.visual)
		item.prepare(item.visual)
		instance_started.emit(item)
	if is_instance_valid(item.visual) and not item.visual.is_queued_for_deletion():
		var rate := player.playback_rate() * (1.0 if effect.use_seconds else player.instant_speed)
		item.elapsed_seconds = maxf(0, player.elapsed - window.begin)
		item.sample(window.age, rate)
