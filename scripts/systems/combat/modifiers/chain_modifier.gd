class_name ChainModifier
extends Modifier

@export var chains: int = 2

func apply(data: WeaponData) -> void:
	for i in data.attacks.size():
		var attack := _attack_for_update(data, i)
		if attack != null and attack.pattern is ProjectileAttack:
			attack.chain_count = chains
