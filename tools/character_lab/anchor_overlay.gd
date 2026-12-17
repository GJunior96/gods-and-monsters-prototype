extends Control

signal picked(anchor_name: StringName)
signal moved(point: Vector2)

var previews: Array[CharacterPreview] = []
var active: CharacterPreview
var selected: StringName
var editable := false
var hidden_names: Dictionary = {}
var _dragging := false
var _grab := Vector2.ZERO


func _ready() -> void:
	%Display.gui_input.connect(_handle_pointer)
	visibility_changed.connect(cancel_drag)


func cancel_drag() -> void:
	_dragging = false


func _process(_delta: float) -> void:
	if visible and not previews.is_empty():
		queue_redraw()


func marker_transform(item: CharacterPreview) -> Transform2D:
	# Origem do personagem no SubViewport, sem o deslocamento local do PNG.
	return %Screen.get_transform() * item.get_global_transform_with_canvas()


func visibility_id(item: CharacterPreview, anchor_name: StringName) -> Array:
	return [item.character_path, item.current_action, anchor_name]


func is_hidden(item: CharacterPreview, anchor_name: StringName) -> bool:
	return hidden_names.has(visibility_id(item, anchor_name))


func _handle_pointer(event: InputEvent) -> void:
	if %CollisionOverlay.dragging or not visible or not editable or not active:
		return
	var mapping := marker_transform(active)
	if event is InputEventMouseMotion and _dragging:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			moved.emit(mapping.affine_inverse() * event.position + _grab)
		else:
			cancel_drag()
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	cancel_drag()
	if not event.pressed:
		return
	var best: StringName
	var distance := 12.0
	for id in active.player.anchor_names():
		if is_hidden(active, id):
			continue
		var point := active.player.get_anchor(id).position
		var d: float = event.position.distance_to(mapping * point)
		if d <= distance:
			best = id
			distance = d
			if best == selected:
				break
	if best != &"":
		picked.emit(best)
		_grab = active.player.get_anchor(best).position - mapping.affine_inverse() * event.position
		_dragging = true


func _draw() -> void:
	var font := get_theme_default_font()
	for item in previews:
		if not item.visible:
			continue
		var mapping := marker_transform(item)
		for id in item.player.anchor_names():
			if is_hidden(item, id):
				continue
			var pose := item.player.get_anchor(id)
			var center := mapping * pose.position
			var highlight: bool = item == active and id == selected
			var tint := Color("ffcf63") if highlight else Color("61e4ed")
			var tip := center + Vector2.RIGHT.rotated(deg_to_rad(pose.rotation_degrees)) * 19
			draw_line(center, tip, Color.BLACK, 4, true)
			draw_line(center, tip, tint, 2, true)
			draw_circle(center, 8 if highlight else 6, Color("101b2b"))
			draw_arc(center, 8 if highlight else 6, 0, TAU, 32, tint, 2, true)
			draw_circle(center, 2, tint)
			var label := center + Vector2(10, -9)
			draw_string_outline(font, label, str(id), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color.BLACK)
			draw_string(font, label, str(id), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint)
