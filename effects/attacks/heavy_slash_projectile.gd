class_name HeavySlashProjectile
extends SlashAttack

var direction: Vector2 = Vector2.ZERO

@export var speed: float = 450.0


func setup(dir, attack):
	direction = dir
	super.setup(dir, attack)


func _process(delta):
	global_position += direction * speed * delta
	super._process(delta)


