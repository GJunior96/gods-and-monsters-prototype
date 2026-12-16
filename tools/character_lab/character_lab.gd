
extends Node2D

@onready var character_preview: CharacterPreview = $World/CharacterPreview
@onready var camera: Camera2D = $World/Camera2D

@onready var character_selector: OptionButton = $UI/PanelContainer/MarginContainer/VBoxContainer/CharacterSelector
@onready var animation_selector: OptionButton = $UI/PanelContainer/MarginContainer/VBoxContainer/AnimationSelector
@onready var direction_selector: OptionButton = $UI/PanelContainer/MarginContainer/VBoxContainer/DirectionSelector

@onready var play_pause_button: Button = $UI/PanelContainer/MarginContainer/VBoxContainer/FrameControls/PlayPauseButton

@onready var frame_label: Label = $UI/PanelContainer/MarginContainer/VBoxContainer/FrameLabel
@onready var frame_slider: HSlider = $UI/PanelContainer/MarginContainer/VBoxContainer/FrameSlider

@onready var previous_frame_button: Button = $UI/PanelContainer/MarginContainer/VBoxContainer/FrameControls/PreviousFrame
@onready var next_frame_button: Button = $UI/PanelContainer/MarginContainer/VBoxContainer/FrameControls/NextFrame

@onready var zoom_label: Label = $UI/PanelContainer/MarginContainer/VBoxContainer/ZoomRow/ZoomLabel
@onready var zoom_slider: HSlider = $UI/PanelContainer/MarginContainer/VBoxContainer/ZoomRow/ZoomSlider

@onready var speed_label: Label = $UI/PanelContainer/MarginContainer/VBoxContainer/SpeedRow/SpeedLabel
@onready var speed_slider: HSlider = $UI/PanelContainer/MarginContainer/VBoxContainer/SpeedRow/SpeedSlider
@onready var loop_checkbox: CheckBox = $UI/PanelContainer/MarginContainer/VBoxContainer/FrameControls/LoopCheckBox

@onready var fps_input: SpinBox = $UI/PanelContainer/MarginContainer/VBoxContainer/Settings/FPS
@onready var save_button: Button = $UI/PanelContainer/MarginContainer/VBoxContainer/Settings/Save
@onready var discard_button: Button = $UI/PanelContainer/MarginContainer/VBoxContainer/Settings/Discard
@onready var status: Label = $UI/PanelContainer/MarginContainer/VBoxContainer/Status

const ICON_PLAY: Texture2D = preload("res://tools/character_lab/icons/play.svg")
const ICON_PAUSE: Texture2D = preload("res://tools/character_lab/icons/pause.svg")

const CHARACTERS_PATH: String = "res://assets/characters"

const DIRECTIONS: Array[String] = [
	"s", "se", "e", "ne", "n", "nw", "w", "sw"
]

var character_paths: Array[String] = []


func _ready() -> void:
	_connect_signals()
	_configure_controls()
	_load_character_list()
	_update_frame_controls()


func _process(_delta: float) -> void:
	_update_frame_display()


func _connect_signals() -> void:
	character_selector.item_selected.connect(_on_character_selected)
	animation_selector.item_selected.connect(_on_animation_selected)
	direction_selector.item_selected.connect(_on_direction_selected)

	play_pause_button.pressed.connect(_on_play_pause_pressed)
	character_preview.player.finished.connect(_update_play_pause_button)
	fps_input.value_changed.connect(_on_fps_changed)
	save_button.pressed.connect(_save)
	discard_button.pressed.connect(_discard)
	previous_frame_button.pressed.connect(_on_previous_frame_pressed)
	next_frame_button.pressed.connect(_on_next_frame_pressed)

	frame_slider.value_changed.connect(_on_frame_slider_changed)
	zoom_slider.value_changed.connect(_on_zoom_changed)
	speed_slider.value_changed.connect(_on_speed_changed)
	loop_checkbox.toggled.connect(_on_loop_toggled)


func _configure_controls() -> void:
	zoom_slider.min_value = 0.3
	zoom_slider.max_value = 2.0
	zoom_slider.step = 0.05
	zoom_slider.set_value_no_signal(0.65)

	speed_slider.min_value = 0.25
	speed_slider.max_value = 6.0
	speed_slider.step = 0.25
	speed_slider.set_value_no_signal(1.0)

	loop_checkbox.set_pressed_no_signal(true)

	_on_zoom_changed(zoom_slider.value)
	_on_speed_changed(speed_slider.value)


func _load_character_list() -> void:
	character_selector.clear()
	character_paths.clear()

	var directory: DirAccess = DirAccess.open(CHARACTERS_PATH)

	if directory == null:
		push_error("Character Lab: pasta de personagens não encontrada.")
		return

	directory.list_dir_begin()

	var folder_name: String = directory.get_next()

	while folder_name != "":
		if directory.current_is_dir() and not folder_name.begins_with("."):
			var path: String = CHARACTERS_PATH.path_join(folder_name)

			character_paths.append(path)
			character_selector.add_item(folder_name.capitalize())

		folder_name = directory.get_next()

	directory.list_dir_end()

	if not character_paths.is_empty():
		character_selector.select(0)
		_select_character(0)


func _select_character(index: int) -> void:
	if index < 0 or index >= character_paths.size():
		return

	if character_preview.character_path != character_paths[index]:
		character_preview.load_character(character_paths[index])
	_update_animation_selector()
	_apply_playback_settings()
	_update_play_pause_button()
	_update_frame_controls()


func _update_animation_selector() -> void:
	animation_selector.clear()

	for action in character_preview.actions:
		animation_selector.add_item(action)

	if character_preview.actions.is_empty():
		direction_selector.clear()
		return

	var index: int = character_preview.actions.find(
		character_preview.current_action
	)

	if index < 0:
		index = 0

	animation_selector.select(index)
	_update_direction_selector()


func _update_direction_selector() -> void:
	direction_selector.clear()

	var action: String = _get_selected_animation()

	if action.is_empty():
		return

	var available: Array = character_preview.available_directions.get(
		action, []
	)

	for direction in DIRECTIONS:
		if available.has(direction):
			direction_selector.add_item(direction.to_upper())

	if direction_selector.item_count == 0:
		return

	var selected_index: int = 0

	for i in range(direction_selector.item_count):
		if direction_selector.get_item_text(i).to_lower() == character_preview.current_direction:
			selected_index = i
			break

	direction_selector.select(selected_index)


func _get_selected_animation() -> String:
	var index: int = animation_selector.selected

	if index < 0:
		return ""

	return animation_selector.get_item_text(index)


func _get_selected_direction() -> String:
	var index: int = direction_selector.selected

	if index < 0:
		return "s"

	return direction_selector.get_item_text(index).to_lower()


func _on_character_selected(index: int) -> void:
	_select_character(index)


func _on_animation_selected(_index: int) -> void:
	var action: String = _get_selected_animation()

	character_preview.set_animation(action, "s")
	_update_direction_selector()
	_apply_playback_settings()
	_update_play_pause_button()
	_update_frame_controls()


func _on_direction_selected(_index: int) -> void:
	var action: String = _get_selected_animation()
	var direction: String = _get_selected_direction()

	character_preview.set_animation(action, direction)
	_apply_playback_settings()
	_update_play_pause_button()
	_update_frame_controls()


func _on_play_pause_pressed() -> void:
	if character_preview.is_playing():
		character_preview.pause()
	else:
		character_preview.play()

	_update_play_pause_button()


func _on_previous_frame_pressed() -> void:
	character_preview.previous_frame()
	_update_play_pause_button()
	_update_frame_display()


func _on_next_frame_pressed() -> void:
	character_preview.next_frame()
	_update_play_pause_button()
	_update_frame_display()


func _update_play_pause_button() -> void:
	var playing: bool = character_preview.is_playing()

	play_pause_button.text = ""
	play_pause_button.icon = ICON_PAUSE if playing else ICON_PLAY
	play_pause_button.tooltip_text = "Pausar" if playing else "Reproduzir"


func _update_frame_controls() -> void:
	var total: int = character_preview.get_frame_count()

	frame_slider.min_value = 0
	# Reduzir o limite do slider pode emitir value_changed e pausar a nova ação.
	frame_slider.set_value_no_signal(0)
	frame_slider.max_value = maxi(0, total - 1)
	frame_slider.step = 1

	_update_frame_display()


func _update_frame_display() -> void:
	var total: int = character_preview.get_frame_count()

	if total <= 0:
		frame_label.text = "Frame: 0 / 0"
		frame_slider.set_value_no_signal(0)
		return

	var current: int = character_preview.player.source_frame()

	frame_label.text = "Frame: %d / %d" % [current, total]
	frame_slider.set_value_no_signal(current - 1)


func _on_frame_slider_changed(value: float) -> void:
	var total: int = character_preview.get_frame_count()

	if total <= 0:
		return

	character_preview.pause()

	var target_frame: int = clampi(int(value), 0, total - 1)
	character_preview.player.seek(target_frame + 1)

	_update_play_pause_button()
	_update_frame_display()


func _on_zoom_changed(value: float) -> void:
	camera.zoom = Vector2.ONE * value
	zoom_label.text = "Zoom: %.2fx" % value


func _on_speed_changed(value: float) -> void:
	character_preview.set_playback_speed(value)
	speed_label.text = "Velocidade: %.2fx" % value


func _on_loop_toggled(enabled: bool) -> void:
	character_preview.set_loop_enabled(enabled)
	_edit_settings()


func _on_fps_changed(_value: float) -> void:
	_edit_settings()


func _edit_settings() -> void:
	character_preview.edit_settings(fps_input.value, loop_checkbox.button_pressed)
	_update_save_controls()


func _apply_playback_settings() -> void:
	character_preview.set_playback_speed(speed_slider.value)
	loop_checkbox.set_pressed_no_signal(character_preview.player.loop)
	fps_input.set_value_no_signal(character_preview.player.fps)
	_update_save_controls()


func _update_save_controls() -> void:
	var pending := character_preview.dirty
	save_button.disabled = not pending
	discard_button.disabled = not pending
	character_selector.disabled = pending
	status.text = "Salve ou descarte antes de trocar." if pending else ""
	if character_preview.config_path.is_empty() and not character_paths.is_empty():
		status.text = "Configuração inválida. Gravação bloqueada."


func _save() -> void:
	var result := character_preview.save_changes()
	_update_save_controls()
	status.text = "Configuração salva." if result == OK else error_string(result)


func _discard() -> void:
	character_preview.discard_changes()
	_apply_playback_settings()
	_update_play_pause_button()
	_update_frame_controls()
