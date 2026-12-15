class_name CooldownModifier
extends Modifier

@export var reduction: float = 0.9


func _default_type() -> ModifierType.Type:
	return ModifierType.Type.MULTIPLICATIVE


func apply(data: WeaponData) -> void:
	for i in data.attacks.size():
		var attack := _attack_for_update(data, i)
		if attack == null or attack.cooldown <= 0.0:
			continue
		match type:
			ModifierType.Type.ADDITIVE:
				attack.cooldown += reduction
			ModifierType.Type.MULTIPLICATIVE:
				attack.cooldown *= reduction
