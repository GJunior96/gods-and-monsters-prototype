class_name MultiAttackModifier
extends Modifier

@export var extra_attacks: int = 1

func apply(_data: WeaponData) -> void:
	GlobalLogger.log("MultiAttackModifier indisponível. Modificador ignorado.", GlobalLogger.LogLevel.WARN)
