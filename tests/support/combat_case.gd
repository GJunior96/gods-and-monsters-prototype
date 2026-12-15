extends "res://tests/support/test_case.gd"

var last_slash: SlashAttack
var slash_count := 0


func _init() -> void:
	child_entered_tree.connect(_record_slash)


func _record_slash(child: Node) -> void:
	if child is SlashAttack:
		last_slash = child
		slash_count += 1


func place_enemy(at: Vector2) -> Enemy:
	var enemy: Enemy = preload("res://scenes/enemies/enemy.tscn").instantiate()
	enemy.position = to_local(at)
	add_child(enemy)
	return enemy
