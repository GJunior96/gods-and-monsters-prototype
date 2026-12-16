extends Node2D


@export var enemy_scenes: Array[PackedScene]
@export var spawn_interval := 2.5
@export var spawn_distance := 400.0
@export var max_enemies := 15

var player: CharacterBody2D
var _spawn_timer: Timer
var _min_spawn_times: Dictionary[PackedScene, float] = {}

func _ready():
	process_mode = Node.PROCESS_MODE_PAUSABLE
	player = get_tree().get_first_node_in_group("player")
	_spawn_timer = Timer.new()
	_spawn_timer.name = "SpawnTimer"
	_spawn_timer.timeout.connect(_spawn_and_schedule)
	add_child(_spawn_timer)

	# If the scene starts paused, wait for the first playable frame.
	set_process(get_tree().paused)
	if not get_tree().paused:
		_spawn_and_schedule()


func _process(_delta: float) -> void:
	set_process(false)
	_spawn_and_schedule()


func _spawn_and_schedule() -> void:
	spawn_enemy()
	if _spawn_timer.is_stopped() or _spawn_timer.wait_time != spawn_interval:
		_spawn_timer.start(spawn_interval)


func spawn_enemy():
	var available = get_available_enemies()

	if available.is_empty():
		return

	var random_scene = available.pick_random()

	if EnemyManager.enemies.size() >= max_enemies:
		return


	if player == null or enemy_scenes == null:
		return

	var enemy = random_scene.instantiate()

	var difficulty = GameManager.get_difficulty_multiplier()
	enemy.setup(difficulty)
	enemy.name = "Enemy_%d" % randi()
	add_child(enemy)

	var angle = randf() * TAU
	var offset = Vector2(cos(angle), sin(angle)) * spawn_distance
	enemy.global_position = player.global_position + offset

	enemy.target = player	


func get_available_enemies():
	var available := []

	for scene in enemy_scenes:
		# Lê o valor efetivo da variante uma vez, inclusive se for adicionada em runtime.
		if not _min_spawn_times.has(scene):
			var sample: Enemy = scene.instantiate()
			_min_spawn_times[scene] = sample.min_spawn_time
			sample.free()

		if GameManager.time_survived >= _min_spawn_times[scene]:
			available.append(scene)

	return available
