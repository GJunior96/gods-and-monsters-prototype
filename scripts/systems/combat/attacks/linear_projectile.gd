class_name LinearProjectile
extends Node2D

var hits: AttackHits
var launch: Transform2D
var velocity: Vector2
var launch_time: float
var age := 0.0
var duration: float


func setup(actor: Node2D, pose: Transform2D, motion: Vector2, start: float, attack: AttackData) -> void:
	launch = pose
	velocity = motion
	launch_time = start
	duration = minf(attack.projectile_lifetime, attack.projectile_range / velocity.length())
	top_level = true
	# Depois da ação, avançar antes da apresentação. Durante a ação só a timeline avança.
	process_physics_priority = actor.process_physics_priority - 2
	actor.add_child(self)
	global_transform = launch
	set_physics_process(false)


func sample(seconds: float) -> void:
	var previous := age
	age = clampf(seconds, 0.0, duration)
	global_position = launch.origin + velocity * age
	if hits:
		hits.sample_projectile(launch, velocity, previous, age)
	if age + 1e-10 >= duration:
		queue_free()


func _physics_process(delta: float) -> void:
	sample(age + delta)
