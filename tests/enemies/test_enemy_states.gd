extends "res://tests/support/test_case.gd"

const TYPES := ["enemy", "enemyFast", "enemyTank"]
const HEALTH := [40, 30, 90]
const DAMAGE := [20, 15, 25]
const SPEED := [100, 125, 80]


func _ready() -> void:
	var enemies: Array[Enemy] = []
	var states := []
	for i in TYPES.size():
		var enemy: Enemy = load("res://scenes/enemies/" + TYPES[i] + ".tscn").instantiate()
		enemy.position = Vector2(-600, 200 * i)
		var target := Node2D.new()
		target.position = Vector2(600, 200 * i)
		add_child(target)
		enemy.target = target
		add_child(enemy)
		enemies.append(enemy)
		check(enemy.current_state == enemy.chase_state and enemy.state_set == enemies[0].state_set
			and enemy.life == HEALTH[i] and enemy.damage == DAMAGE[i], TYPES[i] + " init")
		for state in [enemy.chase_state, enemy.stunned_state, enemy.dead_state]:
			check(state != null and not states.has(state), TYPES[i] + " independent states")
			states.append(state)

	# Atordoamentos defasados detectam contadores compartilhados entre instâncias.
	await physics_frames(30)
	for i in enemies.size():
		var enemy := enemies[i]
		check(enemy.position.x > -600 and is_equal_approx(enemy.velocity.x, SPEED[i]),
			TYPES[i] + " movement " + str(enemy.velocity))
		enemy.apply_knockback(Vector2.LEFT, 100.0)
		check(enemy.current_state == enemy.stunned_state, TYPES[i] + " stun")
		await physics_frames(4)
	check(enemies[0].current_state == enemies[0].chase_state
		and enemies[1].current_state == enemies[1].stunned_state
		and enemies[2].stunned_state.timer > enemies[1].stunned_state.timer, "staggered recovery")
	await physics_frames(12)
	for i in enemies.size():
		var enemy := enemies[i]
		check(enemy.current_state == enemy.chase_state and enemy.velocity.x > 0, TYPES[i] + " resume")
		enemy.take_damage(enemy.life)
		check(enemy.dead and enemy.current_state == enemy.dead_state and enemy.velocity == Vector2.ZERO
			and not enemy.is_physics_processing(), TYPES[i] + " death")
	await physics_frames(3)
	var xp := []
	for child in get_children():
		if child is Area2D:
			xp.append(child.xp_value)
	xp.sort()
	check(xp == [10, 15, 55] and get_tree().get_nodes_in_group("enemies").is_empty(), "XP and removal " + str(xp))
	finish()
