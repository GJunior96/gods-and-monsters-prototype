extends "res://tests/support/test_case.gd"


func _ready() -> void:
	var player: Player = preload("res://scenes/player/player.tscn").instantiate()
	add_child(player)
	var multi := MultiAttackModifier.new()
	multi.extra_attacks = 10
	var empty := WeaponData.new()
	multi.apply(empty)
	check(empty.attacks.is_empty(), "empty weapon")
	var sword: WeaponData = load("res://data/equipment/weapons/sword_data.tres").duplicate(true)
	var attack := sword.attacks[0]
	var damage := attack.damage
	var bonus := DamageModifier.new()
	bonus.bonus_damage = 3
	sword.modifiers.assign([multi, bonus])
	var effective: WeaponData = player.equipment_manager.get_final_weapon_data(sword)
	check(effective.attacks.size() == 1, "no extra attacks")
	check(effective.attacks[0].damage == damage + 3, "valid modifier still applied")
	check(sword.attacks == [attack] and attack.damage == damage, "original unchanged")
	finish()
