class_name SlashAttack
extends Node2D

@onready var hit_area: Area2D = $Area2D
@onready var collision: CollisionPolygon2D = $Area2D/CollisionPolygon2D

@export var is_debug := false

var data: AttackData

var _time := 0.0
var _start_rotation := 0.0
var base_rotation := 0.0
var _hit_active := false
var _window_valid := false

signal hit_detected(targets: Array)


func _ready() -> void:
	_set_hit_active(false)
	
	_time = 0.0
	queue_redraw()

	if not hit_area.area_entered.is_connected(_on_area_2d_area_entered):
		hit_area.area_entered.connect(_on_area_2d_area_entered)


func _draw() -> void:
	var points = data.shape.generate()
	draw_polygon(points, [Color.WHITE])

	# DEBUG
	if is_debug:
		draw_line(Vector2.ZERO, Vector2.RIGHT * data.shape.radius, Color.RED, 3) # frente
		draw_line(Vector2.ZERO, Vector2.UP * data.shape.radius, Color.BLUE, 2) # cima
		draw_line(Vector2.ZERO, Vector2.RIGHT * 50, Color.GREEN, 3) # direcao do ataque
		draw_circle(Vector2.ZERO, 5, Color.GREEN) # centro do slash


func _physics_process(delta: float) -> void:
	var previous := _time / data.attack_duration
	_time = minf(_time + delta, data.attack_duration)
	var progress := _time / data.attack_duration
	if _window_valid and previous < data.hit_start and progress >= data.hit_end:
		_sample_skipped_window()
	_update_pose(progress)
	_update_window(progress)
	if progress >= 1.0:
		queue_free()


func _process(_delta: float) -> void:
	# Interpola a apresentação sem avançar o relógio da colisão.
	var fraction := Engine.get_physics_interpolation_fraction()
	var visual_time := _time + fraction * get_physics_process_delta_time()
	_update_pose(minf(visual_time / data.attack_duration, 1.0))


func _update_pose(progress: float) -> void:
	var swing := lerp_angle(_start_rotation, _start_rotation + deg_to_rad(data.swing_angle), progress)
	rotation = base_rotation + swing
	modulate.a = 1.0 - progress


func _update_window(progress: float) -> void:
	var active := _window_valid and progress >= data.hit_start and progress < data.hit_end
	if active != _hit_active:
		_set_hit_active(active)


func _sample_skipped_window() -> void:
	# Amostra a pose central com as posições disponíveis neste passo de física.
	_update_pose((data.hit_start + data.hit_end) * 0.5)
	_set_hit_active(true)
	var query := PhysicsShapeQueryParameters2D.new()
	query.collision_mask = hit_area.collision_mask
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.exclude = [hit_area.get_rid()]
	var space := get_world_2d().direct_space_state
	for owner in hit_area.get_shape_owners():
		if hit_area.is_shape_owner_disabled(owner):
			continue
		query.transform = hit_area.global_transform * hit_area.shape_owner_get_transform(owner)
		for i in hit_area.shape_owner_get_shape_count(owner):
			query.shape = hit_area.shape_owner_get_shape(owner, i)
			for result in space.intersect_shape(query):
				_on_area_2d_area_entered(result.collider)
	_set_hit_active(false)


func setup(direction: Vector2, attack_data: AttackData) -> void:
	data = attack_data
	if not is_finite(data.attack_duration) or data.attack_duration <= 0.0:
		GlobalLogger.log("SlashAttack: duração inválida em %s" % data.attack_id, GlobalLogger.LogLevel.WARN)
		set_process(false)
		set_physics_process(false)
		queue_free()
		return
	base_rotation = direction.angle() + PI

	if data and data.hit_shape:
		collision.polygon = data.hit_shape.generate()
	_start_rotation = -deg_to_rad(data.swing_angle / 2)
	_window_valid = 0.0 <= data.hit_start and data.hit_start < data.hit_end and data.hit_end <= 1.0
	if not _window_valid:
		GlobalLogger.log("SlashAttack: janela inválida em %s" % data.attack_id, GlobalLogger.LogLevel.WARN)
	_update_pose(0.0)
	_update_window(0.0)


func _set_hit_active(active: bool) -> void:
	_hit_active = active
	if hit_area:
		hit_area.monitoring = active


func _on_area_2d_area_entered(area: Area2D) -> void:
	if not _hit_active:
		return
	
	var enemy = area.get_parent()

	if enemy is Enemy:
		hit_detected.emit([enemy])
