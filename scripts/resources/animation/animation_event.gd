
extends Resource
class_name AnimationEvent

enum EventType {
	SPAWN_EFFECT,
	STOP_EFFECT,
	PLAY_SOUND,
	GAMEPLAY_SIGNAL
}

enum RepeatPolicy {
	EVERY_PASS,
	FIRST_PASS_ONLY,
	LAST_PASS_ONLY,
	ONCE_PER_CYCLE,
	ONCE_PER_PLAYBACK
}

@export_group("Event")
@export var event_name: StringName = &""
@export var event_type: EventType = EventType.SPAWN_EFFECT
@export_range(1, 10000, 1) var trigger_frame: int = 1
@export var repeat_policy: RepeatPolicy = RepeatPolicy.EVERY_PASS
@export var enabled := true
@export var parameters: Dictionary = {}

@export_group("Effect")
@export var effect_scene: PackedScene
@export var effect_id: StringName = &""
@export var anchor_name: StringName = &""
@export var position_offset: Vector2 = Vector2.ZERO
@export var rotation_offset_degrees: float = 0.0

@export_group("Sound")
@export var audio_stream: AudioStream

@export_group("Gameplay")
@export var signal_name: StringName = &""

## A emissão não exige que a cena, o áudio ou o consumidor já estejam definidos.
func can_emit(frame_count: int) -> bool:
	return enabled and not String(event_name).strip_edges().is_empty() \
		and trigger_frame >= 1 and trigger_frame <= frame_count


func is_valid() -> bool:
	if trigger_frame < 1:
		return false

	match event_type:
		EventType.SPAWN_EFFECT:
			return effect_scene != null

		EventType.STOP_EFFECT:
			return effect_id != &""

		EventType.PLAY_SOUND:
			return audio_stream != null

		EventType.GAMEPLAY_SIGNAL:
			return signal_name != &""

	return false
