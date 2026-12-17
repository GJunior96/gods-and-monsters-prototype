extends Control

const COLORS := [Color("62baff"), Color("71ed9c"), Color("ff7379")]
@onready var editor = %CollisionEditor
var dragging := false
var _resize := false
var _base := Transform2D.IDENTITY
var _local := Transform2D.IDENTITY
var _grab := Vector2.ZERO


func _ready() -> void:
	%Display.gui_input.connect(_handle_pointer)
	visibility_changed.connect(cancel_drag)


func cancel_drag() -> void:
	dragging = false


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _items(item: CharacterPreview) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	var mapping: Transform2D = %AnchorOverlay.marker_transform(item)
	for kind in 3:
		if not editor.shown[kind]:
			continue
		var group := item.config.collision_group(item.current_action, item.current_direction, kind)
		if not group:
			continue
		for box in group.shapes:
			var selected: bool = editor.selected == box
			for sample in item.collision_instances(box, kind):
				if not sample.active and not selected:
					continue
				var base: Transform2D = mapping * sample.base
				if is_zero_approx(base.determinant()):
					continue
				var local := base * Transform2D(deg_to_rad(box.rotation_degrees), box.offset)
				var points := local * box.polygon()
				if points.size() < 3:
					continue
				var shape = box.shape
				var handle: Vector2
				if shape is RectangleShape2D:
					handle = shape.size * 0.5
				elif shape is CapsuleShape2D:
					handle = Vector2(shape.radius, shape.height * 0.5)
				else:
					handle = Vector2(shape.radius, 0)
				var entry := {"box": box, "kind": kind, "active": sample.active, "points": points,
					"selected": selected, "base": base, "local": local, "handle": local * handle}
				if selected:
					items.push_front(entry)
				else:
					items.append(entry)
	return items


func _draw() -> void:
	for item in %AnchorOverlay.previews:
		var items := _items(item)
		items.reverse()
		for entry in items:
			var points: PackedVector2Array = entry.points
			var color: Color = COLORS[entry.kind]
			if entry.active:
				draw_colored_polygon(points, Color(color, 0.16))
			else:
				color.a = 0.45
			points.append(points[0])
			draw_polyline(points, color, 2 if entry.selected else 1, true)
			if entry.selected:
				draw_circle(entry.local.origin, 4, Color.WHITE)
				draw_line(entry.local.origin, entry.handle, color)
				draw_rect(Rect2(entry.handle - Vector2(5,5), Vector2(10,10)), Color.WHITE)


func _handle_pointer(event: InputEvent) -> void:
	if not visible or not editor.editable:
		return
	if event is InputEventMouseMotion and dragging:
		if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			cancel_drag()
		elif _resize:
			editor.drag_size(_local.affine_inverse() * event.position)
		else:
			editor.drag_position(_base.affine_inverse() * event.position + _grab)
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	cancel_drag()
	if not event.pressed or %AnchorOverlay.selected:
		return
	for entry in _items(editor.preview):
		_resize = entry.selected and event.position.distance_to(entry.handle) <= 8
		if _resize or event.position.distance_to(entry.local.origin) <= 6 or Geometry2D.is_point_in_polygon(event.position, entry.points):
			editor.pick(entry.box, entry.kind)
			_base = entry.base
			_local = entry.local
			_grab = entry.box.offset - _base.affine_inverse() * event.position
			dragging = true
			return
