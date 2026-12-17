extends "res://tests/support/test_case.gd"

const SHOGAR := "res://assets/characters/shogar"
const PLAYER := preload("res://scenes/player/player.tscn")


func _ready() -> void:
	var legacy := PLAYER.instantiate() as Player
	add_child(legacy)
	check(legacy.get_node("Sprite2D").visible, "legacy presentation")
	legacy.queue_free()
	await frames(2)

	var actor := PLAYER.instantiate() as Player
	var missing := CharacterBodyAnimation.new()
	missing.name = "BodyAnimation"
	missing.character_path = "res://missing_character"
	actor.add_child(missing)
	add_child(actor)
	check(actor.get_node("Sprite2D").visible and missing.current_action.is_empty(), "missing assets fallback")
	actor.queue_free()
	await frames(2)

	for i in 8:
		var facing := Vector2.DOWN.rotated(-i * TAU / 8)
		check(CharacterFrames.facing(facing) == CharacterFrames.DIRECTIONS[i], "direction %d" % i)
	if ResourceLoader.exists(CharacterFrames.config_path(SHOGAR)):
		await _test_shogar()
	else:
		print("SKIP Shogar assets unavailable")
	finish()


func _test_shogar() -> void:
	var saved := load(CharacterFrames.config_path(SHOGAR)) as CharacterAnimationConfig
	var ground := saved.ground_y
	var main := preload("res://main.tscn").instantiate()
	var actor := main.get_node("Player") as Player
	main.remove_child(actor)
	main.free()
	add_child(actor)
	var body := actor.get_node("BodyAnimation") as CharacterBodyAnimation
	var lab := preload("res://tools/character_lab/character_preview.tscn").instantiate() as CharacterPreview
	lab.character_path = SHOGAR
	add_child(lab)
	check(not actor.get_node("Sprite2D").visible and body.current_action == "idle", "configured body")
	check(is_zero_approx(body.global_rotation) and is_equal_approx(absf(actor.rotation), PI), "world oriented")
	check(body.sprite.position == lab.sprite.position and body.sprite.scale == lab.sprite.scale, "ground and scale")
	check(body.sprite.sprite_frames.get_animation_names().size() == 1, "only active direction")
	check(not body.sprite.sprite_frames.get_frame_texture(body.sprite.animation, 1), "defer unseen textures")
	check(body.config != lab.config and body.config == saved and body.config.ground_y == ground, "read-only config")
	Input.action_press("ui_right")
	await physics_frames(3)
	Input.action_release("ui_right")
	check(body.current_action == "walk" and body.current_direction == "e", "walk from input")
	await physics_frames(2)
	check(body.current_action == "idle" and body.current_direction == "e", "retain direction")
	var weapon: WeaponBase = actor.equipment_manager.weapon_slot.equipments.front()
	weapon.try_attack()
	check(body.current_action == "storm_eye" and weapon._attack_last_times.has(&"Slash"), "legacy attack and pose")
	body.update_movement(Vector2.ZERO, 0.3)
	actor.on_attack.emit()
	check(is_equal_approx(body.player.elapsed, 0.3), "pose not restarted")
	body.update_movement(Vector2.ZERO, body.player.cycle_duration())
	check(body.current_action == "idle", "return to idle")
	for i in 8:
		var direction := CharacterFrames.DIRECTIONS[i]
		var heading := Vector2.DOWN.rotated(-i * TAU / 8)
		lab.set_animation("storm_eye", direction)
		body.play_pose("storm_eye", heading)
		check(body.sprite.animation == lab.sprite.animation and not body.player.loop, direction + " exact action")
		for time in [0.0, 0.95, 2.5, 3.75, 4.7]:
			body.update_movement(Vector2.ZERO, time - body.player.elapsed)
			lab.seek_time(time)
			var actual := body.sprite.sprite_frames.get_frame_texture(body.sprite.animation, body.sprite.frame)
			var expected := lab.sprite.sprite_frames.get_frame_texture(lab.sprite.animation, lab.sprite.frame)
			check(actual != null and actual == expected and body.player.source_frame() == lab.player.source_frame() and body.player.current_pass == lab.player.current_pass
				and is_equal_approx(body.sprite.frame_progress, lab.sprite.frame_progress), direction + " at " + str(time))
		body.update_movement(heading, body.player.cycle_duration())
		check(body.current_action == "walk" and body.current_direction == direction, "return to movement")
	lab.queue_free()
	actor.queue_free()
	await frames(2)
