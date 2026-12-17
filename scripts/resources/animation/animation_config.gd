extends Resource
class_name AnimationConfig

@export var collisions: Array[AnimationCollisionSet] = []

@export_group("Animation")
@export var action_name: StringName = &"idle"
@export_range(1.0, 120.0, 1.0) var base_fps: float = 24.0
@export var loop: bool = true

@export_group("Timeline")
@export var segments: Array[AnimationSegment] = []
@export var effects: Array[AnimationEffect] = []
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
	var pose := sample_anchor(get_anchor_keys(anchor_name, direction), frame)
	return pose.position if pose else Vector2.ZERO


class AnchorPose:
	var position: Vector2
	var rotation_degrees: float
	var z_index: int


## As chaves devem estar ordenadas pelo frame de origem. Ausência é distinta de (0, 0).
static func sample_anchor(keys: Array[AnimationAnchor], frame: float) -> AnchorPose:
	if keys.is_empty():
		return null
	var first := 0
	var last := keys.size() - 1
	while first < last:
		var mid := (first + last + 1) >> 1
		if keys[mid].frame <= frame:
			first = mid
		else:
			last = mid - 1
	var a := keys[first]
	var pose := AnchorPose.new()
	pose.position = a.position
	pose.rotation_degrees = a.rotation_degrees
	pose.z_index = a.z_index
	if frame > a.frame and first + 1 < keys.size():
		var b := keys[first + 1]
		var t := (frame - a.frame) / (b.frame - a.frame)
		pose.position = a.position.lerp(b.position, t)
		pose.rotation_degrees = rad_to_deg(lerp_angle(
			deg_to_rad(a.rotation_degrees), deg_to_rad(b.rotation_degrees), t))
	return pose


func find_effect(id: StringName) -> AnimationEffect:
	for effect in effects:
		if effect and effect.effect_id == id:
			return effect
	return null


func rename_collision_binding(previous: StringName, next: StringName, effect: bool) -> void:
	for group in collisions:
		for box in group.shapes:
			if effect and box.effect_id == previous:
				box.effect_id = next
			elif not effect and box.anchor_name == previous:
				box.anchor_name = next
