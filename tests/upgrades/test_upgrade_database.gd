extends "res://tests/support/test_case.gd"

const CATALOG := {
	"area_upgrade": preload("res://data/upgrades/area_up.tres"),
	"damage_upgrade": preload("res://data/upgrades/damage_up.tres"),
	"speed_upgrade": preload("res://data/upgrades/speed_up.tres"),
}


func _ready() -> void:
	var manager: UpgradeManager = $Player.upgrade_manager
	# A primeira consulta deve funcionar mesmo antes de abrir as ofertas.
	for id in CATALOG:
		check(UpgradeDatabase.get_by_id(id) == CATALOG[id], "original resource: " + id)

	var originals := UpgradeDatabase.upgrades
	var available := UpgradeDatabase.get_available($Player, manager)
	check(available == originals, "initial offers")
	for upgrade in available:
		check(UpgradeDatabase.get_by_id(upgrade.id) == upgrade, "offer lookup: " + upgrade.id)
	check(UpgradeDatabase.get_by_id("") == null, "empty lookup")
	check(UpgradeDatabase.get_by_id("missing_upgrade") == null, "unknown lookup")
	check(is_same(originals, UpgradeDatabase.upgrades), "catalog reused")

	test_invalid_ids(manager)
	test_rebuild(manager)
	manager.upgrades.clear()
	manager.rebuild()
	UpgradeDatabase._index_upgrades(originals.duplicate())
	finish()


func test_invalid_ids(manager: UpgradeManager) -> void:
	# Estes caminhos distinguem os Resources em memória. Nenhum arquivo é salvo.
	var first := UpgradeData.new()
	first.id = "shared"
	first.resource_path = "res://tests/upgrades/a/first.tres"
	var last := UpgradeData.new()
	last.id = first.id
	last.resource_path = "res://tests/upgrades/z.tres"
	var blank := UpgradeData.new()
	blank.id = "  "
	var empty := UpgradeData.new()

	for pair in [[last, first], [first, last]]:
		var issues := UpgradeDatabase._index_upgrades(pair + [blank, empty])
		check(issues.size() == 3, "two empty IDs and one duplicate")
		check(UpgradeDatabase.get_by_id("shared") == first, "same winner in either order")
		check(UpgradeDatabase.get_available($Player, manager) == [first], "invalid offers excluded")
		check(UpgradeDatabase.upgrades_by_id.size() == 1, "only one valid ID")
		check(blank.id == "  " and last.id == first.id, "source IDs unchanged")


func test_rebuild(manager: UpgradeManager) -> void:
	# Exercita o rebuild real sem depender de UpgradeAddModifier.
	var stat := UpgradeStat.new()
	stat.id = "test_life"
	stat.life_bonus = 7
	check(UpgradeDatabase._index_upgrades([stat]).is_empty(), "valid index")
	manager.apply_upgrade(stat)
	check(manager.get_stack(stat.id) == 1 and $Player.max_life == $Player.base_max_life + 7, "apply by ID")
	manager.rebuild()
	check($Player.max_life == $Player.base_max_life + 7, "rebuild without accumulation")
	check(UpgradeDatabase.get_available($Player, manager).is_empty(), "stack limit respected")
