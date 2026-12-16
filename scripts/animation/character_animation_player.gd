class_name CharacterAnimationPlayer
extends RefCounted

signal finished

var fps := 24.0
var loop := true
var _sprite: AnimatedSprite2D
var _position := 0.0
var _ended := false


func _init(sprite: AnimatedSprite2D) -> void:
	_sprite = sprite
	# O relógio é externo. O sprite mantém a apresentação e os controles nativos.
	_sprite.process_mode = Node.PROCESS_MODE_DISABLED


func start(animation: StringName, config: AnimationConfig = null) -> void:
	_sprite.play(animation)
	_position = 0.0
	_ended = false
	fps = _sprite.sprite_frames.get_animation_speed(animation)
	loop = _sprite.sprite_frames.get_animation_loop(animation)
	if config != null:
		set_fps(config.base_fps)
		set_loop(config.loop)
	_present()


func advance(delta: float) -> void:
	if not _sprite.is_playing():
		return
	var frames := _sprite.sprite_frames
	var id := _sprite.animation
	var count := frames.get_frame_count(id)
	if count == 0:
		return
	_position += delta * fps * _sprite.speed_scale
	if _position >= count:
		if loop:
			_position = fmod(_position, count)
		else:
			_position = count - 1
			_present()
			_sprite.pause()
			_ended = true
			finished.emit()
			return
	_present()


func _present() -> void:
	_sprite.set_frame_and_progress(floori(_position), _position - floorf(_position))


func source_frame() -> int:
	return _sprite.frame + 1


func seek(source: int) -> void:
	var count := _sprite.sprite_frames.get_frame_count(_sprite.animation)
	if count == 0:
		return
	_sprite.pause()
	_position = clampi(source - 1, 0, count - 1)
	_ended = false
	_present()


func play() -> void:
	if _ended:
		seek(1)
	_sprite.play()
	_present()


func pause() -> void:
	_sprite.pause()


func set_fps(value: float) -> void:
	fps = value


func set_loop(enabled: bool) -> void:
	loop = enabled


func set_speed(speed: float) -> void:
	_sprite.speed_scale = maxf(speed, 0.01)
