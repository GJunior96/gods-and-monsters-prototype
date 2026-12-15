class_name CritModifier
extends Modifier

@export var chance: float = 0.2
@export var multiplier: float = 2.0


func apply(data: WeaponData) -> void:
	for i in data.attacks.size():
		var attack := _attack_for_update(data, i)
		if attack != null and _deals_damage(attack.hit_policy):
			attack.crit_chance += chance
			attack.crit_multiplier *= multiplier
