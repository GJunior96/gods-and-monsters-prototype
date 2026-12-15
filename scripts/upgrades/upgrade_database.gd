extends Node

var upgrades: Array = []
var _loaded := false
var upgrades_by_id: Dictionary = {}

func _ensure_loaded() -> void:
	if _loaded:
		return

	var resources := ResourceLoaderUtil._load_resources_from_folder("res://data/upgrades", UpgradeData.TYPE)
	for issue in _index_upgrades(resources):
		push_error(issue)
	_loaded = true


func _index_upgrades(resources: Array) -> PackedStringArray:
	var issues := PackedStringArray()
	# O primeiro caminho em ordem lexicográfica vence, inclusive entre subpastas.
	resources.sort_custom(func(a: UpgradeData, b: UpgradeData): return a.resource_path < b.resource_path)
	upgrades_by_id.clear()
	for upgrade: UpgradeData in resources:
		if upgrade.id.strip_edges().is_empty():
			issues.append("Empty upgrade ID: %s" % upgrade.resource_path)
			continue
		if upgrades_by_id.has(upgrade.id):
			issues.append("Duplicate upgrade ID '%s': keeping %s, ignoring %s" % [
				upgrade.id, upgrades_by_id[upgrade.id].resource_path, upgrade.resource_path])
			continue
		upgrades_by_id[upgrade.id] = upgrade

	upgrades = upgrades_by_id.values()
	return issues


func get_available(player, manager) -> Array:
	_ensure_loaded()

	var result := []

	for upgrade in upgrades:
		if upgrade.can_offer(player, manager):
			result.append(upgrade)

	return result


func get_by_id(id: String) -> UpgradeData:
	_ensure_loaded()
	return upgrades_by_id.get(id)
