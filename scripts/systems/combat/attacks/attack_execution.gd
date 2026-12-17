class_name AttackExecution
extends Node

## Vida de uma única execução vinculada. Não persiste estado no ataque ou no padrão.
var attack: AttackData
var direction: Vector2
var clock: CharacterAnimationPlayer
var effects := CharacterEffectPlayer.new()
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
	instance._body = body
	# Atualizar antes da apresentação do ator, inclusive quando outra pose tem prioridade.
	instance.process_physics_priority = actor.process_physics_priority - 1
	actor.add_child(instance)
	body.request_pose(timeline, data.pose_priority)
	instance.effects.sync(body, timeline, timeline.action_config())
	return instance


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_body):
		queue_free()
		return
	clock.advance(delta)
	effects.sync(_body, clock, clock.action_config())
	if clock.elapsed >= clock.cycle_duration():
		effects.end_action(_body.effects, clock.overflow_seconds)
		_release()
		queue_free()


func _release() -> void:
	if is_instance_valid(_body):
		_body.release_pose(clock)
	_body = null


func _exit_tree() -> void:
	effects.clear()
	_release()
