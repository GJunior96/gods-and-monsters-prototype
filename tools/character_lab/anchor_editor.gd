extends VBoxContainer

signal anchors_changed
signal paused
signal anchor_selected

@onready var overlay = %AnchorOverlay
@onready var timeline = %Timeline
var preview: CharacterPreview
var selected: StringName
var _names: Array[StringName] = []
var _keys: Array[AnimationAnchor] = []
var _has_other_direction := false
var _editable := false
var _show_game := false
var _show_editor := true
var _game := false
var _previous_frame := -1
var selected_key := 0


func _ready() -> void:
	for field in [%KeyFrame, %AnchorX, %AnchorY, %AnchorAngle, %AnchorLayer]:
		field.get_line_edit().focus_entered.connect(_pause_at_frame)
	%NewAnchor.pressed.connect(_create)
	%NewAnchorName.text_submitted.connect(func(_text: String): _create())
	%RenameAnchor.pressed.connect(_rename)
	%AnchorName.text_submitted.connect(func(_text: String): _rename())
	%AnchorList.item_selected.connect(func(i: int): select_anchor(_names[i]))
	%CloseAnchor.pressed.connect(clear_selection)
	%AddKey.pressed.connect(_add_key)
	%DeleteKey.pressed.connect(_remove_key)
	%DeleteAnchor.pressed.connect(_confirm_remove)
	%ConfirmDeleteAnchor.confirmed.connect(_remove_anchor)
	%ShowAnchors.toggled.connect(_show_markers)
	%AnchorVisible.toggled.connect(_show_selected)
	%KeyFrame.value_changed.connect(_move_key)
	%AnchorX.value_changed.connect(_change.bind(&"x"))
	%AnchorY.value_changed.connect(_change.bind(&"y"))
	%AnchorAngle.value_changed.connect(_change.bind(&"rotation_degrees"))
	%AnchorLayer.value_changed.connect(_change.bind(&"z_index"))
	overlay.picked.connect(select_anchor)
	overlay.moved.connect(_change.bind(&"position"))
	timeline.anchor_picked.connect(select_anchor)
	timeline.segment_picked.connect(clear_selection)


func bind_preview(item: CharacterPreview, editing: bool, game: bool) -> void:
	clear_selection()
	preview = item
	_game = game
	_editable = editing and not item.config_path.is_empty() and item.get_frame_count() > 0
	%AnchorTools.visible = editing
	%NewAnchor.disabled = not _editable
	%NewAnchorName.clear()
	overlay.active = item
	overlay.editable = _editable
	overlay.visible = _show_game if game else _show_editor
	%ShowAnchors.set_pressed_no_signal(overlay.visible)
	_reload()


func _reload() -> void:
	_names.clear()
	_keys.clear()
	_has_other_direction = false
	%AnchorList.clear()
	var action := preview.config.get_animation(preview.current_action)
	if action:
		for key in action.anchors:
			if key and not _names.has(key.anchor_name):
				_names.append(key.anchor_name)
			if key and key.anchor_name == selected and key.direction != preview.current_direction:
				_has_other_direction = true
		if selected:
			_keys = action.get_anchor_keys(selected, preview.current_direction)
	_names.sort()
	for id in _names:
		var missing := preview.player.get_anchor(id) == null
		%AnchorList.add_item(str(id) + ("  ·  —" if missing else ""))
	if _names.has(selected):
		%AnchorList.select(_names.find(selected))
	%AnchorList.visible = not _names.is_empty()
	timeline.set_anchor_tracks(_names, selected)
	_previous_frame = -1
	_sync()


func clear_selection() -> void:
	selected_key = 0
	overlay.cancel_drag()
	selected = &""
	overlay.selected = selected
	%AnchorInspector.hide()
	%AnchorNotice.text = ""
	%AnchorList.deselect_all()
	_keys.clear()
	if not %GameSettings.visible and not %SegmentInspector.visible:
		%EditSettings.show()
		%InspectorTitle.text = "INSPECTOR"
	timeline.highlight_anchor(selected)


func select_anchor(id: StringName) -> void:
	selected_key = 0
	if not _editable or not _names.has(id):
		return
	anchor_selected.emit()
	timeline._select(null)
	selected = id
	overlay.selected = id
	%AnchorNotice.text = ""
	%EditSettings.hide()
	%AnchorInspector.show()
	%InspectorTitle.text = "ÂNCORA"
	%AnchorContext.text = "%s  ·  %s" % [preview.current_action, preview.current_direction.to_upper()]
	%AnchorName.text = str(id)
	%AnchorVisible.set_pressed_no_signal(not overlay.is_hidden(preview, id))
	%KeyFrame.max_value = preview.get_frame_count()
	_reload()


func select_key(frame: int) -> void:
	selected_key = frame
	_sync()
	timeline.queue_redraw()


func _pause_at_frame() -> void:
	if not preview:
		return
	preview.player.seek(selected_key if selected_key else preview.player.source_frame())
	selected_key = 0
	paused.emit()


func _show_markers(enabled: bool) -> void:
	if _game:
		_show_game = enabled
	else:
		_show_editor = enabled
	overlay.visible = enabled


func _show_selected(enabled: bool) -> void:
	var id: Array = overlay.visibility_id(preview, selected)
	if enabled:
		overlay.hidden_names.erase(id)
	else:
		overlay.hidden_names[id] = true


func _process(_delta: float) -> void:
	if selected and (preview.is_playing() or _previous_frame != preview.player.source_frame()):
		_sync()


func _current_key() -> AnimationAnchor:
	for key in _keys:
		if key.frame == (selected_key if selected_key else preview.player.source_frame()):
			return key
	return null


func _sync() -> void:
	if not selected:
		return
	_previous_frame = preview.player.source_frame()
	var frame := selected_key if selected_key else _previous_frame
	var pose := AnimationConfig.sample_anchor(_keys, frame) if selected_key else preview.player.get_anchor(selected)
	var keyed := _current_key() != null
	var state := "Chave" if keyed else ("Interpolado" if pose else "Sem chave nesta direção")
	if selected_key:
		state = "Chave selecionada"
	%KeyState.text = "Frame %d · %s" % [frame, state]
	%KeyFrame.set_value_no_signal(frame)
	%KeyFrame.editable = keyed
	%DeleteKey.disabled = not keyed or _last_key()
	%DeleteKey.tooltip_text = "Para remover a última chave, exclua a âncora." if _last_key() else ""
	%AddKey.disabled = keyed
	%AnchorX.set_value_no_signal(pose.position.x if pose else 0)
	%AnchorY.set_value_no_signal(pose.position.y if pose else 0)
	%AnchorAngle.set_value_no_signal(pose.rotation_degrees if pose else 0)
	%AnchorLayer.set_value_no_signal(pose.z_index if pose else 0)


func _all_keys() -> Array[AnimationAnchor]:
	var result: Array[AnimationAnchor] = []
	var action := preview.config.get_animation(preview.current_action)
	if action:
		result.assign(action.anchors)
	return result


func _last_key() -> bool:
	return _keys.size() == 1 and not _has_other_direction


func _commit(keys: Array[AnimationAnchor]) -> void:
	preview.replace_anchors(keys)
	%AnchorNotice.text = ""
	anchors_changed.emit()
	_reload()
	if not _names.has(selected):
		clear_selection()


func _valid_name(id: StringName) -> bool:
	if id == &"" or _names.has(id):
		%AnchorNotice.text = "Use um nome único e não vazio."
		return false
	return true


func _create() -> void:
	var id := StringName(%NewAnchorName.text.strip_edges())
	if not _editable or not _valid_name(id):
		return
	_pause_at_frame()
	var key := AnimationAnchor.new()
	key.anchor_name = id
	key.direction = preview.current_direction
	key.frame = preview.player.source_frame()
	var keys := _all_keys()
	keys.append(key)
	_commit(keys)
	%NewAnchorName.clear()
	%ShowAnchors.button_pressed = true
	select_anchor(id)


func _rename() -> void:
	var id := StringName(%AnchorName.text.strip_edges())
	if not selected or not _valid_name(id):
		return
	var keys := _all_keys()
	for i in keys.size():
		if keys[i] and keys[i].anchor_name == selected:
			keys[i] = keys[i].duplicate()
			keys[i].anchor_name = id
	var action := preview.config.get_animation(preview.current_action)
	var data := action.effects.duplicate()
	for i in data.size():
		if data[i] and data[i].anchor_name == selected:
			data[i] = data[i].duplicate()
			data[i].anchor_name = id
	preview.replace_effects(data)
	preview._working_action().rename_collision_binding(selected, id, false)
	if overlay.is_hidden(preview, selected):
		_show_selected(true)
		overlay.hidden_names[overlay.visibility_id(preview, id)] = true
	_commit(keys)
	select_anchor(id)


func _confirm_remove() -> void:
	%ConfirmDeleteAnchor.dialog_text = "Excluir '%s' em todas as direções de %s?" % [selected, preview.current_action]
	for fx in preview.config.get_animation(preview.current_action).effects:
		if fx and fx.anchor_name == selected:
			%ConfirmDeleteAnchor.dialog_text += "\nEfeitos associados ficarão suspensos até receberem uma âncora válida."
			break
	for group in preview.config.get_animation(preview.current_action).collisions:
		for box in group.shapes:
			if box.anchor_name == selected:
				%ConfirmDeleteAnchor.dialog_text += "\nColisões vinculadas ficarão suspensas."
				break
	%ConfirmDeleteAnchor.popup_centered()


func _remove_anchor() -> void:
	var keys := _all_keys()
	for i in range(keys.size() - 1, -1, -1):
		if keys[i] and keys[i].anchor_name == selected:
			keys.remove_at(i)
	_show_selected(true)
	_commit(keys)


func _add_key() -> void:
	if not _current_key():
		_change(null, &"")


func _change(value: Variant, field: StringName) -> void:
	if not selected:
		return
	_pause_at_frame()
	var current := _current_key()
	var keys := _all_keys()
	var key := AnimationAnchor.new()
	if current:
		key = current.duplicate()
		keys[keys.find(current)] = key
	else:
		key.anchor_name = selected
		key.direction = preview.current_direction
		key.frame = preview.player.source_frame()
		var pose := preview.player.get_anchor(selected)
		if pose:
			key.position = pose.position
			key.rotation_degrees = pose.rotation_degrees
			key.z_index = pose.z_index
		keys.append(key)
	match field:
		&"x": key.position.x = value
		&"y": key.position.y = value
		&"position": key.position = value
		&"rotation_degrees": key.rotation_degrees = value
		&"z_index": key.z_index = int(value)
	_commit(keys)


func _move_key(value: float) -> void:
	var current := _current_key()
	if not selected or not current or current.frame == int(value):
		return
	for key in _keys:
		if key.frame == int(value):
			%AnchorNotice.text = "Já existe uma chave nesse frame."
			_sync()
			return
	var keys := _all_keys()
	var index := keys.find(current)
	keys[index] = current.duplicate()
	keys[index].frame = int(value)
	selected_key = 0
	preview.player.seek(int(value))
	paused.emit()
	_commit(keys)


func _remove_key() -> void:
	var key := _current_key()
	if not key or _last_key():
		return
	_pause_at_frame()
	var keys := _all_keys()
	keys.erase(key)
	_commit(keys)
