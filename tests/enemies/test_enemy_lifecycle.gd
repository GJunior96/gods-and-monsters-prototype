extends "res://tests/support/test_case.gd"

func spawn(x: float, parent: Node) -> Enemy:
	var enemy: Enemy = preload("res://scenes/enemies/enemy.tscn").instantiate()
	enemy.position = Vector2(x, 0)
	parent.add_child(enemy)
	return enemy


func nearest() -> Node2D:
	return TargetingUtils.get_nearest_enemy(Vector2.ZERO)


func _ready() -> void:
	run.call_deferred()


func run() -> void:
	var tree := get_tree()
	var stage: int = tree.get_meta("stage", 0)
	var list := EnemyManager.enemies
	check(list.is_empty() and nearest() == null, "start clean " + str(stage))
	if stage == 0:
		var first := spawn(100, self)
		var second := spawn(200, self)
		check(list.size() == 2 and nearest() == first, "closest")
		check(TargetingUtils.get_nearest_enemy(Vector2(150, 50)) == first, "tie keeps first registered")
		check(TargetingUtils.get_nearest_enemy(second.global_position) == second, "target at origin of query")
		second.global_position = first.global_position
		check(nearest() == first, "overlapping targets keep registration order")
		second.global_position = Vector2(-30, 40)
		check(nearest() == second, "closer target across axes")
		second.global_position = Vector2(200, 0)
		EnemyManager.register_enemy(first)
		check(list.count(first) == 1, "duplicate")
		var state := first.chase_state
		for i in 3:
			remove_child(first)
			check(list == [second] and nearest() == second, "detach")
			EnemyManager.unregister_enemy(first)
			EnemyManager.unregister_enemy(first)
			check(list == [second], "idempotent")
			add_child(first)
			check(list.count(first) == 1 and nearest() == first and state == first.chase_state, "reattach")
		first.free()
		check(list == [second] and nearest() == second, "free")
		second.queue_free()
		await frames(2)
		check(list.is_empty() and nearest() == null, "queued")
		var dying := spawn(300, self)
		dying.die()
		dying.die()
		check(list.is_empty() and nearest() == null, "death immediate")
		await frames(2)
		var drops := get_children().filter(func(node): return node is Area2D)
		check(drops.size() == 1 and drops[0].xp_value == 10 and not is_instance_valid(dying), "single xp")

		var spawner := preload("res://scenes/systems/enemy_spawner.tscn").instantiate()
		add_child(spawner)
		for i in 10:
			spawn(i * 50, spawner)
		check(list.size() == 10, "group")
		remove_child(spawner)
		check(list.is_empty() and nearest() == null, "parent detach")
		add_child(spawner)
		check(list.size() == 10, "parent reattach")
		spawner.queue_free()
		await frames(2)
		check(list.is_empty() and nearest() == null, "parent free")

	var live := spawn(150, self)
	check(list == [live] and nearest() == live, "new scene target")
	tree.set_meta("stage", stage + 1)
	match stage:
		0:
			if tree.reload_current_scene() != OK:
				tree.quit(2)
		1:
			if tree.change_scene_to_file("res://tests/fixtures/other.tscn") != OK:
				tree.quit(3)
		_:
			finish()


func _exit_tree() -> void:
	if not EnemyManager.enemies.is_empty():
		print("TEST_FAIL enemies still registered on exit")
