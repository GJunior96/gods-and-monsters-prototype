class_name ResourceLoaderUtil
extends Node

static func _load_resources_from_folder(path: String, type_check = null) -> Array:
	var result := []

	var dir = DirAccess.open(path)
	if dir == null:
		push_error("Folder not found: " + path)
		return result
	
	# O ResourceLoader lista os caminhos lógicos mesmo quando o PCK contém .tres.remap.
	for file in ResourceLoader.list_directory(path):
		if file.ends_with("/"):
			result += _load_resources_from_folder(path.path_join(file.trim_suffix("/")), type_check)
			continue
		if file.ends_with(".tres"):
			var file_path := path.path_join(file)
			var res := load(file_path)
			if _accept_resource(res, type_check, file_path):
				result.append(res)

	return result


static func _accept_resource(res: Resource, type_check, path: String) -> bool:
	if res == null:
		GlobalLogger.log("Falha ao carregar " + path, GlobalLogger.LogLevel.WARN)
		return false
	if type_check == null:
		return true
	if type_check == EquipmentData.TYPE and res is EquipmentData:
		return true
	if type_check == UpgradeData.TYPE and res is UpgradeData:
		return true
	GlobalLogger.log("Resource ignorado em %s (esperado %s)" % [path, type_check], GlobalLogger.LogLevel.WARN)
	return false
