extends "res://tests/support/test_case.gd"

const Lab = preload("res://tools/character_lab/character_lab.gd")


func _ready() -> void:
	var lab := preload("res://tools/character_lab/character_lab.tscn").instantiate() as Lab
	add_child(lab)
	await frames(4)
	await test_display(lab)
	test_ground()
	if lab.character_paths.has("res://assets/characters/shogar"):
		await test_slots(lab)
	else:
		print("SKIP Shogar: sprites locais ausentes")
	finish()


func test_display(lab: Lab) -> void:
	var display = lab.display
	var world: SubViewport = display.world
	var screen: SubViewportContainer = display.screen
	var resolution := Vector2i(
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	check(world.size == Vector2i(display.size), "editor fills center")
	check(screen.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "nearest presentation")
	check(lab.guides.density == lab.pixels_per_meter, "configured pixels per meter")
	var before: float = display.size.x
	var split := lab.get_node("%Workspace") as HSplitContainer
	# Na janela mínima, a proporção inicial fica abaixo do mínimo do painel.
	var previous := split.split_offset
	split.split_offset = previous + 60
	await frames(4)
	check(display.size.x < before and Vector2i(display.size) == world.size, "resizable native panels")
	split.split_offset = previous
	lab.zoom_slider.value = 1.75
	lab.get_node("%GamePreview").pressed.emit()
	await frames(4)
	check(display.in_game and world.size == resolution, "real game resolution")
	var source: Node = display.camera_scene.instantiate()
	var camera := source.get_node(display.camera_path) as Camera2D
	check(world.get_camera_2d() == display.game_camera and display.game_camera.zoom == camera.zoom,
		"game camera active")
	source.free()
	var game_zoom: Vector2 = display.game_camera.zoom
	var available: Vector2 = display.size
	lab._present(display.Presentation.ACTUAL)
	check(screen.scale == Vector2.ONE, "actual size")
	display.size = Vector2(resolution) * Vector2(2.9, 3.5)
	lab._present(display.Presentation.INTEGER)
	check(screen.scale == Vector2.ONE * 2, "largest fitting integer")
	display.size = Vector2(resolution) * Vector2(0.5, 0.75)
	check(screen.scale == Vector2.ONE, "integer minimum")
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.relative = Vector2(20, 10)
	display._gui_input(motion)
	check(display.pan == motion.relative, "pan clipped image")
	lab._present(display.Presentation.FIT)
	check(screen.scale.is_equal_approx(Vector2.ONE * 0.5) and display.pan == Vector2.ZERO,
		"fit without distortion")
	check(world.size == resolution and display.game_camera.zoom == game_zoom, "camera independent of scale")
	display.size = available
	lab.get_node("%Edit").pressed.emit()
	await frames(4)
	check(world.get_camera_2d() == lab.camera and lab.camera.zoom == Vector2.ONE * 1.75, "restore zoom")
	check(world.size == Vector2i(display.size) and screen.scale == Vector2.ONE, "restore native viewport")


func test_ground() -> void:
	for width in [128, 256]:
		var preview := CharacterPreview.new()
		preview.sprite = AnimatedSprite2D.new()
		preview.add_child(preview.sprite)
		preview.player = CharacterAnimationPlayer.new(preview.sprite)
		var texture := GradientTexture2D.new()
		texture.width = width
		texture.height = width
		var frameset := SpriteFrames.new()
		frameset.add_animation(&"idle_s")
		frameset.add_frame(&"idle_s", texture)
		preview.sprite.sprite_frames = frameset
		preview.actions.append("idle")
		preview.available_directions["idle"] = ["s"]
		preview.set_animation("idle")
		var path := "user://lab_ground_%d.tres" % Time.get_ticks_usec()
		preview.config_path = path
		var ground: float = width * 0.25
		preview.edit_ground(ground)
		check(preview.save_changes() == OK, "save ground")
		preview.edit_ground(4)
		preview.discard_changes()
		check(preview.config.ground_y == ground and preview.sprite.position.y + ground == 0,
			"loaded ground meets baseline")
		check(preview.sprite.scale == Vector2.ONE and preview.scale == Vector2.ONE, "native sprite size")
		check(DirAccess.remove_absolute(path) == OK, "temporary file removed")
		preview.free()


func test_slots(lab: Lab) -> void:
	lab._select_character(lab.character_paths.find("res://assets/characters/shogar"))
	var a := lab.character_preview
	a.player.seek(5)
	lab.get_node("%Compare").pressed.emit()
	lab.get_node("%AddSlot").pressed.emit()
	var b := lab.character_preview
	check(a.visible and b.visible and a != b and a.player != b.player, "two independent previews")
	check(a.config == b.config and a.position.x < b.position.x, "same working copy, separate positions")
	var walk := b.actions.find("walk")
	lab.animation_selector.select(walk)
	lab.animation_selector.item_selected.emit(walk)
	lab.direction_selector.get_node("E").button_pressed = true
	lab.speed_slider.value = 1.5
	lab.loop_checkbox.button_pressed = not a.player.loop
	await frames(5)
	check(a.player.source_frame() == 5 and not a.is_playing() and b.is_playing(), "isolated clocks")
	check(a.current_action == "idle" and b.current_action == "walk" and b.current_direction == "e",
		"independent action and direction")
	check(a.player.loop != b.player.loop and a.sprite.speed_scale == 1.0, "independent controls")
	check(b.sprite.sprite_frames.get_animation_names().size() == 1, "only requested textures")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = lab.display.world.canvas_transform * a.sprite.global_position
	lab._pick_slot(click)
	check(lab.character_preview == a and lab.speed_slider.value == 1, "select by sprite")
	check(lab.direction_selector.get_node("S").button_pressed, "first slot direction")
	lab._select_slot(1)
	check(lab.direction_selector.get_node("E").button_pressed, "second slot direction")
	lab._set_mode(lab.Mode.GAME)
	lab.direction_selector.get_node("NW").button_pressed = true
	check(b.current_direction == "nw" and a.current_direction == "s", "game preview direction")
	lab._set_mode(lab.Mode.COMPARE)
	lab.fps_input.value = 12
	check(b.player.fps == 12 and not b.dirty, "temporary comparison FPS")
	lab._set_mode(lab.Mode.EDIT)
	var action := b.config.get_animation(b.current_action)
	check(b.player.fps == (action.base_fps if action else b.animation_fps), "restore edit settings")
	lab._set_mode(lab.Mode.COMPARE)
	lab._remove_slot()
	await frames(2)
	check(not is_instance_valid(b) and lab.character_preview == a, "removed preview freed")
	lab.get_node("%Ground").value = 37
	check(a.dirty and lab.character_selector.disabled, "ground participates in pending changes")
	lab._discard()
	check(not a.dirty and not lab.character_selector.disabled, "discard restores editing")
