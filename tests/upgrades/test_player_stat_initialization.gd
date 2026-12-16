extends "res://tests/support/test_case.gd"


const PLAYER := preload("res://scenes/player/player.tscn")


func _ready() -> void:
	var defaults: Player = PLAYER.instantiate()
	add_child(defaults)
	check(defaults.speed == 200.0 and defaults.max_life == 100 and defaults.life == 100, "defaults")
	var player: Player = PLAYER.instantiate()
	player.base_speed = 321.5
	player.base_max_life = 150
	add_child(player)
	check(player.speed == 321.5 and player.max_life == 150 and player.life == 150, "scene overrides")
	player.take_damage(17)
	var manager: UpgradeManager = player.upgrade_manager
	var stat := UpgradeStat.new()
	stat.id = "stats"
	stat.life_bonus = 5
	stat.speed_bonus = 2.0
	stat.max_stacks = 2
	UpgradeDatabase.get_available(player, manager)
	var catalog := UpgradeDatabase.upgrades
	UpgradeDatabase._index_upgrades([stat])
	for stacks in [1, 2]:
		manager.apply_upgrade(stat)
		manager.rebuild()
		manager.rebuild()
		check(player.speed == 321.5 + stacks * 2 and player.max_life == 150 + stacks * 5, "stats by stack")
		check(player.life == 133, "no healing on rebuild")
	manager.upgrades.clear()
	manager.rebuild()
	UpgradeDatabase._index_upgrades(catalog)
	finish()
