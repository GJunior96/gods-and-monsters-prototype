extends "res://tests/support/test_case.gd"

const SWORD := preload("res://data/equipment/weapons/sword_data.tres")
const RecordingWeapon := preload("res://tests/support/recording_weapon.gd")

@onready var player: Player = $Player
@onready var weapon: WeaponBase = player.equipment_manager.weapon_slot.equipments[0]


class TracedSlash extends SlashAttack:
	var transitions := []

	func _set_hit_active(active: bool) -> void:
		if active != _hit_active:
			transitions.append([snappedf(_time, 0.0001), active])
		super._set_hit_active(active)


func _ready() -> void:
	await frames(2)
	observe_ids()
	observe_window(60)
	observe_window(10)
	await observe_pause()
	for origin in [Vector2.ZERO, Vector2(240, 133)]:
		player.global_position = origin
		player.rotation = 0.0 if origin == Vector2.ZERO else PI
		for direction in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
			await observe_direction(direction)
	for shared in [false, true]:
		await observe_overlap(shared)
	check(SWORD.attacks[0].attack_id == &"Slash" and SWORD.attacks.size() == 1, "source unchanged")
	finish()


func observe_ids() -> void:
	var base := WeaponData.new()
	for id in [&"same", &"same", &""]:
		var attack := AttackData.new()
		attack.attack_id = id
		attack.pattern = RecordingWeapon.Pattern.new()
		attack.cooldown = 10 if base.attacks.is_empty() else 30
		base.attacks.append(attack)
	var probe := RecordingWeapon.new()
	add_child(probe)
	probe.setup(player, base)
	probe.try_attack()
	print("F06 first=", probe.executed, " history_keys=", probe._attack_last_times.keys())
	base.attacks.pop_back() # Isola a colisão de IDs após observar o ID vazio.
	# Dois intervalos de 15 s. Um ataque independente de 30 s já estaria pronto.
	for i in 2:
		probe.executed.clear()
		for id in probe._attack_last_times:
			probe._attack_last_times[id] -= 15.0
		probe.try_attack()
		print("F06 step=", i + 1, " executed=", probe.executed)
	probe.queue_free()


func observe_window(hz: int) -> void:
	var data := SWORD.attacks[0]
	var scene := data.attack_scene.instantiate()
	scene.set_script(TracedSlash)
	var slash := scene as TracedSlash
	add_child(slash)
	slash.setup(Vector2.RIGHT, data)
	slash.set_process(false)
	# Passos manuais no método real, sem presumir que cada transição gera contato físico.
	for i in 100:
		slash._process(1.0 / hz)
		if slash.is_queued_for_deletion():
			break
	print("F10 hz=", hz, " end=", slash._time, " transitions=", slash.transitions)


func observe_pause() -> void:
	weapon.try_attack()
	var slash := get_child(-1) as SlashAttack
	var fired := Time.get_ticks_msec()
	await frames(2)
	var before := slash._time
	var start := Time.get_ticks_msec()
	get_tree().paused = true
	# O relógio real também precisa avançar em --fixed-fps.
	while Time.get_ticks_msec() - start < 600:
		OS.delay_msec(10)
		await frames(1)
	var frozen := slash._time
	get_tree().paused = false
	weapon.try_attack()
	print("F07 before_pause_ms=", start - fired, " paused_ms=", Time.get_ticks_msec() - start, " elapsed_before_after=", [before, frozen],
		" immediate_new_slash=", get_child(-1) != slash)
	await frames(16)


func target_at(offset: Vector2) -> Enemy:
	var enemy: Enemy = preload("res://scenes/enemies/enemy.tscn").instantiate()
	add_child(enemy)
	enemy.global_position = player.global_position + offset
	return enemy


func observe_direction(direction: Vector2) -> void:
	var front := target_at(direction * 35)
	var back := target_at(-direction * 42)
	await physics_frames(2)
	weapon._attack_last_times.clear()
	weapon.try_attack()
	var slash := get_child(-1) as SlashAttack
	var elapsed := []
	var start_frame := Engine.get_physics_frames()
	var started := Time.get_ticks_msec()
	for i in 120:
		if not is_instance_valid(slash):
			break
		if slash._hit_active:
			var visual := slash.data.shape.generate()
			var physical := slash.collision.polygon
			var midpoint := (physical.size() - 2) >> 1
			var arc := slash.to_global(visual[midpoint]) - slash.global_position
			var cone := slash.collision.to_global(physical[midpoint]) - slash.global_position
			elapsed.append(slash._time)
			if elapsed.size() == 1:
				print("F09 pos=", player.global_position, " target=", direction, " aim=", player.attack_direction,
					" weapon=", Vector2.RIGHT.rotated(weapon.global_rotation), " base=", Vector2.RIGHT.rotated(slash.base_rotation),
					" arc=", arc.normalized(), " cone=", cone.normalized())
		await frames(1)
	check(not is_instance_valid(slash), "slash terminated")
	print("F09 active_s=", elapsed, " damage_front_back=", [40-front.life, 40-back.life],
		" physics_ticks=", Engine.get_physics_frames() - start_frame, " wall_ms=", Time.get_ticks_msec() - started)
	front.queue_free()
	back.queue_free()
	await frames(2)


func observe_overlap(shared: bool) -> void:
	var enemy := target_at(Vector2.RIGHT * 35)
	await physics_frames(2)
	player.update_target()
	var first: AttackData = SWORD.attacks[0].duplicate(true)
	var second: AttackData = first.duplicate(true)
	second.pattern = first.pattern if shared else MeleeAttack.new()
	first.pattern.execute(weapon, player, first)
	var a := get_child(-1) as SlashAttack
	second.pattern.execute(weapon, player, second)
	var b := get_child(-1) as SlashAttack
	var contacts := [0, 0]
	a.hit_detected.connect(func(_targets): contacts[0] += 1)
	b.hit_detected.connect(func(_targets): contacts[1] += 1)
	var pair := [a.get_instance_id(), b.get_instance_id()]
	await frames(16)
	print("F11 shared=", shared, " instances=", pair, " target=", enemy.get_instance_id(),
		" contacts=", contacts, " damage=", 40 - enemy.life)
	enemy.queue_free()
	await frames(2)
