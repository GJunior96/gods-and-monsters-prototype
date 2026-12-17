extends GridContainer

signal direction_selected(direction: String)

const CELLS := ["nw", "n", "ne", "w", "", "e", "sw", "s", "se"]
const LABELS := ["Noroeste", "Norte", "Nordeste", "Oeste", "", "Leste", "Sudoeste", "Sul", "Sudeste"]

var _buttons: Dictionary[String, Button] = {}


func _ready() -> void:
	columns = 3
	var group := ButtonGroup.new()
	var styles := {
		"normal": _style(Color("#263348")),
		"hover": _style(Color("#364d70")),
		"pressed": _style(Color("#2865b6")),
		"hover_pressed": _style(Color("#3275cd")),
		"disabled": _style(Color("#191f2c")),
	}
	for i in CELLS.size():
		var direction: String = CELLS[i]
		if direction.is_empty():
			add_child(Control.new())
			continue
		var button := Button.new()
		button.name = direction.to_upper()
		button.custom_minimum_size = Vector2(32, 28)
		button.toggle_mode = true
		button.button_group = group
		button.disabled = true
		button.tooltip_text = "%s (%s)" % [LABELS[i], button.name]
		for state in styles:
			button.add_theme_stylebox_override(state, styles[state])
		var axis := Vector2(i % 3 - 1, floori(i / 3.0) - 1).normalized()
		button.draw.connect(_draw_arrow.bind(button, axis))
		button.toggled.connect(_on_toggled.bind(direction))
		add_child(button)
		_buttons[direction] = button


func _style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(5)
	return style


func _draw_arrow(button: Button, axis: Vector2) -> void:
	var center := button.size * 0.5
	var tip := center + axis * 6
	var side := axis.orthogonal() * 5
	var color := Color("#536076") if button.disabled else Color.WHITE
	button.draw_line(center - axis * 6, tip, color, 2, true)
	var base := tip - axis * 5
	button.draw_polyline(PackedVector2Array([base + side, tip, base - side]), color, 2, true)


func sync(available: Array, current: String) -> void:
	for direction in _buttons:
		var button := _buttons[direction]
		button.disabled = not available.has(direction)
		button.set_pressed_no_signal(not button.disabled and direction == current)


func _on_toggled(pressed: bool, direction: String) -> void:
	if pressed and not _buttons[direction].disabled:
		direction_selected.emit(direction)
