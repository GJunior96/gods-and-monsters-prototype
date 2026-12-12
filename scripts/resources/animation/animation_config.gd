
extends Resource
class_name AnimationConfig

@export_group("Animation")
@export var action_name: StringName = &"idle"
@export_range(1.0, 120.0, 1.0) var base_fps: float = 24.0
@export var loop: bool = true

@export_group("Timeline")
@export var segments: Array[AnimationSegment] = []
@export var events: Array[AnimationEvent] = []

@export_group("Anchors")
@export var anchors: Array[AnimationAnchor] = []

func get_anchor_keys(
	anchor_name: StringName,
	direction: String
) -> Array[AnimationAnchor]:
	var result: Array[AnimationAnchor] = []

	for anchor in anchors:
		if anchor == null:
			continue

		if anchor.anchor_name != anchor_name:
			continue

		if anchor.direction != direction:
			continue

		result.append(anchor)

	result.sort_custom(
		func(a: AnimationAnchor, b: AnimationAnchor) -> bool:
			return a.frame < b.frame
	)

	return result


func get_anchor_position(
	anchor_name: StringName,
	direction: String,
	frame: float
) -> Vector2:
	var keys: Array[AnimationAnchor] = get_anchor_keys(
		anchor_name,
		direction
	)

	if keys.is_empty():
		return Vector2.ZERO

	if frame <= float(keys[0].frame):
		return keys[0].position

	var last: AnimationAnchor = keys[keys.size() - 1]

	if frame >= float(last.frame):
		return last.position

	for i in range(keys.size() - 1):
		var current: AnimationAnchor = keys[i]
		var next: AnimationAnchor = keys[i + 1]

		if frame >= float(current.frame) \
		and frame <= float(next.frame):
			var duration: float = float(
				next.frame - current.frame
			)

			var t: float = (
				frame - float(current.frame)
			) / duration

			return current.position.lerp(
				next.position,
				t
			)

	return last.position
