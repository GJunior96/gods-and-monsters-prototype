class_name AnimationEffect
extends Resource

@export var effect_id: StringName
@export var scene: PackedScene
## Geometria opcional para cenas visuais com raiz Polygon2D.
@export var visual_shape: ShapeData
@export var enabled := true
@export_range(1, 100000, 1) var start_frame := 1
@export var use_seconds := false
@export_range(1, 100000, 1) var duration_frames := 1
@export_range(0.001, 3600, 0.001) var duration_seconds := 1.0
@export var repeat_policy: AnimationEvent.RepeatPolicy = AnimationEvent.RepeatPolicy.EVERY_PASS
@export var anchor_name: StringName
enum Placement { ATTACHED, DETACHED, TRAVELING }

@export var placement := Placement.ATTACHED
@export var finish_independently := false
@export var allow_overlap := false
@export_group("Preview")
@export var preview_speed := 100.0
@export var preview_angle_degrees := 0.0
@export_group("Transform")
@export var offset := Vector2.ZERO
@export var scale := Vector2.ONE
@export var rotation_degrees := 0.0
@export_range(-4096, 4096) var z_index := 0


# Compatibilidade com Resources antigos que serializam follow = false.
var follow: bool:
	get:
		return placement == Placement.ATTACHED
	set(value):
		placement = Placement.ATTACHED if value else Placement.DETACHED
