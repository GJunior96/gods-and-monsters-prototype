extends Control

signal segments_changed
signal navigated

const RULER_HEIGHT := 25.0
const MIN_FRAME_WIDTH := 7.0

var preview: CharacterPreview
var selected: AnimationSegment
var editable := false
var _count := 0
var _segments: Array[AnimationSegment] = []
var _updating := false
var _previous_frame := -1


func _ready() -> void:
	for title in ["Original", "Configurada"]:
		%PlaybackMode.add_item(title)
	for title in ["Constant", "Linear", "Ease In", "Ease Out", "Ease In Out"]:
		%Curve.add_item(title)
	for title in ["Quantidade", "Duração"]:
		%RepeatMode.add_item(title)
	for title in ["Por passagem", "Contínua"]:
		%Ramp.add_item(title)
	%PlaybackMode.item_selected.connect(_switch_playback)
	%CreateSegment.pressed.connect(_create)
	%RemoveSegment.pressed.connect(_remove)
	%CloseSegment.pressed.connect(_select.bind(null))
	for field in [%StartFrame, %EndFrame, %InitialSpeed, %FinalSpeed, %Passes, %Seconds]:
		field.value_changed.connect(_edit)
	for field in [%Curve, %RepeatMode, %Ramp]:
		field.item_selected.connect(_edit)


func bind_preview(item: CharacterPreview, can_edit: bool) -> void:
	preview = item
	_count = item.get_frame_count()
	editable = can_edit and _count > 0 and not item.config_path.is_empty()
	var action := item.config.get_animation(item.current_action)
	_segments.clear()
	if action:
		for segment in action.segments:
			if segment:
				_segments.append(segment)
	custom_minimum_size.x = MIN_FRAME_WIDTH * _count
	%PlaybackMode.select(1 if item.player.configured else 0)
	%CreateSegment.visible = can_edit
	%CreateSegment.disabled = not editable
	_previous_frame = -1
	_select(null)
	_sync()


func _switch_playback(index: int) -> void:
	preview.player.set_configured(index == 1)
	_sync()


func _select(segment: AnimationSegment) -> void:
	selected = segment
	%SegmentInspector.visible = selected != null
	%EditSettings.visible = selected == null and not %GameSettings.visible
	if not %GameSettings.visible:
		%InspectorTitle.text = "SEGMENTO" if selected else "INSPECTOR"
	%PropertiesScroll.scroll_vertical = 0
	if selected:
		_updating = true
		%StartFrame.max_value = _count
		%EndFrame.max_value = _count
		%StartFrame.value = selected.start_frame
		%EndFrame.value = selected.end_frame
		%InitialSpeed.value = selected.start_speed
		%FinalSpeed.value = selected.end_speed
		%Curve.select(selected.interpolation)
		%RepeatMode.select(1 if selected.repeat_by_duration else 0)
		%Passes.value = selected.repeat_count
		%Seconds.value = selected.repeat_seconds
		%Ramp.select(1 if selected.continuous_acceleration else 0)
		_updating = false
		_update_fields()
	queue_redraw()


func _update_fields() -> void:
	%Seconds.visible = selected.repeat_by_duration
	%SecondsTitle.visible = selected.repeat_by_duration
	%Passes.visible = not selected.repeat_by_duration
	%PassesTitle.visible = not selected.repeat_by_duration
	%FinalSpeed.editable = selected.interpolation != AnimationSegment.SpeedInterpolation.CONSTANT
	%Ramp.disabled = not %FinalSpeed.editable
	%SegmentDuration.text = "Duração: %.3f s" % preview.player.segment_duration(selected)


func _create() -> void:
	if not editable:
		return
	var frame := preview.player.source_frame()
	var first := 1
	var segment := AnimationSegment.new()
	var found := false
	# Preferir o espaço sob o indicador e, se ocupado, o primeiro livre.
	for i in _segments.size() + 1:
		var last := _count if i == _segments.size() else _segments[i].start_frame - 1
		if first <= last:
			if frame >= first and frame <= last:
				segment.start_frame = frame
				segment.end_frame = last
				found = true
				break
			if not found:
				segment.start_frame = first
				segment.end_frame = last
				found = true
		if i < _segments.size():
			first = _segments[i].end_frame + 1
	if not found:
		%Status.text = "Reduza ou remova um segmento para abrir espaço."
		return
	_segments.append(segment)
	_sort_segments()
	_commit(segment)


func _sort_segments() -> void:
	_segments.sort_custom(func(a: AnimationSegment, b: AnimationSegment): return a.start_frame < b.start_frame)


func _remove() -> void:
	if editable and selected:
		_segments.erase(selected)
		_commit(null)


func _edit(_value: float) -> void:
	if _updating or not editable or not selected:
		return
	var candidate := selected.duplicate() as AnimationSegment
	candidate.start_frame = int(%StartFrame.value)
	candidate.end_frame = int(%EndFrame.value)
	candidate.start_speed = %InitialSpeed.value
	candidate.end_speed = %FinalSpeed.value
	candidate.interpolation = %Curve.selected
	candidate.repeat_by_duration = %RepeatMode.selected == 1
	candidate.repeat_count = int(%Passes.value)
	candidate.repeat_seconds = %Seconds.value
	candidate.continuous_acceleration = %Ramp.selected == 1
	var valid := candidate.is_valid() and candidate.end_frame <= _count
	for other in _segments:
		if other != selected and other.start_frame <= candidate.end_frame and candidate.start_frame <= other.end_frame:
			valid = false
	if not valid:
		%Status.text = "Intervalo inválido ou sobreposto."
		_select(selected)
		return
	_segments[_segments.find(selected)] = candidate
	_sort_segments()
	_commit(candidate)


func _commit(segment: AnimationSegment) -> void:
	preview.pause()
	preview.replace_segments(_segments.duplicate())
	segments_changed.emit()
	if segment and selected:
		selected = segment
		_update_fields()
		queue_redraw()
	else:
		_select(segment)
	_sync()


func _process(_delta: float) -> void:
	if preview and is_visible_in_tree():
		_sync()


func _sync() -> void:
	var player := preview.player
	var frame := player.source_frame()
	if selected:
		%SegmentDuration.text = "Duração: %.3f s" % player.segment_duration(selected)
	%Durations.text = "Original %.3f s    ·    Efetiva %.3f s" % [player.original_duration, player.effective_duration]
	%Durations.tooltip_text = %Durations.text + " (1×)"
	var index := _segments.find(player.active_segment)
	var part := "Segmento %d/%d" % [index + 1, _segments.size()] if index >= 0 else "Base"
	%TimeStatus.text = "Frame %d/%d    ·    %.3f / %.3f s    ·    %s    ·    Passagem %d/%d    ·    %.2f×" % [
		frame, _count, player.elapsed, player.cycle_duration(), part, player.current_pass,
		player.pass_count, player.instant_speed]
	if not player.timeline_error.is_empty():
		%TimeStatus.text = player.timeline_error
	if frame != _previous_frame:
		_previous_frame = frame
		var scroll := %TimeScroll as ScrollContainer
		var x := (frame - 0.5) * size.x / maxi(1, _count)
		if x < scroll.scroll_horizontal or x > scroll.scroll_horizontal + scroll.size.x:
			scroll.scroll_horizontal = int(x - scroll.size.x * 0.5)
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _count == 0 or not event is InputEventMouseButton:
		return
	if not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var frame := clampi(floori(event.position.x * _count / size.x) + 1, 1, _count)
	if event.position.y < RULER_HEIGHT:
		preview.player.seek(frame)
		navigated.emit()
		_sync()
	elif editable:
		for segment in _segments:
			if segment and frame >= segment.start_frame and frame <= segment.end_frame:
				_select(segment)
				return
		_select(null)
		preview.player.seek(frame)
		navigated.emit()


func _draw() -> void:
	if not preview or _count == 0:
		return
	var cell := size.x / _count
	var font := get_theme_default_font()
	var step := 1 if cell >= 32 else (5 if cell >= 9 else 10)
	var muted := Color("a9bdd4")
	draw_rect(Rect2(Vector2.ZERO, size), Color("101722"))
	for i in _count:
		var x := cell * i
		var major := i == 0 or i == _count - 1 or ((i + 1) % step == 0 and size.x - x > 50)
		draw_line(Vector2(x, 17 if major else 21), Vector2(x, RULER_HEIGHT), muted)
		if major:
			var width := font.get_string_size(str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_string(font, Vector2(minf(x + 1, size.x - width), 13), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, muted)
	for index in _segments.size():
		var segment := _segments[index]
		if not segment:
			continue
		var rect := Rect2((segment.start_frame - 1) * cell, RULER_HEIGHT + 2,
			segment.get_frame_count() * cell - 1, size.y - RULER_HEIGHT - 4)
		var color := Color("3b668f") if index % 2 == 0 else Color("634b92")
		draw_rect(rect, color.lightened(0.15) if selected == segment else color)
		if selected == segment:
			draw_rect(rect, Color("8edaff"), false, 2.0)
		var repeat := "%.2f s" % segment.repeat_seconds if segment.repeat_by_duration else "%d×" % segment.repeat_count
		var text := "%d–%d  ·  %s" % [segment.start_frame, segment.end_frame, repeat]
		if rect.size.x > 180:
			text += "  ·  %.2f → %.2f×" % [segment.start_speed, segment.get_speed(1.0)]
		elif rect.size.x < 98:
			text = str(index + 1)
		draw_string(font, rect.position + Vector2(0, rect.size.y * 0.5 + 4), text,
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 12)
	var head := (preview.player.source_frame() - 0.5) * cell
	draw_line(Vector2(head, 0), Vector2(head, size.y), Color("75d8ff"), 2.0)
