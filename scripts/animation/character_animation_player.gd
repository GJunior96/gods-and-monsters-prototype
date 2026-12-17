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
# Fração do passo além do fim da ação, para continuar visuais sem perder tempo.
var overflow_seconds := 0.0
var crossed_hits: Array[AnimationCollision] = []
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

var frame_progress := 0.0
var _frame_index := 0
var _playing := false
var _speed := 1.0
var _sprite: AnimatedSprite2D
var _spans: Array[Span] = []
var _config: AnimationConfig
var _count := 0
var _ended := false
var _direction := "s"
var _anchor_keys: Dictionary = {}
var _source_position := 1.0


func _init(sprite: AnimatedSprite2D = null) -> void:
	_sprite = sprite
	if _sprite:
		_sprite.process_mode = Node.PROCESS_MODE_DISABLED


func start(animation: StringName, config: AnimationConfig = null, direction: String = "s") -> void:
	_sprite.play(animation)
	fps = config.base_fps if config else _sprite.sprite_frames.get_animation_speed(animation)
	loop = config.loop if config else _sprite.sprite_frames.get_animation_loop(animation)
	_begin(_sprite.sprite_frames.get_frame_count(animation), config, direction)


# Trocar apenas a apresentação direcional mantém o ciclo e a emissão já registrada.
func switch_direction(animation: StringName, direction: String, config: AnimationConfig) -> void:
	_direction = direction
	_sprite.animation = animation
	var count := _sprite.sprite_frames.get_frame_count(animation)
	if count != _count or config != _config:
		_count = count
		refresh_events(config)
		_rebuild()
	refresh_anchors(_config)
	crossed_hits.clear()
	var duration := preview_duration(_config)
	elapsed = minf(elapsed, duration)
	_ended = elapsed >= duration
	if _playing:
		_sprite.play()
	else:
		_sprite.pause()
	_present()


# Execução sem apresentação. Uma ação de ataque percorre todas as passagens uma vez.
func start_timeline(count: int, config: AnimationConfig, direction: String) -> void:
	fps = config.base_fps
	loop = false
	_begin(count, config, direction)


func _begin(count: int, config: AnimationConfig, direction: String) -> void:
	_count = count
	_playing = true
	_direction = direction
	_reset_emission()
	refresh_events(config)
	refresh_anchors(config)
	_ended = false
	elapsed = 0.0
	overflow_seconds = 0.0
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
	crossed_hits.clear()
	cycle = 1
	_played.clear()
	_in_cycle.clear()
	_initial_pending = true


func advance(delta: float, preview_action: AnimationConfig = null, minimum_duration := 0.0) -> void:
	overflow_seconds = 0.0
	var rate := playback_rate()
	if rate <= 0.0 or _count == 0 or delta <= 0.0:
		return
	var duration := maxf(minimum_duration, preview_duration(preview_action))
	var target := elapsed + delta * rate
	var wraps := 0
	if loop and target + 1e-10 >= duration:
		target -= duration
		# Efeitos únicos da reprodução podem estender somente o primeiro ciclo.
		duration = preview_duration(preview_action, true)
		var extra := floori((target + 1e-10) / duration)
		wraps = 1 + extra
		target -= extra * duration
	_trace_hits(preview_action, target, wraps)
	if _event_frames.is_empty():
		cycle += wraps
		if wraps:
			_in_cycle.clear()
		_initial_pending = false
	else:
		for i in wraps:
			_cross_events(cycle_duration())
			cycle += 1
			_in_cycle.clear()
			_initial_pending = true
			elapsed = 0.0
	overflow_seconds = maxf(0.0, target - duration)
	target = clampf(target, 0.0, duration)
	if not _event_frames.is_empty():
		_cross_events(minf(target, cycle_duration()))
	elapsed = target
	if not loop and elapsed + 1e-10 >= duration:
		elapsed = duration
		_ended = true
		_present()
		pause()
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
		var context := {
			"event_name": id, "event_type": event.event_type, "action": _config.action_name,
			"direction": _direction, "frame": frame, "segment": segment,
			"passage": passage, "pass_count": total, "cycle": cycle, "time": time,
			"parameters": event.parameters.duplicate(true)
		}
		if event.anchor_name and _anchor_keys.has(event.anchor_name):
			context["anchor_pose"] = AnimationConfig.sample_anchor(_anchor_keys[event.anchor_name], frame)
		event_triggered.emit(context)


func _present() -> void:
	active_segment = null
	current_pass = 1
	pass_count = 1
	instant_speed = 1.0
	if _count == 0:
		return
	_source_position = _sample_position(elapsed, true)


# Amostragem pura para janelas atravessadas sem seek ou reemissão de eventos.
func anchor_at_time(id: StringName, seconds: float) -> AnimationConfig.AnchorPose:
	if not _anchor_keys.has(id):
		return null
	return AnimationConfig.sample_anchor(_anchor_keys[id], _sample_position(seconds, false))


func _sample_position(seconds: float, present: bool) -> float:
	var body_time := clampf(seconds, 0.0, cycle_duration())
	var position := body_time * fps
	var limit := float(_count)
	if configured:
		for span in _spans:
			if body_time + 1e-10 < span.start_time:
				break
			var segment := span.segment
			var local := maxf(0.0, body_time - span.start_time)
			if local + 1e-10 >= span.duration and not (body_time >= cycle_duration() and segment.end_frame == _count):
				position = segment.end_frame + (local - span.duration) * fps
				continue
			var length := segment.get_frame_count()
			var distance := span.distance(local, fps)
			var passage := mini(span.passes, floori((distance + 1e-8) / length) + 1)
			position = segment.start_frame - 1 + distance - (passage - 1) * length
			if passage < span.passes:
				limit = segment.end_frame
			if present:
				active_segment = segment
				pass_count = span.passes
				current_pass = passage
				instant_speed = segment.get_speed(1.0 if body_time >= cycle_duration() else span.progress(local))
			break
	position = clampf(position, 0.0, _count)
	var index := mini(_count - 1, floori(position + 1e-8))
	if present:
		_frame_index = index
		frame_progress = clampf(position - index, 0.0, 1.0)
		if _sprite:
			_sprite.set_frame_and_progress(index, frame_progress)
	return clampf(position + 1.0, index + 1.0, limit)


func source_frame() -> int:
	return _frame_index + 1


func direction() -> String:
	return _direction


func action_config() -> AnimationConfig:
	return _config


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
	crossed_hits.clear()
	_initial_pending = false
	elapsed = frame_time(source, passage)
	_ended = false
	_present()


func frame_time(source: int, passage := 1) -> float:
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
	return time


# Consultas sem seek. O frame de origem começa em 1, a distância expandida em 0.
func frame_at_time(seconds: float) -> int:
	return floori(_sample_position(seconds, false))


func elapsed_frames(begin: float, end: float) -> int:
	return roundi(_distance_at(end) - _distance_at(begin))


func nearest_frame_time(seconds: float) -> float:
	if seconds >= cycle_duration() or seconds <= 0.0:
		return seconds
	var index := floori(_distance_at(seconds))
	var before := _time_at_distance(index)
	var after := _time_at_distance(index + 1)
	return before if seconds - before <= after - seconds else after


func frame_occurrences(source: int, policy := AnimationEvent.RepeatPolicy.EVERY_PASS,
		min_spacing := 0.0) -> PackedFloat64Array:
	var times := PackedFloat64Array()
	if source < 1 or source > _count:
		return times
	if configured:
		for span in _spans:
			var segment := span.segment
			if source < segment.start_frame or source > segment.end_frame:
				continue
			var offset := source - segment.start_frame
			var length := segment.get_frame_count()
			var first := span.passes - 1 if policy == AnimationEvent.RepeatPolicy.LAST_PASS_ONLY else 0
			var limit := span.passes if policy == AnimationEvent.RepeatPolicy.EVERY_PASS else first + 1
			var passage := first
			while passage < limit:
				var time := span.time_at(offset + passage * length, fps)
				times.append(time)
				passage += 1
				# Não materializar milhões de repetições menores que um pixel.
				if min_spacing > 0 and passage < limit:
					var local := minf(span.duration, time + min_spacing - span.start_time)
					passage = maxi(passage, ceili((span.distance(local, fps) - offset) / length))
			return times
	times.append(frame_time(source))
	return times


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


func restart() -> void:
	elapsed = 0.0
	_ended = false
	_reset_emission()
	_playing = true
	if _sprite:
		_sprite.play()
	_present()


func seek_time(seconds: float, duration: float) -> void:
	crossed_hits.clear()
	pause()
	_initial_pending = false
	elapsed = clampf(seconds, 0.0, duration)
	_ended = elapsed >= duration
	_present()


func play() -> void:
	if _ended:
		restart()
		return
	_playing = true
	if _sprite:
		_sprite.play()
	_present()


func pause() -> void:
	_playing = false
	if _sprite:
		_sprite.pause()


func set_fps(value: float) -> void:
	if fps != value and value > 0:
		fps = value
		update_timeline(_config)


func set_loop(enabled: bool) -> void:
	loop = enabled


func set_speed(speed: float) -> void:
	_speed = maxf(speed, 0.01)
	if _sprite:
		_sprite.speed_scale = _speed


# Distância em frames percorridos, incluindo as passagens anteriores.
# O índice interno zero corresponde ao primeiro frame de origem.
func _distance_at(time: float) -> float:
	var extra := 0
	if configured:
		for span in _spans:
			if time < span.start_time:
				return extra + span.segment.start_frame - 1 - (span.start_time - time) * fps
			if time < span.start_time + span.duration:
				return extra + span.segment.start_frame - 1 + span.distance(time - span.start_time, fps)
			extra += (span.passes - 1) * span.segment.get_frame_count()
	return extra + _count - (cycle_duration() - time) * fps


func _time_at_distance(distance: float) -> float:
	var extra := 0
	if configured:
		for span in _spans:
			var local := distance - extra - span.segment.start_frame + 1
			if local < 0:
				return span.start_time + local / fps
			var length := span.segment.get_frame_count()
			if local < length * span.passes:
				return span.time_at(local, fps)
			extra += (span.passes - 1) * length
	return cycle_duration() - (extra + _count - distance) / fps


# A política escolhe o início. A duração pode atravessar a borda de um segmento.
# A consulta é pura para que um seek não dependa do histórico de eventos.
func effect_window(effect: AnimationEffect, project_track := false, requested_pass := 0) -> Dictionary:
	if effect.start_frame < 1 or effect.start_frame > _count:
		return {}
	var cursor := _distance_at(minf(elapsed, cycle_duration()))
	var start := effect.start_frame - 1
	var passage := 1
	var total := 1
	var length := 0
	if configured:
		for span in _spans:
			if effect.start_frame < span.segment.start_frame:
				break
			if effect.start_frame <= span.segment.end_frame:
				length = span.segment.get_frame_count()
				total = span.passes
				break
			start += (span.passes - 1) * span.segment.get_frame_count()
	if total > 1:
		match effect.repeat_policy:
			AnimationEvent.RepeatPolicy.EVERY_PASS:
				var current := 1 + floori((cursor - start + 1e-8) / length)
				passage = total if requested_pass < 0 else clampi(requested_pass if requested_pass else current, 1, total)
			AnimationEvent.RepeatPolicy.LAST_PASS_ONLY:
				passage = total
	start += (passage - 1) * length
	var begin := _time_at_distance(start)
	var end := cycle_duration()
	if effect.use_seconds:
		end = begin + effect.duration_seconds
		if not effect.finish_independently:
			end = minf(end, cycle_duration())
	else:
		end = minf(end, _time_at_distance(start + effect.duration_frames))
	if not effect.allow_overlap and passage < total and effect.repeat_policy == AnimationEvent.RepeatPolicy.EVERY_PASS:
		end = minf(end, _time_at_distance(start + length))
	var eligible := effect.repeat_policy != AnimationEvent.RepeatPolicy.ONCE_PER_PLAYBACK or cycle == 1
	var age := elapsed - begin if effect.use_seconds else (cursor - start) / fps
	return {
		"active": eligible and effect.enabled and elapsed + 1e-10 >= begin and elapsed + 1e-10 < end,
		"begin": begin, "end": end, "passage": passage, "age": maxf(0.0, age), "duration": end - begin,
		"ranges": _source_ranges(start, _distance_at(minf(end, cycle_duration()))) if project_track else []
	}


func active_windows(effect: AnimationEffect) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var window := effect_window(effect)
	while window.get("active", false):
		result.append(window)
		if not effect.allow_overlap or window.passage == 1 or effect.repeat_policy != AnimationEvent.RepeatPolicy.EVERY_PASS:
			break
		# Ocorrências anteriores têm fins monotônicos. Parar na primeira já encerrada.
		window = effect_window(effect, false, window.passage - 1)
	return result


func effect_end(effect: AnimationEffect, later_cycle := false) -> float:
	if not effect.enabled or not effect.scene or not effect.use_seconds or not effect.finish_independently:
		return 0.0
	if effect.anchor_name and not _anchor_keys.has(effect.anchor_name):
		return 0.0
	if (cycle > 1 or later_cycle) and effect.repeat_policy == AnimationEvent.RepeatPolicy.ONCE_PER_PLAYBACK:
		return 0.0
	return effect_window(effect, false, -1).get("end", 0.0)


func preview_duration(action: AnimationConfig, later_cycle := false) -> float:
	var duration := cycle_duration()
	if action:
		for effect in action.effects:
			if effect:
				duration = maxf(duration, effect_end(effect, later_cycle))
		var group := hit_group(action)
		if group:
			for box in group.shapes:
				if not box.enabled or not box.effect_id:
					continue
				var fx := action.find_effect(box.effect_id)
				if fx and effect_end(fx, later_cycle) > 0:
					var start: float = effect_window(fx, false, -1).begin
					for interval in box.windows:
						duration = maxf(duration, start + interval.y)
	return duration


func effect_anchor(effect: AnimationEffect) -> AnimationConfig.AnchorPose:
	if effect.follow:
		return get_anchor(effect.anchor_name)
	if not _anchor_keys.has(effect.anchor_name):
		return null
	return AnimationConfig.sample_anchor(_anchor_keys[effect.anchor_name], effect.start_frame)


func playback_rate() -> float:
	if not _sprite:
		return _speed if _playing else 0.0
	return _sprite.speed_scale if _sprite.is_playing() else 0.0


# Projeta o intervalo expandido na régua de origem sem desenhar repetições em dobro.
func _source_ranges(start: float, end: float) -> Array[Vector2]:
	var ranges: Array[Vector2] = []
	var extra := 0
	if configured:
		for span in _spans:
			var length := span.segment.get_frame_count()
			var base := span.segment.start_frame - 1
			var first := base + extra
			if end <= first:
				break
			if start < first:
				ranges.append(Vector2(start - extra, base))
				start = first
			var limit := first + length * span.passes
			if start < limit:
				var count := minf(end, limit) - start
				var offset := fposmod(start - first, length)
				if count >= length:
					ranges.append(Vector2(base, base + length))
				else:
					ranges.append(Vector2(base + offset, base + minf(length, offset + count)))
					if offset + count > length:
						ranges.append(Vector2(base, base + offset + count - length))
				start = limit
			extra += length * (span.passes - 1)
	if start < end:
		ranges.append(Vector2(start - extra, end - extra))
	return ranges


func hit_group(action: AnimationConfig) -> AnimationCollisionSet:
	var kind := AnimationCollisionSet.Kind.HIT
	var local := AnimationCollisionSet.find_in(action.collisions, kind, _direction)
	return local if local else AnimationCollisionSet.find_in(action.collisions, kind)


# Intervalos em segundos efetivos. Frames de origem começam em 1, fim exclusivo.
func hit_intervals(box: AnimationCollision, action: AnimationConfig, later_cycle := false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if box.anchor_name and not _anchor_keys.has(box.anchor_name):
		return result
	if box.effect_id:
		var fx := action.find_effect(box.effect_id)
		if not fx or not fx.enabled or not fx.scene or (fx.anchor_name and not _anchor_keys.has(fx.anchor_name)):
			return result
		if fx.repeat_policy == AnimationEvent.RepeatPolicy.ONCE_PER_PLAYBACK and (cycle > 1 or later_cycle):
			return result
		var last := effect_window(fx, false, -1)
		if last.is_empty():
			return result
		var count: int = last.passage if fx.repeat_policy == AnimationEvent.RepeatPolicy.EVERY_PASS else 1
		var limit := INF if fx.use_seconds and fx.finish_independently else cycle_duration()
		for i in range(count, 0, -1):
			var occurrence := last if i == count else effect_window(fx, false, i)
			for index in box.windows.size():
				var window := box.windows[index]
				var begin: float = occurrence.begin + window.x
				var end := minf(limit, occurrence.begin + window.y)
				if end > begin:
					result.append({"begin": begin, "end": end, "launch": occurrence.begin,
						"passage": occurrence.passage, "window_index": index, "right": end >= occurrence.begin + window.y})
			if not fx.allow_overlap:
				limit = occurrence.begin
		return result
	var extra := 0
	var first := 1
	if configured:
		for span in _spans:
			var segment := span.segment
			_append_hit_range(result, box, first, segment.start_frame, extra)
			for i in span.passes:
				_append_hit_range(result, box, segment.start_frame, segment.end_frame + 1, extra)
				if i + 1 < span.passes:
					extra += segment.get_frame_count()
			first = segment.end_frame + 1
	_append_hit_range(result, box, first, _count + 1, extra)
	return result


func _append_hit_range(result: Array[Dictionary], box: AnimationCollision, first: int, limit: int, extra: int) -> void:
	for index in box.windows.size():
		var window := box.windows[index]
		var start := maxi(first, int(window.x))
		var end := mini(limit, int(window.y))
		if end > start:
			result.append({"begin": _time_at_distance(start - 1 + extra),
				"end": _time_at_distance(end - 1 + extra), "passage": 1, "window_index": index,
				"left": start == int(window.x), "right": end == int(window.y)})


func hit_ranges(interval: Dictionary) -> Array[Vector2]:
	var body := cycle_duration()
	if interval.begin >= body:
		return []
	return _source_ranges(_distance_at(interval.begin), _distance_at(minf(body, interval.end)))


# Projetar o passo uma vez, sem enumerar todas as passagens a cada atualização.
func _crosses_source(box: AnimationCollision, ranges: Array[Vector2]) -> bool:
	if box.anchor_name and not _anchor_keys.has(box.anchor_name):
		return false
	for pair in box.windows:
		for part in ranges:
			if part.x < pair.y - 1 and part.y >= pair.x - 1:
				return true
	return false


func _trace_hits(action: AnimationConfig, target: float, wraps: int) -> void:
	crossed_hits.clear()
	if not action:
		return
	var group := hit_group(action)
	if not group:
		return
	var ranges: Array[Vector2] = []
	var body := cycle_duration()
	if elapsed < body:
		ranges = _source_ranges(_distance_at(elapsed), _distance_at(body if wraps else minf(target, body)) + 1e-7)
	if wraps:
		ranges.append_array(_source_ranges(0, _distance_at(body if wraps > 1 else minf(target, body)) + 1e-7))
	for box in group.shapes:
		if not box.enabled:
			continue
		if not box.effect_id:
			if _crosses_source(box, ranges):
				crossed_hits.append(box)
			continue
		for interval in hit_intervals(box, action):
			if elapsed < interval.end and (wraps > 0 or target + 1e-10 >= interval.begin):
				crossed_hits.append(box)
				break
		if wraps and not crossed_hits.has(box):
			for interval in hit_intervals(box, action, true):
				if wraps > 1 or target + 1e-10 >= interval.begin:
					crossed_hits.append(box)
					break
