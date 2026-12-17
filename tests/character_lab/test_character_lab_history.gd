extends "res://tests/support/test_case.gd"

const Lab = preload("res://tools/character_lab/character_lab.gd")
const SHOGAR := "res://assets/characters/shogar"
const History = preload("res://tools/character_lab/edit_history.gd")

var lab: Lab
var preview: CharacterPreview
var path := "user://lab_history_%d.tres" % Time.get_ticks_usec()


func _ready() -> void:
	_test_versions()
	if not ResourceLoader.exists(CharacterFrames.config_path(SHOGAR)):
		print("SKIP Shogar assets unavailable")
		finish()
		return
	lab = preload("res://tools/character_lab/character_lab.tscn").instantiate()
	add_child(lab)
	lab._select_character(lab.character_paths.find(SHOGAR))
	preview = lab.character_preview
	preview.config_path = path
	await frames(3)
	_test_keys()
	await _test_scrub()
	_test_segments()
	_test_anchors()
	_test_tracks()
	_test_slots()
	lab.queue_free()
	await frames(2)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	finish()


func _test_versions() -> void:
	var config := CharacterAnimationConfig.new()
	var action := AnimationConfig.new()
	config.animations.append(action)
	var fx := AnimationEffect.new()
	fx.scene = preload("res://tests/character_lab/effect_sample.tscn")
	fx.visual_shape = ConeShapeData.new()
	action.effects.append(fx)
	var box := AnimationCollision.new()
	box.shape = fx.visual_shape
	var group := AnimationCollisionSet.new()
	group.shapes.append(box)
	action.collisions.append(group)
	var history := History.new(config)
	box.shape.radius = 72
	history.pending = "Shape"
	history.commit(config)
	history.stack.undo()
	var before := history.working_copy().animations[0]
	check(before.effects[0].visual_shape == before.collisions[0].shapes[0].shape, "shared geometry")
	check(before.effects[0].visual_shape.radius == 50 and before.effects[0].scene == fx.scene, "isolated shape, same scene")
	before.effects[0].visual_shape.radius = 99
	history.stack.redo()
	check(history.working_copy().animations[0].effects[0].visual_shape.radius == 72, "independent redo")
	check(not History.new(config).stack.has_undo(), "new character starts clean")


func _key(code: Key, ctrl := false, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.pressed = true
	get_viewport().push_input(event, true)
	event.pressed = false
	get_viewport().push_input(event, true)


func _test_keys() -> void:
	get_viewport().gui_release_focus()
	_key(KEY_SPACE)
	check(not preview.is_playing(), "space pauses")
	_key(KEY_HOME)
	_key(KEY_RIGHT)
	check(preview.player.source_frame() == 2, "next")
	_key(KEY_LEFT)
	check(preview.player.source_frame() == 1, "previous")
	_key(KEY_END)
	check(preview.player.elapsed == preview.total_duration(), "end")
	_key(KEY_HOME)
	lab.zoom_slider.value = 2
	lab.direction_selector.get_node("E").button_pressed = true
	check(not preview.edit_history.stack.has_undo() and not preview.dirty, "navigation excluded")
	var fps := preview.player.fps
	lab.fps_input.value = fps + 2
	_key(KEY_Z, true)
	check(preview.player.fps == fps and not preview.dirty, "undo fps")
	_key(KEY_Z, true, true)
	check(preview.player.fps == fps + 2 and preview.dirty, "redo fps")
	_key(KEY_S, true)
	check(FileAccess.file_exists(path) and not preview.dirty, "save checkpoint")
	_key(KEY_Z, true)
	check(preview.dirty, "undo past save")
	_key(KEY_Y, true)
	check(not preview.dirty, "redo to save")
	_key(KEY_Z, true)
	lab.loop_checkbox.button_pressed = not lab.loop_checkbox.button_pressed
	check(preview.dirty and not preview.edit_history.stack.has_redo(), "new branch after undo")
	var field := lab.get_node("%NewAnchorName") as LineEdit
	field.grab_focus()
	_key(KEY_SPACE)
	_key(KEY_RIGHT)
	_key(KEY_Z, true)
	check(preview.dirty and not preview.is_playing() and preview.player.source_frame() == 1, "text focus")
	lab.fps_input.get_line_edit().grab_focus()
	_key(KEY_END)
	check(preview.player.elapsed == 0, "numeric focus")
	get_viewport().gui_release_focus()
	lab._discard()
	check(not preview.edit_history.stack.has_undo() and not preview.dirty, "discard clears history")


func _action() -> AnimationConfig:
	return preview.config.get_animation(preview.current_action)


func _test_scrub() -> void:
	lab.get_node("%TimelineToggle").button_pressed = true
	await frames(4)
	var track = lab.get_node("%Timeline")
	preview.seek_time(0.25)
	preview.play()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(track._x(0.6), 8)
	track._gui_input(click)
	check(not preview.is_playing() and is_equal_approx(preview.player.elapsed, 0.6), "scrub started")
	_key(KEY_ESCAPE)
	check(preview.is_playing() and is_equal_approx(preview.player.elapsed, 0.25), "escape restores scrub")
	check(not preview.edit_history.stack.has_undo(), "scrub not recorded")
	preview.seek_time(0)


func _test_segments() -> void:
	var track = lab.get_node("%Timeline")
	track._create()
	check(_action().segments.size() == 1, "segment created")
	lab.get_node("%InitialSpeed").value = 2
	_key(KEY_Z, true)
	check(_action().segments[0].start_speed == 1 and track.selected == _action().segments[0], "segment reselected")
	track._remove()
	_key(KEY_Z, true)
	check(_action().segments.size() == 1 and track._segments[0] == _action().segments[0], "restore removed segment")


func _test_anchors() -> void:
	var editor = lab.get_node("%AnchorEditor")
	lab.get_node("%NewAnchorName").text = "hand"
	editor._create()
	var first := preview.player.get_anchor(&"hand").position
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	lab._input(mouse)
	editor._change(Vector2(4, 2), &"position")
	editor._change(Vector2(8, 7), &"position")
	mouse.pressed = false
	lab._input(mouse)
	_key(KEY_Z, true)
	check(preview.player.get_anchor(&"hand").position == first, "one undo per drag")
	_key(KEY_Y, true)
	check(preview.player.get_anchor(&"hand").position == Vector2(8, 7), "redo final position")
	mouse.pressed = true
	lab._input(mouse)
	editor._change(Vector2(17, 4), &"position")
	_key(KEY_ESCAPE)
	check(preview.player.get_anchor(&"hand").position == Vector2(8, 7), "escape cancels drag")
	_key(KEY_Z, true)
	check(preview.player.get_anchor(&"hand").position == first, "cancel adds no entry")


func _test_tracks() -> void:
	var events = lab.get_node("%EventEditor")
	events._create()
	_key(KEY_Z, true)
	check(_action().events.is_empty() and events.selected == -1, "undo event")
	_key(KEY_Y, true)
	check(_action().events.size() == 1, "redo event")
	events.select_event(0)
	var name_field := lab.get_node("%EventName") as LineEdit
	var original := _action().events[0].event_name
	name_field.grab_focus()
	name_field.text = "pulse"
	events._edit()
	check(_action().events[0].event_name == &"pulse", "live edit")
	_key(KEY_ESCAPE)
	check(_action().events[0].event_name == original and name_field.text == str(original), "cancel text edit")
	name_field.grab_focus()
	for label in ["one", "two"]:
		name_field.text = label
		events._edit()
	name_field.release_focus()
	lab.get_node("%UndoEdit").pressed.emit()
	check(_action().events[0].event_name == original and not lab.get_node("%RedoEdit").disabled, "group text input")
	lab.get_node("%RedoEdit").pressed.emit()
	check(_action().events[0].event_name == &"two", "redo entire text edit")
	var effects = lab.get_node("%EffectEditor")
	effects._adding = true
	effects._choose("res://tests/character_lab/effect_sample.tscn")
	lab.get_node("%FxX").value = 17
	_key(KEY_Z, true)
	check(_action().effects[0].offset.x == 0 and lab.get_node("%FxX").value == 0, "effect inspector undo")
	var boxes = lab.get_node("%CollisionEditor")
	boxes._create()
	boxes.fields.radius.value = 19
	_key(KEY_Z, true)
	check(boxes.selected != null and boxes.selected.shape.radius != 19, "undo collision shape")
	_key(KEY_Y, true)
	check(boxes.selected.shape.radius == 19 and boxes.group().shapes[0] == boxes.selected, "redo collision shape")


func _test_slots() -> void:
	lab._set_mode(lab.Mode.COMPARE)
	lab._add_slot()
	var other := lab.character_preview
	lab.fps_input.value = 14
	preview.seek_time(0.2)
	other.seek_time(0.4)
	var ground := other.config.ground_y
	lab.get_node("%Ground").value = ground + 7
	lab._select_slot(0)
	_key(KEY_Z, true)
	check(preview.config == other.config and other.config.ground_y == ground, "shared undo across slots")
	check(other.player.fps == 14, "keep temporary compare FPS")
	check(is_equal_approx(preview.player.elapsed, 0.2) and is_equal_approx(other.player.elapsed, 0.4), "separate clocks")
	_key(KEY_Y, true)
	check(preview.sprite.position.y == other.sprite.position.y and preview.config.ground_y == ground + 7, "both previews refreshed")
