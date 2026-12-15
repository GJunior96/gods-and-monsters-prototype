class_name DamageModifier
extends Modifier

@export var bonus_damage: int
@export var type: ModifierType.Type = ModifierType.Type.ADDITIVE

func apply(data: WeaponData) -> void:
	for i in data.attacks.size():
		var attack := _attack_for_update(data, i)
		if attack == null or not _deals_damage(attack.hit_policy):
			continue
		match type:
			ModifierType.Type.ADDITIVE:
				attack.damage += bonus_damage
			ModifierType.Type.MULTIPLICATIVE:
				attack.damage *= bonus_damage
