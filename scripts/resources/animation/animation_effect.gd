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
@export_group("Travel")
@export_range(0.0, 10000.0, 0.1, "or_greater", "suffix:px/s") var travel_speed := 100.0
@export_range(-360.0, 360.0, 0.1, "suffix:°") var travel_angle_degrees := 0.0
@export_group("Transform")
@export var offset := Vector2.ZERO
@export var scale := Vector2.ONE
@export var rotation_degrees := 0.0
@export_range(-4096, 4096) var z_index := 0


# Aliases sem armazenamento para ler configurações salvas nas etapas 6 e 7.
var preview_speed: float:
	get:
		return travel_speed
	set(value):
		travel_speed = value

var preview_angle_degrees: float:
	get:
		return travel_angle_degrees
	set(value):
		travel_angle_degrees = value


# Compatibilidade com Resources antigos que serializam follow = false.
var follow: bool:
	get:
		return placement == Placement.ATTACHED
	set(value):
		placement = Placement.ATTACHED if value else Placement.DETACHED


func travel_velocity(launch: Transform2D) -> Vector2:
	var angle := launch.get_rotation() + deg_to_rad(travel_angle_degrees)
	return Vector2.from_angle(angle) * travel_speed
