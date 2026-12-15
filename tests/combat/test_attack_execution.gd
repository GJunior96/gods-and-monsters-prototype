extends "res://tests/support/test_case.gd"

const SWORD := preload("res://data/equipment/weapons/sword_data.tres")


func active_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for child in get_children():
		if child is SlashAttack:
			ids.append(child.data.attack_id)
	return ids


func _ready() -> void:
	var data: WeaponData = SWORD.duplicate(true)
	var fast := data.attacks[0]
	fast.cooldown = 10.0
	var slow: AttackData = fast.duplicate(true)
	slow.attack_id = &"heavy"
	slow.cooldown = 30.0
	data.attacks.append(slow)
	var weapon := preload("res://tests/support/recording_weapon.gd").new()
	add_child(weapon)
	weapon.setup($Player, data)
	var enemy: Enemy = preload("res://scenes/enemies/enemy.tscn").instantiate()
	enemy.position = Vector2.RIGHT * 35
	add_child(enemy)
	await physics_frames(2)
	weapon.try_attack()
	check(active_ids() == [&"Slash", &"heavy"], "simultaneous melee instances")
	await frames(15)
	check(enemy.life == 20, "one hit per independent attack")
	check(active_ids().is_empty(), "both attacks expired")
	weapon.try_attack()
	check(active_ids().is_empty(), "both cooling down")
	var previous := weapon._attack_last_times[&"heavy"]
	weapon.simulate_elapsed(15.0)
	weapon.try_attack()
	check(active_ids() == [&"Slash"], "only fast attack ready")
	check(weapon._attack_last_times[&"heavy"] == previous, "heavy history unchanged")
	await frames(15)
	check(enemy.life == 10, "new execution can hit the same enemy")
	check(SWORD.attacks.size() == 1 and SWORD.attacks[0].cooldown == 0.5, "original preserved")
	finish()
