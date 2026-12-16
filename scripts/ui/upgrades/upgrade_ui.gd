extends Control

@onready var buttons = [
	$CenterContainer/Panel/VBoxContainer/Option1,
	$CenterContainer/Panel/VBoxContainer/Option2,
	$CenterContainer/Panel/VBoxContainer/Option3
]

var current_upgrades := []
var player
var _owns_pause := false
var _pending_levels := 0

func _ready():
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in buttons.size():
		buttons[i].pressed.connect(_on_upgrade_selected.bind(i))


func _show_upgrades(p: Player, options: Array) -> void:
	player = p
	player.tree_exiting.connect(_close, CONNECT_ONE_SHOT)
	GameManager.request_game_over_screen.connect(_close.unbind(1), CONNECT_ONE_SHOT)
	_owns_pause = not get_tree().paused
	if _owns_pause:
		get_tree().paused = true
	_present(options)


func _queue_level() -> void:
	_pending_levels += 1


func _present(options: Array) -> void:
	if is_queued_for_deletion() or not is_inside_tree():
		return
	current_upgrades = options

	for i in range(buttons.size()):
		if i < current_upgrades.size():
			var up = current_upgrades[i]
			buttons[i].visible = true
			buttons[i].text = _format_upgrade(up)
		else:
			buttons[i].visible = false
	show()


func _on_upgrade_selected(index: int) -> void:
	if is_queued_for_deletion() or not visible or index >= current_upgrades.size():
		return
	hide()
	if GameManager.is_game_over or player.is_queued_for_deletion():
		_close()
		return
	player.upgrade_manager.apply_upgrade(current_upgrades[index])
	if _pending_levels > 0:
		_pending_levels -= 1
		var options := UpgradeRoll.roll_upgrades(player)
		if not options.is_empty():
			# Evita que um segundo sinal do mesmo clique escolha a próxima oferta.
			_present.call_deferred(options)
			return
	_close()


func _close() -> void:
	hide()
	queue_free()
	_release_pause()


func _exit_tree() -> void:
	_release_pause()


func _release_pause() -> void:
	if _owns_pause and is_inside_tree() and not GameManager.is_game_over:
		get_tree().paused = false
	_owns_pause = false


func _format_upgrade(upgrade: UpgradeData) -> String:
	return "%s\n%s" % [upgrade.name, upgrade.description]
