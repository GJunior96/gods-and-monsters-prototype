extends CanvasLayer

var time_label: Label

signal restart_game

func _enter_tree() -> void:
	time_label = $VBoxContainer/TimeLabel
	visible = false
	GameManager.register_game_over_ui(restart_game, display)


func _exit_tree() -> void:
	GameManager.unregister_game_over_ui(restart_game, display)


func display(time_survived):
	visible = true
	time_label.text = "Tempo: %.2f" % time_survived


func _on_restart_pressed():
	restart_game.emit()
