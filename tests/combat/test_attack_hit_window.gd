extends "res://tests/support/test_case.gd"

const SWORD := preload("res://data/equipment/weapons/sword_data.tres")
const TracedSlash := preload("res://tests/support/traced_slash.gd")


func _ready() -> void:
	await test_first_strikes()
	test_boundaries()
	test_invalid_data()
	await physics_frames(2)
	await test_contacts_and_pause()
	await test_removal()
	finish()


func test_first_strikes() -> void:
	# Dispara no segundo passo físico, sem aguardar frames visuais de estabilização.
	var player: Player = $Player
	var weapon: WeaponBase = player.equipment_manager.weapon_slot.equipments[0]
	for duration in [0.12, 0.06, 0.02]:
		var enemy: Enemy = preload("res://scenes/enemies/enemy.tscn").instantiate()
		enemy.position = Vector2.RIGHT * 35
		add_child(enemy)
		var behind: Enemy = preload("res://scenes/enemies/enemy.tscn").instantiate()
		behind.position = Vector2.LEFT * 40
		add_child(behind)
		await physics_frames(2)
		player.update_target()
		var attack: AttackData = SWORD.attacks[0].duplicate(true)
		attack.attack_duration = duration
		attack.pattern.execute(weapon, player, attack)
		attack.pattern.execute(weapon, player, attack)
		await physics_frames(12)
		check(enemy.life == 20, "independent real collisions, duration %s" % duration)
		check(behind.life == 40, "no impact behind player, duration %s" % duration)
		enemy.queue_free()
		behind.queue_free()
		await frames(2)


func controlled(duration: float, start: float, end: float) -> TracedSlash:
	var data: AttackData = SWORD.attacks[0].duplicate(true)
	data.attack_duration = duration
	data.hit_start = start
	data.hit_end = end
	var node := data.attack_scene.instantiate()
	node.set_script(TracedSlash)
	var slash := node as TracedSlash
	add_child(slash)
	slash.setup(Vector2.RIGHT, data)
	slash.set_process(false)
	slash.set_physics_process(false)
	return slash


func test_boundaries() -> void:
	var slash := controlled(1.0, 0.25, 0.5)
	slash._physics_process(0.125)
	check(not slash.hit_area.monitoring, "before start")
	slash._physics_process(0.125)
	check(slash.hit_area.monitoring, "inclusive start")
	slash._physics_process(0.125)
	check(slash.hit_area.monitoring, "inside window")
	slash._physics_process(0.125)
	check(not slash.hit_area.monitoring, "exclusive end")
	for i in 4:
		slash._physics_process(0.125)
	check(slash.transitions == [[0.25, true], [0.5, false]], "one opening and one closing")
	check(slash.is_queued_for_deletion(), "end of execution")
	var full := controlled(0.125, 0.0, 1.0)
	check(full.hit_area.monitoring, "open at setup")
	full._physics_process(0.125)
	check(not full.hit_area.monitoring and full.transitions.size() == 2, "close at expiry")
	var sword := controlled(0.12, 0.2, 0.5)
	for i in 8:
		sword._physics_process(1.0 / 60.0)
	check(sword.transitions.size() == 2 and not sword.hit_area.monitoring, "no repeated toggles")
	check(is_equal_approx(sword._time, 0.12) and sword.is_queued_for_deletion(), "sword duration")
	var tiny := controlled(0.02, 0.2, 0.5)
	tiny._physics_process(1.0 / 60.0)
	check(tiny.transitions.size() == 2 and not tiny.hit_area.monitoring, "skipped window sampled and closed")
	tiny._physics_process(1.0 / 60.0)
	check(tiny.transitions.size() == 2 and tiny.is_queued_for_deletion(), "no retry after sample")


func test_invalid_data() -> void:
	for duration in [0.0, -1.0, INF, NAN]:
		var slash := controlled(duration, 0.2, 0.5)
		check(slash.is_queued_for_deletion() and not slash.hit_area.monitoring, "invalid duration")
	for bounds in [[-0.1, 0.5], [0.5, 1.1], [0.3, 0.3], [0.8, 0.2], [NAN, 0.5], [0.2, INF]]:
		var slash := controlled(1.0, bounds[0], bounds[1])
		for i in 10:
			slash._physics_process(0.125)
			if slash.is_queued_for_deletion():
				break
		check(slash.transitions.is_empty() and slash.is_queued_for_deletion(), "invalid window")


func strike() -> SlashAttack:
	var data: AttackData = SWORD.attacks[0].duplicate(true)
	data.attack_duration = 0.5
	var player: Player = $Player
	player.update_target()
	data.pattern.execute(player.equipment_manager.weapon_slot.equipments[0], player, data)
	return get_child(-1) as SlashAttack


func pause_at(slash: SlashAttack, active: bool) -> void:
	var elapsed := slash._time
	var angle := slash.rotation
	get_tree().paused = true
	await frames(5)
	check(slash._time == elapsed and slash.rotation == angle, "pause freezes progress and pose")
	check(slash.hit_area.monitoring == active, "pause preserves monitoring")
	get_tree().paused = false


func test_contacts_and_pause() -> void:
	var enemy: Enemy = preload("res://scenes/enemies/enemy.tscn").instantiate()
	enemy.position = Vector2.RIGHT * 35
	add_child(enemy)
	await physics_frames(2)
	var slash := strike()
	await physics_frames(3)
	await pause_at(slash, false)
	check(enemy.life == 40, "no early impact")
	await physics_frames(8)
	await pause_at(slash, true)
	check(enemy.life == 30, "one impact on already overlapping target")
	await physics_frames(8)
	await pause_at(slash, false)
	var late: Enemy = preload("res://scenes/enemies/enemy.tscn").instantiate()
	late.position = enemy.position
	add_child(late)
	await physics_frames(16)
	check(late.life == 40 and enemy.life == 30, "no late or repeated impact")
	check(not is_instance_valid(slash), "expires after resume")
	enemy.queue_free()
	late.queue_free()
	await frames(2)


func test_removal() -> void:
	for ticks in [2, 10, 20]:
		var slash := strike()
		await physics_frames(ticks)
		slash.queue_free()
		await frames(2)
		check(not is_instance_valid(slash), "removed at tick %d" % ticks)
