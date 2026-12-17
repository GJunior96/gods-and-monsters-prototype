class_name AttackExecution
extends Node

## Vida de uma única execução vinculada. Não persiste estado no ataque ou no padrão.
var attack: AttackData
var direction: Vector2
var clock: CharacterAnimationPlayer
var _body: CharacterBodyAnimation


static func launch(actor: Node2D, data: AttackData, aim: Vector2) -> AttackExecution:
	var body := actor.get_node_or_null("BodyAnimation") as CharacterBodyAnimation
	if not body:
		return null
	var timeline := body.create_timeline(data.animation_action, aim)
	if not timeline:
		return null
	var instance := AttackExecution.new()
	instance.attack = data
	instance.direction = aim.normalized()
	instance.clock = timeline
	timeline.finished.connect(instance._finish)
	instance._body = body
	# Atualizar antes da apresentação do ator, inclusive quando outra pose tem prioridade.
	instance.process_physics_priority = actor.process_physics_priority - 1
	actor.add_child(instance)
	body.request_pose(timeline, data.pose_priority)
	return instance


func _physics_process(delta: float) -> void:
	clock.advance(delta)


func _finish() -> void:
	_release()
	queue_free()


func _release() -> void:
	if is_instance_valid(_body):
		_body.release_pose(clock)
	_body = null


func _exit_tree() -> void:
	_release()
