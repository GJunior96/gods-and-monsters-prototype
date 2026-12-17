extends "res://tests/support/test_case.gd"

const Lab = preload("res://tools/character_lab/character_lab.gd")
const SHOGAR := "res://assets/characters/shogar"
const WIND := "res://assets/effects/wind/wind_blast/wind_blast_v5.tscn"
const SAMPLE := preload("res://tests/character_lab/effect_sample.tscn")
var fired: Array[Dictionary] = []


func _ready() -> void:
	test_legacy()
	await test_passages()
	if FileAccess.file_exists(SHOGAR + "/config/shogar_animations.tres"):
		await test_preview()
	finish()


func test_legacy() -> void:
	var path := "user://old_effect_%d.tres" % Time.get_ticks_usec()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string('[gd_resource type="Resource" format=3]\n[ext_resource type="Script" path="res://scripts/resources/animation/animation_effect.gd" id="1"]\n[resource]\nscript = ExtResource("1")\nfollow = false\npreview_speed = 175.5\npreview_angle_degrees = -30.0\n')
	file.close()
	var old := load(path) as AnimationEffect
	check(old.placement == AnimationEffect.Placement.DETACHED, "legacy follow=false")
	check(old.travel_speed == 175.5 and old.travel_angle_degrees == -30, "legacy travel settings")
	check(ResourceSaver.save(old, path) == OK, "save migrated motion")
	var text := FileAccess.get_file_as_string(path)
	check(text.contains("travel_speed =") and text.contains("travel_angle_degrees =") and not text.contains("preview_"), "single serialized motion")
	check(not old.finish_independently and not old.allow_overlap, "legacy lifetime")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_passages() -> void:
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = SpriteFrames.new()
	for i in 5:
		sprite.sprite_frames.add_frame("default", GradientTexture2D.new())
	var player := CharacterAnimationPlayer.new(sprite)
	var runtime := CharacterEffectPlayer.new()
	var action := AnimationConfig.new()
	action.base_fps = 10
	var segment := AnimationSegment.new()
	segment.start_frame = 2
	segment.end_frame = 4
	segment.repeat_count = 3
	action.segments.append(segment)
	var event := AnimationEvent.new()
	event.event_name = &"end"
	event.trigger_frame = 5
	event.event_type = AnimationEvent.EventType.GAMEPLAY_SIGNAL
	event.signal_name = event.event_name
	action.events.append(event)
	player.event_triggered.connect(fired.append)
	var fx := AnimationEffect.new()
	fx.effect_id = &"wave"
	fx.start_frame = 2
	fx.scene = SAMPLE
	fx.use_seconds = true
	fx.duration_seconds = 1
	action.effects.append(fx)
	player.start("default", action)
	check(is_equal_approx(player.preview_duration(action), 1.1), "default body limit")
	fx.finish_independently = true
	check(is_equal_approx(player.preview_duration(action), 1.7), "last passage extends preview")
	player.advance(0.75, action)
	runtime.sync(self, player, action)
	check(runtime.instances.size() == 1, "replace by default")
	fx.allow_overlap = true
	runtime.sync(self, player, action)
	check(runtime.instances.size() == 3, "three live passages after large step")
	var first = runtime.instances[[fx, 1]]
	var last = runtime.instances[[fx, 3]]
	check(first.visual != last.visual and first.materials[0] != last.materials[0], "separate visuals")
	check(is_equal_approx(first.last_age, 0.65) and is_equal_approx(last.last_age, 0.05), "per-occurrence age")
	player.advance(0.45, action)
	runtime.sync(self, player, action)
	check(player.source_frame() == 5 and player.cycle == 1, "body stops before loop")
	check(runtime.instances.size() == 2 and runtime.instances[[fx, 3]] == last, "release only expired")
	check(fired.size() == 1, "last body event once")
	player.advance(0.51, action)
	runtime.sync(self, player, action)
	check(runtime.instances.is_empty() and player.cycle == 2, "loop cleanup")
	check(is_equal_approx(player.elapsed, 0.01) and fired.size() == 1, "loop remainder")
	player.seek_time(0.8, player.preview_duration(action))
	runtime.sync(self, player, action)
	check(runtime.instances.size() == 3 and fired.size() == 1, "silent seek reconstruction")
	player.restart()
	fx.repeat_policy = AnimationEvent.RepeatPolicy.ONCE_PER_PLAYBACK
	fx.duration_seconds = 2.0
	player.advance(3.25, action)
	check(player.cycle == 3 and is_equal_approx(player.elapsed, 0.05), "first cycle longer")
	check(is_equal_approx(player.preview_duration(action), 1.1), "unique effect excluded on next loop")
	fx.use_seconds = false
	check(is_equal_approx(player.preview_duration(action), 1.1), "frame duration stays bounded")
	runtime.clear()
	sprite.free()
	await frames(2)


func test_preview() -> void:
	var lab := preload("res://tools/character_lab/character_lab.tscn").instantiate() as Lab
	add_child(lab)
	lab._select_character(lab.character_paths.find(SHOGAR))
	var preview := lab.character_preview
	var index := preview.actions.find("storm_eye")
	lab.animation_selector.select(index)
	lab.animation_selector.item_selected.emit(index)
	var path := "user://extended_%d.tres" % Time.get_ticks_usec()
	preview.config_path = path
	var player := preview.player
	var editor = lab.get_node("%EffectEditor")
	var timeline = lab.get_node("%Timeline")
	lab.get_node("%TimelineToggle").button_pressed = true
	player.seek(103)
	editor._adding = true
	editor._choose(WIND if ResourceLoader.exists(WIND) else SAMPLE.resource_path)
	for pair in [["FxUnit", 1], ["FxPlacement", 2]]:
		var field := lab.get_node("%" + pair[0]) as OptionButton
		field.select(pair[1])
		field.item_selected.emit(pair[1])
	lab.get_node("%FxIndependent").button_pressed = true
	lab.get_node("%FxOverlap").button_pressed = true
	lab.get_node("%FxTravelSpeed").value = 80
	lab.get_node("%FxTravelAngle").value = 90
	lab.get_node("%FxDuration").value = 2
	var fx := preview.config.get_animation("storm_eye").effects.back() as AnimationEffect
	var body := player.cycle_duration()
	var total := preview.total_duration()
	check(is_equal_approx(total - body, 1.875), "two seconds from frame 103")
	check(fx.placement == AnimationEffect.Placement.TRAVELING and fx.allow_overlap, "inspector modes")
	player.play()
	preview._process(0.5)
	preview.pause()
	var item = preview.effects.instances[[fx, 1]]
	check(is_equal_approx(item.last_age, 0.5) and preview.in_extension(), "natural transition")
	check(preview._idle_sprite.visible and not preview.sprite.visible, "automatic idle")
	check(preview.current_action == "storm_eye" and player.source_frame() == 105, "editing context preserved")
	var origin: Vector2 = item.launch.origin
	check(item.root.global_position.is_equal_approx(origin + Vector2(0, 40)), "visual travel")
	preview._process(1.0)
	check(is_equal_approx(item.last_age, 0.5), "pause freezes preview")
	preview.seek_time(total - 0.25)
	check(item.root.global_position.is_equal_approx(origin + Vector2(0, 140)), "seek absolute position")
	preview.seek_time(body - 0.01)
	check(preview.sprite.visible and not preview._idle_sprite.visible, "seek back to body")
	await frames(3)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(timeline._x((body + total) / 2), 10)
	timeline._gui_input(click)
	check(is_equal_approx(player.elapsed, (body + total) / 2), "timeline extended seek")
	check(preview.event_count == 0, "silent idle and seek")
	click.pressed = false
	timeline._gui_input(click)
	check(not preview.is_playing(), "paused after release")
	lab.frame_slider.value = 44
	check(player.source_frame() == 45 and not preview.in_extension(), "frame slider keeps source coordinates")
	click.position.x = timeline._x(total - 0.5)
	click.pressed = true
	timeline._gui_input(click)
	click.pressed = false
	timeline._gui_input(click)
	check(preview.in_extension() and is_equal_approx(player.elapsed, total - 0.5), "ruler returns to extension")
	lab.direction_selector.get_node("E").button_pressed = true
	check(not preview.is_playing() and preview.in_extension() and is_equal_approx(player.elapsed, total - 0.5),
			"paused extension survives direction change")
	check(preview._idle_sprite.visible and is_equal_approx(preview.effects.instances[[fx, 1]].last_age, 1.5),
			"idle and traveling effect reconstructed at original age")
	preview.play()
	preview._process(2.0)
	check(not preview.is_playing() and preview.effects.instances.is_empty(), "finish at preview end")
	lab.get_node("%RestartPreview").pressed.emit()
	check(player.elapsed == 0 and player.cycle == 1 and preview.sprite.visible, "restart body")
	preview.pause()
	lab.save_button.pressed.emit()
	var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as CharacterAnimationConfig
	var restored := saved.get_animation("storm_eye").effects.back() as AnimationEffect
	check(restored.finish_independently and restored.allow_overlap and restored.preview_speed == 80, "persist independent settings")
	check(restored.placement == AnimationEffect.Placement.TRAVELING and restored.preview_angle_degrees == 90, "persist travel")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	lab.queue_free()
	await frames(2)
