extends "res://tests/support/test_case.gd"


func _ready() -> void:
	test_independent_clocks()
	test_persistence()
	if DirAccess.dir_exists_absolute("res://assets/characters/shogar/storm_eye"):
		await test_shogar()
	else:
		print("SKIP Shogar: sprites locais ausentes")
	finish()


func test_independent_clocks() -> void:
	var frames := SpriteFrames.new()
	for i in 4:
		frames.add_frame(&"default", GradientTexture2D.new())
	var first := AnimatedSprite2D.new()
	var second := AnimatedSprite2D.new()
	first.sprite_frames = frames
	second.sprite_frames = frames
	var a := CharacterAnimationPlayer.new(first)
	var b := CharacterAnimationPlayer.new(second)
	var settings := AnimationConfig.new()
	settings.base_fps = 8
	settings.loop = false
	a.start(&"default", settings)
	b.start(&"default", settings)
	a.set_speed(2)
	a.advance(0.125)
	check(a.source_frame() == 3 and b.source_frame() == 1, "independent clocks and speed")
	a.pause()
	a.advance(1)
	check(a.source_frame() == 3, "paused clock")
	a.play()
	a.advance(0.125)
	check(not first.is_playing() and a.source_frame() == 4, "end without loop")
	a.play()
	check(a.source_frame() == 1, "replay starts at first frame")
	b.set_loop(true)
	b.set_fps(10)
	b.advance(1)
	check(b.source_frame() == 3 and second.is_playing(), "loop keeps excess time")
	check(not a.loop and a.fps == 8 and not settings.loop and settings.base_fps == 8,
		"runtime settings isolated")
	first.free()
	second.free()


func test_persistence() -> void:
	var preview := CharacterPreview.new()
	var sprite := AnimatedSprite2D.new()
	sprite.name = "AnimatedSprite2D"
	preview.add_child(sprite)
	preview.sprite = sprite
	preview.player = CharacterAnimationPlayer.new(sprite)
	var frames := SpriteFrames.new()
	frames.add_animation(&"idle_s")
	frames.add_frame(&"idle_s", GradientTexture2D.new())
	sprite.sprite_frames = frames
	preview.actions.append("idle")
	preview.available_directions["idle"] = ["s"]
	preview.set_animation("idle")
	var path := "user://lab_new_%d.tres" % Time.get_ticks_usec()
	preview.config_path = path
	preview.edit_settings(16, false)
	var segment := AnimationSegment.new()
	preview.config.animations[0].segments.append_array([segment, segment])
	check(not FileAccess.file_exists(path), "no implicit save")
	check(preview.save_changes() == OK, "create configuration")
	preview.edit_settings(21, true)
	preview.discard_changes()
	check(preview.player.fps == 16 and not preview.player.loop, "discard restores FPS and loop")
	var keys := preview.config.animations[0].segments
	check(keys.size() == 2 and keys[0] == keys[1], "shared subresources retained")
	check(DirAccess.remove_absolute(path) == OK, "new configuration removed")
	preview.free()


func test_shogar() -> void:
	var lab := preload("res://tools/character_lab/character_lab.tscn").instantiate()
	add_child(lab)
	var preview: CharacterPreview = lab.character_preview
	var index: int = lab.character_paths.find("res://assets/characters/shogar")
	lab.character_selector.select(index)
	lab.character_selector.item_selected.emit(index)
	check(preview.current_action == "idle", "initial idle")
	check(not preview.sprite.sprite_frames.has_animation(&"storm_eye_s"), "lazy loading")
	var storm := preview.actions.find("storm_eye")
	lab.animation_selector.select(storm)
	lab.animation_selector.item_selected.emit(storm)
	var original := preview.config.get_animation(&"storm_eye")
	if original == null:
		check(false, "missing storm_eye configuration")
		return
	var initial_fps := original.base_fps
	var initial_loop := original.loop
	check(preview.get_frame_count() == 105 and lab.loop_checkbox.button_pressed == initial_loop
		and preview.player.fps == initial_fps, "storm settings")
	check(preview.sprite.sprite_frames.get_animation_names().size() == 1, "only selected direction")
	preview.seek_time(2.5)
	var frame := preview.player.source_frame()
	lab.direction_selector.get_node("E").button_pressed = true
	check(not preview.is_playing() and preview.player.current_pass == 2 and preview.player.elapsed == 2.5
			and preview.player.source_frame() == frame, "paused direction preserves accelerated passage")
	preview.play()
	lab.direction_selector.get_node("NE").button_pressed = true
	lab.zoom_slider.value = 1.5
	check(preview.is_playing() and preview.player.elapsed == 2.5 and preview.current_direction == "ne",
			"playing direction and zoom preserve time")
	preview.player.seek(1)
	check(preview.sprite.frame == 0, "first frame")
	lab.frame_slider.value = 104
	check(preview.sprite.frame == 104 and preview.player.source_frame() == 105, "last frame")
	var path := "user://lab_%d.tres" % Time.get_ticks_usec()
	preview.config_path = path
	if ResourceSaver.save(preview.config, path) != OK:
		check(false, "temporary config")
		return
	lab.fps_input.value = 17 if initial_fps != 17 else 19
	lab.loop_checkbox.button_pressed = not initial_loop
	check(preview.dirty and lab.character_selector.disabled, "unsaved edits protected")
	lab.discard_button.pressed.emit()
	lab.get_node("%ConfirmLoss").get_ok_button().pressed.emit()
	check(not preview.dirty and preview.player.loop == initial_loop and preview.player.fps == initial_fps, "discard")
	var cached := load(path) as CharacterAnimationConfig
	lab.fps_input.value = 18
	lab.loop_checkbox.button_pressed = not initial_loop
	check(cached.get_animation(&"storm_eye").base_fps == initial_fps, "cached resource unchanged")
	lab.save_button.pressed.emit()
	check(not preview.dirty and not lab.character_selector.disabled, "explicit save")
	lab.fps_input.value = 15
	lab.discard_button.pressed.emit()
	lab.get_node("%ConfirmLoss").get_ok_button().pressed.emit()
	check(preview.player.fps == 18 and preview.player.loop != initial_loop, "reload saved settings")
	var action := preview.config.get_animation(&"storm_eye")
	check(action.segments.size() == original.segments.size() and action.segments.size() >= 2
		and action.segments[1].repeat_count == original.segments[1].repeat_count
		and action.segments[1].end_speed == original.segments[1].end_speed, "preserved segments")
	check(DirAccess.remove_absolute(path) == OK, "temporary config removed")
	lab.frame_slider.value = 104
	var walk := preview.actions.find("walk")
	lab.animation_selector.select(walk)
	lab.animation_selector.item_selected.emit(walk)
	check(not preview.is_playing() and preview.player.source_frame() == 1, "shorter action starts paused after scrub")
	check(preview.current_direction == "ne", "direction retained across actions")
	preview.play()
	lab.animation_selector.select(storm)
	lab.animation_selector.item_selected.emit(storm)
	check(preview.is_playing() and preview.player.elapsed == 0, "changing action while playing")
	preview.load_character(preview.character_path)
	check(preview.is_playing() and preview.current_direction == "ne" and preview.current_action == "idle",
			"character load preserves playing direction")
	preview.seek_time(0.2)
	preview.load_character(preview.character_path)
	check(not preview.is_playing() and preview.current_direction == "ne" and preview.player.elapsed == 0,
			"character load resets time without resuming")
	await frames(3)
	var panel := lab.get_node("UI/PanelContainer") as Control
	check(panel.get_rect().end.y <= get_viewport_rect().size.y, "controls fit viewport")
