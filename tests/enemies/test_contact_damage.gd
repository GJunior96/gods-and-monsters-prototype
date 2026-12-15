extends "res://tests/support/test_case.gd"

var hits: Array[int] = []
@onready var player = $Player


func spawn(kind := "enemy") -> Enemy:
	var enemy: Enemy = load("res://scenes/enemies/" + kind + ".tscn").instantiate()
	enemy.position = player.position
	add_child(enemy)
	return enemy


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	player.on_damage_taken.connect(func(): hits.append(Engine.get_physics_frames()))
	await physics_frames(3)
	if scenario == "horde":
		for i in 200:
			spawn()
		await physics_frames(4)
		check(player.life == 80 and player.get_node("HurtBox").get_overlapping_areas().size() == 200, "horde")
		await physics_frames(21)
		check(player.attempts == 1, "no redundant calls")
		await physics_frames(42)
		check(player.attempts == 3 and hits.size() == 3 and player.life == 40, "global cooldown")
		finish()
		return

	var basic := spawn()
	await physics_frames(3)
	check(player.life == 80 and hits.size() == 1, "first contact")
	await physics_frames(20)
	check(player.life == 80 and player.attempts == 1, "no attempts during cooldown")
	await physics_frames(11)
	check(player.life == 60 and hits.size() == 2 and hits[1] - hits[0] in [30, 31], "continuous")
	basic.position.x += 200
	await physics_frames(35)
	check(player.life == 60 and player.can_take_damage, "exit")
	basic.position = player.position
	await physics_frames(3)
	check(player.life == 40, "reenter")
	basic.queue_free()
	var fast := spawn("enemyFast")
	await physics_frames(5)
	check(player.life == 40, "entry while immune")
	var timer: Timer = player.get_node("DamageTimer")
	var left := timer.time_left
	get_tree().paused = true
	await physics_frames(65)
	check(player.life == 40 and timer.time_left == left, "paused")
	get_tree().paused = false
	await physics_frames(19)
	check(player.life == 40, "resume remaining")
	await physics_frames(7)
	check(player.life == 25, "fast after cooldown")
	fast.die()
	await physics_frames(35)
	check(player.life == 25 and player.can_take_damage, "death")
	var gone := spawn()
	await physics_frames(3)
	remove_child(gone)
	await physics_frames(35)
	check(player.life == 5 and player.can_take_damage, "removed")
	gone.free()
	var final_life := []
	player.game_over.connect(func(): final_life.append(player.life))
	spawn("enemyTank")
	await physics_frames(3)
	check(final_life == [-20], "tank lethal")
	finish()
