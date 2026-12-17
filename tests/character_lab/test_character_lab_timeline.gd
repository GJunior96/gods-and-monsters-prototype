extends "res://tests/support/test_case.gd"

const Lab = preload("res://tools/character_lab/character_lab.gd")
const SHOGAR := "res://assets/characters/shogar/config/shogar_animations.tres"


func _ready() -> void:
	var sprite := AnimatedSprite2D.new()
	var frameset := SpriteFrames.new()
	for i in 105:
		frameset.add_frame(&"default", GradientTexture2D.new())
	sprite.sprite_frames = frameset
	var player := CharacterAnimationPlayer.new(sprite)
	test_curves(player)
	test_duration(player)
	if FileAccess.file_exists(SHOGAR):
		var data := load(SHOGAR) as CharacterAnimationConfig
		test_storm(player, data.get_animation(&"storm_eye"))
		if DirAccess.dir_exists_absolute("res://assets/characters/shogar/storm_eye"):
			await test_editor()
	else:
		print("SKIP Shogar: configuração local ausente")
	sprite.free()
	finish()


func test_curves(player: CharacterAnimationPlayer) -> void:
	var config := AnimationConfig.new()
	config.loop = false
	config.base_fps = 10
	var part := AnimationSegment.new()
	part.start_frame = 11
	part.end_frame = 20
	part.start_speed = 1
	part.end_speed = 3
	part.repeat_count = 2
	config.segments.append(part)
	for curve in AnimationSegment.SpeedInterpolation.values():
		part.interpolation = curve
		player.start(&"default", config)
		check(player.source_frame() == 1 and player.active_segment == null, "leading gap")
		player.advance(1.0)
		check(player.source_frame() == 11 and player.active_segment == part, "gap to segment")
		player.advance(player.segment_duration(part) * 0.5)
		check(player.source_frame() == 11 and player.current_pass == 2, "pass boundary")
		player.seek(17)
		check(player.current_pass == 2 and player.source_frame() == 17, "inverse curve")
		player.seek(21)
		check(player.active_segment == null and player.source_frame() == 21, "trailing gap")
		player.seek(11)
		check(player.current_pass == 1, "seek into segment starts first pass")
	part.interpolation = AnimationSegment.SpeedInterpolation.LINEAR
	for continuous in [false, true]:
		part.continuous_acceleration = continuous
		player.start(&"default", config)
		player.advance(1.5)
		check(player.source_frame() == (18 if continuous else 11), "continuous versus restarted ramp")
		check(player.current_pass == (1 if continuous else 2), "pass differs with ramp")
		var times := player.frame_occurrences(14)
		check(times.size() == 2 and player.frame_at_time(times[1]) == 14, "source mapping on second pass")
		check(player.frame_occurrences(14, AnimationEvent.RepeatPolicy.LAST_PASS_ONLY)[0] == times[1],
				"last-pass marker")
		check(is_equal_approx(player.nearest_frame_time(times[1] - 0.001), times[1]), "snap across frame boundary")
		check(player.elapsed == 1.5 and player.playback_rate() > 0, "queries preserve clock")
		player.set_configured(false)
		check(player.frame_occurrences(14).size() == 1 and player.frame_at_time(1.31) == 14, "original projection")
		player.set_configured(true)
	part.end_frame = 106
	player.start(&"default", config)
	check(not player.timeline_error.is_empty() and player.cycle_duration() == 10.5, "invalid range fallback")
	part.end_frame = 20
	config.segments.append(part)
	player.start(&"default", config)
	check(not player.timeline_error.is_empty(), "overlap rejected")


func test_duration(player: CharacterAnimationPlayer) -> void:
	var config := AnimationConfig.new()
	config.base_fps = 10
	var part := AnimationSegment.new()
	part.end_frame = 10
	part.repeat_by_duration = true
	config.segments.append(part)
	for deadline in [0.1, 1.0, 1.01, 2.0, 2.5]:
		part.repeat_seconds = deadline
		player.start(&"default", config)
		check(player.pass_count == ceili(deadline), "finish current pass only")
		check(player.segment_duration(part) == ceilf(deadline), "whole passes")
	part.continuous_acceleration = true
	part.end_speed = 3
	part.interpolation = AnimationSegment.SpeedInterpolation.LINEAR
	part.repeat_seconds = 1.25
	player.start(&"default", config)
	check(player.pass_count == 3 and is_equal_approx(player.segment_duration(part), 1.25 + 0.5 / 3),
		"duration tail at final speed")
	player.advance(1.3)
	check(player.current_pass == 3 and player.instant_speed == 3, "end speed maintained")
	player.advance(player.cycle_duration() * 4)
	check(is_equal_approx(player.elapsed, 1.3) and player.current_pass == 3, "large looping delta")
	player.pause()
	player.advance(8)
	check(is_equal_approx(player.elapsed, 1.3), "paused time")


func test_storm(player: CharacterAnimationPlayer, config: AnimationConfig) -> void:
	player.start(&"default", config)
	var visited: Array[int] = []
	for tick in 1200:
		var frame := player.source_frame()
		if visited.is_empty() or visited.back() != frame:
			visited.append(frame)
		player.advance(1.0 / 240)
	var middle := range(23, 103)
	check(visited == range(1, 23) + middle + middle + middle + range(103, 106),
		"265 frame occurrences in source order")
	player.start(&"default", config)
	check(player.original_duration == 4.375, "105 original frames")
	check(is_equal_approx(player.effective_duration, 25.0 / 24 + 3.75), "storm duration")
	player.advance(22.0 / 24)
	for passage in range(1, 4):
		check(player.source_frame() == 23 and player.current_pass == passage, "storm passage start")
		player.advance(1.25)
	check(player.source_frame() == 103 and player.current_pass == 1, "storm exit")
	player.advance(3.0 / 24)
	check(player.source_frame() == 105 and player.elapsed == player.effective_duration, "final frame")
	player.play()
	check(player.source_frame() == 1, "replay")
	for hz in [10, 60, 120]:
		player.start(&"default", config)
		for i in hz * 3:
			player.advance(1.0 / hz)
		# 2/3 da segunda rampa Ease In equivalem a 34,81 frames após o frame 23.
		check(player.source_frame() == 57 and player.current_pass == 2, "stable playback at %d Hz" % hz)
	player.set_configured(false)
	player.seek(23)
	player.play()
	player.advance(1.0)
	check(player.source_frame() == 47 and player.active_segment == null, "original bypass")
	player.set_configured(true)
	check(player.source_frame() == 47 and player.current_pass == 1, "toggle holds source frame")
	player.start(&"default", config)
	player.set_speed(2)
	player.advance(player.effective_duration / 2)
	check(player.source_frame() == 105 and not config.loop, "temporary playback speed")


func test_editor() -> void:
	var lab := preload("res://tools/character_lab/character_lab.tscn").instantiate() as Lab
	add_child(lab)
	lab._select_character(lab.character_paths.find("res://assets/characters/shogar"))
	var preview := lab.character_preview
	var index := preview.actions.find("storm_eye")
	lab.animation_selector.select(index)
	lab.animation_selector.item_selected.emit(index)
	lab.get_node("%TimelineToggle").button_pressed = true
	var timeline = lab.get_node("%Timeline")
	var path := "user://timeline_%d.tres" % Time.get_ticks_usec()
	preview.config_path = path
	await frames(5)
	check(lab.get_node("%PanelContainer").size.y <= get_viewport_rect().size.y, "timeline fits")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var times := preview.player.frame_occurrences(45)
	check(times.size() == 3 and times[0] < times[1] and times[1] < times[2], "three effective occurrences")
	click.position = Vector2(timeline._x(times[0] + 0.002), 8)
	timeline._gui_input(click)
	check(not preview.is_playing() and preview.player.source_frame() == 45, "ruler navigation")
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = Vector2(timeline._x(times[1] + 0.003), 18)
	timeline._gui_input(motion)
	check(preview.player.current_pass == 2 and not preview.is_playing(), "paused while scrubbing")
	check(is_equal_approx(preview.player.elapsed, times[1] + 0.003), "continuous time")
	lab.get_node("%SnapTime").button_pressed = true
	motion.position.x = timeline._x(times[2] + 0.001)
	timeline._gui_input(motion)
	check(is_equal_approx(preview.player.elapsed, times[2]) and preview.player.current_pass == 3, "snap third pass")
	click.pressed = false
	timeline._gui_input(click)
	check(preview.is_playing() and not preview.dirty and preview.event_count == 0, "resume silently")
	preview.pause()
	var width: float = timeline.size.x
	lab.get_node("%TimeIn").pressed.emit()
	await frames(4)
	check(timeline.size.x > width and lab.get_node("%TimeScroll").scroll_horizontal > 0, "zoom around playhead")
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	wheel.shift_pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	var scroll := lab.get_node("%TimeScroll") as ScrollContainer
	var previous := scroll.scroll_horizontal
	timeline._gui_input(wheel)
	check(scroll.scroll_horizontal < previous and not preview.is_playing(), "horizontal scroll while paused")
	lab.get_node("%FitTime").pressed.emit()
	await frames(4)
	check(timeline.size.x == width and lab.get_node("%TimeScroll").scroll_horizontal == 0, "fit composition")
	click.pressed = true
	click.position.y = 36
	timeline._gui_input(click)
	check(timeline.selected.start_frame == 23, "select segment")
	lab.get_node("%StartFrame").value = 22
	check(timeline.selected.start_frame == 23 and not preview.dirty, "overlap blocked")
	lab.get_node("%EndFrame").value = 99
	lab.get_node("%CreateSegment").pressed.emit()
	check(timeline.selected.start_frame == 100 and timeline.selected.end_frame == 102, "create in gap")
	lab.get_node("%RemoveSegment").pressed.emit()
	var action := preview.config.get_animation(&"storm_eye")
	check(action.segments.size() == 3 and preview.dirty, "remove segment")
	timeline._select(action.segments[1])
	for key in ["RepeatMode", "Ramp"]:
		var option := lab.get_node("%" + key) as OptionButton
		option.select(1)
		option.item_selected.emit(1)
	lab.get_node("%Seconds").value = 2.5
	lab.save_button.pressed.emit()
	check(not preview.dirty and FileAccess.file_exists(path), "explicit save")
	lab.get_node("%Seconds").value = 5
	lab.discard_button.pressed.emit()
	lab.get_node("%ConfirmLoss").get_ok_button().pressed.emit()
	var saved := preview.config.get_animation(&"storm_eye").segments[1]
	check(saved.end_frame == 99 and saved.repeat_by_duration and saved.continuous_acceleration
		and saved.repeat_seconds == 2.5, "persist and discard")
	var original := load(SHOGAR) as CharacterAnimationConfig
	check(original.get_animation(&"storm_eye").segments[1].end_frame == 102, "original untouched")
	lab._set_mode(lab.Mode.GAME)
	check(not timeline.editable and not lab.get_node("%CreateSegment").visible, "game read-only")
	lab._set_mode(lab.Mode.COMPARE)
	check(not lab.get_node("%TimelinePanel").visible, "compare hides timeline")
	check(DirAccess.remove_absolute(path) == OK, "temporary config removed")
