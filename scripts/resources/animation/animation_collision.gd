class_name AnimationCollision
extends Resource

@export var id: StringName
@export var enabled := true
@export var offset := Vector2.ZERO
@export var rotation_degrees := 0.0
@export var anchor_name: StringName
@export var effect_id: StringName
# Formas nativas ou ShapeData. Uma referência compartilhada aponta para o mesmo Resource.
@export var shape: Resource
# [início, fim) em frames de origem ou segundos relativos à ocorrência do efeito.
@export var windows: Array[Vector2] = []


func local_pose() -> Transform2D:
	return Transform2D(deg_to_rad(rotation_degrees), offset)


func polygon() -> PackedVector2Array:
	var points := PackedVector2Array()
	if shape is RectangleShape2D:
		var h: Vector2 = shape.size * 0.5
		return PackedVector2Array([-h, Vector2(h.x, -h.y), h, Vector2(-h.x, h.y)])
	if shape is CircleShape2D or shape is CapsuleShape2D:
		var radius: float = shape.radius
		var axis: float = maxf(0, shape.height * 0.5 - radius) if shape is CapsuleShape2D else 0.0
		for side in 2:
			for i in 17:
				if axis == 0 and i == 16:
					continue
				var angle := PI * (side + i / 16.0)
				points.append(Vector2.from_angle(angle) * radius + Vector2(0, axis if side == 0 else -axis))
	elif shape is ShapeData:
		# O gerador de arcos repete os vértices nas pontas.
		for point in shape.generate():
			if points.is_empty() or not point.is_equal_approx(points[-1]):
				points.append(point)
		if points.size() > 1 and points[0].is_equal_approx(points[-1]):
			points.remove_at(points.size() - 1)
	return points


func active_at(value: float) -> bool:
	if not enabled:
		return false
	for interval in windows:
		if value + 0.0000001 >= interval.x and value + 0.0000001 < interval.y:
			return true
	return false
