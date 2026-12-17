extends RefCounted

# Um gesto usa sempre a projeção anterior à edição, mesmo se a duração mudar.
enum Edge { MOVE, LEFT, RIGHT }

var timeline: Control
var preview: CharacterPreview
var start_x: float
var scale_x: float
var initial_time: float
var was_playing: bool
var feedback := ""
var changed := false
var original: Resource
var edge := Edge.MOVE
var begin := 0.0
var end := 0.0
var passage := 1
var window_index := 0
var window: Vector2
var launch := 0.0
var index := 0
var _clock: CharacterAnimationPlayer
var _marker_distance := 6.0
var _count: int
var _start_frame: int
var _end_frame: int


func _init(track: Control, x: float) -> void:
	timeline = track
	preview = track.preview
	start_x = x
	scale_x = track._pixels_per_second()
	initial_time = preview.player.elapsed
	was_playing = preview.is_playing()
	_count = preview.get_frame_count()
	_clock = preview.player


func _handle(left: bool, right: bool) -> void:
	var width := minf(6, (end - begin) * scale_x * 0.3)
	if right and absf(start_x - timeline._x(end)) <= width:
		edge = Edge.RIGHT
	elif left and absf(start_x - timeline._x(begin)) <= width:
		edge = Edge.LEFT


func segment(item: AnimationSegment) -> void:
	original = item
	index = timeline._segments.find(item)
	_start_frame = timeline._segments[index - 1].end_frame + 1 if index else 1
	_end_frame = timeline._segments[index + 1].start_frame - 1 if index + 1 < timeline._segments.size() else _count
	# A lista de trabalho substitui segmentos inteiros. Manter os intervalos originais.
	var data := AnimationConfig.new()
	data.base_fps = preview.player.fps
	data.segments.assign(timeline._segments)
	_clock = CharacterAnimationPlayer.new()
	_clock.start_timeline(_count, data, preview.current_direction)
	_clock.set_configured(preview.player.configured)
	begin = _clock.frame_time(item.start_frame)
	end = _clock.frame_time(item.end_frame + 1)
	_handle(true, true)


func marker(item: Resource, frame: int, policy := AnimationEvent.RepeatPolicy.EVERY_PASS) -> void:
	for time in _clock.frame_occurrences(frame, policy, 2 / scale_x):
		var distance := absf(timeline._x(time) - start_x)
		if distance <= _marker_distance:
			_marker_distance = distance
			original = item
			begin = time


func effect(fx: AnimationEffect) -> void:
	var last := _clock.effect_window(fx, false, -1)
	if not last:
		return
	var first: int = 1 if fx.repeat_policy == AnimationEvent.RepeatPolicy.EVERY_PASS else last.passage
	for i in range(last.passage, first - 1, -1):
		var interval := _clock.effect_window(fx, false, i)
		if start_x >= timeline._x(interval.begin) and start_x <= timeline._x(interval.end):
			original = fx
			begin = interval.begin
			end = interval.end
			passage = i
			_handle(false, true)
			return


func hitbox(box: AnimationCollision) -> void:
	var action := preview.config.get_animation(preview.current_action)
	if not action:
		return
	for interval in _clock.hit_intervals(box, action):
		if start_x >= timeline._x(interval.begin) and start_x <= timeline._x(interval.end):
			original = box
			begin = interval.begin
			end = interval.end
			launch = interval.get("launch", 0.0)
			window_index = interval.window_index
			window = box.windows[window_index]
			_handle(interval.get("left", true), interval.get("right", true))
			timeline.get_node("%CollisionEditor")._select_window(window_index)
			return


func move(x: float) -> void:
	if not original or (not changed and absf(x - start_x) < 2):
		return
	var delta := (x - start_x) / scale_x
	var time := maxf(0, (end if edge == Edge.RIGHT else begin) + delta)
	var body := _clock.cycle_duration()
	if timeline.get_node("%SnapTime").button_pressed and time < body:
		time = _clock.nearest_frame_time(time)
	var frame := _clock.frame_at_time(minf(body, _clock.nearest_frame_time(minf(body, time))))
	if original is AnimationSegment:
		_segment(delta)
	elif original is AnimationCollision:
		_window(time)
	elif original is AnimationEffect:
		_effect(frame, time)
	elif original is AnimationEvent:
		var editor = timeline.get_node("%EventEditor")
		if editor._events[editor.selected].trigger_frame == frame:
			return
		var event := original.duplicate() as AnimationEvent
		event.trigger_frame = frame
		editor._events[editor.selected] = event
		editor._commit()
		editor.select_event(editor.selected)
		_show(_closest(frame, time, event.repeat_policy))
	elif original is AnimationAnchor:
		var editor = timeline.get_node("%AnchorEditor")
		if editor.selected_key == frame:
			return
		for key in editor._keys:
			if key.frame == frame:
				feedback = "Já existe uma chave no frame %d" % frame
				return
		editor._move_key(frame)
		editor.select_key(frame)
		_show(_closest(frame, time))


func _closest(frame: int, time: float, policy := AnimationEvent.RepeatPolicy.EVERY_PASS) -> float:
	var nearest := INF
	for instant in _clock.frame_occurrences(frame, policy, 1 / scale_x):
		if absf(instant - time) < absf(nearest - time):
			nearest = instant
	return nearest


func _show(time: float, duration := 0.0) -> void:
	changed = true
	preview.seek_time(time)
	feedback = "Frame %d · %.3f s · Pass. %d" % [preview.player.source_frame(), preview.player.elapsed, preview.player.current_pass]
	if duration > 0:
		feedback += " · Duração %.3f s" % duration
	timeline.navigated.emit()


func _effect(frame: int, time: float) -> void:
	var editor = timeline.get_node("%EffectEditor")
	var fx := original.duplicate() as AnimationEffect
	var current: AnimationEffect = editor._effects[editor.selected]
	if edge == Edge.RIGHT:
		if fx.use_seconds:
			if not fx.finish_independently:
				time = minf(time, _clock.cycle_duration())
			fx.duration_seconds = clampf(snappedf(time - begin, 0.001), 0.001, 3600)
		else:
			fx.duration_frames = clampi(_clock.elapsed_frames(begin, minf(time, _clock.cycle_duration())), 1, 100000)
	else:
		fx.start_frame = frame
	if fx.start_frame == current.start_frame and fx.duration_frames == current.duration_frames \
			and fx.duration_seconds == current.duration_seconds:
		return
	editor._effects[editor.selected] = fx
	editor._commit()
	editor.select_effect(editor.selected)
	var interval := _clock.effect_window(fx, false, passage)
	_show(interval.end - 0.0001 if edge == Edge.RIGHT else interval.begin, interval.duration)


func _window(time: float) -> void:
	var box := original as AnimationCollision
	var seconds := not box.effect_id.is_empty()
	var low := 0.0 if seconds else 1.0
	var high := 3600.0 if seconds else float(_count + 1)
	var step := 0.001 if seconds else 1.0
	var origin := end if edge == Edge.RIGHT else begin
	var delta := snappedf(time - origin, step) if seconds else float(_clock.elapsed_frames(origin, minf(time, _clock.cycle_duration())))
	var pair := window
	match edge:
		Edge.LEFT:
			pair.x = clampf(window.x + delta, low, window.y - step)
		Edge.RIGHT:
			pair.y = clampf(window.y + delta, window.x + step, high)
		Edge.MOVE:
			pair += Vector2.ONE * clampf(delta, low - window.x, high - window.y)
	if pair == box.windows[window_index]:
		return
	box.windows[window_index] = pair
	var editor = timeline.get_node("%CollisionEditor")
	editor._select_window(window_index)
	editor._commit()
	var a := launch + pair.x if seconds else begin
	var b := launch + pair.y if seconds else end
	if not seconds:
		var action := preview.config.get_animation(preview.current_action)
		var best := INF
		for interval in _clock.hit_intervals(box, action):
			if interval.window_index != window_index:
				continue
			var distance := absf(time - (interval.end if edge == Edge.RIGHT else interval.begin))
			if distance < best:
				best = distance
				a = interval.begin
				b = interval.end
	_show(b - 0.0001 if edge == Edge.RIGHT else a, b - a)


func _segment(delta: float) -> void:
	var base := original as AnimationSegment
	var segment := base.duplicate() as AnimationSegment
	# Nas lacunas a velocidade é a base. Nas alças medir a distância expandida
	# a partir da primeira ou última passagem, sem saltar ao repetir.
	match edge:
		Edge.MOVE:
			var offset := clampi(roundi(delta * _clock.fps), _start_frame - base.start_frame, _end_frame - base.end_frame)
			segment.start_frame += offset
			segment.end_frame += offset
		Edge.LEFT:
			var offset := _clock.elapsed_frames(begin, begin + delta)
			segment.start_frame = clampi(base.start_frame + offset, _start_frame, base.end_frame)
		Edge.RIGHT:
			var offset := _clock.elapsed_frames(end, end + delta)
			segment.end_frame = clampi(base.end_frame + offset, base.start_frame, _end_frame)
	var current: AnimationSegment = timeline._segments[index]
	if not segment.is_valid() or (segment.start_frame == current.start_frame and segment.end_frame == current.end_frame):
		return
	timeline._segments[index] = segment
	timeline._commit(segment)
	timeline._select(segment)
	var start := preview.player.frame_time(segment.start_frame)
	var finish := preview.player.frame_time(segment.end_frame + 1)
	_show(finish - 0.0001 if edge == Edge.RIGHT else start, finish - start)
