class_name AreaModifier
extends Modifier

@export var bonus_radius: float

func apply(data: WeaponData) -> void:
	var updated := {}
	for i in data.attacks.size():
		var attack := _attack_for_update(data, i)
		if attack != null:
			attack.shape = _update_radius(attack.shape, updated)
			attack.hit_shape = _update_radius(attack.hit_shape, updated)


func _update_radius(shape: ShapeData, updated: Dictionary) -> ShapeData:
	if not (shape is ArcShapeData or shape is ConeShapeData):
		return shape
	# A mesma forma pode servir ao desenho e à colisão de vários ataques.
	if not updated.has(shape):
		var effective := shape
		if not shape.resource_path.is_empty():
			effective = shape.duplicate()
		effective.radius += bonus_radius
		updated[shape] = effective
	return updated[shape]
