extends "res://tests/support/combat_case.gd"

const SWORD := preload("res://data/equipment/weapons/sword_data.tres")
const SAMPLE_TICKS := 120

var attempts := 0


class TimedEquipment extends EquipmentManager:
	var samples: Array[int] = []

	func get_final_weapon_data(base_data: WeaponData) -> WeaponData:
		var start := Time.get_ticks_usec()
		var result := super.get_final_weapon_data(base_data)
		samples.append(Time.get_ticks_usec() - start)
		return result


func _ready() -> void:
	var player: Player = preload("res://scenes/player/player.tscn").instantiate()
	player.get_node("EquipmentManager").set_script(TimedEquipment)
	add_child(player)
	var manager: TimedEquipment = player.equipment_manager
	EventBus.attack_requested.connect(_record_attempt)
	await sample(manager, "sword")
	for id in ["damage_upgrade", "speed_upgrade", "area_upgrade"]:
		player.upgrade_manager.apply_upgrade(UpgradeDatabase.get_by_id(id))
	await sample(manager, "upgraded")
	var multi: WeaponData = SWORD.duplicate(true)
	for i in 3:
		var extra: AttackData = multi.attacks[0].duplicate(true)
		extra.attack_id = StringName("extra_%d" % i)
		multi.attacks.append(extra)
	player.equip(multi)
	await sample(manager, "four_upgraded")
	EventBus.attack_requested.disconnect(_record_attempt)
	finish()


func _record_attempt() -> void:
	attempts += 1


func sample(manager: TimedEquipment, label: String) -> void:
	Input.action_press("attack")
	await physics_frames(31)
	print("F08 ", label, " warmup_compositions_us=", manager.samples)
	check(manager.samples.size() == 1, "one composition during warmup " + label)
	manager.samples.clear()
	attempts = 0
	var initial_count := slash_count
	var start := Time.get_ticks_usec()
	await physics_frames(SAMPLE_TICKS)
	var wall := Time.get_ticks_usec() - start
	Input.action_release("attack")
	var times := manager.samples.duplicate()
	var count := times.size()
	var total := 0
	for usec in times:
		total += usec
	times.sort()
	var median := 0.0
	if count > 0:
		median = (times[(count - 1) >> 1] + times[count >> 1]) / 2.0
	print("F08 ", label, " wall_us=", wall, " attempts=", attempts, " executions=", slash_count - initial_count,
		" compositions=", count, " sum_us=", total, " mean_us=", float(total) / count if count else null,
		" median_us=", median if count else null)
	check(attempts == SAMPLE_TICKS, "continuous input " + label)
	check(count == 0, "no steady-state composition " + label)
	await frames(15)
