extends Control
## A interface usa pixels da janela. Só o mundo passa pelo SubViewport.
enum Presentation { ACTUAL, INTEGER, FIT }

@export var camera_scene: PackedScene
@export var camera_path := NodePath("Camera2D")

@onready var world: SubViewport = %World
@onready var screen: SubViewportContainer = %Screen
@onready var editor_camera: Camera2D = %Camera2D
@onready var guides: Control = %Guides

var game_camera: Camera2D
var in_game := false
var presentation := Presentation.FIT
var pan := Vector2.ZERO
var editor_pan := Vector2.ZERO


func _ready() -> void:
	world.world_2d = World2D.new()
	resized.connect(refresh)
	refresh()


func _load_camera() -> bool:
	if game_camera != null:
		return true
	if camera_scene == null:
		return false
	# Extrair apenas a câmera antes de entrar na árvore evita iniciar o jogador.
	var source := camera_scene.instantiate()
	game_camera = source.get_node_or_null(camera_path) as Camera2D
	if game_camera != null:
		game_camera.owner = null
		game_camera.get_parent().remove_child(game_camera)
		world.add_child(game_camera)
	source.free()
	return game_camera != null


func show_game(enabled: bool) -> bool:
	if enabled and not _load_camera():
		return false
	in_game = enabled
	world.transparent_bg = not enabled
	guides.visible = not enabled
	pan = Vector2.ZERO
	if enabled:
		game_camera.make_current()
		game_camera.reset_smoothing()
	else:
		editor_camera.make_current()
	refresh()
	return true


func refresh() -> void:
	if not is_node_ready() or size.x < 2 or size.y < 2:
		return
	var factor := 1.0
	if in_game:
		world.size = Vector2i(
			ProjectSettings.get_setting_with_override("display/window/size/viewport_width"),
			ProjectSettings.get_setting_with_override("display/window/size/viewport_height")
		)
		var fit := minf(size.x / world.size.x, size.y / world.size.y)
		match presentation:
			Presentation.INTEGER:
				factor = maxf(1.0, floorf(fit))
			Presentation.FIT:
				factor = fit
		%GameInfo.text = "%d × %d px\nCâmera %.2f×" % [world.size.x, world.size.y, game_camera.zoom.x]
		%ScaleInfo.text = "Imagem %.2f×" % factor
		if factor > fit:
			%ScaleInfo.text += "\nArraste para mover."
	else:
		world.size = Vector2i(size)
		editor_camera.offset = editor_pan
		editor_camera.position.y = -roundf(size.y * 0.24) / editor_camera.zoom.y
		guides.queue_redraw()
	screen.size = Vector2(world.size)
	screen.scale = Vector2.ONE * factor
	var margin := (size - screen.size * factor) * 0.5
	var limit := (-margin).max(Vector2.ZERO)
	pan = pan.clamp(-limit, limit)
	screen.position = (margin + pan).round()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and in_game and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		pan += event.relative
		refresh()
	elif event is InputEventMouseMotion and not in_game and event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		editor_pan -= event.relative / editor_camera.zoom
		refresh()
	elif event is InputEventMouseButton and event.pressed and not in_game:
		match event.button_index:
			MOUSE_BUTTON_MIDDLE:
				if event.double_click:
					editor_pan = Vector2.ZERO
					refresh()
			MOUSE_BUTTON_WHEEL_UP:
				%ZoomSlider.value += 0.1
			MOUSE_BUTTON_WHEEL_DOWN:
				%ZoomSlider.value -= 0.1
