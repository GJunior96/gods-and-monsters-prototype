extends Control

@onready var buttons = [
	$CenterContainer/Panel/VBoxContainer/Option1,
	$CenterContainer/Panel/VBoxContainer/Option2,
	$CenterContainer/Panel/VBoxContainer/Option3
]

var current_upgrades := []
var player
var _owns_pause := false

func _ready():
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS


func _show_upgrades(p: Player, options: Array) -> void:
	player = p
	current_upgrades = options

	for i in range(buttons.size()):
		if i < current_upgrades.size():
			var up = current_upgrades[i]
			buttons[i].visible = true
			buttons[i].text = _format_upgrade(up)
			buttons[i].pressed.connect(_on_upgrade_selected.bind(i))
		else:
			buttons[i].visible = false

	_owns_pause = not get_tree().paused
	if _owns_pause:
		get_tree().paused = true
	show()


func _on_upgrade_selected(index: int) -> void:
	if is_queued_for_deletion():
		return
	hide()
	queue_free()
	if not GameManager.is_game_over:
		player.upgrade_manager.apply_upgrade(current_upgrades[index])
	_release_pause()


func _exit_tree() -> void:
	_release_pause()


func _release_pause() -> void:
	if _owns_pause and not GameManager.is_game_over:
		get_tree().paused = false
	_owns_pause = false


func _format_upgrade(upgrade: UpgradeData) -> String:
	return "%s\n%s" % [upgrade.name, upgrade.description]
