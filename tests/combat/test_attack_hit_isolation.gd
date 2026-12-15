extends "res://tests/support/test_case.gd"

const SWORD := preload("res://data/equipment/weapons/sword_data.tres")
const FRONT := Vector2(35, 0)

@onready var player: Player = $Player
@onready var weapon: WeaponBase = player.equipment_manager.weapon_slot.equipments[0]


func _ready() -> void:
	# Deixa o primeiro passo de renderização passar antes da janela curta da espada.
	await frames(2)
	var original := SWORD.attacks[0]
	var pattern := original.pattern
	var independent: AttackData = original.duplicate(true)
	independent.pattern = MeleeAttack.new()
	await overlap(original, independent, "independent patterns")
	var shared: AttackData = original.duplicate(true)
	shared.pattern = pattern
	await overlap(original, shared, "shared pattern")
	await overlap(original, original, "shared attack data")
	await reentry()
	await remove_target()
	await remove_source(false)
	await remove_source(true)
	check(original.pattern == pattern and original.damage == 10 and original.attack_duration == 0.12
		and original.hit_start == 0.2 and original.hit_end == 0.5, "sword configuration preserved")
	finish()


func target() -> Enemy:
	var enemy: Enemy = preload("res://scenes/enemies/enemy.tscn").instantiate()
	enemy.position = FRONT
	add_child(enemy)
	return enemy


func strike(data: AttackData) -> SlashAttack:
	player.update_target()
	data.pattern.execute(weapon, player, data)
	return get_child(-1) as SlashAttack


func overlap(first: AttackData, second: AttackData, label: String) -> void:
	var enemy := target()
	await physics_frames(2)
	var a := strike(first)
	var b := strike(second)
	var contacts := [0, 0]
	a.hit_detected.connect(func(_targets): contacts[0] += 1)
	b.hit_detected.connect(func(_targets): contacts[1] += 1)
	await frames(16)
	check(contacts == [1, 1], label + " both scenes made contact")
	check(enemy.life == 20, "%s expected 20 damage, got %d" % [label, 40 - enemy.life])
	check(not is_instance_valid(a) and not is_instance_valid(b), label + " both scenes freed")
	enemy.queue_free()
	await frames(2)


func long_attack() -> AttackData:
	var data: AttackData = SWORD.attacks[0].duplicate(true)
	data.attack_duration = 0.8
	data.hit_start = 0.0
	data.hit_end = 0.9
	data.swing_angle = 0.0
	return data


func reentry() -> void:
	var enemy := target()
	enemy.add_child(enemy.get_node("Hitbox").duplicate())
	await physics_frames(2)
	var data := long_attack()
	var a := strike(data)
	var contacts := [0]
	a.hit_detected.connect(func(_targets): contacts[0] += 1)
	await physics_frames(6)
	check(contacts[0] == 2 and enemy.life == 30, "two hitboxes, one impact")
	enemy.position = FRONT * 4
	await physics_frames(4)
	# O segundo golpe começa após o primeiro impacto e fica longe do alvo.
	var b := strike(data)
	b.global_position += Vector2(0, 200)
	enemy.position = FRONT
	await physics_frames(6)
	check(contacts[0] == 4, "both hitboxes reentered")
	check(enemy.life == 30, "later execution cannot reset earlier hit history")
	enemy.queue_free()
	await frames(60)
	check(not is_instance_valid(a) and not is_instance_valid(b), "overlapping attacks expired")


func remove_target() -> void:
	var enemy := target()
	await physics_frames(2)
	var slash := strike(long_attack())
	await physics_frames(5)
	check(enemy.life == 30, "first target hit")
	enemy.queue_free()
	await frames(2)
	slash.hit_detected.emit([enemy]) # Referência já liberada em um lote atrasado.
	var replacement := target()
	await physics_frames(5)
	check(not is_instance_valid(enemy) and replacement.life == 30, "new target hit after removal")
	# Simula um contato já enfileirado ao remover o alvo.
	var pending := target()
	pending.queue_free()
	slash.hit_detected.emit([pending])
	check(pending.life == 40, "ignore target queued for deletion")
	replacement.queue_free()
	await frames(50)
	check(not is_instance_valid(slash), "no lingering attack after target removal")


func remove_source(free_source: bool) -> void:
	var enemy := target()
	await physics_frames(2)
	var slash := strike(SWORD.attacks[0])
	if free_source:
		player.queue_free()
		slash.hit_detected.emit([enemy])
	else:
		remove_child(player)
	var contacts := [0]
	slash.hit_detected.connect(func(_targets): contacts[0] += 1)
	await frames(16)
	check(contacts[0] == 1, "real collision after source removal")
	check(enemy.life == 40 and enemy.velocity == Vector2.ZERO, "no impact without source")
	check(not is_instance_valid(slash), "visual effect expired without source")
	if not free_source:
		add_child(player)
	enemy.queue_free()
	await frames(2)
