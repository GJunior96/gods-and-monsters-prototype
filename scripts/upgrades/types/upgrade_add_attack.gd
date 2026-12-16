class_name UpgradeAddAttack
extends UpgradeData

@export var attack: AttackData

func apply(_player, manager) -> void:
	if manager.get_stack(id) > 0:
		manager.add_extra_attack(attack)
