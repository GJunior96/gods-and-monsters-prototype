extends "res://tests/support/test_case.gd"

const UNLOCK := {"enemy.tscn": 0, "enemyFast.tscn": 60, "enemyTank.tscn": 120}
var counts := {}


func _ready() -> void:
	for child in $EnemySpawner.get_children():
		record(child)
	$EnemySpawner.child_entered_tree.connect(record)


func record(child: Node) -> void:
	if child is Enemy:
		var kind := child.scene_file_path.get_file()
		check(GameManager.time_survived >= UNLOCK[kind], "early spawn " + kind)
		counts[kind] = counts.get(kind, 0) + 1


func _physics_process(_delta: float) -> void:
	# Libera vagas sem alterar o relógio, o limite ou a seleção do spawner.
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not enemy.dead and enemy.global_position.distance_to($Player.global_position) < 220:
			enemy.take_damage(enemy.life)
	if GameManager.time_survived >= 180:
		check(counts.has_all(UNLOCK.keys()) and $Player.life == 100, "natural spawns " + str(counts))
		finish()
