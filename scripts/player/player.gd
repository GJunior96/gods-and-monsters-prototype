class_name Player
extends CharacterBody2D

@onready var equipment_manager = $EquipmentManager
@onready var upgrade_manager = $UpgradeManager
@onready var _body_animation := get_node_or_null("BodyAnimation") as CharacterBodyAnimation
@onready var _hurt_box: Area2D = $HurtBox

var _physical_shapes: CharacterCollisionShapes
var _hurt_shapes: CharacterCollisionShapes

# base stats -------------------------
@export var base_speed := 200.0
@export var base_max_life := 100
# ------------------------------------

var speed: float
var max_life: int
@export var starting_equipment_id: String

var life: int
var damage_cooldown := 0.5
var can_take_damage := true
var _damage_timer: Timer
var level: int = 1
var xp: int = 0
var xp_to_next_level: int = 20

# targeting vars -----------------------------
@export var target_update_interval := 0.2
var _target_timer := 0.0
var current_target: Node2D
var attack_direction: Vector2 = Vector2.RIGHT
# --------------------------------------------

# debug attack vars ----------
var show_attack_debug := true
var _debug_data_id := 0
var _debug_points := PackedVector2Array()
var _debug_range := 0.0
# ---------------------------

signal xp_changed(current, max)
signal leveled_up(new_level)
signal game_over
signal on_attack
signal on_kill
signal on_damage_taken

 
func _enter_tree() -> void:
	GameManager.register_player(game_over)


func _exit_tree() -> void:
	GameManager.unregister_player(game_over)


func _ready():
	if _body_animation and not _body_animation.current_action.is_empty():
		_physical_shapes = CharacterCollisionShapes.new(self)
		_hurt_shapes = CharacterCollisionShapes.new(_hurt_box)
		_sync_character_shapes()
		$Sprite2D.hide()
		on_attack.connect(_show_attack_pose)

	speed = base_speed
	max_life = base_max_life
	life = max_life

	_damage_timer = Timer.new()
	_damage_timer.name = "DamageTimer"
	_damage_timer.one_shot = true
	_damage_timer.process_mode = Node.PROCESS_MODE_PAUSABLE
	_damage_timer.timeout.connect(_on_damage_timer_timeout)
	add_child(_damage_timer)

	equipment_manager.setup(self)
	upgrade_manager.setup(self)
	var equipment_data = ItemDatabase.get_item(starting_equipment_id)

	equip(equipment_data)


func _process(delta):
	_target_timer += delta

	if _target_timer >= target_update_interval:
		update_target()
		_target_timer = 0.0

	if show_attack_debug and OS.is_debug_build():
		_update_attack_debug()
		queue_redraw()


func _show_attack_pose() -> void:
	_body_animation.play_pose(_body_animation.attack_pose, attack_direction)


func _physics_process(delta: float) -> void:

	handle_movement()
	if _body_animation:
		_body_animation.update_movement(velocity, delta)
	handle_attack()
	_sync_character_shapes()
	_check_contact_damage()


func _sync_character_shapes() -> void:
	if _physical_shapes:
		_physical_shapes.sync(_body_animation, AnimationCollisionSet.Kind.BODY)
		_hurt_shapes.sync(_body_animation, AnimationCollisionSet.Kind.HURT)


func _check_contact_damage() -> void:
	if not can_take_damage or get_tree().paused or is_queued_for_deletion():
		return

	for area in _hurt_box.get_overlapping_areas():
		if not area.is_in_group("enemy_hitbox") or area.is_queued_for_deletion():
			continue
		var enemy := area.get_parent() as Enemy
		if not enemy or enemy.dead or not enemy.is_inside_tree() or enemy.is_queued_for_deletion():
			continue

		take_damage(enemy.damage)
		return


func update_target():
	current_target = TargetingUtils.get_nearest_enemy(global_position)

	if current_target:
		var direction := TargetingUtils.get_direction(global_position, current_target.global_position)
		if not direction.is_zero_approx():
			attack_direction = direction


func _update_attack_debug() -> void:
	var weapons: Array = equipment_manager.weapon_slot.equipments
	var weapon := weapons.front() as WeaponBase if not weapons.is_empty() else null
	var effective := weapon.get_runtime_data() if weapon else null
	var id := effective.get_instance_id() if effective else 0
	if id == _debug_data_id:
		return
	_debug_data_id = id
	_debug_points.clear()
	if effective and not effective.attacks.is_empty():
		var shape := effective.attacks[0].hit_shape
		if shape:
			_debug_points = shape.generate()
			_debug_range = effective.attack_range


func _draw():
	if not show_attack_debug or not OS.is_debug_build() or _debug_points.size() < 3:
		return

	var aim := Transform2D(attack_direction.angle(), global_position)
	draw_set_transform_matrix(global_transform.affine_inverse() * aim)
	draw_polygon(_debug_points, [Color("#ffd90080")])
	draw_line(Vector2.ZERO, Vector2.RIGHT * _debug_range, Color.GREEN, 3) # direcao do ataque
	draw_circle(Vector2.ZERO, _debug_range, Color(1, 0, 0, 0.2)) # range do ataque


func handle_movement() -> void:
	var direction := Vector2.ZERO

	direction.x = Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left")
	direction.y = Input.get_action_strength("ui_down") - Input.get_action_strength("ui_up")

	velocity = direction.normalized() * speed
	move_and_slide()


func handle_attack() -> void:
	if Input.is_action_pressed("attack"):
		EventBus.attack_requested.emit()
		

func take_damage(amount: int):
	if not can_take_damage:
		GlobalLogger.log("PLAYER damage cooldown", GlobalLogger.LogLevel.WARN)
		return

	can_take_damage = false

	life -= amount
	on_damage_taken.emit()
	GlobalLogger.log("Player life: %s" % life)

	if life <= 0:
		game_over.emit()
		queue_free()
		return

	_damage_timer.start(damage_cooldown)


func _on_damage_timer_timeout() -> void:
	can_take_damage = true


func gain_xp(amount: int):
	xp += amount

	while xp >= xp_to_next_level:
		level_up()

	emit_signal("xp_changed", xp, xp_to_next_level)


func level_up():
	level += 1
	xp = xp - xp_to_next_level
	xp_to_next_level = int(100 * pow(1.12, level - 1))

	GlobalLogger.log("LEVELUP")

	EventBus.level_up_requested.emit(self)


func equip(data: EquipmentData) -> void:
	equipment_manager.equip(data)
