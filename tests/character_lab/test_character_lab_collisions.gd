extends "res://tests/support/test_case.gd"

const Lab = preload("res://tools/character_lab/character_lab.gd")
const SHOGAR := "res://assets/characters/shogar"
const WIND := "res://assets/effects/wind/wind_blast/wind_blast_v5.tscn"
const SAMPLE := preload("res://tests/character_lab/effect_sample.tscn")
const Kind = AnimationCollisionSet.Kind


func _ready() -> void:
	var box := AnimationCollision.new()
	for shape in [CircleShape2D.new(), RectangleShape2D.new(), CapsuleShape2D.new(), ArcShapeData.new(), ConeShapeData.new()]:
		box.shape = shape
		check(not Geometry2D.triangulate_polygon(box.polygon()).is_empty(), shape.get_class())
	box.windows.append(Vector2(2, 3))
	check(box.active_at(2) and not box.active_at(3), "exclusive end")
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
	segment.start_speed = 2
	segment.end_speed = 4
	segment.interpolation = AnimationSegment.SpeedInterpolation.LINEAR
	var group := AnimationCollisionSet.new()
	group.kind = Kind.HIT
	group.shapes.append(box)
	action.collisions.append(group)
	player.start("default", action)
	check(player.hit_intervals(box, action).size() == 3, "three accelerated passes")
	player.advance(player.cycle_duration() - 0.05, action)
	check(player.crossed_hits.has(box) and player.source_frame() == 5, "skipped window")
	player.seek(2)
	check(player.crossed_hits.is_empty(), "seek silent")
	player.set_loop(true)
	player.restart()
	player.play()
	player.advance(player.cycle_duration() + 0.03, action)
	check(player.cycle == 2 and player.crossed_hits.has(box), "loop crosses earlier window")
	player.restart()
	check(player.crossed_hits.is_empty(), "restart clears crossings")
	var fx := AnimationEffect.new()
	fx.effect_id = &"flow"
	fx.scene = SAMPLE
	fx.start_frame = 2
	fx.allow_overlap = true
	fx.use_seconds = true
	fx.finish_independently = true
	action.effects.append(fx)
	box.effect_id = fx.effect_id
	box.windows[0] = Vector2(0, 1)
	check(player.hit_intervals(box, action).size() == 3, "separate launches")
	var anchor := AnimationAnchor.new()
	anchor.position = Vector2(10, 15)
	action.anchors.append(anchor)
	player.refresh_anchors(action)
	box.effect_id = &""
	box.anchor_name = anchor.anchor_name
	check(player.get_anchor(box.anchor_name).position == anchor.position, "anchor sampling")
	action.rename_collision_binding(anchor.anchor_name, &"arm", false)
	check(box.anchor_name == &"arm" and player.hit_intervals(box, action).is_empty(), "missing binding suspended")
	sprite.free()
	if FileAccess.file_exists(SHOGAR + "/config/shogar_animations.tres"):
		await test_preview()
	finish()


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
	var areas = lab.get_node("%CollisionEditor")
	areas._create()
	var original: AnimationCollision = areas.selected
	await frames(3)
	var overlay = lab.get_node("%CollisionOverlay")
	var mapping: Transform2D = lab.get_node("%AnchorOverlay").marker_transform(preview)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = mapping * original.offset
	overlay._handle_pointer(click)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = mapping * Vector2(7, -9)
	overlay._handle_pointer(motion)
	check(original.offset.is_equal_approx(Vector2(7, -9)), "drag in local coordinates")
	click.position = mapping * (original.offset + Vector2(original.shape.radius, 0))
	overlay._handle_pointer(click)
	motion.position = mapping * (original.offset + Vector2(15, 0))
	overlay._handle_pointer(motion)
	check(is_equal_approx(original.shape.radius, 15), "resize handle")
	areas._scope(1)
	areas._scope(2)
	preview.play()
	var before_pick: float = preview.player.elapsed
	areas._pick_index(0)
	check(preview.is_playing() and preview.player.elapsed == before_pick, "collision selection preserves playback")
	preview.pause()
	areas.fields.radius.value = 24
	check(original.shape.radius != 24 and areas._level() == 2, "isolated directional override")
	areas._inherit()
	check(areas._level() == 1, "restore action")
	areas._inherit()
	check(areas.group().shapes[0] == original, "restore character")
	areas._category(Kind.HURT)
	areas._create()
	areas._change_form(2)
	areas._create()
	check(areas.group().shapes.size() == 2, "multiple hurtboxes")
	areas._category(Kind.HIT)
	areas._create()
	areas._bind(areas._names.find(fx.effect_id))
	areas.fields.end.value = 1
	var hit: AnimationCollision = areas.selected
	check(hit.effect_id == fx.effect_id, "effect binding")
	var launch := player.frame_time(103)
	preview.seek_time(launch + 0.5)
	await frames(3)
	areas._add_window()
	areas.fields.end.value = 0.9
	check(preview.collision_instances(hit, Kind.HIT).size() == 1, "overlapping windows, single instance")
	areas._remove_window()
	check(hit.windows.size() == 1, "remove second window")
	var samples := preview.collision_instances(hit, Kind.HIT)
	check(samples.size() == 1 and samples[0].active and preview.in_extension(), "after body")
	var pose: Transform2D = samples[0].base
	check((preview.global_transform * pose).is_equal_approx(preview.effects.instances[[fx, 1]].root.global_transform), "wind pose")
	preview.effects.clear()
	check(preview.collision_instances(hit, Kind.HIT)[0].base.is_equal_approx(pose), "hidden reconstruction")
	preview.seek_time(launch + 1)
	check(not preview.collision_instances(hit, Kind.HIT)[0].active and not preview.effects.instances.is_empty(), "visual outlives hit")
	areas.fields.end.value = 2.5
	preview.seek_time(launch + 2.25)
	check(preview.effects.instances.is_empty() and preview.collision_instances(hit, Kind.HIT)[0].active, "hit outlives visual")
	check(timeline._areas.size() >= 4, "timeline rows")
	var polygon := Polygon2D.new()
	var packed := PackedScene.new()
	packed.pack(polygon)
	polygon.free()
	fx.scene = packed
	areas._change_form(4)
	areas.share.button_pressed = true
	areas.fields.radius.value = 50
	preview.seek_time(launch + 0.5)
	var visual = preview.effects.instances[[fx, 1]].visual
	check(fx.visual_shape == hit.shape and visual.polygon == hit.shape.generate(), "shared cone")
	areas.share.button_pressed = false
	areas.fields.radius.value = 75
	check(fx.visual_shape.radius == 50, "independent cone")
	areas.share.button_pressed = true
	lab.save_button.pressed.emit()
	var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as CharacterAnimationConfig
	var restored := saved.collision_group("storm_eye", preview.current_direction, Kind.HIT).shapes.back() as AnimationCollision
	check(restored.effect_id == fx.effect_id and restored.windows == hit.windows, "save/load")
	preview._load_config()
	var working := preview.config.collision_group("storm_eye", preview.current_direction, Kind.HIT).shapes.back() as AnimationCollision
	check(working.shape == preview.config.get_animation("storm_eye").find_effect(fx.effect_id).visual_shape, "shared after reload")
	working.shape.radius = 20
	check(restored.shape.radius == 50, "original preserved")
	lab._discard()
	check(preview.config.collision_group("storm_eye", preview.current_direction, Kind.HIT).shapes.back().shape.radius == 50, "discard edits")
	lab._set_mode(Lab.Mode.GAME)
	check(not areas.editable, "read-only game")
	lab._set_mode(Lab.Mode.COMPARE)
	check(not areas.editable, "read-only compare")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	lab.queue_free()
	await frames(2)
