class_name CharacterAnimationPlayer
extends RefCounted

signal finished
signal event_triggered(context: Dictionary)

# Um intervalo por segmento, independentemente da quantidade de passagens.
class Span:
	var segment: AnimationSegment
	var start_time: float
	var duration: float
	var passes: int
	var ramp: float

	func _init(data: AnimationSegment, start: float, fps: float) -> void:
		segment = data
		start_time = start
		var base := data.get_frame_count() / fps
		var single := base / data.integrated_speed(1.0)
		passes = data.repeat_count
		if data.repeat_by_duration:
			# Não abrir outra passagem se o prazo coincidir com o fim da atual.
			passes = maxi(1, ceili(data.repeat_seconds / single - 1e-10))
		duration = single * passes
		ramp = duration if data.continuous_acceleration else single
		if data.continuous_acceleration and data.repeat_by_duration:
			ramp = data.repeat_seconds
			var remaining := base * passes - ramp * data.integrated_speed(1.0)
			duration = ramp + maxf(remaining, 0.0) / data.get_speed(1.0)

	func progress(seconds: float) -> float:
		if segment.continuous_acceleration:
			return seconds / ramp
		return fmod(seconds, ramp) / ramp

	func distance(seconds: float, fps: float) -> float:
		if segment.continuous_acceleration:
			return fps * ramp * segment.integrated_speed(seconds / ramp)
		var complete := floori(seconds / ramp)
		var fraction := maxf(0.0, seconds / ramp - complete)
		return complete * segment.get_frame_count() + fps * ramp * segment.integrated_speed(fraction)

	func time_at(frame_distance: float, fps: float) -> float:
		if frame_distance <= 0.0:
			return start_time
		# Busca inversa na navegação e nos gatilhos, usando a mesma curva da reprodução.
		var low := 0.0
		var high := duration
		for i in 52:
			var mid := (low + high) * 0.5
			if distance(mid, fps) < frame_distance:
				low = mid
			else:
				high = mid
		return start_time + high


var fps := 24.0
var loop := true
var configured := true
var elapsed := 0.0
var original_duration := 0.0
var effective_duration := 0.0
var active_segment: AnimationSegment
var current_pass := 1
var pass_count := 1
var instant_speed := 1.0
var timeline_error := ""

var cycle := 1
var _events: Dictionary = {}
var _event_frames: Array[int] = []
var _played: Dictionary = {}
var _in_cycle: Dictionary = {}
var _initial_pending := true

var _sprite: AnimatedSprite2D
var _spans: Array[Span] = []
var _config: AnimationConfig
var _count := 0
var _ended := false
var _direction := "s"
var _anchor_keys: Dictionary = {}
var _source_position := 1.0


func _init(sprite: AnimatedSprite2D) -> void:
	_sprite = sprite
	_sprite.process_mode = Node.PROCESS_MODE_DISABLED


func start(animation: StringName, config: AnimationConfig = null, direction: String = "s") -> void:
	_sprite.play(animation)
	_count = _sprite.sprite_frames.get_frame_count(animation)
	_direction = direction
	_reset_emission()
	refresh_events(config)
	refresh_anchors(config)
	_ended = false
	elapsed = 0.0
	fps = config.base_fps if config else _sprite.sprite_frames.get_animation_speed(animation)
	loop = config.loop if config else _sprite.sprite_frames.get_animation_loop(animation)
	_rebuild()
	_present()


func _rebuild() -> void:
	_spans.clear()
	timeline_error = ""
	original_duration = _count / fps
	effective_duration = original_duration
	if not _config:
		return
	var next := 1
	var time := 0.0
	for segment in _config.segments:
		if not segment or not segment.is_valid() or segment.start_frame < next or segment.end_frame > _count:
			timeline_error = "Intervalos inválidos. Usando a sequência original."
			_spans.clear()
			return
		time += (segment.start_frame - next) / fps
		var span := Span.new(segment, time, fps)
		_spans.append(span)
		time += span.duration
		next = segment.end_frame + 1
	effective_duration = time + (_count + 1 - next) / fps


func segment_duration(segment: AnimationSegment) -> float:
	for span in _spans:
		if span.segment == segment:
			return span.duration
	return 0.0


func cycle_duration() -> float:
	return effective_duration if configured else original_duration


func refresh_events(config: AnimationConfig) -> void:
	_config = config
	_events.clear()
	_event_frames.clear()
	if not config:
		return
	var registered := {}
	for event in config.events:
		if not event or not event.can_emit(_count) or registered.has(event.event_name):
			continue
		registered[event.event_name] = true
		if not _events.has(event.trigger_frame):
			_event_frames.append(event.trigger_frame)
			_events[event.trigger_frame] = []
		_events[event.trigger_frame].append(event)
	_event_frames.sort()


func _reset_emission() -> void:
	cycle = 1
	_played.clear()
	_in_cycle.clear()
	_initial_pending = true


func advance(delta: float) -> void:
	if not _sprite.is_playing() or _count == 0 or delta <= 0.0:
		return
	var duration := cycle_duration()
	var target := elapsed + delta * _sprite.speed_scale
	var wraps := floori((target + 1e-10) / duration) if loop else 0
	if _event_frames.is_empty():
		cycle += wraps
		if wraps:
			_in_cycle.clear()
		_initial_pending = false
	else:
		for i in wraps:
			_cross_events(duration)
			cycle += 1
			_in_cycle.clear()
			_initial_pending = true
			elapsed = 0.0
	target = clampf(target - wraps * duration, 0.0, duration)
	if not _event_frames.is_empty():
		_cross_events(target)
	elapsed = target
	if not loop and elapsed + 1e-10 >= duration:
		elapsed = duration
		_ended = true
		_present()
		_sprite.pause()
		finished.emit()
		return
	_present()


# Cada intervalo inclui a chegada e exclui a saída, exceto ao entrar em um ciclo.
func _cross_events(target: float) -> void:
	var start := -1.0 if _initial_pending else elapsed
	_initial_pending = false
	var base_frame := 1
	var base_time := 0.0
	if configured:
		for index in _spans.size():
			var span := _spans[index]
			var segment := span.segment
			_cross_linear(start, target, base_frame, segment.start_frame - 1, base_time)
			if target + 1e-10 < span.start_time:
				return
			base_time = span.start_time + span.duration
			base_frame = segment.end_frame + 1
			if start >= base_time:
				continue
			var length := segment.get_frame_count()
			var first := 0
			if start + 1e-10 >= span.start_time:
				first = floori(span.distance(maxf(0.0, start - span.start_time), fps) + 1e-8) + 1
			var local := clampf(target - span.start_time, 0.0, span.duration)
			var last := mini(length * span.passes - 1, floori(span.distance(local, fps) + 1e-8))
			if first > last:
				continue
			for pass_index in range(floori(float(first) / length), floori(float(last) / length) + 1):
				var offset := pass_index * length
				var low := segment.start_frame + maxi(0, first - offset)
				var high := segment.start_frame + mini(length - 1, last - offset)
				for frame in _event_frames:
					if frame > high:
						break
					if frame >= low:
						var time := span.time_at(offset + frame - segment.start_frame, fps)
						_emit_frame(frame, time, index + 1, pass_index + 1, span.passes)
	_cross_linear(start, target, base_frame, _count, base_time)


func _cross_linear(start: float, target: float, first: int, last: int, time: float) -> void:
	if first > last or target + 1e-10 < time:
		return
	var low := first + maxi(0, floori((start - time + 1e-10) * fps) + 1)
	var high := mini(last, first + floori((target - time + 1e-10) * fps))
	if low > high:
		return
	for frame in _event_frames:
		if frame > high:
			break
		if frame >= low:
			_emit_frame(frame, time + (frame - first) / fps, 0, 1, 1)


func _emit_frame(frame: int, time: float, segment: int, passage: int, total: int) -> void:
	for event: AnimationEvent in _events[frame]:
		var id := event.event_name
		match event.repeat_policy:
			AnimationEvent.RepeatPolicy.FIRST_PASS_ONLY:
				if passage != 1:
					continue
			AnimationEvent.RepeatPolicy.LAST_PASS_ONLY:
				if passage != total:
					continue
			AnimationEvent.RepeatPolicy.ONCE_PER_CYCLE:
				if _in_cycle.has(id):
					continue
				_in_cycle[id] = true
			AnimationEvent.RepeatPolicy.ONCE_PER_PLAYBACK:
				if _played.has(id):
					continue
				_played[id] = true
		event_triggered.emit({
			"event_name": id, "event_type": event.event_type, "action": _config.action_name,
			"direction": _direction, "frame": frame, "segment": segment,
			"passage": passage, "pass_count": total, "cycle": cycle, "time": time,
			"parameters": event.parameters.duplicate(true)
		})


func _present() -> void:
	active_segment = null
	current_pass = 1
	pass_count = 1
	instant_speed = 1.0
	if _count == 0:
		return
	var position := elapsed * fps
	if configured:
		for span in _spans:
			if elapsed + 1e-10 < span.start_time:
				break
			var segment := span.segment
			var local := maxf(0.0, elapsed - span.start_time)
			if local + 1e-10 >= span.duration and not (_ended and segment.end_frame == _count):
				position = segment.end_frame + (local - span.duration) * fps
				continue
			active_segment = segment
			pass_count = span.passes
			var length := segment.get_frame_count()
			var distance := span.distance(local, fps)
			current_pass = mini(pass_count, floori((distance + 1e-8) / length) + 1)
			position = segment.start_frame - 1 + distance - (current_pass - 1) * length
			instant_speed = segment.get_speed(1.0 if _ended else span.progress(local))
			break
	position = clampf(position, 0.0, _count)
	var index := mini(_count - 1, floori(position + 1e-8))
	_source_position = clampf(position + 1.0, index + 1.0, float(_count))
	# Antes de repetir, não interpolar para fora do trecho em execução.
	if active_segment and current_pass < pass_count:
		_source_position = minf(_source_position, active_segment.end_frame)
	_sprite.set_frame_and_progress(index, clampf(position - index, 0.0, 1.0))


func source_frame() -> int:
	return _sprite.frame + 1


func refresh_anchors(config: AnimationConfig) -> void:
	_anchor_keys.clear()
	if config:
		for key in config.anchors:
			if key and key.direction == _direction and not _anchor_keys.has(key.anchor_name):
				_anchor_keys[key.anchor_name] = config.get_anchor_keys(key.anchor_name, _direction)


func get_anchor(anchor_name: StringName) -> AnimationConfig.AnchorPose:
	if not _anchor_keys.has(anchor_name):
		return null
	return AnimationConfig.sample_anchor(_anchor_keys[anchor_name], _source_position)


func anchor_names() -> Array:
	return _anchor_keys.keys()


func _locate(source: int, passage: int) -> void:
	_initial_pending = false
	var time := (source - 1) / fps
	if configured:
		for span in _spans:
			var segment := span.segment
			if source < segment.start_frame:
				break
			if source <= segment.end_frame:
				var offset := source - segment.start_frame
				if active_segment == segment:
					offset += (mini(passage, span.passes) - 1) * segment.get_frame_count()
				time = span.time_at(offset, fps)
				break
			time = span.start_time + span.duration + (source - 1 - segment.end_frame) / fps
	elapsed = time
	_ended = false
	_present()


func seek(source: int) -> void:
	if _count > 0:
		pause()
		_locate(clampi(source, 1, _count), current_pass)


func update_timeline(config: AnimationConfig) -> void:
	refresh_events(config)
	refresh_anchors(config)
	_rebuild()
	if _count > 0:
		_locate(source_frame(), current_pass)


func set_configured(enabled: bool) -> void:
	if configured != enabled:
		configured = enabled
		_locate(source_frame(), 1)


func play() -> void:
	if _ended:
		seek(1)
		_reset_emission()
	_sprite.play()
	_present()


func pause() -> void:
	_sprite.pause()


func set_fps(value: float) -> void:
	if fps != value and value > 0:
		fps = value
		update_timeline(_config)


func set_loop(enabled: bool) -> void:
	loop = enabled


func set_speed(speed: float) -> void:
	_sprite.speed_scale = maxf(speed, 0.01)
