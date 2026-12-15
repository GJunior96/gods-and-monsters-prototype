extends "res://tests/support/combat_case.gd"

const RecordingWeapon := preload("res://tests/support/recording_weapon.gd")

@onready var player: Player = $Player
@onready var weapon: WeaponBase = player.equipment_manager.weapon_slot.equipments[0]

var shots: Array[int] = []


func _ready() -> void:
	var original_hz := Engine.physics_ticks_per_second
	if scenario.is_valid_int():
		Engine.physics_ticks_per_second = scenario.to_int()
	test_exact_intervals()
	test_modified_interval()
	player.on_attack.connect(func(): shots.append(weapon._clock_usec))
	await physics_frames(2)
	await test_pause_and_upgrade()
	await test_continuous_input(450_000)
	player.upgrade_manager.upgrades.clear()
	player.upgrade_manager.rebuild()
	await test_continuous_input(500_000)
	Engine.physics_ticks_per_second = original_hz
	finish()


func make_probe(cooldown: float) -> RecordingWeapon:
	var data := WeaponData.new()
	var attack := AttackData.new()
	attack.attack_id = &"probe"
	attack.cooldown = cooldown
	attack.pattern = RecordingWeapon.Pattern.new()
	data.attacks.append(attack)
	var probe := RecordingWeapon.new()
	add_child(probe)
	probe.setup(player, data)
	return probe


func test_exact_intervals() -> void:
	for usec in [450_000, 500_000, 30_000_000]:
		var probe := make_probe(usec / 1_000_000.0)
		probe.simulate_elapsed(0.112)
		probe.try_attack()
		check(probe.executed == [&"probe"], "immediate first shot")
		probe.simulate_elapsed((usec - 1) / 1_000_000.0)
		probe.try_attack()
		check(probe.executed.is_empty(), "blocked one microsecond before %d" % usec)
		probe.simulate_elapsed(0.000001)
		probe.try_attack()
		check(probe.executed == [&"probe"], "exact boundary %d" % usec)
		probe.queue_free()
	for hz in [30, 60, 120]:
		var probe := make_probe(30.0)
		probe.try_attack()
		for tick in 30 * hz - 1:
			probe.simulate_elapsed(1.0 / hz)
		probe.try_attack()
		check(probe.executed.is_empty(), "last tick before 30 s at %d Hz" % hz)
		probe.simulate_elapsed(1.0 / hz)
		probe.try_attack()
		check(probe._clock_usec == 30_000_000 and probe.executed == [&"probe"], "30 s at %d Hz" % hz)
		probe.queue_free()


func test_modified_interval() -> void:
	var probe := make_probe(0.5)
	probe.try_attack()
	probe.simulate_elapsed(0.3)
	var slower := CooldownModifier.new()
	slower.reduction = 2.0
	player.upgrade_manager.add_modifier(slower)
	probe.simulate_elapsed(0.2)
	probe.try_attack()
	check(probe.executed.is_empty(), "longer cooldown blocks at old deadline")
	probe.simulate_elapsed(0.5)
	probe.try_attack()
	check(probe.executed == [&"probe"], "increased cooldown preserves elapsed time")
	probe.simulate_elapsed(0.6)
	player.upgrade_manager.rebuild()
	probe.try_attack()
	check(probe.executed == [&"probe"], "shorter cooldown already satisfied")
	probe.queue_free()


func test_pause_and_upgrade() -> void:
	var tree := get_tree()
	var hz := Engine.physics_ticks_per_second
	tree.paused = true
	weapon.try_attack()
	check(shots.is_empty() and weapon._attack_last_times.is_empty(), "pause blocks first shot")
	tree.paused = false
	weapon.try_attack()
	check(shots.size() == 1, "first real slash")
	var slash := last_slash
	var fired := weapon._clock_usec
	for i in 2:
		var progress := slash._time
		var clock := weapon._clock_usec
		tree.paused = true
		await physics_frames(hz)
		weapon.try_attack()
		check(weapon._clock_usec == clock and slash._time == progress, "pause freezes F07 and F10")
		tree.paused = false
		weapon.try_attack()
		check(shots.size() == 1, "no immediate attack after pause")
		await physics_frames(1)
	var elapsed_ticks := roundi(hz * 0.3)
	await physics_frames(elapsed_ticks - 2)
	check(weapon._clock_usec - fired == 300_000, "300 ms before level up")
	player.gain_xp(player.xp_to_next_level)
	var menu = $UI.get_child(0)
	check(tree.paused, "real upgrade pause")
	await physics_frames(hz)
	for i in menu.current_upgrades.size():
		if menu.current_upgrades[i].id == "speed_upgrade":
			menu.buttons[i].pressed.emit()
			break
	check(not tree.paused and player.upgrade_manager.get_stack("speed_upgrade") == 1, "speed acquired")
	check(weapon._clock_usec - fired == 300_000, "upgrade preserves 300 ms")
	var ready_tick := ceili(hz * 0.45)
	await physics_frames(ready_tick - elapsed_ticks - 1)
	weapon.try_attack()
	check(shots.size() == 1, "blocked until upgraded interval")
	await physics_frames(1)
	weapon.try_attack()
	check(shots.size() == 2 and is_equal_approx(weapon.get_runtime_data().attacks[0].cooldown, 0.45),
		"available at first eligible physics tick")


func test_continuous_input(interval_usec: int) -> void:
	var hz := Engine.physics_ticks_per_second
	var ticks := ceili(interval_usec * hz / 1_000_000.0)
	await physics_frames(hz)
	shots.clear()
	var start := weapon._clock_usec
	# Arredonda o instante absoluto uma só vez, conservando a fase do passo inicial.
	var start_tick := roundi(start * hz / 1_000_000.0)
	Input.action_press("attack")
	await physics_frames(ticks * 3 + 1)
	Input.action_release("attack")
	print("CADENCE hz=", hz, " interval_us=", interval_usec, " start=", start, " shots=", shots)
	check(shots.size() == 4, "four shots under continuous input")
	for i in shots.size():
		var expected := roundi((start_tick + 1 + ticks * i) * 1_000_000.0 / hz)
		check(shots[i] == expected, "clock updated before input, shot %d" % i)
