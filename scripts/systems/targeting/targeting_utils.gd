class_name TargetingUtils

static func get_nearest_enemy(from: Vector2) -> Node2D:
	var enemies = EnemyManager.enemies

	var nearest = null
	var min_dist_squared := INF

	for enemy in enemies:
		var dist_squared := from.distance_squared_to(enemy.global_position)

		if dist_squared < min_dist_squared:
			min_dist_squared = dist_squared
			nearest = enemy
	
	return nearest


static func get_direction(from: Vector2, to: Vector2) -> Vector2:
	return (to - from).normalized()
