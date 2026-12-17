extends "res://tests/support/test_case.gd"

const Policy = AnimationEvent.RepeatPolicy
const SAMPLE := "res://tests/character_lab/effect_sample.tscn"
const SHOGAR := "res://assets/characters/shogar"
const Lab = preload("res://tools/character_lab/character_lab.gd")


func _ready() -> void:
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = SpriteFrames.new()
	for i in 105:
		sprite.sprite_frames.add_frame(&"default", GradientTexture2D.new())
	var player := CharacterAnimationPlayer.new(sprite)
	test_windows(player)
	await test_instances(player)
	await test_sampling(player)
	if FileAccess.file_exists(SHOGAR + "/config/shogar_animations.tres"):
		await test_lab()
	sprite.free()
	finish()


func make_fx(start: int, length: int) -> AnimationEffect:
	var fx := AnimationEffect.new()
	fx.scene = load(SAMPLE)
	fx.effect_id = "fx_%d" % start
	fx.start_frame = start
	fx.duration_frames = length
	return fx


func test_windows(player: CharacterAnimationPlayer) -> void:
	var config := AnimationConfig.new()
	config.base_fps = 10
	var segment := AnimationSegment.new()
	segment.start_frame = 3
	segment.end_frame = 6
	segment.repeat_count = 3
	segment.start_speed = 2
	segment.end_speed = 2
	config.segments.append(segment)
	var fx := make_fx(3, 2)
	player.start(&"default", config)
	check(not player.effect_window(fx).active, "before start")
	player.advance(0.2)
	check(player.effect_window(fx).active, "start included")
	check(is_equal_approx(player.effect_window(fx).duration, 0.1), "speed changes frame duration")
	var wrapped := make_fx(6, 2)
	var ranges: Array = player.effect_window(wrapped, true).ranges
	check(ranges.size() == 2 and ranges[0].is_equal_approx(Vector2(5, 6)) and ranges[1].is_equal_approx(Vector2(2, 3)), "track wraps over repeated frames")
	player.advance(0.1)
	check(not player.effect_window(fx).active, "end excluded")
	fx.use_seconds = true
	fx.duration_seconds = 0.15
	check(player.effect_window(fx).active, "seconds independent of segment rate")
	player.advance(0.11)
	check(player.effect_window(fx).passage == 2, "restart in second pass")
	for policy in [Policy.FIRST_PASS_ONLY, Policy.LAST_PASS_ONLY, Policy.ONCE_PER_CYCLE, Policy.ONCE_PER_PLAYBACK]:
		fx.repeat_policy = policy
		check(not player.effect_window(fx).active, "skip middle pass %d" % policy)
	fx.repeat_policy = Policy.LAST_PASS_ONLY
	player.advance(0.2)
	check(player.effect_window(fx).active, "last only")
	player.advance(player.cycle_duration() - player.elapsed + 0.21)
	fx.repeat_policy = Policy.ONCE_PER_PLAYBACK
	check(not player.effect_window(fx).active, "no duplicate on loop")
	fx.repeat_policy = Policy.ONCE_PER_CYCLE
	check(player.effect_window(fx).active, "cycle reset")
	player.seek(7)
	check(not player.effect_window(fx).active, "seek past repeated segment")
	player.set_configured(false)
	player.seek(3)
	fx.use_seconds = false
	check(is_equal_approx(player.effect_window(fx).duration, 0.2), "original mode")
	player.set_configured(true)
	segment.repeat_by_duration = true
	segment.repeat_seconds = 0.55
	segment.continuous_acceleration = true
	segment.interpolation = AnimationSegment.SpeedInterpolation.LINEAR
	segment.end_speed = 4
	player.start(&"default", config)
	player.advance(0.74)
	fx.repeat_policy = Policy.EVERY_PASS
	fx.duration_frames = 4
	check(player.current_pass > 1 and player.effect_window(fx).passage == player.current_pass, "duration repeats and ramp")


func test_instances(player: CharacterAnimationPlayer) -> void:
	var config := AnimationConfig.new()
	config.base_fps = 10
	config.loop = false
	var fx := make_fx(1, 6)
	fx.anchor_name = &"hand"
	fx.offset = Vector2(3, 0)
	fx.scale = Vector2(2, 3)
	fx.z_index = 2
	var other := make_fx(2, 5)
	config.effects.assign([fx, other])
	for i in [1, 5]:
		var key := AnimationAnchor.new()
		key.anchor_name = &"hand"
		key.direction = "s"
		key.frame = i
		key.position = Vector2(i, 0)
		key.rotation_degrees = 90
		key.z_index = 1
		config.anchors.append(key)
	var a := CharacterEffectPlayer.new()
	var b := CharacterEffectPlayer.new()
	player.start(&"default", config)
	player.seek(3)
	a.sync(self, player, config)
	b.sync(self, player, config)
	check(a.instances.size() == 2, "concurrent effects")
	var item = a.instances[fx]
	check(item.root.position.is_equal_approx(Vector2(3, 3)), "interpolated anchor and local offset")
	check(item.root.z_index == 3 and item.root.scale.is_equal_approx(fx.scale), "scale and layer")
	check(item.visual != b.instances[fx].visual, "independent instances")
	check(item.materials[0] != b.instances[fx].materials[0], "isolated shader")
	check(is_equal_approx(item.materials[0].get_shader_parameter("effect_time"), 0.2), "shader seek")
	check(item.particles[0].speed_scale == 0, "paused")
	player.play()
	player.set_speed(2)
	player.advance(0.05)
	a.sync(self, player, config)
	check(item.particles[0].speed_scale == 2, "resume at global speed")
	check(item == a.instances[fx], "no duplicate")
	player.seek(1)
	a.sync(self, player, config)
	check(a.instances.size() == 1 and item.last_age == 0, "rewind")
	b.clear()
	a.clear()
	fx.follow = false
	player.seek(4)
	a.sync(self, player, config)
	check(a.instances[fx].root.position.is_equal_approx(Vector2(1, 3)), "fixed initial pose")
	player.start(&"default", config, "n")
	a.sync(self, player, config)
	check(a.instances.is_empty(), "missing direction suspends")
	player.start(&"default", config)
	player.advance(20)
	a.sync(self, player, config)
	check(a.instances.is_empty(), "end cleanup")
	await frames(2)
	check(not is_instance_valid(item.root), "released root")
	player.set_speed(1)


func test_sampling(player: CharacterAnimationPlayer) -> void:
	var config := AnimationConfig.new()
	config.base_fps = 10
	var fx := make_fx(1, 10)
	var root := Node2D.new()
	var sprite := AnimatedSprite2D.new()
	sprite.name = "Sprite"
	sprite.sprite_frames = SpriteFrames.new()
	sprite.sprite_frames.set_animation_speed("default", 10)
	sprite.sprite_frames.add_frame("default", GradientTexture2D.new(), 2)
	sprite.sprite_frames.add_frame("default", GradientTexture2D.new())
	root.add_child(sprite)
	sprite.owner = root
	var animator := AnimationPlayer.new()
	var library := AnimationLibrary.new()
	var clip := Animation.new()
	var track := clip.add_track(Animation.TYPE_VALUE)
	clip.track_set_path(track, NodePath(".:position"))
	clip.track_insert_key(track, 0, Vector2.ZERO)
	clip.track_insert_key(track, 1, Vector2(100, 0))
	library.add_animation("move", clip)
	animator.add_animation_library("", library)
	animator.autoplay = "move"
	root.add_child(animator)
	animator.owner = root
	fx.scene = PackedScene.new()
	fx.scene.pack(root)
	root.free()
	config.effects.append(fx)
	player.start(&"default", config)
	var runtime := CharacterEffectPlayer.new()
	player.seek(3)
	runtime.sync(self, player, config)
	var item = runtime.instances[fx]
	check(item.visual.get_node("Sprite").frame == 1, "weighted sprite frames")
	check(is_equal_approx(item.visual.position.x, 20.0), "AnimationPlayer seek")
	player.seek(2)
	runtime.sync(self, player, config)
	check(item.visual.get_node("Sprite").frame == 0 and is_equal_approx(item.visual.position.x, 10.0), "backward seek")
	runtime.visible = false
	runtime.sync(self, player, config)
	check(runtime.instances.is_empty(), "global hide")
	var area := Area2D.new()
	check(not CharacterEffectPlayer.is_visual(area), "reject collision scenes")
	area.free()
	await frames(2)


func test_lab() -> void:
	var lab := preload("res://tools/character_lab/character_lab.tscn").instantiate() as Lab
	add_child(lab)
	lab._select_character(lab.character_paths.find(SHOGAR))
	var preview := lab.character_preview
	var index := preview.actions.find("storm_eye")
	lab.animation_selector.select(index)
	lab.animation_selector.item_selected.emit(index)
	var path := "user://fx_%d.tres" % Time.get_ticks_usec()
	preview.config_path = path
	var editor = lab.get_node("%EffectEditor")
	var timeline = lab.get_node("%Timeline")
	lab.get_node("%TimelineToggle").button_pressed = true
	var action := preview.config.get_animation("storm_eye")
	var initial := action.effects.size()
	var player := preview.player
	player.seek(23)
	editor._adding = true
	editor._choose(SAMPLE)
	lab.get_node("%FxDuration").value = 80
	lab.get_node("%FxY").value = -40
	await frames(3)
	var fx := action.effects[initial]
	check(preview.dirty and fx.start_frame == 23 and fx.offset.y == -40, "create and edit")
	check(preview.effects.instances.has(fx), "paused visual")
	check(timeline.selected_effect == initial, "timeline selection")
	lab.get_node("%FxVisible").button_pressed = false
	await frames(2)
	check(not preview.effects.instances.has(fx) and fx.enabled, "session visibility")
	lab.get_node("%FxVisible").button_pressed = true
	var duration: float = player.effect_window(fx).duration
	player.play()
	player.advance(duration * 2 + 0.001)
	player.pause()
	check(player.effect_window(fx).passage == 3, "storm_eye accelerated traversal")
	player.seek(103)
	check(not player.effect_window(fx).active, "storm_eye frame 103")
	editor._choose(SAMPLE)
	lab.get_node("%FxDuration").value = 3
	check(player.effect_window(action.effects.back()).active, "final burst")
	lab.get_node("%NewAnchorName").text = "test_hand"
	lab.get_node("%NewAnchor").pressed.emit()
	editor.select_effect(initial)
	var anchor := lab.get_node("%FxAnchor") as OptionButton
	anchor.select(anchor.item_count - 1)
	anchor.item_selected.emit(anchor.selected)
	lab.get_node("%AnchorEditor").select_anchor(&"test_hand")
	lab.get_node("%AnchorName").text = "test_hand_renamed"
	lab.get_node("%RenameAnchor").pressed.emit()
	check(action.effects[initial].anchor_name == &"test_hand_renamed", "rename linked anchor")
	await frames(2)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(timeline._gutter + 2, timeline._effect_top() + (initial + 1.5) * timeline.KEY_ROW)
	player.play()
	var before_pick: float = player.elapsed
	timeline._gui_input(click)
	check(player.playback_rate() > 0 and player.elapsed == before_pick, "effect selection preserves playback")
	player.pause()
	check(editor.selected == initial + 1, "track selects effect")
	lab.get_node("%FxName").text = str(action.effects[initial].effect_id)
	editor._edit()
	lab.save_button.pressed.emit()
	check(not FileAccess.file_exists(path), "reject duplicate id")
	editor.select_effect(initial + 1)
	lab.save_button.pressed.emit()
	var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as CharacterAnimationConfig
	check(saved.get_animation("storm_eye").effects[initial].scene.resource_path == SAMPLE, "saved scene reference")
	lab.get_node("%DeleteEffect").pressed.emit()
	check(action.effects.size() == initial + 1, "delete")
	lab._discard()
	check(preview.config.get_animation("storm_eye").effects.size() == initial + 2, "restore")
	check(preview.event_count == 0, "no synthetic events")
	check(load(SHOGAR + "/config/shogar_animations.tres").get_animation("storm_eye").effects.size() == initial, "unchanged source")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	lab.queue_free()
	await frames(2)
