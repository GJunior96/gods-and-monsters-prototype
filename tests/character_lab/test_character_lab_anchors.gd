extends "res://tests/support/test_case.gd"

const Lab = preload("res://tools/character_lab/character_lab.gd")
const SHOGAR := "res://assets/characters/shogar/config/shogar_animations.tres"


func _ready() -> void:
	test_sample()
	if FileAccess.file_exists(SHOGAR):
		test_passes()
		if DirAccess.dir_exists_absolute("res://assets/characters/shogar/storm_eye"):
			await test_editor()
	else:
		print("SKIP Shogar: configuração ausente")
	finish()


func key(frame: int, x: float, direction := "s") -> AnimationAnchor:
	var item := AnimationAnchor.new()
	item.frame = frame
	item.position = Vector2(x, -40)
	item.direction = direction
	return item


func test_sample() -> void:
	var config := AnimationConfig.new()
	var a := key(2, 0)
	var b := key(8, 60)
	a.rotation_degrees = 350
	b.rotation_degrees = 10
	a.z_index = -2
	b.z_index = 4
	config.anchors.assign([b, key(1, 75, "e"), a])
	var keys := config.get_anchor_keys(&"right_hand", "s")
	check(keys == [a, b], "ordered directional keys")
	check(config.get_anchor_position(&"right_hand", "s", 1) == a.position, "first pose before keys")
	check(config.get_anchor_position(&"right_hand", "s", 9) == b.position, "last pose after keys")
	check(config.get_anchor_position(&"right_hand", "e", 6).x == 75, "single key")
	var middle := AnimationConfig.sample_anchor(keys, 5)
	check(middle.position.x == 30, "linear interpolation")
	check(absf(angle_difference(0, deg_to_rad(middle.rotation_degrees))) < 0.00001, "shortest rotation")
	check(middle.z_index == -2 and AnimationConfig.sample_anchor(keys, 8).z_index == 4, "layer steps")
	check(AnimationConfig.sample_anchor(keys, 8).rotation_degrees == 10, "exact key angle")
	middle.position.x = 99
	check(a.position.x == 0 and b.position.x == 60, "pose independent of resource")
	for width in [128, 256]:
		var sprite := AnimatedSprite2D.new()
		var frameset := SpriteFrames.new()
		var texture := GradientTexture2D.new()
		texture.width = width
		for i in 10:
			frameset.add_frame(&"default", texture)
		sprite.sprite_frames = frameset
		var player := CharacterAnimationPlayer.new(sprite)
		player.start(&"default", config)
		player.advance(1.5 / player.fps)
		check(is_equal_approx(player.get_anchor(&"right_hand").position.x, 5), "fractional source pose")
		player.start(&"default", config, "n")
		check(player.get_anchor(&"right_hand") == null, "unavailable direction")
		player.start(&"default", config, "e")
		check(player.get_anchor(&"right_hand").position.x == 75, "switch direction")
		player.start(&"default")
		check(player.get_anchor(&"right_hand") == null, "action clears previous cache")
		sprite.free()


func test_passes() -> void:
	var source := load(SHOGAR) as CharacterAnimationConfig
	var storm := source.get_animation(&"storm_eye").duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL) as AnimationConfig
	storm.anchors.clear()
	for frame in [1, 23, 45, 78, 102, 105]:
		storm.anchors.append(key(frame, frame))
	var sprite := AnimatedSprite2D.new()
	var frameset := SpriteFrames.new()
	for i in 105:
		frameset.add_frame(&"default", GradientTexture2D.new())
	sprite.sprite_frames = frameset
	var player := CharacterAnimationPlayer.new(sprite)
	player.start(&"default", storm)
	var duration := player.segment_duration(storm.segments[1]) / 3
	var reference := 0.0
	for passage in range(1, 4):
		player.start(&"default", storm)
		player.advance(22.0 / 24 + duration * (passage - 0.5))
		var pose := player.get_anchor(&"right_hand")
		if passage == 1:
			reference = pose.position.x
		check(player.current_pass == passage and is_equal_approx(pose.position.x, reference),
			"same pose at equivalent ramp progress")
		for frame in [23, 45, 78, 102]:
			player.seek(frame)
			check(player.current_pass == passage and player.get_anchor(&"right_hand").position.x == frame,
				"seek anchors on repeated source frames")
		player.play()
		player.advance(0.001)
		if passage < 3:
			check(player.get_anchor(&"right_hand").position.x == 102, "no preview of next segment")
	player.seek(105)
	check(player.get_anchor(&"right_hand").position.x == 105, "last source frame")
	player.set_configured(false)
	player.seek(45)
	check(player.get_anchor(&"right_hand").position.x == 45, "original playback")
	sprite.free()


func test_editor() -> void:
	var lab := preload("res://tools/character_lab/character_lab.tscn").instantiate() as Lab
	add_child(lab)
	lab._select_character(lab.character_paths.find("res://assets/characters/shogar"))
	var preview := lab.character_preview
	var index := preview.actions.find("storm_eye")
	lab.animation_selector.select(index)
	lab.animation_selector.item_selected.emit(index)
	var path := "user://anchors_%d.tres" % Time.get_ticks_usec()
	preview.config_path = path
	var editor = lab.get_node("%AnchorEditor")
	var overlay = lab.get_node("%AnchorOverlay")
	var timeline = lab.get_node("%Timeline")
	var id := StringName("test_grip_%d" % Time.get_ticks_usec())
	lab.get_node("%TimelineToggle").button_pressed = true
	preview.player.seek(23)
	lab.get_node("%NewAnchorName").text = "  "
	lab.get_node("%NewAnchor").pressed.emit()
	check(not preview.dirty, "reject empty name")
	lab.get_node("%NewAnchorName").text = str(id)
	lab.get_node("%NewAnchor").pressed.emit()
	check(editor.selected == id and preview.dirty and overlay.visible, "create and select")
	lab.get_node("%NewAnchorName").text = str(id)
	lab.get_node("%NewAnchor").pressed.emit()
	check(editor._keys.size() == 1, "reject duplicate")
	lab.get_node("%AnchorAngle").value = 30
	lab.get_node("%AnchorLayer").value = 7
	preview.player.seek(45)
	await frames(4)
	lab.get_node("%AnchorX").value = 22
	check(editor._keys.size() == 2 and editor._keys[1].rotation_degrees == 30 and editor._keys[1].z_index == 7,
		"automatic key preserves other properties")
	lab.get_node("%KeyFrame").value = 23
	check(editor._keys[1].frame == 45, "cannot overwrite another key")
	lab.get_node("%KeyFrame").value = 46
	check(preview.player.source_frame() == 46 and editor._keys[1].frame == 46, "move key")
	lab.get_node("%DeleteKey").pressed.emit()
	check(editor._keys.size() == 1, "remove one key")
	lab.get_node("%AddKey").pressed.emit()
	check(editor._keys.size() == 2, "add explicit key")
	lab.zoom_slider.value = 1.5
	lab.display.editor_pan = Vector2(7, -8)
	lab.display.refresh()
	await frames(4)
	var mapping: Transform2D = overlay.marker_transform(preview)
	var point: Vector2 = lab.display.global_position + mapping * Vector2.ZERO
	check(lab.get_node("%PanelContainer").size.y <= get_viewport_rect().size.y, "compact tracks fit")
	check(lab.get_node("%TimeScroll").size.y >= 98, "visible key row")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = point
	get_viewport().push_input(click, true)
	var motion := InputEventMouseMotion.new()
	motion.position = point + Vector2(15, -30)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(motion, true)
	click.pressed = false
	get_viewport().push_input(click, true)
	check(preview.player.get_anchor(id).position.is_equal_approx(Vector2(10, -20)), "local drag at zoom")
	check(not preview.is_playing(), "pause on edit")
	lab.get_node("%AnchorVisible").button_pressed = false
	check(overlay.is_hidden(preview, id) and preview.player.get_anchor(id) != null, "editor-only visibility")
	lab.get_node("%AnchorVisible").button_pressed = true
	await frames(3)
	click.pressed = true
	click.position = Vector2(timeline._x(preview.player.frame_time(23) + 0.005),
		timeline.TRACK_TOP + timeline.KEY_ROW * (timeline._tracks.find(id) + 0.5))
	var before_pick: float = preview.player.elapsed
	preview.play()
	timeline._gui_input(click)
	check(preview.player.elapsed == before_pick and preview.is_playing() and editor.selected == id, "anchor selection preserves clock")
	click.position.y = 5
	timeline._gui_input(click)
	click.pressed = false
	timeline._gui_input(click)
	check(preview.player.source_frame() == 23 and editor.selected == id, "timeline selects source key")
	preview.set_animation("storm_eye", "e")
	lab._update_frame_controls()
	editor.select_anchor(id)
	check(preview.player.get_anchor(id) == null, "east initially empty")
	lab.get_node("%AnchorX").value = 41
	var renamed := StringName(str(id) + "_new")
	lab.get_node("%AnchorName").text = str(renamed)
	lab.get_node("%RenameAnchor").pressed.emit()
	var action := preview.config.get_animation("storm_eye")
	check(action.get_anchor_keys(renamed, "s").size() == 2 and action.get_anchor_keys(renamed, "e").size() == 1,
		"rename applies across directions")
	check(preview.player.get_anchor(id) == null and preview.player.get_anchor(renamed).position.x == 41, "rename refresh")
	lab.save_button.pressed.emit()
	check(FileAccess.file_exists(path) and not preview.dirty, "save explicitly")
	editor._remove_anchor()
	check(action.get_anchor_keys(renamed, "s").is_empty() and preview.player.get_anchor(renamed) == null,
		"remove all directions")
	lab.discard_button.pressed.emit()
	lab.get_node("%ConfirmLoss").get_ok_button().pressed.emit()
	check(preview.player.get_anchor(renamed).position.x == 41, "restore from disk")
	lab._set_mode(lab.Mode.GAME)
	check(not overlay.visible and not overlay.editable, "game hidden default")
	lab.get_node("%ShowAnchors").button_pressed = true
	check(overlay.visible and not overlay.editable, "game read only")
	lab._set_mode(lab.Mode.COMPARE)
	check(not overlay.editable, "compare read only")
	check(DirAccess.remove_absolute(path) == OK, "temporary config removed")
