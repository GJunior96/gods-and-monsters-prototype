extends "res://tests/support/test_case.gd"

const SWORD := preload("res://data/equipment/weapons/sword_data.tres")

@onready var player: Player = $Player
@onready var weapon: WeaponBase = player.equipment_manager.weapon_slot.equipments[0]


func _ready() -> void:
	await frames(2)
	var initial := fire()
	check(initial.base_rotation == 0.0, "no target starts facing +X")
	await frames(12)
	await directions(50)
	position = Vector2(-20, -47)
	player.position = Vector2(260, 180)
	player.rotation = PI
	await directions(50)
	player.upgrade_manager.apply_upgrade(UpgradeDatabase.get_by_id("area_upgrade"))
	rotation = 0.65
	player.rotation = -0.4
	scale = Vector2(-1.25, 0.8)
	await directions(55)
	await retarget()
	check(SWORD.attacks[0].shape.radius == 50 and SWORD.attacks[0].hit_shape.radius == 50,
		"original sword shapes unchanged")
	finish()


func target(offset: Vector2) -> Enemy:
	var enemy: Enemy = preload("res://scenes/enemies/enemy.tscn").instantiate()
	add_child(enemy)
	enemy.global_position = player.global_position + offset
	return enemy


func fire() -> SlashAttack:
	weapon._attack_last_times.clear()
	weapon.try_attack()
	return get_child(-1) as SlashAttack


func directions(radius: float) -> void:
	for i in 8:
		var direction := Vector2.RIGHT.rotated(i * TAU / 8)
		var label := "%s at %s " % [direction, player.global_position]
		var front := target(direction * 35)
		var back := target(-direction * 42)
		await physics_frames(2)
		var slash := fire()
		check(player.attack_direction.distance_to(direction) < 0.0001, label + "aim")
		check(Vector2.RIGHT.rotated(slash.base_rotation).distance_to(direction) < 0.0001, label + "base")
		# Restaura a pose inicial antes do primeiro passo físico do golpe.
		for progress in [1.0, 0.5, 0.0]:
			slash._update_pose(progress)
			var swing: float = deg_to_rad(slash.data.swing_angle) * (progress - 0.5)
			var expected := player.global_position + direction.rotated(swing) * radius
			var cone := slash.collision.polygon
			var midpoint := (cone.size() - 2) >> 1
			var arc := slash.data.shape.generate()
			check(slash.to_global(arc[midpoint]).distance_to(expected) < 0.001, label + "arc")
			check(slash.collision.to_global(cone[midpoint]).distance_to(expected) < 0.001, label + "cone")
		await frames(2)
		check(weapon.global_transform.x.normalized().distance_to(direction) < 0.0001, label + "weapon")
		await frames(12)
		check(front.life == 30 and back.life == 40, label + "front only")
		check(front.velocity.normalized().distance_to(direction) < 0.0001, label + "knockback")
		front.queue_free()
		back.queue_free()
		await frames(2)


func retarget() -> void:
	var enemy := target(Vector2.UP * 35)
	var first := fire()
	enemy.global_position = player.global_position + Vector2.DOWN * 35
	var second := fire()
	check(weapon.global_transform.x.normalized().distance_to(Vector2.DOWN) < 0.0001,
		"weapon faces new target at firing time")
	enemy.global_position = player.global_position
	player.update_target()
	check(player.attack_direction.distance_to(Vector2.DOWN) < 0.0001, "coincident target keeps heading")
	enemy.queue_free()
	await frames(2)
	player.update_target()
	check(player.attack_direction.distance_to(Vector2.DOWN) < 0.0001, "lost target keeps heading")
	check(first.global_transform.x.dot(Vector2.UP) > 0.0 and second.global_transform.x.dot(Vector2.DOWN) > 0.0,
		"simultaneous strikes retain independent headings")
	await frames(12)
