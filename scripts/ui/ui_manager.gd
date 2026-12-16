extends Node


@onready var ui_layer = $"../UI"
var _active_offer: Control

func _ready():
	EventBus.level_up_requested.connect(_on_level_up)


func _on_level_up(player):
	if GameManager.is_game_over:
		return
	if is_instance_valid(_active_offer) and not _active_offer.is_queued_for_deletion():
		_active_offer._queue_level()
		return

	var options := UpgradeRoll.roll_upgrades(player)
	if options.is_empty():
		return

	var ui = preload("res://scenes/ui/UpgradeUI.tscn").instantiate()
	_active_offer = ui
	ui_layer.add_child(ui)
	ui.tree_exiting.connect(_clear_offer.bind(ui), CONNECT_ONE_SHOT)
	ui._show_upgrades(player, options)


func _clear_offer(ui: Control) -> void:
	if _active_offer == ui:
		_active_offer = null
