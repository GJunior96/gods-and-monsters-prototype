extends Node2D
class_name CharacterPreview

signal animations_loaded
signal animation_changed(action: String, direction: String)

@export_dir var character_path: String = "res://assets/characters/shogar"
@export_range(1.0, 120.0, 1.0) var animation_fps: float = 24.0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

@onready var player := CharacterAnimationPlayer.new(sprite)

var _idle_sprite: AnimatedSprite2D
var _idle_player: CharacterAnimationPlayer
var effects := CharacterEffectPlayer.new()
var config := CharacterAnimationConfig.new()
var config_path := ""
var dirty := false
var _initial_ground := 0.0
const HISTORY_LIMIT := 100
var event_history: Array[Dictionary] = []
var event_count := 0

const DIRECTIONS := ["s", "se", "e", "ne", "n", "nw", "w", "sw"]

var actions: Array[String] = []
var available_directions: Dictionary = {}
var current_action: String = ""
var current_direction: String = "s"

func _ready() -> void:
	player.event_triggered.connect(_record_event)
	if not character_path.is_empty():
		load_character(character_path)

func _process(delta: float) -> void:
	var action := config.get_animation(current_action)
	player.advance(delta, action)
	var total := player.preview_duration(action)
	if player.elapsed > total:
		player.seek_time(total, total)
	_sync_idle()
	effects.sync(self, player, action, _idle_player if not sprite.visible else null)
	# Simulação exclusiva do Lab. O gameplay delega o movimento ao projétil.
	for item: CharacterEffectPlayer.Instance in effects.instances.values():
		var fx := item.effect
		if fx.placement == AnimationEffect.Placement.TRAVELING:
			item.root.global_transform = _travel_pose(fx, item.launch, item.elapsed_seconds)


func _travel_pose(fx: AnimationEffect, launch: Transform2D, seconds: float) -> Transform2D:
	var angle := launch.get_rotation() + deg_to_rad(fx.preview_angle_degrees)
	launch.origin += Vector2.from_angle(angle) * fx.preview_speed * seconds
	return launch


func _effect_pose(fx: AnimationEffect, interval: Dictionary) -> Transform2D:
	var key: Variant = [fx, interval.passage] if fx.allow_overlap else fx
	var instance: CharacterEffectPlayer.Instance = effects.instances.get(key)
	if instance and instance.passage == interval.passage and instance.cycle == player.cycle:
		return global_transform.affine_inverse() * instance.root.global_transform
	# A hitbox continua independente da visibilidade e do fim da instância visual.
	var pose := player.effect_anchor(fx)
	if fx.follow and _idle_player and not sprite.visible and _idle_player.get_anchor(fx.anchor_name):
		pose = _idle_player.get_anchor(fx.anchor_name)
	var local := CharacterEffectPlayer.local_pose(fx, pose)
	if fx.placement == AnimationEffect.Placement.TRAVELING:
		return global_transform.affine_inverse() * _travel_pose(fx, global_transform * local, player.elapsed - interval.launch)
	return local


func collision_instances(box: AnimationCollision, kind: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var action := config.get_animation(current_action)
	if box.effect_id:
		if not action:
			return result
		var fx := action.find_effect(box.effect_id)
		var seen := {}
		for interval in player.hit_intervals(box, action):
			if seen.has(interval.passage):
				continue
			if player.elapsed + 0.0000001 >= interval.begin and player.elapsed + 0.0000001 < interval.end:
				seen[interval.passage] = true
				result.append({"base": _effect_pose(fx, interval), "active": box.enabled})
		# Permitir editar a forma fora da janela, enquanto o efeito estiver visível.
		if result.is_empty() and fx and fx.enabled and (not fx.anchor_name or player.effect_anchor(fx)):
			for window in player.active_windows(fx):
				window.launch = window.begin
				result.append({"base": _effect_pose(fx, window), "active": false})
		return result
	var base := Transform2D.IDENTITY
	if box.anchor_name:
		var pose := player.get_anchor(box.anchor_name)
		if not pose:
			return result
		base = Transform2D(deg_to_rad(pose.rotation_degrees), pose.position)
	var active := box.enabled
	if kind == AnimationCollisionSet.Kind.HIT:
		active = player.elapsed < player.cycle_duration() and box.active_at(player.source_frame())
	result.append({"base": base, "active": active})
	return result


func total_duration() -> float:
	return player.preview_duration(config.get_animation(current_action))


func in_extension() -> bool:
	return player.elapsed >= player.cycle_duration() and total_duration() > player.cycle_duration()


func seek_time(seconds: float) -> void:
	player.seek_time(seconds, total_duration())
	_process(0.0)


func restart() -> void:
	effects.clear()
	player.restart()
	_process(0.0)


func _clear_idle() -> void:
	if _idle_sprite:
		_idle_sprite.hide()
		_idle_sprite.queue_free()
		_idle_sprite = null
		_idle_player = null
	sprite.show()


func _sync_idle() -> void:
	var show_idle := in_extension() and current_action != "idle" and actions.has("idle")
	if show_idle and not _idle_sprite:
		var directions: Array = available_directions.get("idle", [])
		if directions.is_empty():
			return
		var direction: String = current_direction if directions.has(current_direction) else directions[0]
		var frames := _load_frames("idle", direction)
		if not frames:
			return
		_idle_sprite = AnimatedSprite2D.new()
		add_child(_idle_sprite)
		move_child(_idle_sprite, sprite.get_index() + 1)
		_idle_sprite.sprite_frames = frames
		_idle_player = CharacterAnimationPlayer.new(_idle_sprite)
		_idle_player.start("idle_" + direction, config.get_animation("idle"), direction)
	if _idle_sprite:
		_idle_sprite.visible = show_idle
		sprite.visible = not show_idle
		if show_idle:
			_idle_sprite.transform = sprite.transform
			var length := _idle_player.cycle_duration()
			_idle_player.seek_time(fposmod(player.elapsed - player.cycle_duration(), length), length)


func load_character(path: String) -> void:
	_clear_idle()
	effects.clear()
	effects.hidden.clear()
	clear_history()
	character_path = path
	_initial_ground = 0.0
	config_path = path.path_join("config").path_join(path.get_file() + "_animations.tres")
	_load_config()
	sprite.stop()
	actions.clear()
	available_directions.clear()
	current_action = ""

	sprite.sprite_frames = SpriteFrames.new()
	var root := DirAccess.open(character_path)

	if root == null:
		push_error("Character Lab: pasta não encontrada: " + character_path)
		return

	root.list_dir_begin()

	var action_name := root.get_next()

	while action_name != "":
		if root.current_is_dir() and not action_name.begins_with("."):
			_discover_action(action_name)

		action_name = root.get_next()

	root.list_dir_end()

	actions.sort()

	if not actions.is_empty():
		var first_action := "idle" if actions.has("idle") else actions[0]
		set_animation(first_action, "s")
		if not is_finite(config.ground_y) and get_frame_count() > 0:
			var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, 0)
			var image := texture.get_image()
			if image != null and not image.is_empty():
				var bounds := image.get_used_rect()
				if bounds.has_area():
					_initial_ground = bounds.end.y - image.get_height() * 0.5
		_apply_ground()

	animations_loaded.emit()

func _discover_action(action_name: String) -> void:
	var action_path := character_path.path_join(action_name)
	var directions_found: Array[String] = []

	for direction in DIRECTIONS:
		var direction_path := action_path.path_join(direction)

		if not DirAccess.dir_exists_absolute(direction_path):
			continue

		for filename in DirAccess.get_files_at(direction_path):
			if filename.get_extension().to_lower() == "png":
				directions_found.append(direction)
				break

	if not directions_found.is_empty():
		actions.append(action_name)
		available_directions[action_name] = directions_found

func _get_png_files(path: String) -> Array[String]:
	var result: Array[String] = []
	var directory := DirAccess.open(path)

	if directory == null:
		return result

	directory.list_dir_begin()

	var filename := directory.get_next()

	while filename != "":
		if not directory.current_is_dir():
			if filename.get_extension().to_lower() == "png":
				result.append(filename)

		filename = directory.get_next()

	directory.list_dir_end()
	result.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)

	return result


func _load_frames(action: String, direction: String) -> SpriteFrames:
	var animation_id := action + "_" + direction
	var folder := character_path.path_join(action).path_join(direction)
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	frames.add_animation(animation_id)
	frames.set_animation_speed(animation_id, animation_fps)
	for filename in _get_png_files(folder):
		var texture := load(folder.path_join(filename)) as Texture2D
		if texture == null:
			push_error("Character Lab: falha ao carregar " + filename)
			return null
		frames.add_frame(animation_id, texture)
	if frames.get_frame_count(animation_id) == 0:
		return null
	return frames


func set_animation(action: String, direction: String = "s") -> void:
	if not actions.has(action):
		return

	var directions: Array[String] = []

	for direction_name in available_directions.get(action, []):
		directions.append(str(direction_name))

	if directions.is_empty():
		return

	if not directions.has(direction):
		direction = directions[0]

	var animation_id: String = action + "_" + direction

	if not sprite.sprite_frames.has_animation(animation_id):
		var frames := _load_frames(action, direction)
		if not frames:
			return
		sprite.sprite_frames = frames

	_clear_idle()
	effects.clear()
	current_action = action
	current_direction = direction

	player.start(animation_id, config.get_animation(action), direction)
	animation_changed.emit(action, direction)


func play() -> void:
	player.play()

func pause() -> void:
	player.pause()

func is_playing() -> bool:
	return sprite.is_playing()

func next_frame() -> void:
	if total_duration() > player.cycle_duration() and player.source_frame() == get_frame_count():
		seek_time(player.elapsed + 1.0 / player.fps if in_extension() else player.cycle_duration())
		return
	player.pause()
	var count := sprite.sprite_frames.get_frame_count(sprite.animation)
	if count > 0:
		player.seek(player.source_frame() % count + 1)

func previous_frame() -> void:
	if in_extension():
		if player.elapsed - player.cycle_duration() < 1.0 / player.fps:
			player.seek(get_frame_count())
		else:
			seek_time(player.elapsed - 1.0 / player.fps)
		return
	player.pause()
	var count := sprite.sprite_frames.get_frame_count(sprite.animation)
	if count > 0:
		player.seek(posmod(player.source_frame() - 2, count) + 1)

func get_frame_count() -> int:
	if sprite.sprite_frames == null:
		return 0
	if not sprite.sprite_frames.has_animation(sprite.animation):
		return 0
	return sprite.sprite_frames.get_frame_count(sprite.animation)


func set_playback_speed(speed: float) -> void:
	player.set_speed(speed)


func restore_action_settings() -> void:
	if get_frame_count() == 0:
		return
	var action := config.get_animation(current_action)
	player.set_fps(action.base_fps if action else sprite.sprite_frames.get_animation_speed(sprite.animation))
	player.set_loop(action.loop if action else sprite.sprite_frames.get_animation_loop(sprite.animation))


func set_loop_enabled(enabled: bool) -> void:
	if get_frame_count() > 0:
		player.set_loop(enabled)


func _load_config() -> void:
	dirty = false
	sprite.position.y = 0.0
	config = CharacterAnimationConfig.new()
	config.character_id = character_path.get_file()
	if not FileAccess.file_exists(config_path):
		return
	var saved := ResourceLoader.load(config_path, "", ResourceLoader.CACHE_MODE_IGNORE) as CharacterAnimationConfig
	if saved == null:
		push_error("Character Lab: configuração inválida em " + config_path)
		config_path = ""
		return
	config = saved.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL) as CharacterAnimationConfig
	# Isolar formas externas sem copiar PackedScenes ou texturas.
	var copies := {}
	config.collisions = _copy_groups(config.collisions, copies)
	for i in config.animations.size():
		var action := config.animations[i]
		if not action or action.collisions.is_empty():
			continue
		action = action.duplicate()
		config.animations[i] = action
		action.collisions = _copy_groups(action.collisions, copies)
		action.effects = action.effects.duplicate()
		for j in action.effects.size():
			var fx := action.effects[j]
			if fx and fx.visual_shape:
				if not copies.has(fx.visual_shape):
					copies[fx.visual_shape] = fx.visual_shape.duplicate()
				action.effects[j] = fx.duplicate()
				action.effects[j].visual_shape = copies[fx.visual_shape]


func _copy_groups(groups: Array[AnimationCollisionSet], copies: Dictionary) -> Array[AnimationCollisionSet]:
	var result: Array[AnimationCollisionSet] = []
	for group in groups:
		if not group:
			continue
		var local := group.duplicate() as AnimationCollisionSet
		local.shapes = []
		for box in group.shapes:
			if not box or not box.shape:
				continue
			var copy := box.duplicate() as AnimationCollision
			copy.windows = box.windows.duplicate()
			if not copies.has(box.shape):
				copies[box.shape] = box.shape.duplicate()
			copy.shape = copies[box.shape]
			local.shapes.append(copy)
		result.append(local)
	return result


func _apply_ground() -> void:
	if not is_finite(config.ground_y):
		config.ground_y = _initial_ground
	sprite.position.y = -config.ground_y


func edit_ground(value: float) -> void:
	if config_path.is_empty():
		return
	config.ground_y = value
	sprite.position.y = -value
	dirty = true


func _working_action() -> AnimationConfig:
	var action := config.get_animation(current_action)
	if action == null:
		action = AnimationConfig.new()
		action.action_name = current_action
		action.base_fps = player.fps
		action.loop = player.loop
		config.animations.append(action)
	elif not action.resource_path.is_empty():
		# Editar uma ação externa não deve alterar o Resource compartilhado.
		var index := config.animations.find(action)
		action = action.duplicate() as AnimationConfig
		config.animations[index] = action
	return action


func _record_event(context: Dictionary) -> void:
	event_count += 1
	var entry := context.duplicate()
	entry["preview_ms"] = Time.get_ticks_msec()
	if event_history.size() >= HISTORY_LIMIT:
		event_history.pop_front()
	event_history.append(entry)


func clear_history() -> void:
	event_count = 0
	event_history.clear()


func replace_effects(data: Array[AnimationEffect]) -> void:
	if config_path.is_empty():
		return
	_working_action().effects = data
	dirty = true


func replace_events(events: Array[AnimationEvent]) -> void:
	if current_action.is_empty() or config_path.is_empty():
		return
	var action := _working_action()
	action.events = events
	player.refresh_events(action)
	dirty = true


func replace_anchors(anchors: Array[AnimationAnchor]) -> void:
	if current_action.is_empty() or config_path.is_empty():
		return
	var action := _working_action()
	action.anchors = anchors
	player.refresh_anchors(action)
	dirty = true


func replace_segments(segments: Array[AnimationSegment]) -> void:
	if current_action.is_empty() or config_path.is_empty():
		return
	var action := _working_action()
	action.segments = segments
	player.update_timeline(action)
	dirty = true


func edit_settings(fps: float, loop: bool) -> void:
	if current_action.is_empty() or config_path.is_empty():
		return
	var action := _working_action()
	action.base_fps = fps
	action.loop = loop
	player.set_fps(fps)
	player.set_loop(loop)
	dirty = true


func discard_changes() -> void:
	_load_config()
	_apply_ground()
	set_animation(current_action, current_direction)


func save_changes() -> Error:
	if config_path.is_empty():
		return ERR_INVALID_PARAMETER
	var result := DirAccess.make_dir_recursive_absolute(config_path.get_base_dir())
	if result == OK:
		result = ResourceSaver.save(config, config_path)
	if result == OK:
		dirty = false
	return result
