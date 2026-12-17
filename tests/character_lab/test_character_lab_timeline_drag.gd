extends "res://tests/support/test_case.gd"

const Lab = preload("res://tools/character_lab/character_lab.gd")
const SHOGAR := "res://assets/characters/shogar"
var lab: Lab
var preview: CharacterPreview
var track
var point: Vector2
var scale_x: float


func _ready() -> void:
	if not ResourceLoader.exists(CharacterFrames.config_path(SHOGAR)):
		print("SKIP Shogar assets unavailable")
		finish()
		return
	lab = preload("res://tools/character_lab/character_lab.tscn").instantiate()
	add_child(lab)
	lab._select_character(lab.character_paths.find(SHOGAR))
	preview = lab.character_preview
	preview.config_path = "user://lab_drag.tres"
	var index := preview.actions.find("storm_eye")
	lab.animation_selector.select(index)
	lab.animation_selector.item_selected.emit(index)
	lab.get_node("%TimelineToggle").button_pressed = true
	track = lab.get_node("%Timeline")
	_setup_tracks()
	lab.get_node("%SnapTime").button_pressed = false
	track._set_zoom(4)
	await frames(4)
	_markers()
	_intervals()
	_segments()
	lab.queue_free()
	await frames(2)
	finish()


func _action() -> AnimationConfig:
	return preview.config.get_animation("storm_eye")


func _setup_tracks() -> void:
	var action := _action()
	for frame in [32, 60]:
		var key := AnimationAnchor.new()
		key.direction = preview.current_direction
		key.frame = frame
		key.position = Vector2(11, -12)
		action.anchors.append(key)
	var event := AnimationEvent.new()
	event.event_name = &"example"
	event.trigger_frame = 45
	action.events.append(event)
	var fx := AnimationEffect.new()
	fx.effect_id = &"blast"
	fx.scene = preload("res://tests/character_lab/effect_sample.tscn")
	fx.start_frame = 103
	fx.use_seconds = true
	fx.finish_independently = true
	fx.duration_seconds = 1.2
	fx.placement = AnimationEffect.Placement.TRAVELING
	action.effects.append(fx)
	var timed := fx.duplicate() as AnimationEffect
	timed.effect_id = &"timed"
	timed.start_frame = 40
	timed.use_seconds = false
	timed.duration_frames = 12
	action.effects.append(timed)
	var group := AnimationCollisionSet.new()
	group.kind = AnimationCollisionSet.Kind.HIT
	var box := AnimationCollision.new()
	box.id = &"impact"
	box.effect_id = fx.effect_id
	box.shape = CircleShape2D.new()
	box.windows.assign([Vector2(0.1, 0.7), Vector2(0.8, 1.1)])
	group.shapes.append(box)
	var melee := AnimationCollision.new()
	melee.id = &"melee"
	melee.shape = RectangleShape2D.new()
	melee.windows.append(Vector2(30, 54))
	group.shapes.append(melee)
	action.collisions.append(group)
	preview.player.update_timeline(action)
	preview.edit_history = CharacterPreview.EditHistory.new(preview.config)
	lab._update_frame_controls()
	preview.seek_time(0.2)


func _press(time: float, y: float, inset := 0.0) -> void:
	lab.get_node("%TimeScroll").scroll_vertical = 0
	lab.get_node("%TimeScroll").scroll_horizontal = 0
	scale_x = track._pixels_per_second()
	point = Vector2(track._x(time) + inset, y)
	_button(true)


func _button(pressed: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	click.position = point
	lab._input(click)
	track._gui_input(click)


func _move(seconds: float) -> void:
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = point + Vector2(seconds * scale_x, 0)
	track._gui_input(motion)


func _drag(time: float, y: float, delta: float, inset := 0.0) -> void:
	_press(time, y, inset)
	_move(delta)
	_button(false)


func _second(frame: int) -> float:
	return preview.player.frame_occurrences(frame)[1]


func _markers() -> void:
	_press(_second(45), 68)
	_move(_second(47) - _second(45))
	_move(_second(49) - _second(45))
	_button(false)
	check(_action().events.size() == 1 and _action().events[0].trigger_frame == 49, "move one source event")
	check(preview.player.current_pass == 2, "keep repeated occurrence")
	lab._step_history(false)
	check(_action().events[0].trigger_frame == 45, "one undo per gesture")
	lab._step_history(true)
	check(_action().events[0].trigger_frame == 49, "redo gesture")
	var y: float = track._anchor_top() + 10
	_drag(_second(32), y, _second(60) - _second(32))
	check(_action().anchors[0].frame == 32, "reject duplicate key")
	_drag(_second(32), y, _second(36) - _second(32))
	check(_action().anchors[0].frame == 36 and _action().anchors[0].position == Vector2(11, -12), "move key with pose")
	check(lab.get_node("%AnchorEditor").selected_key == 36, "key selected in inspector")
	lab._on_next_frame_pressed()
	check(lab.get_node("%AnchorEditor").selected_key == 0, "step returns to live pose")
	var time := preview.player.elapsed
	_press(_second(36), y)
	_move(_second(40) - _second(36))
	check(_action().anchors[0].frame == 40, "live key")
	var cancel := InputEventKey.new()
	cancel.pressed = true
	cancel.keycode = KEY_ESCAPE
	lab._input(cancel)
	_button(false)
	check(_action().anchors[0].frame == 36 and is_equal_approx(time, preview.player.elapsed), "cancel edit and seek")


func _intervals() -> void:
	var y: float = track._effect_top() + 10
	var start := preview.player.frame_time(103)
	_drag(start + 1.2, y, 0.4, -1)
	check(is_equal_approx(_action().effects[0].duration_seconds, 1.6), "extend past body")
	var shift := preview.player.frame_time(104) - start
	_drag(start + 0.15, y, shift)
	var fx := _action().effects[0]
	check(fx.start_frame == 104 and fx.placement == AnimationEffect.Placement.TRAVELING, "move traveling effect")
	start = preview.player.frame_time(104)
	y = track._collision_top() + 10
	var box := _action().collisions[0].shapes[0]
	_drag(start + 0.35, y, 0.05)
	check(box.windows[0].is_equal_approx(Vector2(0.15, 0.75)), "move window relative to launch")
	_drag(start + 0.8, y, 0.05, 1)
	_drag(start + 1.1, y, 0.1, -1)
	check(box.windows[1].is_equal_approx(Vector2(0.85, 1.2)), "resize second window")
	check(box.effect_id == fx.effect_id and is_equal_approx(fx.duration_seconds, 1.6), "keep binding and lifetime")


func _segments() -> void:
	var y: float = track._effect_top() + track.KEY_ROW + 10
	_drag(_second(52), y, _second(55) - _second(52), -1)
	check(_action().effects[1].duration_frames == 15, "resize in accelerated frame units")
	y = track._collision_top() + track.KEY_ROW + 10
	_drag(_second(35), y, _second(34) - _second(30))
	var melee := _action().collisions[0].shapes[1]
	check(melee.windows[0] == Vector2(34, 58), "move source window across all passes")
	_drag(_second(58), y, _second(62) - _second(58), -1)
	check(melee.windows[0] == Vector2(34, 62), "resize exclusive source end")
	check(preview.event_count == 0, "manual edits do not dispatch events")
	track._select(_action().segments[1])
	lab.get_node("%StartFrame").value = 30
	lab.get_node("%EndFrame").value = 90
	var player := preview.player
	var original := _action().segments[1]
	_drag(player.frame_time(30) + 0.3, 36, 5 / player.fps)
	var segment := _action().segments[1]
	check(segment.start_frame == 35 and segment.end_frame == 95, "translate accelerated segment")
	_drag(player.frame_time(35), 36, -1, 1)
	_drag(player.frame_time(96), 36, 1, -1)
	segment = _action().segments[1]
	check(segment.start_frame == 23 and segment.end_frame == 102, "stop at neighbors")
	check(segment.repeat_count == original.repeat_count and segment.end_speed == original.end_speed, "keep speed and repeats")
	track.editable = false
	_drag(_second(49), 68, 0.1)
	check(_action().events[0].trigger_frame == 49, "read-only timeline")
