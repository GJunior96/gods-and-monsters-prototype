extends Node2D

@onready var character_preview: CharacterPreview = %CharacterPreview
@onready var camera: Camera2D = %Camera2D

@onready var character_selector: OptionButton = %CharacterSelector
@onready var animation_selector: OptionButton = %AnimationSelector
@onready var direction_selector: OptionButton = %DirectionSelector

@onready var play_pause_button: Button = %PlayPauseButton

@onready var frame_label: Label = %FrameLabel
@onready var frame_slider: HSlider = %FrameSlider

@onready var previous_frame_button: Button = %PreviousFrame
@onready var next_frame_button: Button = %NextFrame

@onready var zoom_label: Label = %ZoomLabel
@onready var zoom_slider: HSlider = %ZoomSlider

@onready var speed_label: Label = %SpeedLabel
@onready var speed_slider: HSlider = %SpeedSlider
@onready var loop_checkbox: CheckBox = %LoopCheckBox

@onready var fps_input: SpinBox = %FPS
@onready var save_button: Button = %Save
@onready var discard_button: Button = %Discard
@onready var status: Label = %Status

const ICON_PLAY: Texture2D = preload("res://tools/character_lab/icons/play.svg")
const ICON_PAUSE: Texture2D = preload("res://tools/character_lab/icons/pause.svg")

enum Mode { EDIT, COMPARE, GAME }

@export_dir var characters_path := "res://assets/characters"
@export_range(1, 1000) var pixels_per_meter := 45
@export_range(1, 1000) var spacing := 160
@onready var display = %Display
@onready var guides = %Guides
@onready var previews: Array[CharacterPreview] = [character_preview]
var mode := Mode.EDIT

const DIRECTIONS: Array[String] = [
	"s", "se", "e", "ne", "n", "nw", "w", "sw"
]

var character_paths: Array[String] = []


func _ready() -> void:
	if get_tree().current_scene == self:
		var window := get_window()
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		window.unresizable = false
		window.min_size = Vector2i(620, 340)
		if DisplayServer.get_name() != "headless":
			window.mode = Window.MODE_MAXIMIZED
	guides.density = pixels_per_meter
	%TimelineToggle.set_pressed_no_signal(get_viewport_rect().size.y >= 450)
	guides.previews = previews
	%AnchorOverlay.previews = previews
	for title in ["Actual Size", "Integer Scale", "Fit to Viewport"]:
		%Presentation.add_item(title)
	%Presentation.select(display.presentation)
	_connect_signals()
	_configure_controls()
	_load_character_list()
	_update_frame_controls()
	_set_mode(Mode.EDIT)


func _process(_delta: float) -> void:
	_update_frame_display()


func _connect_signals() -> void:
	%CollisionEditor.changed.connect(_on_effects_changed)
	%CollisionEditor.paused.connect(_update_play_pause_button)
	%EffectEditor.effects_changed.connect(_on_effects_changed)
	%EventEditor.events_changed.connect(_on_events_changed)
	%EventEditor.navigated.connect(_update_play_pause_button)
	%EventLogToggle.toggled.connect(_toggle_history)
	%AnchorEditor.anchors_changed.connect(_on_anchors_changed)
	%AnchorEditor.paused.connect(_update_play_pause_button)
	get_viewport().size_changed.connect(_fit_playback_bar)
	%TimelineToggle.toggled.connect(_toggle_timeline)
	%Timeline.navigated.connect(_update_play_pause_button)
	%Timeline.segments_changed.connect(_on_segments_changed)
	%Edit.pressed.connect(_set_mode.bind(Mode.EDIT))
	%Compare.pressed.connect(_set_mode.bind(Mode.COMPARE))
	%GamePreview.pressed.connect(_set_mode.bind(Mode.GAME))
	%Slots.item_selected.connect(_select_slot)
	%AddSlot.pressed.connect(_add_slot)
	%RemoveSlot.pressed.connect(_remove_slot)
	%Presentation.item_selected.connect(_present)
	%Ground.value_changed.connect(_set_ground)
	%PositionX.value_changed.connect(_move_slot)
	for toggle in [%Grid, %FloorLine, %Ruler]:
		toggle.toggled.connect(func(_enabled: bool): guides.queue_redraw())
	display.gui_input.connect(_pick_slot)
	character_selector.item_selected.connect(_on_character_selected)
	animation_selector.item_selected.connect(_on_animation_selected)
	direction_selector.item_selected.connect(_on_direction_selected)

	play_pause_button.pressed.connect(_on_play_pause_pressed)
	character_preview.player.finished.connect(_update_play_pause_button)
	fps_input.value_changed.connect(_on_fps_changed)
	save_button.pressed.connect(_save)
	discard_button.pressed.connect(_discard)
	%RestartPreview.pressed.connect(func():
		character_preview.restart()
		_update_play_pause_button()
	)
	previous_frame_button.pressed.connect(_on_previous_frame_pressed)
	next_frame_button.pressed.connect(_on_next_frame_pressed)

	frame_slider.value_changed.connect(_on_frame_slider_changed)
	zoom_slider.value_changed.connect(_on_zoom_changed)
	speed_slider.value_changed.connect(_on_speed_changed)
	loop_checkbox.toggled.connect(_on_loop_toggled)


func _configure_controls() -> void:
	zoom_slider.min_value = 0.3
	zoom_slider.max_value = 12.0
	zoom_slider.exp_edit = true
	zoom_slider.step = 0.05
	zoom_slider.set_value_no_signal(clampf(roundf(get_viewport_rect().size.y / 280.0), 1.0, 6.0))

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

	var directory: DirAccess = DirAccess.open(characters_path)

	if directory == null:
		push_error("Character Lab: pasta de personagens não encontrada.")
		return

	directory.list_dir_begin()

	var folder_name: String = directory.get_next()

	while folder_name != "":
		if directory.current_is_dir() and not folder_name.begins_with("."):
			var path: String = characters_path.path_join(folder_name)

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
		_adopt_working_copy()
	_refresh_slots()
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
	%Timeline.bind_preview(character_preview, mode == Mode.EDIT)
	%AnchorEditor.bind_preview(character_preview, mode == Mode.EDIT, mode == Mode.GAME)
	%EventEditor.bind_preview(character_preview, mode == Mode.EDIT)
	%EffectEditor.bind_preview(character_preview, mode == Mode.EDIT)
	%CollisionEditor.bind_preview(character_preview, mode == Mode.EDIT)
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

	var player := character_preview.player
	var duration := character_preview.total_duration()
	var extended := duration > player.cycle_duration()
	frame_slider.set_block_signals(true)
	frame_slider.step = 0.0 if extended else 1.0
	frame_slider.max_value = duration if extended else float(total - 1)
	frame_slider.set_block_signals(false)
	frame_slider.tooltip_text = "Tempo efetivo do preview (s)" if extended else "Frame de origem"
	frame_slider.set_value_no_signal(player.elapsed if extended else float(current - 1))
	if character_preview.in_extension():
		frame_label.text = "FX +%.2f s" % (player.elapsed - player.cycle_duration())
	else:
		frame_label.text = "Frame: %d / %d" % [current, total]


func _on_frame_slider_changed(value: float) -> void:
	var total: int = character_preview.get_frame_count()

	if total <= 0:
		return

	character_preview.pause()

	if character_preview.total_duration() > character_preview.player.cycle_duration():
		character_preview.seek_time(value)
	else:
		var target_frame := clampi(int(value), 0, total - 1)
		character_preview.player.seek(target_frame + 1)

	_update_play_pause_button()
	_update_frame_display()


func _on_zoom_changed(value: float) -> void:
	camera.zoom = Vector2.ONE * value
	display.refresh()
	zoom_label.text = "Zoom: %.2fx" % value


func _on_speed_changed(value: float) -> void:
	character_preview.set_playback_speed(value)
	speed_label.text = "Velocidade: %.2fx" % value


func _on_loop_toggled(enabled: bool) -> void:
	character_preview.set_loop_enabled(enabled)
	if mode == Mode.EDIT:
		_edit_settings()


func _on_fps_changed(_value: float) -> void:
	if mode == Mode.EDIT:
		_edit_settings()
	else:
		character_preview.player.set_fps(fps_input.value)


func _edit_settings() -> void:
	character_preview.edit_settings(fps_input.value, loop_checkbox.button_pressed)
	_share_changes()
	_update_save_controls()


func _apply_playback_settings() -> void:
	character_preview.set_playback_speed(speed_slider.value)
	loop_checkbox.set_pressed_no_signal(character_preview.player.loop)
	fps_input.set_value_no_signal(character_preview.player.fps)
	_update_save_controls()


func _update_save_controls() -> void:
	var pending := character_preview.dirty
	%RemoveSlot.disabled = pending or previews.size() < 2
	save_button.disabled = not pending
	discard_button.disabled = not pending
	character_selector.disabled = pending
	status.text = "Salve ou descarte antes de trocar." if pending else ""
	if character_preview.config_path.is_empty() and not character_paths.is_empty():
		status.text = "Configuração inválida. Gravação bloqueada."


func _save() -> void:
	if %EffectEditor.has_invalid_name():
		status.text = "Corrija o identificador do efeito antes de salvar."
		return
	if %EventInspector.visible and not %EventWarning.text.is_empty():
		status.text = "Corrija o evento antes de salvar."
		return
	var result := character_preview.save_changes()
	_share_changes()
	_update_save_controls()
	status.text = "Configuração salva." if result == OK else error_string(result)


func _discard() -> void:
	character_preview.discard_changes()
	_share_changes(true)
	_refresh_slots()
	_apply_playback_settings()
	_update_play_pause_button()
	_update_frame_controls()


func _set_mode(next: Mode) -> void:
	if not display.show_game(next == Mode.GAME):
		status.text = "Câmera do jogo indisponível."
		next = mode
	if next == Mode.EDIT and mode != Mode.EDIT:
		character_preview.restore_action_settings()
		_apply_playback_settings()
	mode = next
	%FpsTitle.text = "FPS da animação" if mode == Mode.EDIT else "FPS do preview"
	loop_checkbox.tooltip_text = "Salvar com a ação" if mode == Mode.EDIT else "Somente neste preview"
	%Edit.set_pressed_no_signal(mode == Mode.EDIT)
	%Compare.set_pressed_no_signal(mode == Mode.COMPARE)
	%GamePreview.set_pressed_no_signal(mode == Mode.GAME)
	%GameSettings.visible = mode == Mode.GAME
	%EditSettings.visible = mode != Mode.GAME
	%ZoomRow.visible = mode != Mode.GAME
	%SlotActions.visible = mode == Mode.COMPARE
	%Slots.visible = mode != Mode.EDIT
	%SlotTitle.visible = mode != Mode.EDIT
	%PositionX.visible = mode == Mode.COMPARE
	%PositionXTitle.visible = mode == Mode.COMPARE
	%InspectorTitle.text = "GAME PREVIEW" if mode == Mode.GAME else "INSPECTOR"
	%TimelineToggle.visible = mode != Mode.COMPARE
	_update_bottom_panel()
	_update_frame_controls()
	_refresh_slots()


func _toggle_timeline(enabled: bool) -> void:
	if enabled:
		%EventLogToggle.set_pressed_no_signal(false)
	_update_bottom_panel()


func _toggle_history(enabled: bool) -> void:
	if enabled:
		%TimelineToggle.set_pressed_no_signal(false)
	_update_bottom_panel()


func _update_bottom_panel() -> void:
	%EventLog.visible = %EventLogToggle.button_pressed
	%TimelineLayout.visible = %TimelineToggle.button_pressed and mode != Mode.COMPARE
	%TimelinePanel.visible = %TimelineLayout.visible or %EventLog.visible
	_fit_playback_bar()


func _on_events_changed() -> void:
	_share_changes()
	for item in previews:
		if item != character_preview and item.config == character_preview.config:
			item.player.refresh_events(item.config.get_animation(item.current_action))
	_update_save_controls()
	_update_play_pause_button()


func _on_effects_changed() -> void:
	%Timeline.refresh_collisions()
	_share_changes()
	_update_save_controls()


func _on_anchors_changed() -> void:
	%EffectEditor.bind_preview(character_preview, mode == Mode.EDIT)
	_share_changes()
	for item in previews:
		if item != character_preview and item.config == character_preview.config:
			item.player.refresh_anchors(item.config.get_animation(item.current_action))
	_update_save_controls()
	_update_play_pause_button()


func _fit_playback_bar() -> void:
	var compact: bool = %TimelinePanel.visible and get_viewport_rect().size.y < 460
	%PlaybackScroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if compact else ScrollContainer.SCROLL_MODE_DISABLED
	%PlaybackScroll.custom_minimum_size.y = 58 if compact else 0
	%Display.custom_minimum_size.y = 44 if compact else 80


func _on_segments_changed() -> void:
	_share_changes(false, true)
	_update_save_controls()
	_update_play_pause_button()


func _present(index: int) -> void:
	display.presentation = index
	display.pan = Vector2.ZERO
	display.refresh()


func _refresh_slots() -> void:
	%Slots.clear()
	for i in previews.size():
		var item := previews[i]
		item.visible = mode != Mode.EDIT or item == character_preview
		%Slots.add_item("%s · %s" % [String.chr(65 + i), item.character_path.get_file().capitalize()])
	%Slots.select(previews.find(character_preview))
	%Ground.set_value_no_signal(-character_preview.sprite.position.y)
	%PositionX.set_value_no_signal(character_preview.position.x)
	%Info.text = "%s\n%d px/m" % [character_preview.character_path.get_file().capitalize(), pixels_per_meter]
	camera.position.x = character_preview.position.x if mode == Mode.EDIT else 0.0
	guides.compare = mode == Mode.COMPARE
	guides.active = character_preview
	guides.queue_redraw()


func _select_slot(index: int) -> void:
	character_preview.player.finished.disconnect(_update_play_pause_button)
	character_preview = previews[index]
	character_preview.player.finished.connect(_update_play_pause_button)
	character_selector.select(character_paths.find(character_preview.character_path))
	speed_slider.set_value_no_signal(character_preview.sprite.speed_scale)
	_on_speed_changed(speed_slider.value)
	_update_animation_selector()
	_apply_playback_settings()
	_update_play_pause_button()
	_update_frame_controls()
	_refresh_slots()


func _add_slot() -> void:
	var item: CharacterPreview = preload("res://tools/character_lab/character_preview.tscn").instantiate()
	item.character_path = character_preview.character_path
	%World.add_child(item)
	var rightmost := previews[0].position.x
	for preview in previews:
		rightmost = maxf(rightmost, preview.position.x)
		preview.position.x -= spacing * 0.5
	item.position.x = rightmost + spacing * 0.5
	previews.append(item)
	_select_slot(previews.size() - 1)
	_adopt_working_copy()
	_apply_playback_settings()
	_refresh_slots()


func _remove_slot() -> void:
	if previews.size() <= 1 or character_preview.dirty:
		return
	var removed := character_preview
	previews.erase(removed)
	if previews.size() == 1:
		previews[0].position.x = 0
	_select_slot(0)
	removed.queue_free()


func _pick_slot(event: InputEvent) -> void:
	if mode != Mode.COMPARE or not event is InputEventMouseButton:
		return
	if not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var point: Vector2 = %World.canvas_transform.affine_inverse() * event.position
	var best := -1
	var distance := INF
	for i in previews.size():
		var sprite := previews[i].sprite
		var local := sprite.to_local(point)
		if previews[i].get_frame_count() == 0:
			continue
		var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		var bounds := Rect2(-texture.get_size() * 0.5, texture.get_size())
		if bounds.has_point(local) and local.length_squared() < distance:
			best = i
			distance = local.length_squared()
	if best >= 0:
		_select_slot(best)


func _move_slot(value: float) -> void:
	character_preview.position.x = value
	guides.queue_redraw()


func _set_ground(value: float) -> void:
	character_preview.edit_ground(value)
	_share_changes()
	_update_save_controls()


func _adopt_working_copy() -> void:
	for other in previews:
		if other != character_preview and other.character_path == character_preview.character_path:
			character_preview.config = other.config
			character_preview.dirty = other.dirty
			character_preview.sprite.position.y = -other.config.ground_y
			character_preview.set_animation(character_preview.current_action, character_preview.current_direction)
			return


func _share_changes(restore: bool = false, segments_changed: bool = false) -> void:
	for item in previews:
		if item == character_preview or item.character_path != character_preview.character_path:
			continue
		item.config = character_preview.config
		item.dirty = character_preview.dirty
		item.sprite.position.y = -item.config.ground_y
		if restore or (segments_changed and item.current_action == character_preview.current_action):
			item.player.update_timeline(item.config.get_animation(item.current_action))
		if restore:
			item.restore_action_settings()
