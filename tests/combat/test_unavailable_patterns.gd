extends "res://tests/support/combat_case.gd"


var signals_received := 0


func _ready() -> void:
	var player: Player = preload("res://scenes/player/player.tscn").instantiate()
	add_child(player)
	player.on_attack.connect(func(): signals_received += 1)
	var weapon: WeaponBase = player.equipment_manager.weapon_slot.equipments.front()
	var data: WeaponData = weapon.data.duplicate(true)
	var slash := data.attacks[0]
	var projectile := AttackData.new()
	projectile.attack_id = &"projectile"
	projectile.pattern = ProjectileAttack.new()
	var unbound := projectile.duplicate(true) as AttackData
	unbound.attack_id = &"missing_projectile_track"
	unbound.animation_action = &"wind_blast"
	unbound.projectile_range = 100
	unbound.projectile_lifetime = 1
	var spin := AttackData.new()
	spin.attack_id = &"spin"
	spin.pattern = AttackPatternSpin.new()
	weapon.setup(player, data)
	for attack in [projectile, unbound, spin]:
		data.attacks.assign([attack])
		data.emit_changed()
		for i in 10:
			weapon.try_attack()
		check(weapon._attack_last_times.is_empty(), "no cooldown")
		check(signals_received == 0, "no attack signal")
		attack.pattern.execute(weapon, player, attack)
	check(weapon._reported_unavailable.size() == 3, "one report per ID")
	data.attacks.assign([projectile, slash, spin])
	data.emit_changed()
	check(weapon.get_runtime_data().attacks.size() == 3, "composition retained")
	weapon.try_attack()
	weapon.try_attack()
	check(slash_count == 1 and signals_received == 1, "only slash fires")
	check(weapon._attack_last_times.keys() == [slash.attack_id], "only slash on cooldown")
	finish()
