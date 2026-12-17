class_name CharacterBodyAnimation
extends Node2D

## Apresentação direcional opcional. A cena escolhe o personagem.
@export_dir var character_path := ""
@export var idle_action := "idle"
@export var walk_action := "walk"
@export var attack_pose := ""

var effects := CharacterEffectPlayer.new()
var sprite := AnimatedSprite2D.new()
var _local := CharacterAnimationPlayer.new(sprite)
var _poses: Dictionary[CharacterAnimationPlayer, int] = {}
var _selected: CharacterAnimationPlayer
var player: CharacterAnimationPlayer:
	get:
		return _selected if _selected else _local
var config: CharacterAnimationConfig
var current_action := ""
var current_direction := "s"
var _directions := {}
var _locomotion := ""
var _facing := "s"
var _one_shot := false


func _ready() -> void:
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(sprite)
	_directions = CharacterFrames.discover(character_path)
	if _directions.is_empty():
		return
	var path := CharacterFrames.config_path(character_path)
	if ResourceLoader.exists(path):
		config = load(path) as CharacterAnimationConfig
	if not config:
		config = CharacterAnimationConfig.new()
	if not _directions.has(idle_action):
		idle_action = _directions.keys()[0]
	_locomotion = idle_action
	# As direções dos PNGs são absolutas, mesmo com o ator rotacionado.
	global_rotation = 0.0
	if _present(idle_action, _facing):
		sprite.position.y = -config.ground_y if is_finite(config.ground_y) else -CharacterFrames.ground_offset(sprite)


func _present(action: String, direction: String, keep_phase := false) -> bool:
	if not _directions.has(action):
		return false
	var available: Array = _directions[action]
	if not available.has(direction):
		direction = available[0]
	if not _bind_frames(action, direction):
		return false
	var time := _local.elapsed
	if not keep_phase:
		effects.end_action(effects)
	_local.start(action + "_" + direction, config.get_animation(action), direction)
	if keep_phase:
		# Mudar a direção mantém a ocorrência e a pose de lançamento de Detached.
		var duration := _local.cycle_duration()
		_local.seek_time(fmod(time, duration) if _local.loop else minf(time, duration), duration)
		if _local.elapsed < duration:
			_local.play()
	effects.sync(self, _local, _local.action_config())
	return true


func _bind_frames(action: String, direction: String) -> bool:
	var id := action + "_" + direction
	if not sprite.sprite_frames or not sprite.sprite_frames.has_animation(id):
		var frames := CharacterFrames.load_frames(character_path, action, direction, CharacterFrames.DEFAULT_FPS, true)
		if not frames:
			return false
		sprite.sprite_frames = frames
	current_action = action
	current_direction = direction
	return true


func update_movement(velocity: Vector2, delta: float) -> void:
	if current_action.is_empty():
		return
	if not is_zero_approx(global_rotation):
		global_rotation = 0.0
	_locomotion = idle_action
	if not velocity.is_zero_approx():
		_facing = CharacterFrames.facing(velocity)
		if _directions.has(walk_action):
			_locomotion = walk_action
	if _selected:
		_draw_timeline()
		effects.advance_continuing(delta, player)
		return
	if not _one_shot:
		_resume_movement()
	if player.playback_rate() > 0:
		var cycle := player.cycle
		player.advance(delta)
		if cycle != player.cycle:
			effects.end_action(effects, delta)
		effects.sync(self, player, player.action_config())
		if not player.loop and player.elapsed >= player.cycle_duration():
			effects.end_action(effects, player.overflow_seconds)
			if _one_shot:
				_one_shot = false
				_resume_movement(true)
	effects.advance_continuing(delta, player)
	var frames := sprite.sprite_frames as CharacterFrames
	frames.ensure_texture(sprite.animation, sprite.frame)


func _resume_movement(force := false) -> void:
	var available: Array = _directions[_locomotion]
	var direction: String = _facing if available.has(_facing) else available[0]
	if not force and current_action == _locomotion and current_direction == direction:
		return
	var keep_phase := not force and current_action == _locomotion
	_present(_locomotion, direction, keep_phase)


func play_pose(action: String, facing: Vector2) -> void:
	if _selected or _one_shot or current_action.is_empty() or action.is_empty():
		return
	var direction := _facing if facing.is_zero_approx() else CharacterFrames.facing(facing)
	if _present(action, direction):
		_facing = direction
		_one_shot = true
		player.set_loop(false)


# Consultar metadados não exige carregar as texturas das ações ocultas.
func create_timeline(action: StringName, facing: Vector2) -> CharacterAnimationPlayer:
	if not config or not _directions.has(String(action)):
		return null
	var data := config.get_animation(action)
	if not data or not is_finite(data.base_fps) or data.base_fps <= 0:
		return null
	var direction := _facing if facing.is_zero_approx() else CharacterFrames.facing(facing)
	var options: Array = _directions[String(action)]
	if not options.has(direction):
		direction = options[0]
	var path := character_path.path_join(action).path_join(direction)
	var count := CharacterFrames.png_files(path).size()
	if count == 0:
		return null
	var clock := CharacterAnimationPlayer.new()
	clock.start_timeline(count, data, direction)
	return clock if clock.timeline_error.is_empty() else null


func request_pose(clock: CharacterAnimationPlayer, priority: int) -> void:
	_poses[clock] = priority
	_select_pose()


func release_pose(clock: CharacterAnimationPlayer) -> void:
	_poses.erase(clock)
	if clock == _selected:
		_select_pose()


func _select_pose() -> void:
	var next: CharacterAnimationPlayer
	for clock in _poses:
		if not next or _poses[clock] > _poses[next]:
			next = clock
	if _selected == next:
		return
	_selected = next
	_one_shot = false
	if not next:
		_resume_movement(true)
		return
	effects.end_action(effects)
	_local.pause()
	_facing = next.direction()
	if not _bind_frames(next.action_config().action_name, _facing):
		release_pose(next)
		return
	sprite.animation = current_action + "_" + current_direction
	_draw_timeline()


func _draw_timeline() -> void:
	var index := _selected.source_frame() - 1
	var frames := sprite.sprite_frames as CharacterFrames
	if frames.ensure_texture(sprite.animation, index):
		sprite.set_frame_and_progress(index, _selected.frame_progress)


func _exit_tree() -> void:
	effects.clear()
