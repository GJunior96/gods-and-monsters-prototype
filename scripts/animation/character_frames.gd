class_name CharacterFrames
extends SpriteFrames

var _paths: Array[String] = []

const DIRECTIONS: Array[String] = ["s", "se", "e", "ne", "n", "nw", "w", "sw"]
const DEFAULT_FPS := 24.0


static func config_path(folder: String) -> String:
	return folder.path_join("config").path_join(folder.get_file() + "_animations.tres")


static func facing(vector: Vector2) -> String:
	var sector := roundi(vector.angle_to(Vector2.DOWN) / (TAU / DIRECTIONS.size()))
	return DIRECTIONS[posmod(sector, DIRECTIONS.size())]


static func png_files(folder: String) -> Array[String]:
	var names: Array[String] = []
	if not DirAccess.dir_exists_absolute(folder):
		return names
	var files := DirAccess.get_files_at(folder)
	for file in files:
		if file.get_extension().to_lower() == "png":
			names.append(file)
	# No pacote exportado pode existir apenas o remapeamento da textura.
	if names.is_empty():
		for file in files:
			var original := file.trim_suffix(".import")
			if original.get_extension().to_lower() == "png" and ResourceLoader.exists(folder.path_join(original)):
				names.append(original)
	names.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return names


static func discover(folder: String) -> Dictionary:
	var result := {}
	if folder.is_empty() or not DirAccess.dir_exists_absolute(folder):
		return result
	for action in DirAccess.get_directories_at(folder):
		if action.begins_with("."):
			continue
		var directions: Array[String] = []
		for direction in DIRECTIONS:
			var path := folder.path_join(action).path_join(direction)
			if not DirAccess.dir_exists_absolute(path):
				continue
			for file in DirAccess.get_files_at(path):
				if file.trim_suffix(".import").get_extension().to_lower() == "png":
					directions.append(direction)
					break
		if not directions.is_empty():
			result[action] = directions
	return result


static func load_frames(folder: String, action: String, direction: String, fps := DEFAULT_FPS, lazy := false) -> CharacterFrames:
	var id := action + "_" + direction
	var path := folder.path_join(action).path_join(direction)
	var frames := CharacterFrames.new()
	frames.remove_animation(&"default")
	frames.add_animation(id)
	frames.set_animation_speed(id, fps)
	for filename in png_files(path):
		frames._paths.append(path.path_join(filename))
		frames.add_frame(id, null)
		if (not lazy or frames._paths.size() == 1) and not frames.ensure_texture(id, frames._paths.size() - 1):
			return null
	return frames if frames.get_frame_count(id) > 0 else null


# A sequência inteira define o relógio. Só o índice apresentado precisa de textura.
func ensure_texture(id: StringName, index: int) -> bool:
	if get_frame_texture(id, index):
		return true
	var texture := load(_paths[index]) as Texture2D
	if not texture:
		return false
	set_frame(id, index, texture)
	return true


static func ground_offset(sprite: AnimatedSprite2D) -> float:
	var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, 0)
	var image := texture.get_image() if texture else null
	if image and not image.is_empty():
		var bounds := image.get_used_rect()
		if bounds.has_area():
			return bounds.end.y - image.get_height() * 0.5
	return 0.0
