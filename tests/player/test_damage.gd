extends "res://tests/support/test_case.gd"

var events := ""
var fired := 0


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	var player: Player = $Player
	var timer: Timer = player.get_node("DamageTimer")
	player.on_damage_taken.connect(func(): events += "D")
	player.game_over.connect(func(): events += "G")
	timer.timeout.connect(func(): fired += 1)
	check(timer.one_shot and timer.is_stopped() and timer.process_mode == PROCESS_MODE_PAUSABLE, "timer ready")
	check(player.can_take_damage and player.life == 100 and player.damage_cooldown == 0.5, "initial")

	if scenario in ["exact", "excess"]:
		player.take_damage(100 if scenario == "exact" else 110)
		player.take_damage(100)
		check(events == "DG" and player.life == (0 if scenario == "exact" else -10), "lethal order once")
		check(get_tree().paused and player.is_queued_for_deletion(), "game over pause")
		check(timer.is_stopped(), "no lethal start")
		await frames(3)
		check(not is_instance_valid(player) and not is_instance_valid(timer), "death free")
		finish()
		return

	player.take_damage(20)
	check(events == "D" and not player.can_take_damage and player.life == 80, "hit")
	player.take_damage(100)
	check(events == "D" and player.life == 80, "same frame")
	await frames(9)
	var left := timer.time_left
	player.take_damage(20)
	check(events == "D" and player.life == 80 and timer.time_left == left, "blocked no restart")

	match scenario:
		"remove":
			player.queue_free()
			await frames(40)
			check(not is_instance_valid(player) and not is_instance_valid(timer) and fired == 0, "free no callback")
		"exit", "pausedexit":
			get_tree().paused = scenario == "pausedexit"
			check(not player.can_take_damage and not timer.is_stopped(), "exit active")
		"pause", "detach":
			for i in 2:
				if scenario == "pause":
					get_tree().paused = true
				else:
					remove_child(player)
				await frames(50)
				check(not player.can_take_damage and timer.time_left == left, "frozen")
				if scenario == "pause":
					get_tree().paused = false
				else:
					add_child(player)
			player.take_damage(20)
			check(player.life == 80, "resume blocked")
			await frames(19)
			check(not player.can_take_damage, "before remaining")
			await frames(5)
			check(player.can_take_damage and fired == 1, "resume complete")
		"damage":
			player.damage_cooldown = 1.0
			await frames(19)
			check(not player.can_take_damage, "default still active")
			await frames(5)
			check(player.can_take_damage, "default end")
			player.take_damage(20)
			check(player.life == 60 and events == "DD", "new hit")
			await frames(58)
			check(not player.can_take_damage, "custom active")
			await frames(5)
			check(player.can_take_damage and fired == 2 and player.get_node("DamageTimer") == timer, "custom end reuse")
		_:
			check(false, "unknown damage case")
	finish()
