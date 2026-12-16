extends Control

var density := 45.0
var previews: Array[CharacterPreview] = []
var active: CharacterPreview
var compare := false


func _draw() -> void:
	var camera: Camera2D = %Camera2D
	var zoom := camera.zoom.x
	var origin := size * 0.5 - (camera.position + camera.offset) * zoom
	var font := get_theme_default_font()
	var muted := Color("aabed5")
	if %Grid.button_pressed:
		var step := zoom
		while step < 8.0:
			step *= 2.0
		var grid_color := Color(0.5, 0.65, 0.85, 0.14)
		var x := fposmod(origin.x, step)
		while x < size.x:
			draw_line(Vector2(x, 0), Vector2(x, size.y), grid_color)
			x += step
		var y := fposmod(origin.y, step)
		while y < size.y:
			draw_line(Vector2(0, y), Vector2(size.x, y), grid_color)
			y += step
	if %FloorLine.button_pressed:
		draw_line(Vector2(0, origin.y), Vector2(size.x, origin.y), Color("52dcd0"), 1.5)
	if %Ruler.button_pressed:
		var meters := 0.5
		while meters * density * zoom < 26:
			meters *= 2
		var height := maxf(0, ceilf((origin.y - size.y + 6) / (meters * density * zoom))) * meters * density
		while height * zoom <= origin.y - 10:
			var y := origin.y - height * zoom
			draw_line(Vector2(0, y), Vector2(10, y), muted)
			draw_string(font, Vector2(14, y + 4), "%.1f m · %s px" % [height / density, str(height)],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, muted)
			height += meters * density
	if compare:
		for index in previews.size():
			var preview := previews[index]
			var pos := origin + preview.position * zoom
			var color := Color("7ccfff") if preview == active else muted
			draw_string(font, pos + Vector2(-10, 22), String.chr(65 + index),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 15, color)
