extends Control

signal segments_changed
signal navigated
signal anchor_picked(anchor_name: StringName)
signal segment_picked
signal effect_picked(index: int)
var _areas: Array[AnimationCollision] = []
var _kinds: Array[int] = []
var selected_effect := -1
var _effects: Array[AnimationEffect] = []

signal event_picked(index: int)

var _events: Array[AnimationEvent] = []
var selected_event := -1
var _event_row := false
var _flashes: Dictionary = {}
var _markers: Dictionary = {}
var _last_fire := -1

const RULER_HEIGHT := 25.0
const MIN_FRAME_WIDTH := 7.0
const KEY_ROW := 24.0
const TRACK_TOP := 58.0

var _tracks: Array[StringName] = []
var _highlight: StringName
var _gutter := 0.0

var preview: CharacterPreview
var selected: AnimationSegment
var editable := false
var _count := 0
var _extension := 0.0
var _tail_width := 0.0
var _tail_time := -1.0
var _segments: Array[AnimationSegment] = []
var _updating := false
var _previous_frame := -1


func _ready() -> void:
	%TimeScroll.resized.connect(func(): _previous_frame = -1)
	resized.connect(func(): _previous_frame = -1)
	%CollisionTracks.toggled.connect(func(_on: bool): _expand_tracks(%AnchorTracks.button_pressed))
	%EffectTracks.toggled.connect(func(_on: bool): _expand_tracks(%AnchorTracks.button_pressed))
	%EventTrack.toggled.connect(func(_on: bool): _expand_tracks(%AnchorTracks.button_pressed))
	%AnchorTracks.toggled.connect(_expand_tracks)
	%TimeScroll.get_h_scroll_bar().value_changed.connect(func(_x: float): queue_redraw())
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
	if selected:
		segment_picked.emit()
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
	_update_flash()
	var player := preview.player
	var frame := player.source_frame()
	_update_extension()
	if selected:
		%SegmentDuration.text = "Duração: %.3f s" % player.segment_duration(selected)
	%Durations.text = "Original %.3f s    ·    Efetiva %.3f s" % [player.original_duration, player.effective_duration]
	if _extension > 0:
		%Durations.text = "Corpo %.3f s · Preview %.3f s" % [player.cycle_duration(), preview.total_duration()]
	%Durations.tooltip_text = %Durations.text + " (1×)"
	var index := _segments.find(player.active_segment)
	var part := "Segmento %d/%d" % [index + 1, _segments.size()] if index >= 0 else "Base"
	%TimeStatus.text = "Frame %d/%d    ·    %.3f / %.3f s    ·    %s    ·    Passagem %d/%d    ·    %.2f×" % [
		frame, _count, player.elapsed, player.cycle_duration(), part, player.current_pass,
		player.pass_count, player.instant_speed]
	if preview.in_extension():
		%TimeStatus.text = "Após ação +%.3f s    ·    Preview %.3f / %.3f s" % [
			player.elapsed - player.cycle_duration(), player.elapsed, preview.total_duration()]
	if not player.timeline_error.is_empty():
		%TimeStatus.text = player.timeline_error
	if (_effects.size() and %EffectTracks.button_pressed) or (_areas.size() and %CollisionTracks.button_pressed):
		queue_redraw()
	var tail_time := player.elapsed if preview.in_extension() else -1.0
	if frame != _previous_frame or _tail_time != tail_time:
		_tail_time = tail_time
		_previous_frame = frame
		var scroll := %TimeScroll as ScrollContainer
		var x := _head_x()
		if x < scroll.scroll_horizontal + _gutter or x > scroll.scroll_horizontal + scroll.size.x:
			scroll.scroll_horizontal = int(x - scroll.size.x * 0.5)
		queue_redraw()


func set_anchor_tracks(names: Array[StringName], active: StringName) -> void:
	var changed := _highlight != active or _tracks != names
	_tracks.assign(names)
	_highlight = active
	%AnchorTracks.visible = not _tracks.is_empty()
	_expand_tracks(%AnchorTracks.button_pressed)
	if changed and active:
		_reveal_track.call_deferred()


func set_effects(data: Array[AnimationEffect], index: int) -> void:
	_effects.assign(data)
	if selected_effect != index and index >= 0:
		_reveal_effect.call_deferred()
	selected_effect = index
	%EffectTracks.visible = not _effects.is_empty()
	_expand_tracks(%AnchorTracks.button_pressed)


func _effect_top() -> float:
	return _anchor_top() + (_tracks.size() * KEY_ROW if %AnchorTracks.button_pressed else 0.0)


func set_events(events: Array[AnimationEvent], index: int) -> void:
	_events.assign(events)
	_markers.clear()
	_flashes.clear()
	_last_fire = -1
	for i in _events.size():
		var event := _events[i]
		if event:
			if not _markers.has(event.trigger_frame):
				_markers[event.trigger_frame] = []
			_markers[event.trigger_frame].append(i)
	selected_event = index
	%EventTrack.visible = not _markers.is_empty()
	_expand_tracks(%AnchorTracks.button_pressed)


func _update_flash() -> void:
	if not _event_row:
		return
	var now := Time.get_ticks_msec()
	if preview.event_count != _last_fire:
		_last_fire = preview.event_count
		_flashes.clear()
		for entry in preview.event_history:
			if entry.action == StringName(preview.current_action) and entry.direction == preview.current_direction:
				if entry.preview_ms + 350 > now:
					_flashes[entry.frame] = entry.preview_ms + 350
		queue_redraw()
	for frame in _flashes.keys():
		if now >= _flashes[frame]:
			_flashes.erase(frame)
			queue_redraw()


func _anchor_top() -> float:
	return TRACK_TOP + (KEY_ROW if _event_row else 0.0)


func _reveal_track() -> void:
	var row := _tracks.find(_highlight)
	if row < 0 or _gutter == 0:
		return
	_reveal_y(_anchor_top() + row * KEY_ROW)


func _reveal_effect() -> void:
	if selected_effect >= 0 and %EffectTracks.button_pressed:
		_reveal_y(_effect_top() + selected_effect * KEY_ROW)


func _reveal_y(y: float) -> void:
	var scroll := %TimeScroll as ScrollContainer
	var height := scroll.size.y - scroll.get_h_scroll_bar().size.y
	if y < scroll.scroll_vertical:
		scroll.scroll_vertical = int(y)
	elif y + KEY_ROW > scroll.scroll_vertical + height:
		scroll.scroll_vertical = ceili(y + KEY_ROW - height)


func highlight_anchor(id: StringName) -> void:
	_highlight = id
	queue_redraw()


func _update_extension() -> void:
	var extra := preview.total_duration() - preview.player.cycle_duration()
	if extra == _extension:
		return
	_extension = extra
	_tail_width = clampf(extra * 170.0, 115, 1600) if extra > 0 else 0.0
	_expand_tracks(%AnchorTracks.button_pressed)


func _cell_width() -> float:
	return maxf(1.0, size.x - _gutter - _tail_width) / maxi(1, _count)


func _head_x() -> float:
	if _extension > 0 and preview.in_extension():
		var age := preview.player.elapsed - preview.player.cycle_duration()
		return size.x - _tail_width + age / _extension * _tail_width
	return _gutter + (preview.player.source_frame() - 0.5) * _cell_width()


func _expand_tracks(expanded: bool) -> void:
	_event_row = not _markers.is_empty() and %EventTrack.button_pressed
	var rows := (_tracks.size() if expanded else 0) + int(_event_row)
	if %EffectTracks.button_pressed:
		rows += _effects.size()
	if %CollisionTracks.button_pressed:
		rows += _areas.size()
	_gutter = 110.0 if rows else 0.0
	custom_minimum_size = Vector2(_count * MIN_FRAME_WIDTH + _gutter + _tail_width, TRACK_TOP + rows * KEY_ROW)
	# Reservar uma linha completa mesmo com a barra de rolagem horizontal.
	%TimeScroll.custom_minimum_size.y = TRACK_TOP + KEY_ROW + 16 if rows else 74
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _count == 0 or not event is InputEventMouseButton:
		return
	if not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var cell := _cell_width()
	var frame := clampi(floori((event.position.x - _gutter) / cell) + 1, 1, _count)
	var label: bool = event.position.x < _gutter + %TimeScroll.scroll_horizontal and _gutter > 0
	var area := floori((event.position.y - _collision_top()) / KEY_ROW)
	if %CollisionTracks.button_pressed and area >= 0 and area < _areas.size():
		if not label:
			if _extension > 0 and event.position.x >= size.x - _tail_width:
				preview.seek_time(preview.total_duration() - (size.x - event.position.x) * _extension / _tail_width)
			else:
				preview.player.seek(frame)
			navigated.emit()
		if editable:
			%CollisionEditor.pick(_areas[area], _kinds[area])
		_sync()
		return
	if not label and _extension > 0 and event.position.x >= size.x - _tail_width:
		var fraction: float = 1.0 - (size.x - event.position.x) / _tail_width
		preview.seek_time(preview.player.cycle_duration() + fraction * _extension)
		navigated.emit()
		if editable and %EffectTracks.button_pressed and event.position.y >= _effect_top():
			var index := floori((event.position.y - _effect_top()) / KEY_ROW)
			if index < _effects.size():
				effect_picked.emit(index)
		_sync()
		return
	if _gutter > 0 and event.position.y >= TRACK_TOP:
		if _event_row and event.position.y < _anchor_top():
			if not label and editable:
				var matches: Array = _markers.get(frame, [])
				if not matches.is_empty():
					var index := (matches.find(selected_event) + 1) % matches.size()
					event_picked.emit(matches[index])
			return
		if %EffectTracks.button_pressed and event.position.y >= _effect_top():
			var fx_row := floori((event.position.y - _effect_top()) / KEY_ROW)
			if fx_row < _effects.size() and editable:
				if not label:
					preview.player.seek(frame)
					navigated.emit()
				effect_picked.emit(fx_row)
			return
		if not %AnchorTracks.button_pressed:
			return
		var row := floori((event.position.y - _anchor_top()) / KEY_ROW)
		if row < _tracks.size() and editable:
			if not label:
				preview.player.seek(frame)
				navigated.emit()
			anchor_picked.emit(_tracks[row])
		return
	if label:
		return
	if event.position.y < RULER_HEIGHT:
		preview.player.seek(frame)
		navigated.emit()
		_sync()
	elif editable:
		for segment in _segments:
			if segment and frame >= segment.start_frame and frame <= segment.end_frame:
				_select(segment)
				return
		segment_picked.emit()
		_select(null)
		preview.player.seek(frame)
		navigated.emit()


func _draw() -> void:
	if not preview or _count == 0:
		return
	var cell := _cell_width()
	var font := get_theme_default_font()
	var step := 1 if cell >= 32 else (5 if cell >= 9 else 10)
	var muted := Color("a9bdd4")
	draw_rect(Rect2(Vector2.ZERO, size), Color("101722"))
	if _extension > 0:
		var start := size.x - _tail_width
		draw_rect(Rect2(start, 0, _tail_width, size.y), Color("182c35"))
		draw_line(Vector2(start, 0), Vector2(start, size.y), Color("76bea9"))
		draw_string(font, Vector2(start + 5, 15), "Após ação +%.2f s" % _extension, HORIZONTAL_ALIGNMENT_LEFT, _tail_width - 5, 11, muted)
		for tick in range(1, maxi(1, int(_tail_width / 80))):
			var ratio := float(tick) / int(_tail_width / 80)
			draw_string(font, Vector2(start + ratio * _tail_width, 45), "+%.2f s" % (ratio * _extension), HORIZONTAL_ALIGNMENT_LEFT, 75, 11, muted)
	for i in _count:
		var x := _gutter + cell * i
		var major := i == 0 or i == _count - 1 or ((i + 1) % step == 0 and size.x - _tail_width - x > 50)
		draw_line(Vector2(x, 17 if major else 21), Vector2(x, RULER_HEIGHT), muted)
		if major:
			var width := font.get_string_size(str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_string(font, Vector2(minf(x + 1, size.x - _tail_width - width - 2), 13), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, muted)
	for index in _segments.size():
		var segment := _segments[index]
		if not segment:
			continue
		var bottom := TRACK_TOP if _gutter > 0 else size.y
		var rect := Rect2(_gutter + (segment.start_frame - 1) * cell, RULER_HEIGHT + 2,
			segment.get_frame_count() * cell - 1, bottom - RULER_HEIGHT - 4)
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
	if _gutter > 0:
		if _event_row:
			_draw_events(cell)
		if %AnchorTracks.button_pressed:
			_draw_keys(cell)
		if %EffectTracks.button_pressed:
			_draw_effects(cell)
		if %CollisionTracks.button_pressed:
			_draw_collisions(cell)
	var head := _head_x()
	draw_line(Vector2(head, 0), Vector2(head, size.y), Color("75d8ff"), 2.0)
	if _gutter > 0:
		var left := float(%TimeScroll.scroll_horizontal)
		draw_rect(Rect2(left, 0, _gutter, size.y), Color("151f31"))
		draw_string(font, Vector2(left + 6, 46), "Segmentos", HORIZONTAL_ALIGNMENT_LEFT, 98, 12, muted)
		if _event_row:
			draw_string(font, Vector2(left + 6, TRACK_TOP + 16), "Eventos", HORIZONTAL_ALIGNMENT_LEFT, 98, 12, Color("ff9988"))
		if %EffectTracks.button_pressed:
			for i in _effects.size():
				if _effects[i]:
					draw_string(font, Vector2(left + 6, _effect_top() + KEY_ROW * i + 16),
						str(_effects[i].effect_id), HORIZONTAL_ALIGNMENT_LEFT, 98, 12, Color("79e4bb"))
		if %CollisionTracks.button_pressed:
			for i in _areas.size():
				draw_string(font, Vector2(left + 6, _collision_top() + KEY_ROW * i + 16),
					str(_areas[i].id), HORIZONTAL_ALIGNMENT_LEFT, 98, 12, %CollisionOverlay.COLORS[_kinds[i]])
		if not %AnchorTracks.button_pressed:
			return
		for row in _tracks.size():
			var tint := Color("ffce64") if _highlight == _tracks[row] else muted
			draw_string(font, Vector2(left + 6, _anchor_top() + KEY_ROW * row + 16),
				str(_tracks[row]), HORIZONTAL_ALIGNMENT_LEFT, 98, 12, tint)


func _draw_keys(cell: float) -> void:
	var action := preview.config.get_animation(preview.current_action)
	if not action:
		return
	for row in _tracks.size():
		var y := _anchor_top() + row * KEY_ROW
		if _tracks[row] == _highlight:
			draw_rect(Rect2(0, y, size.x, KEY_ROW), Color("233757"))
		draw_line(Vector2(0, y), Vector2(size.x, y), Color("34415a"))
	for key in action.anchors:
		if not key or key.direction != preview.current_direction:
			continue
		var row := _tracks.find(key.anchor_name)
		if row < 0:
			continue
		var center := Vector2(_gutter + (key.frame - 0.5) * cell, _anchor_top() + (row + 0.5) * KEY_ROW)
		var diamond := PackedVector2Array()
		for axis in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
			diamond.append(center + axis * 5)
		var active := key.anchor_name == _highlight and key.frame == preview.player.source_frame()
		draw_colored_polygon(diamond, Color.WHITE if active else Color("ffce64"))


func _get_tooltip(at_position: Vector2) -> String:
	if %EffectTracks.button_pressed and at_position.y >= _effect_top():
		var index := floori((at_position.y - _effect_top()) / KEY_ROW)
		if index < _effects.size() and _effects[index]:
			var fx := _effects[index]
			var duration := "%.3f s" % fx.duration_seconds if fx.use_seconds else "%d frames" % fx.duration_frames
			return "%s · início %d · %s" % [fx.effect_id, fx.start_frame, duration]
	if not _event_row or _count == 0 or at_position.y < TRACK_TOP or at_position.y >= _anchor_top():
		return ""
	var frame := floori((at_position.x - _gutter) / _cell_width()) + 1
	var names := PackedStringArray()
	for i in _markers.get(frame, []):
		names.append("%d · %s" % [frame, _events[i].event_name])
	return "\n".join(names)


func _draw_events(cell: float) -> void:
	draw_rect(Rect2(0, TRACK_TOP, size.x, KEY_ROW), Color("202637"))
	for frame: int in _markers:
		var indices: Array = _markers[frame]
		var x := _gutter + (frame - 0.5) * cell
		var tint := Color("68768c")
		for i in indices:
			if _events[i].enabled:
				tint = Color("ff907c")
				break
		if _flashes.has(frame):
			tint = Color("82faae")
		if indices.has(selected_event):
			draw_circle(Vector2(x, TRACK_TOP + 11), 9, Color("586685"))
		var y := TRACK_TOP + 5
		draw_colored_polygon(PackedVector2Array([
			Vector2(x - 5, y), Vector2(x + 5, y), Vector2(x, y + 12)
		]), tint)
		if indices.size() > 1:
			draw_line(Vector2(x - 4, y + 15), Vector2(x + 4, y + 15), tint, 2)


func _draw_effects(cell: float) -> void:
	for i in _effects.size():
		var fx := _effects[i]
		if not fx:
			continue
		var window := preview.player.effect_window(fx, true)
		if window.is_empty():
			continue
		var tint := Color("409779") if window.active else Color("26534e")
		var extra := preview.player.effect_end(fx) - preview.player.cycle_duration()
		if extra > 0 and not fx.allow_overlap:
			# Desenhar a última passagem quando ela é a que alcança a extensão.
			window = preview.player.effect_window(fx, true, -1)
		if extra > 0 and _extension > 0:
			var tail := Rect2(size.x - _tail_width, _effect_top() + KEY_ROW * i + 3,
				_tail_width * extra / _extension, KEY_ROW - 6)
			draw_rect(tail, tint.lightened(0.12))
			if i == selected_effect:
				draw_rect(tail, Color("8cfacf"), false, 2)
		for interval: Vector2 in window.ranges:
			var x := _gutter + interval.x * cell
			var width := maxf(2, (interval.y - interval.x) * cell)
			var rect := Rect2(x, _effect_top() + KEY_ROW * i + 3, width, KEY_ROW - 6)
			draw_rect(rect, tint if fx.enabled else Color("474957"))
			if i == selected_effect:
				draw_rect(rect, Color("8cfacf"), false, 2)


func refresh_collisions() -> void:
	_areas.clear()
	_kinds.clear()
	for kind in 3:
		var group := preview.config.collision_group(preview.current_action, preview.current_direction, kind)
		if group:
			for box in group.shapes:
				_areas.append(box)
				_kinds.append(kind)
	%CollisionTracks.visible = not _areas.is_empty()
	_expand_tracks(%AnchorTracks.button_pressed)


func _collision_top() -> float:
	return _effect_top() + (_effects.size() * KEY_ROW if %EffectTracks.button_pressed else 0.0)


func reveal_collision(box: AnimationCollision) -> void:
	var row := _areas.find(box)
	if row >= 0 and %CollisionTracks.button_pressed:
		_reveal_y.call_deferred(_collision_top() + row * KEY_ROW)


func _draw_collisions(cell: float) -> void:
	var action := preview.config.get_animation(preview.current_action)
	var body := preview.player.cycle_duration()
	for i in _areas.size():
		var box := _areas[i]
		var y := _collision_top() + i * KEY_ROW
		var color: Color = %CollisionOverlay.COLORS[_kinds[i]]
		var active := false
		for sample in preview.collision_instances(box, _kinds[i]):
			active = active or sample.active
		color.a = (0.85 if active else 0.4) if box.enabled else 0.15
		if box == %CollisionEditor.selected:
			draw_rect(Rect2(0, y, size.x, KEY_ROW), Color("233757"))
		if _kinds[i] != AnimationCollisionSet.Kind.HIT:
			draw_rect(Rect2(_gutter, y + 6, size.x - _gutter, KEY_ROW - 12), color)
			continue
		if box.effect_id and action:
			for interval in preview.player.hit_intervals(box, action):
				for pair in preview.player.hit_ranges(interval):
					draw_rect(Rect2(_gutter + pair.x * cell, y + 3, maxf(2, (pair.y - pair.x) * cell), KEY_ROW - 6), color)
				if interval.end > body and _extension > 0:
					var start := maxf(body, interval.begin)
					var scale_x := _tail_width / _extension
					draw_rect(Rect2(size.x - _tail_width + (start - body) * scale_x, y + 3,
						(interval.end - start) * scale_x, KEY_ROW - 6), color)
		else:
			for pair in box.windows:
				draw_rect(Rect2(_gutter + (pair.x - 1) * cell, y + 3, (pair.y - pair.x) * cell, KEY_ROW - 6), color)
		if preview.player.crossed_hits.has(box) and not active:
			draw_circle(Vector2(_head_x(), y + KEY_ROW / 2), 4, Color.WHITE)
