extends "res://tests/support/test_case.gd"


class TestLab extends "res://tools/character_lab/character_lab.gd":
	func _load_character_list() -> void:
		_update_animation_selector()
		_apply_playback_settings()
		_update_play_pause_button()


class TestPreview extends CharacterPreview:
	func load_character(_path: String) -> void:
		var animations := SpriteFrames.new()
		for action in ["idle", "walk"]:
			actions.append(action)
			available_directions[action] = DIRECTIONS
			for direction in DIRECTIONS:
				var id := StringName(action + "_" + direction)
				animations.add_animation(id)
				animations.set_animation_speed(id, 12.0)
				for i in 4:
					animations.add_frame(id, GradientTexture2D.new())
		sprite.sprite_frames = animations
		set_animation("idle")


func _ready() -> void:
	var scene := preload("res://tools/character_lab/character_lab.tscn").instantiate()
	scene.set_script(TestLab)
	scene.get_node("%CharacterPreview").set_script(TestPreview)
	add_child(scene)
	var lab := scene as TestLab
	test_order(lab.character_preview)
	await test_controls(lab)
	await frames(2)
	test_zoom_layout(lab)
	finish()


func test_order(preview: CharacterPreview) -> void:
	var path := "user://lab_frames_%d" % Time.get_ticks_usec()
	if DirAccess.make_dir_absolute(path) != OK:
		check(false, "create temporary directory")
		return
	var expected: Array[String] = []
	for pattern in ["%d.png", "frame_%d.png", "walk_%04d.PNG"]:
		for i in range(1, 106):
			expected.append(pattern % i)
	var names := expected.duplicate()
	names.reverse()
	names.append("ignore.txt")
	for filename in names:
		var file := FileAccess.open(path.path_join(filename), FileAccess.WRITE)
		if file:
			file.close()
	check(preview._get_png_files(path) == expected, "natural order, padding and PNG filter")
	for filename in names:
		DirAccess.remove_absolute(path.path_join(filename))
	check(DirAccess.remove_absolute(path) == OK, "temporary files removed")


func test_controls(lab: TestLab) -> void:
	var sprite := lab.character_preview.sprite
	var scale_before := sprite.scale
	var button := lab.play_pause_button
	lab.loop_checkbox.button_pressed = false
	check(button.icon == lab.ICON_PAUSE and button.tooltip_text == "Pausar", "playing")
	await frames(32)
	check(not sprite.is_playing() and sprite.frame == 3, "natural end on last frame")
	check(button.icon == lab.ICON_PLAY and button.tooltip_text == "Reproduzir", "finished")
	check(lab.frame_label.text == "Frame: 4 / 4" and lab.frame_slider.value == 3, "frame display")
	button.pressed.emit()
	check(sprite.is_playing() and button.icon == lab.ICON_PAUSE, "replay")
	button.pressed.emit()
	check(not sprite.is_playing() and button.icon == lab.ICON_PLAY, "pause")
	lab.frame_slider.value = 1
	lab.next_frame_button.pressed.emit()
	check(sprite.frame == 2 and not sprite.is_playing(), "next")
	lab.previous_frame_button.pressed.emit()
	check(sprite.frame == 1, "previous")
	lab.loop_checkbox.button_pressed = true
	button.pressed.emit()
	await frames(45)
	check(sprite.is_playing() and button.icon == lab.ICON_PAUSE, "loop")
	lab.speed_slider.value = 1.5
	lab.zoom_slider.value = 1.25
	lab.animation_selector.select(1)
	lab.animation_selector.item_selected.emit(1)
	var grid := lab.direction_selector
	check(grid.columns == 3 and grid.get_child_count() == 9, "direction grid")
	var layout := ["NW", "N", "NE", "W", "", "E", "SW", "S", "SE"]
	for i in layout.size():
		var arrow := grid.get_child(i) as Button
		if i == 4:
			check(arrow == null, "empty center")
			continue
		check(arrow.name == layout[i] and arrow.tooltip_text.contains(layout[i]), "direction and tooltip")
		arrow.button_pressed = true
		check(sprite.animation == StringName("walk_" + layout[i].to_lower()) and sprite.is_playing(), "direction")
		check(arrow.button_group.get_pressed_button() == arrow, "exclusive direction")
	lab.character_preview.available_directions["walk"] = ["n", "se"]
	lab._update_direction_selector()
	check(grid.get_node("S").disabled and not grid.get_node("N").disabled, "unavailable direction")
	check(grid.get_node("SE").button_pressed, "sync current direction")
	grid.sync([], "")
	for child in grid.get_children():
		if child is Button:
			check(child.disabled and not child.button_pressed, "no available directions")
	lab.character_preview.available_directions["walk"] = CharacterFrames.DIRECTIONS
	lab._update_direction_selector()
	check(sprite.speed_scale == 1.5 and lab.camera.zoom == Vector2.ONE * 1.25, "speed and zoom")
	check(sprite.scale == scale_before and sprite.sprite_frames.get_animation_speed(sprite.animation) == 12.0, "scale and FPS")
	lab.character_preview.available_directions["idle"] = ["e", "s"]
	lab.character_preview.set_animation("idle")
	check(lab.character_preview.current_direction == "s", "prefer south when facing unavailable")
	lab.character_preview.available_directions["walk"] = ["ne", "n"]
	lab.character_preview.set_animation("walk")
	check(lab.character_preview.current_direction == "ne", "first available without south")


func test_zoom_layout(lab: TestLab) -> void:
	var zoom := lab.zoom_slider.get_global_rect()
	var speed := lab.speed_slider.get_global_rect()
	check(zoom.size.x >= 100 and zoom.size.y >= 22, "zoom has usable pointer area")
	check(zoom.position.x == speed.position.x and zoom.size.x == speed.size.x, "aligned sliders")
	check(not zoom.intersects(lab.zoom_label.get_global_rect()), "zoom label clear of slider")
	for fraction in [0.15, 0.85]:
		var point := zoom.position + zoom.size * Vector2(fraction, 0.5)
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.position = point
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			get_viewport().push_input(click, true)
		check(lab.camera.zoom.x < 0.9 if fraction < 0.5 else lab.camera.zoom.x > 1.5,
			"zoom responds to pointer at both ends")
