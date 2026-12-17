extends "res://tests/combat/test_linear_projectile.gd"

const SPEED := preload("res://tests/upgrades/projectile_speed_up.tres")


func _ready() -> void:
	UpgradeDatabase.get_by_id(SPEED.id)
	var catalog := UpgradeDatabase.upgrades
	var extra := UpgradeAddAttack.new()
	extra.id = "extra_gust"
	extra.attack = _projectile(&"additional")
	var bonus := UpgradeAddModifier.new()
	bonus.id = "bonus"
	bonus.modifier = _modifier(10)
	check(UpgradeDatabase._index_upgrades([SPEED, extra, bonus]).is_empty(), "test catalog")
	if scenario != "manual":
		_test_composition(extra, bonus)
	if ResourceLoader.exists(CharacterFrames.config_path(SHOGAR)):
		_setup_actor()
		await _test_upgrade()
	else:
		print("SKIP Shogar assets unavailable")
	UpgradeDatabase._index_upgrades(catalog.duplicate())
	if scenario != "manual":
		finish()


func _projectile(id: StringName) -> AttackData:
	var data := AttackData.new()
	data.attack_id = id
	data.pattern = ProjectileAttack.new()
	data.animation_action = &"wind_blast"
	data.projectile_effect_id = &"gust"
	return data


func _modifier(value: float, multiply := false) -> ProjectileSpeedModifier:
	var mod := ProjectileSpeedModifier.new()
	mod.value = value
	if multiply:
		mod.type = ModifierType.Type.MULTIPLICATIVE
	return mod


func _test_composition(extra: UpgradeAddAttack, bonus: UpgradeAddModifier) -> void:
	var player := preload("res://scenes/player/player.tscn").instantiate() as Player
	add_child(player)
	var manager: UpgradeManager = player.upgrade_manager
	var track := AnimationEffect.new()
	track.travel_speed = 140
	var data := WeaponData.new()
	var base := _projectile(&"original")
	base.resource_path = "res://tests/upgrades/virtual_projectile.tres"
	var melee := _projectile(&"slash")
	melee.pattern = MeleeAttack.new()
	data.attacks.assign([base, melee])
	data.modifiers.assign([_modifier(3, true), _modifier(20)])
	manager.apply_upgrade(SPEED)
	manager.apply_upgrade(extra)
	manager.apply_upgrade(bonus)
	manager.apply_upgrade(SPEED)
	for i in 3:
		manager.rebuild()
		var attacks: Array[AttackData] = player.equipment_manager.get_final_weapon_data(data).attacks
		check(attacks[0].effective_projectile_speed(track) == 2040, "(140 + 20 + 10) * 3 * 2 * 2")
		check(attacks[1].effective_projectile_speed(track) == 140, "unaffected melee")
		check(attacks[2].effective_projectile_speed(track) == 600, "global only on extra")
		check(base.effective_projectile_speed(track) == 140 and extra.attack.effective_projectile_speed(track) == 140, "originals intact")
	player.free()


func _test_upgrade() -> void:
	if scenario == "manual":
		await physics_frames(60)
	weapon.try_attack()
	var first := active
	var stamp := weapon._attack_last_times[attack.attack_id]
	actor.upgrade_manager.apply_upgrade(SPEED)
	weapon.try_attack()
	check(active == first and signals_received == 1 and weapon._attack_last_times[attack.attack_id] == stamp, "cooldown retained")
	await physics_frames(16)
	var normal := first.projectiles[1] as LinearProjectile
	check(normal.velocity.distance_to(Vector2(140, 0)) < 0.001, "upgrade before release preserves pending shot")
	var duration := first.clock.cycle_duration()
	await physics_frames(145)
	weapon.try_attack()
	await physics_frames(16)
	var fast := active.projectiles[1] as LinearProjectile
	var visual: CharacterEffectPlayer.Instance = active.effects.instances[fx]
	check(fast.velocity.distance_to(Vector2(280, 0)) < 0.001, "next shot faster")
	check(is_equal_approx(fast.duration, 0.75) and is_equal_approx(fast.duration * fast.velocity.length(), 210), "fixed range")
	check(is_equal_approx(active.clock.cycle_duration(), duration) and is_equal_approx(visual.last_age, fast.age), "body and internal clock unchanged")
	check(fx.travel_speed == 140 and fx.duration_seconds == 2 and attack.projectile_speed_factor == 1, "base resources intact")
	await physics_frames(45)
	check(not is_instance_valid(fast) and is_instance_valid(visual.root), "visual survives range limit")
	await physics_frames(70)
	check(not is_instance_valid(visual.root), "visual ends on original schedule")
	if scenario == "manual":
		return
	weapon.data.modifiers.assign([_modifier(-140)])
	weapon.data.emit_changed()
	await physics_frames(25)
	weapon.try_attack()
	check(signals_received == 2, "nonpositive speed rejected")
