class_name SplitModifier
extends Modifier

@export var count: int = 2
@export var angle: float = 15.0

func apply(data: WeaponData) -> void:
	for i in data.attacks.size():
		var attack := _attack_for_update(data, i)
		if attack != null and attack.pattern is ProjectileAttack:
			attack.split_count = count
			attack.split_angle = angle
