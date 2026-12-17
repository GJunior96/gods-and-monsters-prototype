extends RefCounted

# Cada versão mantém uma única cópia do grafo de configuração, sem nós de execução.
# O cursor separado evita que a pilha retenha o próprio histórico ou o Lab.
class Cursor:
	var config: CharacterAnimationConfig

var stack := UndoRedo.new()
var pending := ""
var _cursor := Cursor.new()
var _saved: CharacterAnimationConfig


func _init(config: CharacterAnimationConfig) -> void:
	stack.max_steps = 100
	_cursor.config = _snapshot(config)
	mark_saved()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		stack.free()


func _snapshot(config: CharacterAnimationConfig) -> CharacterAnimationConfig:
	# A cópia de trabalho já isolou as formas externas. Preservar cenas e texturas.
	return config.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL) as CharacterAnimationConfig


func mark_saved() -> void:
	_saved = _cursor.config


func dirty() -> bool:
	return not pending.is_empty() or _cursor.config != _saved


func commit(config: CharacterAnimationConfig) -> void:
	if pending.is_empty():
		return
	stack.create_action(pending)
	stack.add_undo_property(_cursor, &"config", _cursor.config)
	stack.add_do_property(_cursor, &"config", _snapshot(config))
	stack.commit_action()
	pending = ""


func working_copy() -> CharacterAnimationConfig:
	return _snapshot(_cursor.config)
