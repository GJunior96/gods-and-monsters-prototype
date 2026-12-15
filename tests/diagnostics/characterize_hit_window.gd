extends "res://tests/support/test_case.gd"

const SWORD := preload("res://data/equipment/weapons/sword_data.tres")
var trace := []
var observed: SlashAttack
var contacts := [0, 0]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		Engine.physics_ticks_per_second = int(args[1])
	if scenario == "warm":
		await frames(2)
	var enemy: Enemy = preload("res://scenes/enemies/enemy.tscn").instantiate()
	enemy.position = Vector2(35, 0)
	add_child(enemy)
	await physics_frames(2)
	var player: Player = $Player
	var weapon: WeaponBase = player.equipment_manager.weapon_slot.equipments[0]
	var attack := SWORD.attacks[0]
	if args.size() > 2:
		attack = attack.duplicate(true)
		attack.attack_duration = float(args[2])
	var other: AttackData = attack.duplicate(true)
	other.pattern = MeleeAttack.new()
	player.update_target()
	attack.pattern.execute(weapon, player, attack)
	observed = get_child(-1)
	observed.hit_detected.connect(func(_targets): contacts[0] += 1)
	other.pattern.execute(weapon, player, other)
	var second := get_child(-1) as SlashAttack
	second.hit_detected.connect(func(_targets): contacts[1] += 1)
	for i in 300:
		await frames(1)
		if not is_instance_valid(observed) and not is_instance_valid(second):
			break
	print("TRACE ", trace)
	print("WINDOW ", scenario, " hz=", Engine.physics_ticks_per_second, " duration=", attack.attack_duration,
		" contacts=", contacts, " damage=", 40 - enemy.life)
	check(not is_instance_valid(observed) and not is_instance_valid(second), "attacks expired")
	finish()


func _process(delta: float) -> void:
	record("visual", delta)


func _physics_process(delta: float) -> void:
	record("physics", delta)


func record(kind: String, delta: float) -> void:
	if is_instance_valid(observed):
		trace.append([kind, Engine.get_process_frames(), Engine.get_physics_frames(),
			snappedf(delta, 0.0001), snappedf(observed._time, 0.0001), observed.hit_area.monitoring])
