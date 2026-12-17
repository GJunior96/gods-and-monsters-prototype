extends VBoxContainer

signal changed
signal paused

const Kind = AnimationCollisionSet.Kind
const TITLES := ["Corpo físico", "Hurtbox", "Hitbox"]
const FORMS := ["Círculo", "Retângulo", "Cápsula", "Arco", "Cone"]

@onready var panel: VBoxContainer = %CollisionInspector
@onready var timeline = %Timeline
@onready var overlay = %CollisionOverlay
var preview: CharacterPreview
var editable := false
var selected: AnimationCollision
var kind := Kind.BODY
var window_index := 0
var tools := VBoxContainer.new()
var category := OptionButton.new()
var scope := OptionButton.new()
var inherit_button: Button
var list := ItemList.new()
var form := OptionButton.new()
var binding := OptionButton.new()
var share := CheckBox.new()
var box_name := LineEdit.new()
var enabled := CheckBox.new()
var warning := Label.new()
var fields := {}
var windows := VBoxContainer.new()
var window_list := OptionButton.new()
var state := Label.new()
var shown := [true, true, true]
var _loading := false
var _bindings: Array[int] = []
var _names: Array[StringName] = []


func _button(parent: Control, title: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _field(parent: Control, id: String, title: String, minimum := -8192.0) -> void:
	var field := SpinBox.new()
	field.prefix = title
	field.min_value = minimum
	field.max_value = 100000
	field.step = 0.01
	field.value_changed.connect(_edit.bind(id))
	parent.add_child(field)
	fields[id] = field


func _ready() -> void:
	add_child(HSeparator.new())
	var title := Label.new()
	title.text = "COLISÕES"
	title.add_theme_color_override("font_color", Color("81cafa"))
	add_child(title)
	for i in TITLES.size():
		var toggle := CheckBox.new()
		toggle.text = TITLES[i]
		toggle.button_pressed = true
		toggle.add_theme_color_override("font_color", overlay.COLORS[i])
		toggle.toggled.connect(func(on: bool): shown[i] = on)
		add_child(toggle)
		category.add_item(TITLES[i])
	add_child(tools)
	tools.add_child(category)
	category.item_selected.connect(_category)
	for label in ["Personagem", "Animação", "Direção atual"]:
		scope.add_item(label)
	tools.add_child(scope)
	scope.item_selected.connect(_scope)
	inherit_button = _button(tools, "Restaurar herança", _inherit)
	list.custom_minimum_size.y = 75
	list.allow_reselect = true
	tools.add_child(list)
	list.item_selected.connect(_pick_index)
	_button(tools, "+ Forma", _create)
	box_name.placeholder_text = "Nome da forma"
	panel.add_child(box_name)
	box_name.text_submitted.connect(func(_value: String): _rename())
	box_name.focus_exited.connect(_rename)
	enabled.text = "Habilitada"
	panel.add_child(enabled)
	enabled.toggled.connect(_enable)
	for label in FORMS:
		form.add_item(label)
	panel.add_child(form)
	form.item_selected.connect(_change_form)
	binding.clip_text = true
	panel.add_child(binding)
	binding.item_selected.connect(_bind)
	share.text = "Geometria do efeito"
	panel.add_child(share)
	share.toggled.connect(_share)
	_field(panel, "x", "Posição X")
	_field(panel, "y", "Posição Y")
	_field(panel, "rotation", "Rotação °")
	_field(panel, "radius", "Raio", 0.5)
	_field(panel, "width", "Largura", 1.0)
	_field(panel, "height", "Altura", 1.0)
	_field(panel, "thickness", "Espessura", 0.1)
	_field(panel, "angle", "Abertura °", 1.0)
	fields.angle.max_value = 359
	panel.add_child(windows)
	windows.add_child(window_list)
	window_list.item_selected.connect(_select_window)
	_field(windows, "start", "Início", 0)
	_field(windows, "end", "Fim excl.", 0)
	_button(windows, "+ Janela", _add_window)
	_button(windows, "Remover janela", _remove_window)
	windows.add_child(state)
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning.add_theme_color_override("font_color", Color("ffce75"))
	panel.add_child(warning)
	_button(panel, "Excluir forma", _delete)
	_button(panel, "Fechar", clear_selection)
	timeline.segment_picked.connect(clear_selection)
	%AnchorEditor.anchor_selected.connect(clear_selection)


func bind_preview(item: CharacterPreview, editing: bool) -> void:
	clear_selection()
	preview = item
	editable = editing and not item.config_path.is_empty() and item.get_frame_count() > 0
	tools.visible = editable
	_category(kind)
	timeline.refresh_collisions()


func group() -> AnimationCollisionSet:
	return preview.config.collision_group(preview.current_action, preview.current_direction, kind)


func _level() -> int:
	var current := group()
	if not current:
		return 1 if kind == Kind.HIT else 0
	if preview.config.collisions.has(current):
		return 0
	return 1 if current.direction.is_empty() else 2


func _category(index: int) -> void:
	clear_selection()
	kind = index
	category.select(kind)
	scope.set_item_disabled(0, kind == Kind.HIT)
	_refresh_list()


func _refresh_list() -> void:
	list.clear()
	var level := _level()
	scope.select(level)
	for i in 3:
		scope.set_item_disabled(i, i < level)
	inherit_button.visible = group() != null and level > 0
	inherit_button.tooltip_text = "Excluir a substituição da categoria e voltar ao nível anterior"
	if group():
		for box in group().shapes:
			list.add_item(str(box.id) + ("" if box.enabled else " (off)"))
			if box == selected:
				list.select(list.item_count - 1)
	list.visible = list.item_count > 0


func _scope(level: int) -> void:
	if level <= _level():
		return
	var source := group()
	var local := AnimationCollisionSet.new()
	local.kind = kind
	local.direction = preview.current_direction if level == 2 else ""
	if source:
		for box in source.shapes:
			var copy := box.duplicate(true) as AnimationCollision
			local.shapes.append(copy)
	clear_selection()
	preview._working_action().collisions.append(local)
	_commit()


func _inherit() -> void:
	if _level() == 0:
		return
	var current := group()
	clear_selection()
	preview._working_action().collisions.erase(current)
	_commit()


func _commit() -> void:
	preview.dirty = true
	_refresh_list()
	changed.emit()
	timeline.queue_redraw()


func _create() -> void:
	if not editable:
		return
	var target := group()
	if not target:
		target = AnimationCollisionSet.new()
		target.kind = kind
		if kind == Kind.HIT:
			preview._working_action().collisions.append(target)
		else:
			preview.config.collisions.append(target)
	var box := AnimationCollision.new()
	var number := 1
	var ids := target.shapes.map(func(item: AnimationCollision): return item.id)
	while ids.has(StringName("%s_%d" % [TITLES[kind], number])):
		number += 1
	box.id = "%s_%d" % [TITLES[kind], number]
	box.shape = RectangleShape2D.new() if kind == Kind.HIT else CircleShape2D.new()
	box.offset = Vector2(32, -32) if kind == Kind.HIT else Vector2(0, -12)
	if kind == Kind.HIT:
		var frame := preview.player.source_frame()
		box.windows.append(Vector2(frame, frame + 1))
	target.shapes.append(box)
	_commit()
	pick(box, kind)


func _delete() -> void:
	group().shapes.erase(selected)
	clear_selection()
	_commit()


func clear_selection() -> void:
	if not selected:
		return
	selected = null
	list.deselect_all()
	panel.hide()
	overlay.cancel_drag()
	%EditSettings.visible = not %GameSettings.visible
	%InspectorTitle.text = "GAME PREVIEW" if %GameSettings.visible else "INSPECTOR"
	timeline.queue_redraw()


func _pick_index(index: int) -> void:
	pick(group().shapes[index], kind)


func pick(box: AnimationCollision, category_id: int) -> void:
	if not editable:
		return
	%EventEditor.clear_selection()
	%EffectEditor.clear_selection()
	%AnchorEditor.clear_selection()
	timeline._select(null)
	_category(category_id)
	selected = box
	window_index = 0
	%EditSettings.hide()
	panel.show()
	%InspectorTitle.text = str(box.id)
	_refresh_list()
	_refresh()
	timeline.reveal_collision(box)


func _rename() -> void:
	if not selected:
		return
	var id := StringName(box_name.text.strip_edges())
	for box in group().shapes:
		if not id or box.id == id:
			box_name.text = selected.id
			return
	selected.id = id
	box_name.text = id
	%InspectorTitle.text = id
	_commit()


func _enable(value: bool) -> void:
	if not _loading and selected:
		selected.enabled = value
		_commit()


func _option(label: String, type: int, id: StringName) -> void:
	binding.add_item(label)
	_names.append(id)
	_bindings.append(type)
	if (type == 1 and selected.anchor_name == id) or (type == 2 and selected.effect_id == id):
		binding.select(_names.size() - 1)


func _refresh() -> void:
	_loading = true
	box_name.text = selected.id
	enabled.button_pressed = selected.enabled
	var shape = selected.shape
	var type := 0
	if shape is RectangleShape2D:
		type = 1
	elif shape is CapsuleShape2D:
		type = 2
	elif shape is ArcShapeData:
		type = 3
	elif shape is ConeShapeData:
		type = 4
	form.select(type)
	form.set_item_disabled(3, kind != Kind.HIT)
	form.set_item_disabled(4, kind != Kind.HIT)
	binding.visible = kind == Kind.HIT
	binding.clear()
	_names.clear()
	_bindings.clear()
	_option("Origem do personagem", 0, &"")
	var action := preview.config.get_animation(preview.current_action)
	if action and kind == Kind.HIT:
		for key in action.anchors:
			if key and not _names.has(key.anchor_name):
				_option("Âncora · " + str(key.anchor_name), 1, key.anchor_name)
		for fx in action.effects:
			if fx:
				_option("FX · " + str(fx.effect_id), 2, fx.effect_id)
	warning.text = ""
	if selected.anchor_name and not preview.player.get_anchor(selected.anchor_name):
		warning.text = "Âncora ausente nesta direção."
		if binding.selected == 0:
			_option("Ausente · " + str(selected.anchor_name), 1, selected.anchor_name)
	var linked := _effect()
	share.visible = linked != null
	share.button_pressed = linked != null and linked.visual_shape == shape
	share.disabled = not linked or not _compatible(linked) or (not linked.visual_shape and not shape is ShapeData)
	if linked and share.disabled:
		warning.text = "Geometria própria. Compartilhar requer arco ou cone e cena Polygon2D."
	if selected.effect_id and not linked:
		warning.text = "Efeito ausente."
		_option("Ausente · " + str(selected.effect_id), 2, selected.effect_id)
	form.disabled = share.button_pressed
	for id in ["radius", "width", "height", "thickness", "angle"]:
		fields[id].visible = false
	fields.x.value = selected.offset.x
	fields.y.value = selected.offset.y
	fields.rotation.value = selected.rotation_degrees
	if type == 1:
		fields.width.visible = true
		fields.width.value = shape.size.x
	else:
		fields.radius.visible = true
		fields.radius.value = shape.radius
	if type == 1 or type == 2:
		fields.height.visible = true
		fields.height.value = shape.size.y if type == 1 else shape.height
	if type == 3:
		fields.thickness.visible = true
		fields.thickness.value = shape.thickness
	if type >= 3:
		fields.angle.visible = true
		fields.angle.value = shape.angle
	windows.visible = kind == Kind.HIT
	_refresh_windows()
	_loading = false


func _effect() -> AnimationEffect:
	var action := preview.config.get_animation(preview.current_action)
	return action.find_effect(selected.effect_id) if action and selected.effect_id else null


func _compatible(fx: AnimationEffect) -> bool:
	if not fx.scene:
		return false
	var data := fx.scene.get_state()
	return data.get_node_count() > 0 and data.get_node_type(0) == &"Polygon2D"


func _share(value: bool) -> void:
	if _loading:
		return
	var fx := _effect()
	if value:
		if not fx.visual_shape:
			fx.visual_shape = selected.shape
		selected.shape = fx.visual_shape
	else:
		selected.shape = selected.shape.duplicate()
	_commit()
	_refresh()


func _bind(index: int) -> void:
	var previous := _effect()
	var was_seconds := selected.effect_id != &""
	if index == binding.selected and _bindings[index] == 2 and _names[index] == selected.effect_id:
		return
	if share.button_pressed:
		selected.shape = selected.shape.duplicate()
	selected.anchor_name = _names[index] if _bindings[index] == 1 else &""
	selected.effect_id = _names[index] if _bindings[index] == 2 else &""
	var fx := _effect()
	if fx and not was_seconds:
		var player := preview.player
		var launch: float = player.effect_window(fx).get("begin", 0.0)
		for i in selected.windows.size():
			var pair := selected.windows[i]
			var first := player.frame_time(int(pair.x), player.current_pass)
			var last := player.frame_time(int(pair.y), player.current_pass)
			var start := maxf(0, first - launch)
			selected.windows[i] = Vector2(start, start + maxf(0.001, last - first))
	elif was_seconds and not fx:
		var launch: float = preview.player.effect_window(previous).get("begin", 0.0) if previous else 0.0
		var converted: Array[Vector2] = []
		for pair in selected.windows:
			var ranges := preview.player.hit_ranges({"begin": launch + pair.x, "end": launch + pair.y})
			if ranges.is_empty():
				var count := preview.get_frame_count()
				converted.append(Vector2(count, count + 1))
				%Status.text = "Janela após a ação movida para o último frame."
			for part in ranges:
				converted.append(Vector2(floori(part.x + 0.00001) + 1, ceili(part.y - 0.00001) + 1))
		selected.windows = converted
	window_index = 0
	_commit()
	_refresh()


func _change_form(index: int) -> void:
	selected.shape = [CircleShape2D.new(), RectangleShape2D.new(), CapsuleShape2D.new(),
		ArcShapeData.new(), ConeShapeData.new()][index]
	_commit()
	_refresh()


func _edit(value: float, id: String) -> void:
	if _loading or not selected:
		return
	var shape = selected.shape
	match id:
		"x": selected.offset.x = value
		"y": selected.offset.y = value
		"rotation": selected.rotation_degrees = value
		"width": shape.size.x = value
		"height":
			if shape is CapsuleShape2D:
				shape.height = maxf(value, shape.radius * 2)
				fields.height.set_value_no_signal(shape.height)
			else:
				shape.size.y = value
		"radius":
			shape.radius = value
			if shape is CapsuleShape2D:
				fields.height.set_value_no_signal(shape.height)
			if shape is ArcShapeData:
				shape.thickness = minf(value, shape.thickness)
				fields.thickness.set_value_no_signal(shape.thickness)
		"thickness":
			shape.thickness = minf(value, shape.radius)
			fields.thickness.set_value_no_signal(shape.thickness)
		"angle": shape.angle = value
		"start", "end":
			var a: float = fields.start.value
			var b: float = fields.end.value
			if b <= a:
				if id == "start":
					b = a + fields.start.step
				else:
					a = b - fields.end.step
			selected.windows[window_index] = Vector2(a, b)
			_loading = true
			_refresh_windows()
			_loading = false
	_commit()


func _pause_drag() -> void:
	if preview.is_playing():
		preview.pause()
		paused.emit()


func drag_position(point: Vector2) -> void:
	_pause_drag()
	selected.offset = point
	fields.x.set_value_no_signal(point.x)
	fields.y.set_value_no_signal(point.y)
	_commit()


func drag_size(point: Vector2) -> void:
	_pause_drag()
	if selected.shape is RectangleShape2D:
		fields.width.value = absf(point.x) * 2
		fields.height.value = absf(point.y) * 2
	elif selected.shape is CapsuleShape2D:
		fields.radius.value = absf(point.x)
		fields.height.value = absf(point.y) * 2
	else:
		fields.radius.value = point.length()


func _select_window(index: int) -> void:
	window_index = index
	_loading = true
	_refresh_windows()
	_loading = false


func _refresh_windows() -> void:
	if kind != Kind.HIT:
		return
	var seconds := selected.effect_id != &""
	window_list.clear()
	for pair in selected.windows:
		window_list.add_item("[%.3f, %.3f) s" % [pair.x, pair.y] if seconds else "Frames [%d, %d)" % [pair.x, pair.y])
	var any := not selected.windows.is_empty()
	window_list.visible = any
	fields.start.visible = any
	fields.end.visible = any
	if not any:
		return
	window_list.select(window_index)
	var step := 0.001 if seconds else 1.0
	var minimum := 0.0 if seconds else 1.0
	var maximum := 3600.0 if seconds else float(preview.get_frame_count() + 1)
	for field in [fields.start, fields.end]:
		field.step = step
		field.min_value = minimum if field == fields.start else minimum + step
		field.max_value = maximum - step if field == fields.start else maximum
		field.suffix = "s" if seconds else ""
	fields.start.value = selected.windows[window_index].x
	fields.end.value = selected.windows[window_index].y


func _add_window() -> void:
	var start := float(preview.player.source_frame())
	var duration := 1.0
	if selected.effect_id:
		var fx := _effect()
		if not fx:
			return
		start = maxf(0, preview.player.elapsed - preview.player.effect_window(fx).get("begin", 0.0))
		duration = 0.1
	selected.windows.append(Vector2(start, start + duration))
	_select_window(selected.windows.size() - 1)
	_commit()


func _remove_window() -> void:
	if selected.windows.is_empty():
		return
	selected.windows.remove_at(window_index)
	_select_window(0)
	_commit()


func _process(_delta: float) -> void:
	if selected and kind == Kind.HIT:
		var active := false
		for sample in preview.collision_instances(selected, kind):
			active = active or sample.active
		state.text = "Ativa" if active else "Inativa"
