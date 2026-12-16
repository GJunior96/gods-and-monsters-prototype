
extends Node2D
class_name CharacterPreview

signal animations_loaded
signal animation_changed(action: String, direction: String)

@export_dir var character_path: String = "res://assets/characters/shogar"
@export_range(1.0, 120.0, 1.0) var animation_fps: float = 24.0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

const DIRECTIONS := ["s", "se", "e", "ne", "n", "nw", "w", "sw"]

var actions: Array[String] = []
var available_directions: Dictionary = {}
var current_action: String = ""
var current_direction: String = "s"

func _ready() -> void:
	load_character(character_path)

func load_character(path: String) -> void:
	character_path = path
	actions.clear()
	available_directions.clear()
	current_action = ""

	var frames := SpriteFrames.new()

	for animation_name in frames.get_animation_names():
		frames.remove_animation(animation_name)

	var root := DirAccess.open(character_path)

	if root == null:
		push_error("Character Lab: pasta não encontrada: " + character_path)
		return

	root.list_dir_begin()

	var action_name := root.get_next()

	while action_name != "":
		if root.current_is_dir() and not action_name.begins_with("."):
			_load_action(frames, action_name)

		action_name = root.get_next()

	root.list_dir_end()

	sprite.sprite_frames = frames

	actions.sort()

	if not actions.is_empty():
		var first_action := "idle" if actions.has("idle") else actions[0]
		set_animation(first_action, "s")

	animations_loaded.emit()

func _load_action(frames: SpriteFrames, action_name: String) -> void:
	var action_path := character_path.path_join(action_name)
	var directions_found: Array[String] = []

	for direction in DIRECTIONS:
		var direction_path := action_path.path_join(direction)

		if not DirAccess.dir_exists_absolute(direction_path):
			continue

		var image_files := _get_png_files(direction_path)

		if image_files.is_empty():
			continue

		var animation_id: String = action_name + "_" + direction

		frames.add_animation(animation_id)
		frames.set_animation_speed(animation_id, animation_fps)
		frames.set_animation_loop(animation_id, true)

		for filename in image_files:
			var texture := load(direction_path.path_join(filename)) as Texture2D

			if texture != null:
				frames.add_frame(animation_id, texture)

		if frames.get_frame_count(animation_id) > 0:
			directions_found.append(direction)
		else:
			frames.remove_animation(animation_id)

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
		return

	current_action = action
	current_direction = direction

	sprite.play(animation_id)
	animation_changed.emit(action, direction)


func play() -> void:
	sprite.play()

func pause() -> void:
	sprite.pause()

func is_playing() -> bool:
	return sprite.is_playing()

func next_frame() -> void:
	sprite.pause()
	var count := sprite.sprite_frames.get_frame_count(sprite.animation)
	if count > 0:
		sprite.frame = (sprite.frame + 1) % count

func previous_frame() -> void:
	sprite.pause()
	var count := sprite.sprite_frames.get_frame_count(sprite.animation)
	if count > 0:
		sprite.frame = (sprite.frame - 1 + count) % count

func get_frame_count() -> int:
	if sprite.sprite_frames == null:
		return 0
	if not sprite.sprite_frames.has_animation(sprite.animation):
		return 0
	return sprite.sprite_frames.get_frame_count(sprite.animation)


func set_playback_speed(speed: float) -> void:
	sprite.speed_scale = maxf(speed, 0.01)


func set_loop_enabled(enabled: bool) -> void:
	if sprite.sprite_frames == null:
		return

	if sprite.animation.is_empty():
		return

	if not sprite.sprite_frames.has_animation(sprite.animation):
		return

	sprite.sprite_frames.set_animation_loop(sprite.animation, enabled)
