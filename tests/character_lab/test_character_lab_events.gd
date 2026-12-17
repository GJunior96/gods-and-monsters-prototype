extends "res://tests/support/test_case.gd"

const Lab = preload("res://tools/character_lab/character_lab.gd")
const SHOGAR := "res://assets/characters/shogar/config/shogar_animations.tres"
const Policy = AnimationEvent.RepeatPolicy

var fired: Array[Dictionary] = []


func _ready() -> void:
	var sprite := AnimatedSprite2D.new()
	var frameset := SpriteFrames.new()
	for i in 105:
		frameset.add_frame(&"default", GradientTexture2D.new())
	sprite.sprite_frames = frameset
	var player := CharacterAnimationPlayer.new(sprite)
	player.event_triggered.connect(fired.append)
	test_linear(player)
	test_repeats(player)
	test_loops(player, frameset)
	if FileAccess.file_exists(SHOGAR):
		var data := load(SHOGAR) as CharacterAnimationConfig
		test_storm(player, data.get_animation(&"storm_eye"))
		if DirAccess.dir_exists_absolute("res://assets/characters/shogar/storm_eye"):
			await test_editor()
	else:
		print("SKIP Shogar: configuração local ausente")
	sprite.free()
	finish()


func make_event(id: StringName, frame: int, policy := Policy.EVERY_PASS) -> AnimationEvent:
	var event := AnimationEvent.new()
	event.event_name = id
	event.event_type = AnimationEvent.EventType.GAMEPLAY_SIGNAL
	event.signal_name = id
	event.trigger_frame = frame
	event.repeat_policy = policy
	return event


func names() -> Array:
	return fired.map(func(item: Dictionary): return String(item.event_name))


func test_linear(player: CharacterAnimationPlayer) -> void:
	var config := AnimationConfig.new()
	config.base_fps = 10
	config.loop = false
	var off := make_event(&"off", 2)
	off.enabled = false
	var first := make_event(&"first", 1)
	first.parameters = {"a": [1]}
	config.events.assign([make_event(&"z", 5), first, off, make_event(&"a", 5),
		make_event(&"end", 105), make_event(&"out", 106), make_event(&"gap", 3)])
	player.start(&"default", config, "nw")
	player.advance(0)
	check(fired.is_empty(), "no emission before first positive advance")
	player.advance(0.2)
	check(names() == ["first", "gap"], "start and inclusive arrival")
	check(fired[0].direction == "nw" and fired[0].time == 0 and fired[0].frame == 1, "context")
	fired[0].parameters.a[0] = 99
	check(first.parameters.a[0] == 1, "parameter copy")
	player.pause()
	player.advance(9)
	player.play()
	player.advance(0.2)
	check(names() == ["first", "gap", "z", "a"], "resume and same-frame order")
	player.advance(50)
	check(names() == ["first", "gap", "z", "a", "end"], "finish without duplicates")
	player.play()
	player.advance(0.01)
	check(names().back() == "first" and fired.size() == 6, "explicit replay resets state")
	fired.clear()
	player.start(&"default", config)
	player.seek(3)
	player.seek(5)
	player.set_configured(false)
	player.set_configured(true)
	player.update_timeline(config)
	player.play()
	player.advance(0.01)
	check(fired.is_empty(), "seek, edit and mode switch are silent")
	player.advance(20)
	check(names() == ["end"], "resume after seek only crosses future triggers")
	fired.clear()
	player.seek(1)
	player.play()
	player.advance(0.2)
	check(names() == ["gap"], "rewind itself is silent, next natural crossing fires")


func test_repeats(player: CharacterAnimationPlayer) -> void:
	var config := AnimationConfig.new()
	config.base_fps = 10
	config.loop = false
	var segment := AnimationSegment.new()
	segment.start_frame = 11
	segment.end_frame = 20
	segment.end_speed = 3
	segment.interpolation = AnimationSegment.SpeedInterpolation.LINEAR
	segment.repeat_by_duration = true
	segment.repeat_seconds = 1.25
	config.segments.append(segment)
	config.events.assign([make_event(&"before", 10), make_event(&"enter", 11),
		make_event(&"last", 20, Policy.LAST_PASS_ONLY), make_event(&"after", 21)])
	for continuous in [true, false]:
		segment.continuous_acceleration = continuous
		fired.clear()
		player.start(&"default", config)
		player.set_speed(6)
		player.advance(5)
		check(names() == ["before", "enter", "enter", "enter", "last", "after"], "duration and gaps")
		check(fired[4].passage == 3 and fired[4].pass_count == 3, "final partial deadline")
		check(fired[4].time < fired[5].time, "ordered final trigger")
	player.set_speed(1)
	player.set_configured(false)
	player.start(&"default", config)
	fired.clear()
	player.advance(20)
	check(names() == ["before", "enter", "last", "after"], "original has one pass")
	player.set_configured(true)


func test_loops(player: CharacterAnimationPlayer, frameset: SpriteFrames) -> void:
	var config := AnimationConfig.new()
	config.events.assign([make_event(&"frame1", 1), make_event(&"cycle", 2, Policy.ONCE_PER_CYCLE),
		make_event(&"playback", 2, Policy.ONCE_PER_PLAYBACK), make_event(&"last", 105)])
	fired.clear()
	player.start(&"default", config)
	player.advance(player.cycle_duration() * 2)
	check(names() == ["frame1", "cycle", "playback", "last", "frame1", "cycle", "last", "frame1"],
		"exact boundary across two full cycles")
	player.advance(0.001)
	check(fired.size() == 8 and player.cycle == 3, "no duplicate on wrap")
	player.switch_direction(&"default", "e", config)
	check(player.cycle == 3 and fired.size() == 8, "rotation preserves cycle without emission")
	player.seek(1)
	player.play()
	player.advance(0.05)
	player.seek(1)
	player.play()
	player.advance(0.05)
	check(fired.size() == 9 and fired.back().cycle == 3, "seek preserves once policies")
	check(fired.back().direction == "e", "future events reflect new facing")
	var other := AnimatedSprite2D.new()
	other.sprite_frames = frameset
	var independent := CharacterAnimationPlayer.new(other)
	independent.event_triggered.connect(fired.append)
	independent.start(&"default", config)
	fired.clear()
	independent.advance(0.05)
	check(names() == ["frame1", "cycle", "playback"], "isolated players sharing config")
	other.free()


func test_storm(player: CharacterAnimationPlayer, source: AnimationConfig) -> void:
	var config := source.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL) as AnimationConfig
	config.events.clear()
	for frame in [1, 22, 23, 45, 102, 103, 105]:
		config.events.append(make_event(StringName("f%d" % frame), frame))
	config.events.append(make_event(&"first", 45, Policy.FIRST_PASS_ONLY))
	config.events.append(make_event(&"last", 45, Policy.LAST_PASS_ONLY))
	config.events.append(make_event(&"cycle", 45, Policy.ONCE_PER_CYCLE))
	config.events.append(make_event(&"playback", 45, Policy.ONCE_PER_PLAYBACK))
	var expected := ["f1", "f22", "f23", "f45", "first", "cycle", "playback", "f102",
		"f23", "f45", "f102", "f23", "f45", "last", "f102", "f103", "f105"]
	for hz in [10, 30, 60, 120]:
		fired.clear()
		player.start(&"default", config)
		for tick in hz * 5:
			player.advance(1.0 / hz)
		check(names() == expected, "storm_eye ordering at %d Hz" % hz)
		check(fired[4].passage == 1 and fired[13].passage == 3, "pass policies")
		check(is_equal_approx(fired[2].time, 22.0 / 24) and fired[2].segment == 2, "segment boundary")
		check(is_equal_approx(fired[9].time - fired[3].time, 1.25), "trigger time independent of delta")
	fired.clear()
	player.start(&"default", config)
	player.set_loop(true)
	player.advance(player.cycle_duration() * 2 - 0.001)
	var second := expected.duplicate()
	second.erase("playback")
	check(names() == expected + second, "storm_eye two cycles in one update")
	config.events.clear()
	for frame in range(1, 106):
		config.events.append(make_event(StringName("frame_%d" % frame), frame))
	var middle := range(23, 103)
	var sequence := range(1, 23) + middle + middle + middle + range(103, 106)
	for continuous in [false, true]:
		config.segments[1].continuous_acceleration = continuous
		player.start(&"default", config)
		player.set_speed(6)
		fired.clear()
		for i in 15:
			player.advance(0.1)
		check(fired.map(func(item: Dictionary): return item.frame) == sequence, "all 265 at 6x, 10 Hz")
		var previous := -1.0
		var ordered := true
		for context in fired:
			ordered = ordered and context.time > previous
			previous = context.time
		check(ordered, "strictly increasing crossing times")


func test_editor() -> void:
	var lab := preload("res://tools/character_lab/character_lab.tscn").instantiate() as Lab
	add_child(lab)
	lab._select_character(lab.character_paths.find("res://assets/characters/shogar"))
	var preview := lab.character_preview
	var index := preview.actions.find("storm_eye")
	lab.animation_selector.select(index)
	lab.animation_selector.item_selected.emit(index)
	var path := "user://events_%d.tres" % Time.get_ticks_usec()
	preview.config_path = path
	lab.get_node("%TimelineToggle").button_pressed = true
	var editor = lab.get_node("%EventEditor")
	var timeline = lab.get_node("%Timeline")
	preview.player.seek(45)
	var initial := preview.config.get_animation("storm_eye").events.size()
	lab.get_node("%NewEvent").pressed.emit()
	lab.get_node("%EventName").text = "pulse_test"
	lab.get_node("%EventParameters").text = '{"value":42}'
	editor._edit()
	lab.get_node("%NewEvent").pressed.emit()
	lab.get_node("%EventName").text = "pulse_test"
	editor._edit()
	check(not lab.get_node("%EventWarning").text.is_empty(), "duplicate identifier rejected")
	lab.save_button.pressed.emit()
	check(not FileAccess.file_exists(path), "invalid draft blocks save")
	lab.get_node("%EventName").text = "pulse_second"
	lab.get_node("%EventParameters").text = "[1]"
	editor._edit()
	check(not lab.get_node("%EventWarning").text.is_empty(), "parameters require object")
	lab.get_node("%EventParameters").text = "{}"
	editor._edit()
	await frames(4)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(timeline._x(preview.player.frame_time(45)),
		timeline.TRACK_TOP + 12)
	check(timeline._get_tooltip(click.position).contains("pulse_second"), "shared marker tooltip")
	preview.seek_time(0.35)
	preview.play()
	timeline._gui_input(click)
	check(preview.is_playing() and is_equal_approx(preview.player.elapsed, 0.35), "marker preserves time and playback")
	check(editor.selected == initial and preview.event_count == 0, "silent marker selection")
	timeline._gui_input(click)
	check(editor.selected == initial + 1, "cycle through shared frame")
	lab.get_node("%DeleteEvent").pressed.emit()
	check(preview.config.get_animation("storm_eye").events.size() == initial + 1, "remove event")
	lab.save_button.pressed.emit()
	check(not preview.dirty and FileAccess.file_exists(path), "save copy")
	lab.get_node("%NewEvent").pressed.emit()
	lab.discard_button.pressed.emit()
	lab.get_node("%ConfirmLoss").get_ok_button().pressed.emit()
	var action := preview.config.get_animation("storm_eye")
	check(action.events.size() == initial + 1 and action.events.back().parameters.value == 42, "discard and reload")
	check(action.segments.size() == 3, "segments preserved")
	preview.player.advance(5)
	check(preview.event_count == 3, "three firings recorded")
	lab.get_node("%EventLogToggle").button_pressed = true
	await frames(3)
	check(lab.get_node("%History").item_count == 3, "history visible")
	lab._set_mode(lab.Mode.COMPARE)
	lab._add_slot()
	check(lab.character_preview.event_count == 0, "slot isolation")
	lab._select_slot(0)
	preview.player.play()
	preview.player.set_loop(true)
	preview.player.advance(200)
	check(preview.event_count > 100 and preview.event_history.size() == 100, "bounded history")
	lab.get_node("%ClearLog").pressed.emit()
	check(preview.event_count == 0 and preview.event_history.is_empty(), "clear history")
	lab._set_mode(lab.Mode.GAME)
	check(not editor.visible and not lab.get_node("%EventInspector").visible, "game preview read only")
	check(DirAccess.remove_absolute(path) == OK, "temporary file removed")
