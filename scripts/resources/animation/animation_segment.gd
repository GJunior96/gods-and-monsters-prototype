
extends Resource
class_name AnimationSegment

enum SpeedInterpolation {
	CONSTANT,
	LINEAR,
	EASE_IN,
	EASE_OUT,
	EASE_IN_OUT
}

@export_group("Frames")
@export_range(1, 10000, 1) var start_frame: int = 1
@export_range(1, 10000, 1) var end_frame: int = 1
@export_range(1, 1000, 1) var repeat_count: int = 1
@export var repeat_by_duration := false
@export_range(0.01, 3600.0, 0.01) var repeat_seconds := 1.0
@export var continuous_acceleration := false

@export_group("Speed")
@export_range(0.01, 20.0, 0.01) var start_speed: float = 1.0
@export_range(0.01, 20.0, 0.01) var end_speed: float = 1.0
@export var interpolation: SpeedInterpolation = SpeedInterpolation.CONSTANT

func get_frame_count() -> int:
	return maxi(0, end_frame - start_frame + 1)

func is_valid() -> bool:
	return start_frame >= 1 \
		and end_frame >= start_frame \
		and (repeat_count >= 1 if not repeat_by_duration else repeat_seconds > 0 and is_finite(repeat_seconds)) \
		and start_speed > 0.0 and is_finite(start_speed) \
		and end_speed > 0.0 and is_finite(end_speed)


## Integral de get_speed entre 0 e t. Após o prazo mantém a velocidade final.
func integrated_speed(progress: float) -> float:
	var t := clampf(progress, 0.0, 1.0)
	var area := 0.0
	match interpolation:
		SpeedInterpolation.CONSTANT:
			return start_speed * maxf(0.0, progress)
		SpeedInterpolation.LINEAR:
			area = t * t / 2.0
		SpeedInterpolation.EASE_IN:
			area = t * t * t / 3.0
		SpeedInterpolation.EASE_OUT:
			area = t * t * (1.0 - t / 3.0)
		SpeedInterpolation.EASE_IN_OUT:
			area = t * t * t * (1.0 - t / 2.0)
	return start_speed * t + (end_speed - start_speed) * area + maxf(0, progress - 1) * end_speed

func get_speed(progress: float) -> float:
	var t: float = clampf(progress, 0.0, 1.0)

	match interpolation:
		SpeedInterpolation.CONSTANT:
			return start_speed

		SpeedInterpolation.LINEAR:
			pass

		SpeedInterpolation.EASE_IN:
			t = t * t

		SpeedInterpolation.EASE_OUT:
			t = 1.0 - pow(1.0 - t, 2.0)

		SpeedInterpolation.EASE_IN_OUT:
			t = t * t * (3.0 - 2.0 * t)

	return lerpf(start_speed, end_speed, t)
