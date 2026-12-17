class_name CharacterBodyAnimation
extends Node2D

## Apresentação direcional opcional. A cena escolhe o personagem.
@export_dir var character_path := ""
@export var idle_action := "idle"
@export var walk_action := "walk"
@export var attack_pose := ""

var sprite := AnimatedSprite2D.new()
var player := CharacterAnimationPlayer.new(sprite)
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


func _present(action: String, direction: String) -> bool:
	if not _directions.has(action):
		return false
	var available: Array = _directions[action]
	if not available.has(direction):
		direction = available[0]
	var id := action + "_" + direction
	if not sprite.sprite_frames or not sprite.sprite_frames.has_animation(id):
		var frames := CharacterFrames.load_frames(character_path, action, direction, CharacterFrames.DEFAULT_FPS, true)
		if not frames:
			return false
		sprite.sprite_frames = frames
	player.start(id, config.get_animation(action), direction)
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
	if not _one_shot:
		_resume_movement()
	player.advance(delta)
	if _one_shot and not sprite.is_playing():
		_one_shot = false
		_resume_movement(true)
	var frames := sprite.sprite_frames as CharacterFrames
	frames.ensure_texture(sprite.animation, sprite.frame)


func _resume_movement(force := false) -> void:
	var available: Array = _directions[_locomotion]
	var direction: String = _facing if available.has(_facing) else available[0]
	if not force and current_action == _locomotion and current_direction == direction:
		return
	var keep_phase := not force and current_action == _locomotion
	var time := player.elapsed
	if _present(_locomotion, direction) and keep_phase:
		var duration := player.cycle_duration()
		player.seek_time(fmod(time, duration) if player.loop else minf(time, duration), duration)
		if player.elapsed < duration:
			player.play()


func play_pose(action: String, facing: Vector2) -> void:
	if _one_shot or current_action.is_empty() or action.is_empty():
		return
	var direction := _facing if facing.is_zero_approx() else CharacterFrames.facing(facing)
	if _present(action, direction):
		_facing = direction
		_one_shot = true
		player.set_loop(false)
