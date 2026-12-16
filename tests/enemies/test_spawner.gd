extends "res://tests/support/test_case.gd"

var seen := {}
var hits := 0
const BASIC = preload("res://scenes/enemies/enemy.tscn")
const FAST = preload("res://scenes/enemies/enemyFast.tscn")
const TANK = preload("res://scenes/enemies/enemyTank.tscn")


class CountingEnemy extends Enemy:
	static var created := 0

	func _init() -> void:
		created += 1


func test_availability() -> void:
	var spawner = preload("res://scenes/systems/enemy_spawner.tscn").instantiate()
	var saved_time := GameManager.time_survived
	spawner.enemy_scenes.assign([BASIC, FAST, TANK])
	for time in [0.0, 59.99, 60.0, 60.01, 119.99, 120.0, 120.01]:
		GameManager.time_survived = time
		var expected := [BASIC]
		if time >= 60.0:
			expected.append(FAST)
		if time >= 120.0:
			expected.append(TANK)
		check(spawner.get_available_enemies() == expected, "availability at %s" % time)

	var scene := PackedScene.new()
	var sample := CountingEnemy.new()
	check(scene.pack(sample) == OK, "pack counted variant")
	sample.free()
	CountingEnemy.created = 0
	spawner.enemy_scenes.assign([scene, BASIC, scene])
	for i in 20:
		spawner.get_available_enemies()
	check(spawner.get_available_enemies() == [scene, BASIC, scene], "order and duplicate weights")
	check(CountingEnemy.created == 1, "one sample per scene")
	spawner.free()
	GameManager.time_survived = saved_time


func make_spawner() -> Node2D:
	var spawner = load("res://scenes/systems/enemy_spawner.tscn").instantiate()
	spawner.enemy_scenes.assign([BASIC])
	# Um filho já existente volta a entrar na árvore junto com o spawner.
	spawner.child_entered_tree.connect(func(child):
		if child is Enemy and not seen.has(child.get_instance_id()):
			seen[child.get_instance_id()] = true
			hits += 1
			child.process_mode = Node.PROCESS_MODE_DISABLED)
	add_child(spawner)
	return spawner


func _ready() -> void:
	test_availability()
	process_mode = Node.PROCESS_MODE_ALWAYS
	var player = CharacterBody2D.new()
	player.add_to_group("player")
	add_child(player)
	await frames(2)
	var spawner = make_spawner()
	var timer = spawner.get_node("SpawnTimer")
	check(hits == 1 and timer.wait_time == 2.5, "immediate default")
	await frames(60)
	spawner.spawn_interval = 0.5
	await frames(88)
	check(hits == 1, "no early change")
	await frames(5)
	check(hits == 2 and timer.wait_time == 0.5, "next cycle changed")
	await frames(90)
	check(hits == 5, "three more cycles")
	for i in 2:
		await frames(10)
		var left = timer.time_left
		var before = hits
		get_tree().paused = true
		await frames(90)
		check(hits == before and timer.time_left == left, "pause frozen")
		get_tree().paused = false
		await frames(int(left * 60) - 1)
		check(hits == before, "resume no burst")
		await frames(3)
		check(hits == before + 1, "resume remainder")
	check(spawner.find_children("*", "Timer", false, false).size() == 1, "single timer")
	var old = hits
	remove_child(spawner)
	await frames(45)
	check(hits == old and not timer.is_inside_tree(), "detach")
	add_child(spawner)
	await frames(32)
	check(hits == old + 1, "reattach")
	spawner.queue_free()
	await frames(40)
	check(not is_instance_valid(timer) and hits == old + 1, "free")
	hits = 0
	get_tree().paused = true
	spawner = make_spawner()
	spawner.spawn_interval = 0.25
	spawner.max_enemies = 1
	await frames(170)
	check(hits == 0, "paused start")
	get_tree().paused = false
	await frames(1)
	check(hits == 1, "first resumed frame")
	await frames(20)
	check(hits == 1, "cap")
	get_tree().get_first_node_in_group("enemies").queue_free()
	spawner.enemy_scenes.clear()
	await frames(20)
	check(hits == 1, "empty")
	spawner.enemy_scenes.assign([FAST])
	await frames(20)
	check(hits == 1, "locked")
	spawner.enemy_scenes.assign([BASIC])
	await frames(17)
	check(hits == 2, "vacancy")
	var active: Enemy = EnemyManager.enemies.front()
	active.remove_from_group("enemies")
	spawner.spawn_enemy()
	check(hits == 2 and EnemyManager.enemies == [active], "registered enemy counts without group")
	active.add_to_group("enemies")
	active.die()
	check(active.is_inside_tree() and TargetingUtils.get_nearest_enemy(Vector2.ZERO) == null,
		"dead enemy excluded before deferred removal")
	spawner.spawn_enemy()
	check(hits == 3 and EnemyManager.enemies.size() == 1, "immediate vacancy on death")
	check(TargetingUtils.get_nearest_enemy(Vector2.ZERO) == EnemyManager.enemies.front(),
		"replacement is the active target")
	spawner.queue_free()
	await frames(2)
	check(EnemyManager.enemies.is_empty(), "no remaining population")
	finish()
