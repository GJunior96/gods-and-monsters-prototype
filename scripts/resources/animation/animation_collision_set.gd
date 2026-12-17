class_name AnimationCollisionSet
extends Resource

enum Kind { BODY, HURT, HIT }

@export var kind := Kind.BODY
@export var direction := ""
@export var shapes: Array[AnimationCollision] = []


static func find_in(groups: Array[AnimationCollisionSet], category: int, facing := "") -> AnimationCollisionSet:
	for group in groups:
		if group and group.kind == category and group.direction == facing:
			return group
	return null
