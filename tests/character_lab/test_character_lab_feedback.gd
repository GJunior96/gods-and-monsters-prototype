extends "res://tests/support/test_case.gd"

const SHOGAR := "res://assets/characters/shogar"


func _ready() -> void:
	if not ResourceLoader.exists(CharacterFrames.config_path(SHOGAR)):
		print("SKIP Shogar assets unavailable")
		finish()
		return
	var auto_quit := get_tree().auto_accept_quit
	var lab = preload("res://tools/character_lab/character_lab.tscn").instantiate()
	add_child(lab)
	lab._select_character(lab.character_paths.find(SHOGAR))
	var preview: CharacterPreview = lab.character_preview
	var path := "user://lab_feedback_%d.tres" % Time.get_ticks_usec()
	preview.config_path = path
	var dialog: ConfirmationDialog = lab.get_node("%ConfirmLoss")
	var title: Label = lab.get_node("%Title")
	check(get_tree().auto_accept_quit == auto_quit, "embedded lab leaves host close policy alone")
	check(not title.text.ends_with("*") and lab.save_button.disabled, "initial clean state")
	var ground := preview.config.ground_y
	lab._set_ground(ground + 3)
	await frames(3)
	check(title.text.ends_with("*") and lab.character_selector.disabled, "pending indicator and switch guard")
	check(lab.status.size.y > 5 and lab.status.text == "Não salvo", "pending label has space")
	lab.save_button.pressed.emit()
	check(FileAccess.file_exists(path) and lab.status.text.contains("Shogar"), "save names character")
	check(not preview.dirty and not title.text.ends_with("*"), "saved clears indicator")
	lab._set_ground(ground + 7)
	var history := preview.edit_history
	lab.discard_button.pressed.emit()
	await frames(2)
	check(dialog.visible and dialog.dialog_text.contains("Shogar"), "discard asks for confirmation")
	check(preview.config.ground_y == ground + 7, "prompt preserves edits")
	dialog.get_cancel_button().pressed.emit()
	await frames(2)
	check(not dialog.visible and preview.dirty and preview.edit_history == history, "cancel keeps history")
	lab._set_mode(lab.Mode.COMPARE)
	lab._add_slot()
	check(lab.get_node("%Slots").get_item_text(1).ends_with("*"), "second slot marked")
	lab._request_close()
	check(dialog.visible and dialog.dialog_text.count("Shogar") == 1, "close lists shared copy once")
	dialog.get_cancel_button().pressed.emit()
	await frames(2)
	lab._select_slot(0)
	lab.discard_button.pressed.emit()
	dialog.get_ok_button().pressed.emit()
	await frames(2)
	check(not preview.dirty and preview.config.ground_y == ground + 3, "confirmed discard restores saved state")
	check(lab.previews[1].config == preview.config and not lab.previews[1].dirty, "discard updates shared slots")
	check(not title.text.ends_with("*") and not preview.edit_history.stack.has_undo(), "discard resets indicators and history")
	lab._set_ground(ground + 8)
	preview.config_path = ""
	lab._save()
	check(preview.dirty and lab.status.text.contains("Falha"), "failed save keeps work")
	lab.queue_free()
	await frames(2)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	finish()
