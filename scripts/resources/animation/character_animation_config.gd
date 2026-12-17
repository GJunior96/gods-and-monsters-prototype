extends Resource
class_name CharacterAnimationConfig

@export_group("Character")
@export var character_id: StringName = &""
## Distância vertical do centro do sprite até o chão, em pixels do mundo.
## Sem calibração, o Lab estima a origem uma vez na pose inicial.
@export var ground_y: float = INF

@export var collisions: Array[AnimationCollisionSet] = []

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


# Um grupo vazio é uma substituição explícita, diferente de um grupo ausente.
func collision_group(action_name: StringName, direction: String, kind: int) -> AnimationCollisionSet:
	var action := get_animation(action_name)
	if action:
		var group := AnimationCollisionSet.find_in(action.collisions, kind, direction)
		if not group:
			group = AnimationCollisionSet.find_in(action.collisions, kind)
		if group:
			return group
	if kind == AnimationCollisionSet.Kind.HIT:
		return null
	return AnimationCollisionSet.find_in(collisions, kind)
