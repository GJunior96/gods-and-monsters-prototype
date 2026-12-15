class_name Modifier
extends Resource

@export var type: ModifierType.Type = _default_type()


func _default_type() -> ModifierType.Type:
	return ModifierType.Type.ADDITIVE


func apply(_attack_data: WeaponData) -> void:
	pass


func _attack_for_update(data: WeaponData, index: int) -> AttackData:
	var attack := data.attacks[index]
	# duplicate(true) da arma preserva referências a Resources externos.
	if attack != null and not attack.resource_path.is_empty():
		attack = attack.duplicate(true)
		data.attacks[index] = attack
	return attack


func _deals_damage(policy: HitPolicy) -> bool:
	if policy is DamagePolicy:
		return true
	if policy is CompositeHitPolicy:
		for child in policy.policies:
			if _deals_damage(child):
				return true
	return false
