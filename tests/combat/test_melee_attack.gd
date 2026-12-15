extends "res://tests/support/test_case.gd"

const ENEMY := preload("res://scenes/enemies/enemy.tscn")
const SWORD := preload("res://data/equipment/weapons/sword_data.tres")


func place_enemy(at: Vector2) -> Enemy:
	var enemy: Enemy = ENEMY.instantiate()
	enemy.position = at
	add_child(enemy)
	return enemy


func _ready() -> void:
	var player: Player = $Player
	var weapon: WeaponBase = player.equipment_manager.weapon_slot.equipments[0]
	check(weapon.data == SWORD, "starting sword")
	var front := place_enemy(Vector2(32, 0))
	var second := place_enemy(Vector2(40, -5))
	var behind := place_enemy(Vector2(-42, 0))
	var distant := place_enemy(Vector2(90, 0))
	second.life = 10
	await physics_frames(2)
	Input.action_press("attack")
	await physics_frames(1)
	Input.action_release("attack")
	var slash := get_child(-1) as SlashAttack
	check(slash != null and slash.data.attack_id == &"Slash", "manual attack creates Slash")
	await frames(15)
	check(not is_instance_valid(slash), "slash expired")
	check(front.life == 30, "one hit on surviving target")
	check(front.current_state == front.stunned_state and front.velocity.x > 0, "outward knockback")
	check(not is_instance_valid(second), "lethal hit on second target")
	check(behind.life == 40 and distant.life == 40, "outside cone or range")
	check(SWORD.attacks[0].damage == 10 and SWORD.attacks[0].cooldown == 0.5, "original sword")
	finish()
