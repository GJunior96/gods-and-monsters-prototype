class_name ProjectileSpeedModifier
extends Modifier

## Aditivo em px/s ou multiplicador direto (1.5 = +50%).
@export var value := 0.0


func apply(data: WeaponData) -> void:
	for i in data.attacks.size():
		var attack := data.attacks[i]
		if not attack or not attack.pattern is ProjectileAttack \
				or not attack.animation_action or not attack.projectile_effect_id:
			continue
		attack = _attack_for_update(data, i)
		match type:
			ModifierType.Type.ADDITIVE:
				attack.projectile_speed_bonus += value
			ModifierType.Type.MULTIPLICATIVE:
				attack.projectile_speed_factor *= value
