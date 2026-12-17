extends Control

const TimelineDrag := preload("res://tools/character_lab/timeline_drag.gd")
var drag: TimelineDrag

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
var _duration := 0.0
var _last_time := -1.0
var _zoom := 1.0
var _scrubbing := false
var _scrub_start := 0.0
var _resume := false
var _segments: Array[AnimationSegment] = []
var _updating := false
var _previous_frame := -1


func _ready() -> void:
	%TimeScroll.resized.connect(_resize_axis)
	%TimeScroll.get_v_scroll_bar().visibility_changed.connect(_resize_axis)
	%TimeOut.pressed.connect(func(): _set_zoom(_zoom / 2))
	%TimeIn.pressed.connect(func(): _set_zoom(_zoom * 2))
	%FitTime.pressed.connect(_set_zoom.bind(1.0))
	visibility_changed.connect(_finish_scrub)
	get_window().focus_exited.connect(_finish_scrub)
	resized.connect(func(): _previous_frame = -1)
	%CollisionTracks.toggled.connect(func(_on: bool): _expand_tracks(%AnchorTracks.button_pressed))
	%EffectTracks.toggled.connect(func(_on: bool): _expand_tracks(%AnchorTracks.button_pressed))
	%EventTrack.toggled.connect(func(_on: bool): _expand_tracks(%AnchorTracks.button_pressed))
	%AnchorTracks.toggled.connect(_expand_tracks)
	%TimeScroll.get_v_scroll_bar().value_changed.connect(func(_y: float): queue_redraw())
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
	drag = null
	_finish_scrub()
	preview = item
	_count = item.get_frame_count()
	editable = can_edit and _count > 0 and not item.config_path.is_empty()
	var action := item.config.get_animation(item.current_action)
	_segments.clear()
	if action:
		for segment in action.segments:
			if segment:
				_segments.append(segment)
	_resize_axis()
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
	var part := "Seg. %d/%d" % [index + 1, _segments.size()] if index >= 0 else "Base"
	%TimeStatus.text = "Frame %d/%d  ·  %.3f / %.3f s  ·  %s  ·  Pass. %d/%d  ·  %.2f×" % [
		frame, _count, player.elapsed, _duration, part, player.current_pass,
		player.pass_count, player.instant_speed]
	if preview.in_extension():
		%TimeStatus.text = "Frame %d  ·  Após ação +%.3f s  ·  %.3f / %.3f s" % [frame,
			player.elapsed - player.cycle_duration(), player.elapsed, preview.total_duration()]
	if not player.timeline_error.is_empty():
		%TimeStatus.text = player.timeline_error
	elif drag and not drag.feedback.is_empty():
		%TimeStatus.text = drag.feedback
	%TimeStatus.tooltip_text = %TimeStatus.text
	if (_effects.size() and %EffectTracks.button_pressed) or (_areas.size() and %CollisionTracks.button_pressed):
		queue_redraw()
	if frame != _previous_frame or _last_time != player.elapsed:
		_last_time = player.elapsed
		_previous_frame = frame
		var scroll := %TimeScroll as ScrollContainer
		var x := _head_x()
		var width := scroll.size.x - (scroll.get_v_scroll_bar().size.x if scroll.get_v_scroll_bar().visible else 0.0)
		if not _scrubbing and not drag and (x < scroll.scroll_horizontal + _gutter or x > scroll.scroll_horizontal + width):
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
	var height := scroll.size.y - (scroll.get_h_scroll_bar().size.y if scroll.get_h_scroll_bar().visible else 0.0)
	if y < scroll.scroll_vertical + RULER_HEIGHT:
		scroll.scroll_vertical = int(y - RULER_HEIGHT)
	elif y + KEY_ROW > scroll.scroll_vertical + height:
		scroll.scroll_vertical = ceili(y + KEY_ROW - height)


func highlight_anchor(id: StringName) -> void:
	_highlight = id
	queue_redraw()


func _update_extension() -> void:
	_duration = preview.total_duration()
	_extension = _duration - preview.player.cycle_duration()


func _resize_axis() -> void:
	var scroll := %TimeScroll as ScrollContainer
	var width := scroll.size.x
	if scroll.get_v_scroll_bar().visible:
		width -= scroll.get_v_scroll_bar().size.x + 4
	custom_minimum_size.x = 0 if _zoom == 1 else _gutter + maxf(1, width - _gutter) * _zoom
	%TimeOut.disabled = _zoom <= 1
	%TimeIn.disabled = _zoom >= 64
	%FitTime.text = "Enquadrar" if _zoom == 1 else "Enquadrar · %d×" % _zoom
	queue_redraw()


func _set_zoom(value: float) -> void:
	_zoom = clampf(value, 1, 64)
	_resize_axis()
	_center_head.call_deferred()


func _center_head() -> void:
	var scroll := %TimeScroll as ScrollContainer
	scroll.scroll_horizontal = 0 if _zoom == 1 else roundi(_head_x() - (scroll.size.x + _gutter) * 0.5)


func _pixels_per_second() -> float:
	if drag and drag.changed:
		return drag.scale_x
	return maxf(1, size.x - _gutter) / maxf(0.000001, _duration)


func _x(seconds: float) -> float:
	return _gutter + seconds * _pixels_per_second()


func _seconds(x: float) -> float:
	return clampf((x - _gutter) / _pixels_per_second(), 0, _duration)


func _head_x() -> float:
	return _x(preview.player.elapsed)


func _scrub(x: float) -> void:
	if %AnchorEditor.selected_key:
		%AnchorEditor.select_key(0)
	var time := _seconds(x)
	if %SnapTime.button_pressed:
		time = preview.player.nearest_frame_time(time)
	preview.seek_time(time)
	navigated.emit()
	_sync()


func cancel_scrub() -> bool:
	if not _scrubbing:
		return false
	preview.seek_time(_scrub_start)
	_finish_scrub()
	_sync()
	return true


func _finish_scrub() -> void:
	if not _scrubbing:
		return
	_scrubbing = false
	if _resume and (preview.player.loop or preview.player.elapsed < preview.total_duration()):
		preview.play()
	navigated.emit()


func _expand_tracks(expanded: bool) -> void:
	_event_row = not _markers.is_empty() and %EventTrack.button_pressed
	var rows := (_tracks.size() if expanded else 0) + int(_event_row)
	if %EffectTracks.button_pressed:
		rows += _effects.size()
	if %CollisionTracks.button_pressed:
		rows += _areas.size()
	_gutter = 110.0 if rows else 0.0
	custom_minimum_size.y = TRACK_TOP + rows * KEY_ROW
	_resize_axis()
	# Reservar uma linha completa mesmo com a barra de rolagem horizontal.
	%TimeScroll.custom_minimum_size.y = TRACK_TOP + KEY_ROW + 16 if rows else 74
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _count == 0:
		return
	if drag and event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			drag.move(event.position.x)
			_sync()
			accept_event()
		else:
			drag = null
		return
	if event is InputEventMouseMotion and _scrubbing:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_scrub(event.position.x)
		else:
			_finish_scrub()
		accept_event()
		return
	if not event is InputEventMouseButton:
		return
	if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
		if event.ctrl_pressed:
			_set_zoom(_zoom * (2.0 if step > 0 else 0.5))
			accept_event()
		elif event.shift_pressed:
			%TimeScroll.scroll_horizontal -= step * 64
			accept_event()
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	drag = null
	if not event.pressed:
		if _scrubbing:
			_finish_scrub()
			accept_event()
		return
	var label: bool = event.position.x < _gutter + %TimeScroll.scroll_horizontal and _gutter > 0
	if event.position.y < %TimeScroll.scroll_vertical + RULER_HEIGHT:
		if label:
			return
		_resume = preview.is_playing()
		_scrub_start = preview.player.elapsed
		_scrubbing = true
		_scrub(event.position.x)
		accept_event()
		return
	var time := _seconds(event.position.x)
	var frame := preview.player.frame_at_time(time)
	var area := floori((event.position.y - _collision_top()) / KEY_ROW)
	if %CollisionTracks.button_pressed and area >= 0 and area < _areas.size():
		if editable:
			%CollisionEditor.pick(_areas[area], _kinds[area])
			if not label and _kinds[area] == AnimationCollisionSet.Kind.HIT:
				drag = TimelineDrag.new(self, event.position.x)
				drag.hitbox(_areas[area])
		_sync()
		return
	if _gutter > 0 and event.position.y >= TRACK_TOP:
		if _event_row and event.position.y < _anchor_top():
			if not label and editable:
				var matches := _events_at(event.position.x)
				if not matches.is_empty():
					var index := (matches.find(selected_event) + 1) % matches.size()
					event_picked.emit(matches[index])
					var marker := _events[matches[index]]
					drag = TimelineDrag.new(self, event.position.x)
					drag.marker(marker, marker.trigger_frame, marker.repeat_policy)
			return
		if %EffectTracks.button_pressed and event.position.y >= _effect_top():
			var fx_row := floori((event.position.y - _effect_top()) / KEY_ROW)
			if fx_row < _effects.size() and editable:
				effect_picked.emit(fx_row)
				if not label and _effects[fx_row]:
					drag = TimelineDrag.new(self, event.position.x)
					drag.effect(_effects[fx_row])
			return
		if not %AnchorTracks.button_pressed:
			return
		var row := floori((event.position.y - _anchor_top()) / KEY_ROW)
		if row < _tracks.size() and editable:
			anchor_picked.emit(_tracks[row])
			if not label:
				drag = TimelineDrag.new(self, event.position.x)
				for key in %AnchorEditor._keys:
					drag.marker(key, key.frame)
				if drag.original:
					%AnchorEditor.select_key(drag.original.frame)
		return
	if label or time >= preview.player.cycle_duration():
		return
	if editable:
		for segment in _segments:
			if segment and frame >= segment.start_frame and frame <= segment.end_frame:
				_select(segment)
				if preview.player.timeline_error.is_empty():
					drag = TimelineDrag.new(self, event.position.x)
					drag.segment(segment)
				return
		segment_picked.emit()
		_select(null)
		preview.seek_time(time)
		navigated.emit()


func _draw_handles(rect: Rect2, left: bool, right: bool) -> void:
	if not editable or rect.size.x < 7:
		return
	for side in [0, 1]:
		if (side == 0 and left) or (side == 1 and right):
			var x := rect.position.x + 2 if side == 0 else rect.end.x - 2
			draw_line(Vector2(x, rect.position.y + 3), Vector2(x, rect.end.y - 3), Color.WHITE, 2)


func _draw() -> void:
	if not preview or _count == 0 or _duration <= 0:
		return
	var font := get_theme_default_font()
	var muted := Color("a9bdd4")
	draw_rect(Rect2(Vector2.ZERO, size), Color("101722"))
	if _extension > 0:
		var start := _x(preview.player.cycle_duration())
		draw_rect(Rect2(start, 0, size.x - start, size.y), Color("182c35"))
		draw_line(Vector2(start, 0), Vector2(start, size.y), Color("76bea9"))
		if size.x - start > 65:
			draw_string(font, Vector2(start + 5, 45), "Após ação +%.2f s" % _extension, HORIZONTAL_ALIGNMENT_LEFT, size.x - start - 6, 11, muted)
	var scale_x := _pixels_per_second()
	for index in _segments.size():
		var segment := _segments[index]
		if not segment:
			continue
		var bottom := TRACK_TOP if _gutter > 0 else size.y
		var start := _x(preview.player.frame_time(segment.start_frame))
		var end := _x(preview.player.frame_time(segment.end_frame + 1))
		var rect := Rect2(start, RULER_HEIGHT + 2, maxf(1, end - start - 1), bottom - RULER_HEIGHT - 4)
		var color := Color("3b668f") if index % 2 == 0 else Color("634b92")
		draw_rect(rect, color.lightened(0.15) if selected == segment else color)
		for time in preview.player.frame_occurrences(segment.start_frame, AnimationEvent.RepeatPolicy.EVERY_PASS, 2 / scale_x):
			if _x(time) > start + 1:
				draw_line(Vector2(_x(time), rect.position.y), Vector2(_x(time), rect.end.y), Color("92b5d6"))
		if selected == segment:
			draw_rect(rect, Color("8edaff"), false, 2.0)
			_draw_handles(rect, true, true)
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
			_draw_events()
		if %AnchorTracks.button_pressed:
			_draw_keys()
		if %EffectTracks.button_pressed:
			_draw_effects()
		if %CollisionTracks.button_pressed:
			_draw_collisions()
	var top := float(%TimeScroll.scroll_vertical)
	draw_set_transform(Vector2(0, top))
	_draw_ruler(font, muted)
	draw_set_transform(Vector2.ZERO)
	var head := _head_x()
	draw_colored_polygon(PackedVector2Array([Vector2(head - 5, top), Vector2(head + 5, top), Vector2(head, top + 8)]), Color("75d8ff"))
	draw_line(Vector2(head, 0), Vector2(head, size.y), Color("75d8ff"), 2.0)
	if _gutter > 0:
		var left := float(%TimeScroll.scroll_horizontal)
		draw_rect(Rect2(left, 0, _gutter, size.y), Color("151f31"))
		var row_y := -1.0
		if selected:
			row_y = TRACK_TOP - KEY_ROW
		elif selected_event >= 0 and _event_row:
			row_y = TRACK_TOP
		elif selected_effect >= 0 and %EffectTracks.button_pressed:
			row_y = _effect_top() + selected_effect * KEY_ROW
		elif %AnchorTracks.button_pressed and _tracks.has(_highlight):
			row_y = _anchor_top() + _tracks.find(_highlight) * KEY_ROW
		elif %CollisionTracks.button_pressed and _areas.has(%CollisionEditor.selected):
			row_y = _collision_top() + _areas.find(%CollisionEditor.selected) * KEY_ROW
		if row_y >= 0:
			draw_rect(Rect2(left, row_y, _gutter, KEY_ROW), Color("263e60"))
			draw_rect(Rect2(left, row_y, 3, KEY_ROW), Color("75d8ff"))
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
		for row in (_tracks.size() if %AnchorTracks.button_pressed else 0):
			var tint := Color("ffce64") if _highlight == _tracks[row] else muted
			draw_string(font, Vector2(left + 6, _anchor_top() + KEY_ROW * row + 16),
				str(_tracks[row]), HORIZONTAL_ALIGNMENT_LEFT, 98, 12, tint)
		draw_rect(Rect2(left, top, _gutter, RULER_HEIGHT), Color("151f31"))
		draw_string(font, Vector2(left + 6, top + 16), "Tempo (s)", HORIZONTAL_ALIGNMENT_LEFT, 98, 11, muted)


func _draw_ruler(font: Font, muted: Color) -> void:
	draw_rect(Rect2(0, 0, size.x, RULER_HEIGHT), Color("101722"))
	var scale_x := _pixels_per_second()
	var step := pow(10.0, floorf(log(72.0 / scale_x) / log(10.0)))
	if step * scale_x < 72:
		step *= 2 if step * scale_x >= 36 else (5 if step * scale_x >= 14.4 else 10)
	var scroll := %TimeScroll as ScrollContainer
	var first := floori(_seconds(scroll.scroll_horizontal + _gutter) / step)
	var last := ceili(_seconds(scroll.scroll_horizontal + scroll.size.x) / step)
	for tick in range(first, last + 1):
		var x := _x(tick * step)
		if x > size.x:
			break
		draw_line(Vector2(x, 16), Vector2(x, RULER_HEIGHT), muted)
		for j in range(1, 5):
			var minor := x + j * step * scale_x / 5
			draw_line(Vector2(minor, 21), Vector2(minor, RULER_HEIGHT), muted)
		if x + 52 < size.x:
			var label := ("%.3f s" if step < 0.01 else "%.2f s") % (tick * step)
			draw_string(font, Vector2(x + 3, 13), label, HORIZONTAL_ALIGNMENT_LEFT, 68, 11, muted)

func _draw_keys() -> void:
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
		for time in preview.player.frame_occurrences(key.frame, AnimationEvent.RepeatPolicy.EVERY_PASS, 2 / _pixels_per_second()):
			var center := Vector2(_x(time), _anchor_top() + (row + 0.5) * KEY_ROW)
			var diamond := PackedVector2Array()
			for axis in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
				diamond.append(center + axis * 5)
			var key_frame: int = %AnchorEditor.selected_key if %AnchorEditor.selected_key else preview.player.source_frame()
			var active := key.anchor_name == _highlight and key.frame == key_frame
			draw_colored_polygon(diamond, Color.WHITE if active else Color("ffce64"))


func _get_tooltip(at_position: Vector2) -> String:
	if at_position.y < %TimeScroll.scroll_vertical + RULER_HEIGHT:
		return "Arraste para navegar · Ctrl + roda para zoom · Shift + roda para rolar"
	var row := floori((at_position.y - _collision_top()) / KEY_ROW)
	var hit := row >= 0 and row < _kinds.size() and _kinds[row] == AnimationCollisionSet.Kind.HIT
	if editable and (at_position.y < TRACK_TOP or hit):
		return "Arraste o centro para mover ou as bordas para ajustar · Esc cancela"
	if %EffectTracks.button_pressed and at_position.y >= _effect_top():
		var index := floori((at_position.y - _effect_top()) / KEY_ROW)
		if index < _effects.size() and _effects[index]:
			var fx := _effects[index]
			var duration := "%.3f s" % fx.duration_seconds if fx.use_seconds else "%d frames" % fx.duration_frames
			var hint := " · Arraste a borda direita para ajustar a duração" if editable else ""
			return "%s · início %d · %s%s" % [fx.effect_id, fx.start_frame, duration, hint]
	if not _event_row or _count == 0 or at_position.y < TRACK_TOP or at_position.y >= _anchor_top():
		return ""
	var names := PackedStringArray()
	for i in _events_at(at_position.x):
		names.append("%d · %s" % [_events[i].trigger_frame, _events[i].event_name])
	return "\n".join(names)


func _events_at(x: float) -> Array[int]:
	var matches: Array[int] = []
	var best := 6.0
	for i in _events.size():
		var event := _events[i]
		if not event:
			continue
		for time in preview.player.frame_occurrences(event.trigger_frame, event.repeat_policy, 2 / _pixels_per_second()):
			var distance := absf(_x(time) - x)
			if distance > best:
				continue
			if distance < best:
				matches.clear()
				best = distance
			matches.append(i)
	return matches


func _draw_events() -> void:
	draw_rect(Rect2(0, TRACK_TOP, size.x, KEY_ROW), Color("233757") if selected_event >= 0 else Color("202637"))
	var markers := {}
	for i in _events.size():
		var event := _events[i]
		if not event:
			continue
		for time in preview.player.frame_occurrences(event.trigger_frame, event.repeat_policy, 2 / _pixels_per_second()):
			if not markers.has(time):
				markers[time] = []
			markers[time].append(i)
	for time: float in markers:
		var indices: Array = markers[time]
		var frame := _events[indices[0]].trigger_frame
		var x := _x(time)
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


func _draw_effects() -> void:
	for i in _effects.size():
		if i == selected_effect:
			draw_rect(Rect2(0, _effect_top() + i * KEY_ROW, size.x, KEY_ROW), Color("233757"))
		var fx := _effects[i]
		if not fx:
			continue
		var last := preview.player.effect_window(fx, false, -1)
		if last.is_empty():
			continue
		var first: int = 1 if fx.repeat_policy == AnimationEvent.RepeatPolicy.EVERY_PASS else last.passage
		for passage in range(first, last.passage + 1):
			var window := preview.player.effect_window(fx, false, passage)
			var x := _x(window.begin)
			if x >= size.x:
				continue
			var width := maxf(2, _x(minf(window.end, _duration)) - x)
			var rect := Rect2(x, _effect_top() + KEY_ROW * i + 3, width, KEY_ROW - 6)
			var tint := Color("409779") if window.active else Color("26534e")
			draw_rect(rect, tint if fx.enabled else Color("474957"))
			if i == selected_effect:
				draw_rect(rect, Color("8cfacf"), false, 2)
				_draw_handles(rect, false, true)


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


func _draw_collisions() -> void:
	var action := preview.config.get_animation(preview.current_action)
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
		var source := action if action else AnimationConfig.new()
		for interval in preview.player.hit_intervals(box, source):
			var x := _x(interval.begin)
			var rect := Rect2(x, y + 3, maxf(2, _x(interval.end) - x), KEY_ROW - 6)
			draw_rect(rect, color)
			if box == %CollisionEditor.selected and interval.window_index == %CollisionEditor.window_index:
				_draw_handles(rect, interval.get("left", true), interval.get("right", true))
		if preview.player.crossed_hits.has(box) and not active:
			draw_circle(Vector2(_head_x(), y + KEY_ROW / 2), 4, Color.WHITE)
