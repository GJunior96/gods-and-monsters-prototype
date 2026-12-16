extends "res://tests/support/test_case.gd"


func _ready() -> void:
	# Simula o retorno de load() sem provocar erros de parser no motor.
	check(not ResourceLoaderUtil._accept_resource(null, null, "missing.tres"), "null without filter")
	check(not ResourceLoaderUtil._accept_resource(null, UpgradeData.TYPE, "missing.tres"), "null with filter")
	check(not ResourceLoaderUtil._accept_resource(Resource.new(), EquipmentData.TYPE, "other.tres"), "missing TYPE")
	check(ResourceLoaderUtil._accept_resource(Resource.new(), null, "other.tres"), "unfiltered resource")

	# A pasta real mistura catálogos e Resources sem TYPE em subpastas.
	var equipment := ResourceLoaderUtil._load_resources_from_folder("res://data", EquipmentData.TYPE)
	var upgrades := ResourceLoaderUtil._load_resources_from_folder("res://data", UpgradeData.TYPE)
	check(equipment.all(func(item): return item is EquipmentData), "only equipment")
	check(upgrades.all(func(item): return item is UpgradeData), "only upgrades")
	check(load("res://data/equipment/weapons/sword_data.tres") in equipment, "nested sword")
	for file in ["damage_up", "area_up", "speed_up"]:
		check(load("res://data/upgrades/%s.tres" % file) in upgrades, file)
	finish()
