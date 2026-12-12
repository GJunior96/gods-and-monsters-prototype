extends Resource
class_name CharacterAnimationConfig

@export_group("Character")
@export var character_id: StringName = &""

@export_group("Animations")
@export var animations: Array[AnimationConfig] = []

func get_animation(
	action_name: StringName
) -> AnimationConfig:
	for animation in animations:
		if animation == null:
			continue

		if animation.action_name == action_name:
			return animation

	return null


func has_animation(action_name: StringName) -> bool:
	return get_animation(action_name) != null
