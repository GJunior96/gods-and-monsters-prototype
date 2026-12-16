class_name WeaponData
extends EquipmentData

@export var weapon_scene: PackedScene
#@export var attack_pattern: AttackPattern
@export var attacks: Array[AttackData]

#@export var cooldown: float = 0.5
@export var attack_range: float = 80
@export var modifiers: Array[Modifier]

@export var projectile_scene: PackedScene


func create_instance(player) -> EquipmentBase:
	if weapon_scene == null or not weapon_scene.can_instantiate():
		return null
	var weapon := weapon_scene.instantiate()
	if not weapon is WeaponBase:
		if weapon != null:
			weapon.free()
		return null
	weapon.setup(player, self)
	return weapon
