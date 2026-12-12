extends Resource
class_name AnimationAnchor

@export var anchor_name: StringName = &"right_hand"
@export_enum("s", "se", "e", "ne", "n", "nw", "w", "sw") var direction: String = "s"

@export_group("Position")
@export_range(1, 10000, 1) var frame: int = 1
@export var position: Vector2 = Vector2.ZERO

@export_group("Display")
@export var rotation_degrees: float = 0.0
@export var z_index: int = 0
