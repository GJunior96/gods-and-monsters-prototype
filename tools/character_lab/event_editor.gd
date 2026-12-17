extends VBoxContainer

signal events_changed
signal navigated

@onready var timeline = %Timeline
var preview: CharacterPreview
var selected := -1
var _events: Array[AnimationEvent] = []
var _loading := false
var _shown_count := -1


func _ready() -> void:
	for title in ["Iniciar efeito", "Parar efeito", "Som", "Sinal"]:
		%EventType.add_item(title)
	for title in ["Toda passagem", "Primeira passagem", "Última passagem", "Uma vez por ciclo", "Uma vez por reprodução"]:
		%EventPolicy.add_item(title)
	%NewEvent.pressed.connect(_create)
	%DeleteEvent.pressed.connect(_delete)
	%CloseEvent.pressed.connect(clear_selection)
	%EventList.item_selected.connect(select_event)
	timeline.event_picked.connect(select_event)
	timeline.segment_picked.connect(clear_selection)
	%AnchorEditor.anchor_selected.connect(clear_selection)
	%EventName.text_changed.connect(_edit)
	%EventFrame.value_changed.connect(_edit)
	%EventEnabled.toggled.connect(_edit)
	%EventPolicy.item_selected.connect(_edit)
	%EventType.item_selected.connect(_edit)
	%EventParameters.text_changed.connect(_edit)
	%ClearLog.pressed.connect(_clear_log)


func bind_preview(item: CharacterPreview, editing: bool) -> void:
	clear_selection()
	preview = item
	_shown_count = -1
	visible = editing
	%NewEvent.disabled = not editing or item.config_path.is_empty() or not item.get_frame_count()
	_events.clear()
	var config := preview.config.get_animation(preview.current_action)
	if config:
		_events.assign(config.events)
	_refresh()


func _refresh() -> void:
	%EventList.clear()
	for event in _events:
		var title := "Evento inválido"
		if event:
			title = "%d · %s" % [event.trigger_frame, event.event_name]
			if not event.enabled:
				title += " (off)"
		%EventList.add_item(title)
	%EventList.visible = not _events.is_empty()
	if selected >= 0:
		%EventList.select(selected)
	timeline.set_events(_events, selected)


func clear_selection() -> void:
	selected = -1
	%EventWarning.text = ""
	%EventList.deselect_all()
	%EventInspector.hide()
	timeline.selected_event = -1
	timeline.queue_redraw()
	if not %GameSettings.visible and not %SegmentInspector.visible and not %AnchorInspector.visible:
		%EditSettings.show()
		%InspectorTitle.text = "INSPECTOR"


func select_event(index: int) -> void:
	if not visible or index < 0 or index >= _events.size() or not _events[index]:
		return
	%CollisionEditor.clear_selection()
	%EffectEditor.clear_selection()
	%AnchorEditor.clear_selection()
	timeline._select(null)
	selected = index
	var event := _events[index]
	preview.player.seek(event.trigger_frame)
	navigated.emit()
	%EventList.select(index)
	timeline.selected_event = index
	timeline.queue_redraw()
	%EditSettings.hide()
	%EventInspector.show()
	%InspectorTitle.text = "EVENTO"
	_loading = true
	%EventName.text = str(event.event_name)
	%EventFrame.max_value = preview.get_frame_count()
	%EventFrame.value = event.trigger_frame
	%EventEnabled.button_pressed = event.enabled
	%EventType.select(event.event_type)
	%EventPolicy.select(event.repeat_policy)
	%EventParameters.text = JSON.stringify(event.parameters, "  ")
	%EventWarning.text = ""
	_loading = false


func _name_taken(id: StringName) -> bool:
	for i in _events.size():
		if i != selected and _events[i] and _events[i].event_name == id:
			return true
	return false


func _create() -> void:
	if not visible or %NewEvent.disabled:
		return
	clear_selection()
	var event := AnimationEvent.new()
	event.event_type = AnimationEvent.EventType.GAMEPLAY_SIGNAL
	event.trigger_frame = preview.player.source_frame()
	var suffix := _events.size() + 1
	while _name_taken(StringName("evento_%d" % suffix)):
		suffix += 1
	event.event_name = StringName("evento_%d" % suffix)
	event.signal_name = event.event_name
	_events.append(event)
	%EventTrack.button_pressed = true
	_commit()
	select_event(_events.size() - 1)


func _edit(_value: Variant = null) -> void:
	if _loading or selected < 0:
		return
	var id := StringName(%EventName.text.strip_edges())
	if id == &"" or _name_taken(id):
		%EventWarning.text = "Alteração ignorada. Use um identificador único e não vazio."
		return
	var json := JSON.new()
	if json.parse(%EventParameters.text) != OK or not json.data is Dictionary:
		%EventWarning.text = "Alteração ignorada. Informe um objeto JSON válido."
		return
	var original := _events[selected]
	var event := original.duplicate() as AnimationEvent
	if %EventType.selected == AnimationEvent.EventType.GAMEPLAY_SIGNAL and (
			event.signal_name == original.event_name or event.signal_name == &""):
		event.signal_name = id
	event.event_name = id
	event.trigger_frame = int(%EventFrame.value)
	event.event_type = %EventType.selected
	event.repeat_policy = %EventPolicy.selected
	event.enabled = %EventEnabled.button_pressed
	if JSON.stringify(original.parameters, "  ") != %EventParameters.text:
		event.parameters = json.data
	_events[selected] = event
	%EventWarning.text = ""
	if event.trigger_frame != original.trigger_frame:
		preview.player.seek(event.trigger_frame)
	_commit()


func _delete() -> void:
	if selected < 0:
		return
	_events.remove_at(selected)
	clear_selection()
	_commit()


func _commit() -> void:
	preview.pause()
	preview.replace_events(_events.duplicate())
	_refresh()
	events_changed.emit()


func _clear_log() -> void:
	preview.clear_history()
	_shown_count = -1


func _process(_delta: float) -> void:
	if not preview or not %EventLog.is_visible_in_tree() or _shown_count == preview.event_count:
		return
	_shown_count = preview.event_count
	%LogCount.text = "%s · %d disparos · últimos %d" % [
		preview.character_path.get_file().capitalize(), _shown_count, preview.HISTORY_LIMIT]
	%History.clear()
	for i in range(preview.event_history.size() - 1, -1, -1):
		var context := preview.event_history[i]
		var line := "%.3f s   ·   F%d   ·   %s   ·   %s / %s   ·   ciclo %d   ·   passagem %d/%d" % [
			context.time, context.frame, context.event_name, context.action, context.direction,
			context.cycle, context.passage, context.pass_count]
		var row: int = %History.add_item(line)
		%History.set_item_tooltip(row, line + "\n" + JSON.stringify(context.parameters))
