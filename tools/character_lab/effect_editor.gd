extends VBoxContainer

signal effects_changed

@onready var timeline = %Timeline
var preview: CharacterPreview
var selected := -1
var _effects: Array[AnimationEffect] = []
var _loading := false
var _adding := false
var _anchors: Array[StringName] = []


func _ready() -> void:
	for title in ["Attached · seguir", "Detached · fixar", "Traveling · simular"]:
		%FxPlacement.add_item(title)
	for title in ["Duração em frames", "Duração em segundos"]:
		%FxUnit.add_item(title)
	for title in ["Toda passagem", "Primeira passagem", "Última passagem", "Uma vez por ciclo", "Uma vez por reprodução"]:
		%FxPolicy.add_item(title)
	%NewEffect.pressed.connect(_browse.bind(true))
	%FxScene.pressed.connect(_browse.bind(false))
	%EffectFile.file_selected.connect(_choose)
	%EffectList.item_selected.connect(select_effect)
	timeline.effect_picked.connect(select_effect)
	timeline.segment_picked.connect(clear_selection)
	%AnchorEditor.anchor_selected.connect(clear_selection)
	%CloseEffect.pressed.connect(clear_selection)
	%DeleteEffect.pressed.connect(_delete)
	%ShowEffects.toggled.connect(func(on: bool): preview.effects.visible = on)
	%FxVisible.toggled.connect(_visibility)
	%FxName.text_changed.connect(_edit)
	for field in [%FxTravelAngle, %FxTravelSpeed, %FxStart, %FxDuration, %FxX, %FxY, %FxScaleX, %FxScaleY, %FxAngle, %FxLayer]:
		field.value_changed.connect(_edit)
	for field in [%FxPlacement, %FxPolicy, %FxAnchor]:
		field.item_selected.connect(_edit)
	for field in [%FxEnabled, %FxIndependent, %FxOverlap]:
		field.toggled.connect(_edit)
	%FxUnit.item_selected.connect(_unit_changed)


func bind_preview(item: CharacterPreview, editing: bool) -> void:
	clear_selection()
	preview = item
	%SceneWarning.hide()
	%ShowEffects.set_pressed_no_signal(item.effects.visible)
	%NewEffect.visible = editing
	%NewEffect.disabled = item.config_path.is_empty() or not item.get_frame_count()
	_effects.clear()
	var action := item.config.get_animation(item.current_action)
	if action:
		_effects.assign(action.effects)
	visible = editing or not _effects.is_empty()
	_refresh()


func _refresh() -> void:
	%EffectList.clear()
	for fx in _effects:
		%EffectList.add_item("%d · %s" % [fx.start_frame, fx.effect_id] if fx else "Inválido")
	%EffectList.visible = %NewEffect.visible and not _effects.is_empty()
	if selected >= 0:
		%EffectList.select(selected)
	timeline.set_effects(_effects, selected)


func clear_selection() -> void:
	if selected < 0:
		return
	selected = -1
	%EffectList.deselect_all()
	%EffectInspector.hide()
	timeline.selected_effect = -1
	timeline.queue_redraw()
	if not %GameSettings.visible and not %SegmentInspector.visible:
		%EditSettings.show()
		%InspectorTitle.text = "INSPECTOR"


func select_effect(index: int) -> void:
	if not %NewEffect.visible or index < 0 or index >= _effects.size() or not _effects[index]:
		return
	%CollisionEditor.clear_selection()
	%EventEditor.clear_selection()
	%AnchorEditor.clear_selection()
	timeline._select(null)
	selected = index
	var fx := _effects[index]
	%EditSettings.hide()
	%EffectInspector.show()
	%InspectorTitle.text = "EFEITO"
	_loading = true
	%FxName.text = fx.effect_id
	%FxScene.text = fx.scene.resource_path.get_file() if fx.scene else "Selecionar cena"
	%FxScene.tooltip_text = fx.scene.resource_path if fx.scene else ""
	%FxEnabled.button_pressed = fx.enabled
	%FxVisible.set_pressed_no_signal(not preview.effects.hidden.has([StringName(preview.current_action), fx.effect_id]))
	%FxStart.max_value = preview.get_frame_count()
	%FxStart.value = fx.start_frame
	%FxUnit.select(int(fx.use_seconds))
	_set_duration(fx)
	%FxPolicy.select(fx.repeat_policy)
	_anchors.assign([&""])
	%FxAnchor.clear()
	%FxAnchor.add_item("Origem do personagem")
	var action := preview.config.get_animation(preview.current_action)
	for key in action.anchors:
		if key and not _anchors.has(key.anchor_name):
			_anchors.append(key.anchor_name)
			%FxAnchor.add_item(key.anchor_name)
	if not _anchors.has(fx.anchor_name):
		_anchors.append(fx.anchor_name)
		%FxAnchor.add_item(fx.anchor_name)
	%FxAnchor.select(_anchors.find(fx.anchor_name))
	%FxPlacement.select(fx.placement)
	%FxTravelSpeed.value = fx.preview_speed
	%FxTravelAngle.value = fx.preview_angle_degrees
	%FxOverlap.button_pressed = fx.allow_overlap
	%FxIndependent.button_pressed = fx.finish_independently
	_sync_options()
	%FxX.value = fx.offset.x
	%FxY.value = fx.offset.y
	%FxScaleX.value = fx.scale.x
	%FxScaleY.value = fx.scale.y
	%FxAngle.value = fx.rotation_degrees
	%FxLayer.value = fx.z_index
	_loading = false
	_warn(fx)
	_refresh()


func _sync_options() -> void:
	%FxIndependent.disabled = %FxUnit.selected != 1
	if %FxIndependent.disabled:
		%FxIndependent.set_pressed_no_signal(false)
	%FxTravelSpeed.visible = %FxPlacement.selected == AnimationEffect.Placement.TRAVELING
	%FxTravelAngle.visible = %FxTravelSpeed.visible


func _warn(fx: AnimationEffect) -> void:
	%FxWarning.text = ""
	if fx.anchor_name and not preview.player.get_anchor(fx.anchor_name):
		%FxWarning.text = "Efeito suspenso. Âncora ausente nesta direção."


func _set_duration(fx: AnimationEffect) -> void:
	%FxDuration.step = 0.001 if fx.use_seconds else 1
	%FxDuration.min_value = %FxDuration.step
	%FxDuration.max_value = 3600 if fx.use_seconds else 100000
	%FxDuration.value = fx.duration_seconds if fx.use_seconds else fx.duration_frames


func _unit_changed(index: int) -> void:
	var fx := _effects[selected].duplicate() as AnimationEffect
	fx.use_seconds = index == 1
	_loading = true
	_set_duration(fx)
	_loading = false
	_edit()


func _process(_delta: float) -> void:
	if selected >= 0:
		var window := preview.player.effect_window(_effects[selected])
		%FxTiming.text = "%.3f s · passagem %d" % [window.duration, window.passage] if window else "Fora da animação"


func _browse(adding: bool) -> void:
	_adding = adding
	%SceneWarning.hide()
	if adding:
		preview.pause()
		timeline.navigated.emit()
	%EffectFile.popup_centered_ratio(0.8)


func _choose(path: String) -> void:
	var scene := load(path) as PackedScene
	var node := scene.instantiate() if scene else null
	var valid := node is Node2D and CharacterEffectPlayer.is_visual(node)
	if node:
		node.free()
	if not valid:
		%SceneWarning.text = "Use uma cena visual Node2D sem corpos, áreas ou câmera."
		%SceneWarning.show()
		return
	if _adding:
		var fx := AnimationEffect.new()
		var number := 1
		while _taken("fx_%d" % number, -1):
			number += 1
		fx.effect_id = "fx_%d" % number
		fx.start_frame = preview.player.source_frame()
		fx.scene = scene
		_effects.append(fx)
		selected = _effects.size() - 1
	elif selected >= 0:
		_effects[selected] = _effects[selected].duplicate()
		_effects[selected].scene = scene
		_effects[selected].visual_shape = null
	else:
		return
	_commit()
	select_effect(selected)


func has_invalid_name() -> bool:
	return selected >= 0 and %FxName.text.strip_edges() != str(_effects[selected].effect_id)


func _taken(id: StringName, except: int) -> bool:
	for i in _effects.size():
		if i != except and _effects[i] and _effects[i].effect_id == id:
			return true
	return false


func _visibility(on: bool) -> void:
	var key := [StringName(preview.current_action), _effects[selected].effect_id]
	if on:
		preview.effects.hidden.erase(key)
	else:
		preview.effects.hidden[key] = true


func _edit(_value = null) -> void:
	if _loading or selected < 0:
		return
	var id := StringName(%FxName.text.strip_edges())
	if not id or _taken(id, selected):
		%FxWarning.text = "Informe um identificador único."
		return
	var fx := _effects[selected].duplicate() as AnimationEffect
	_visibility(true)
	if fx.effect_id != id:
		preview._working_action().rename_collision_binding(fx.effect_id, id, true)
	fx.effect_id = id
	fx.enabled = %FxEnabled.button_pressed
	fx.start_frame = int(%FxStart.value)
	fx.use_seconds = %FxUnit.selected == 1
	if fx.use_seconds:
		fx.duration_seconds = %FxDuration.value
	else:
		fx.duration_frames = int(%FxDuration.value)
	fx.repeat_policy = %FxPolicy.selected
	fx.anchor_name = _anchors[%FxAnchor.selected]
	_sync_options()
	fx.placement = %FxPlacement.selected
	fx.preview_speed = %FxTravelSpeed.value
	fx.preview_angle_degrees = %FxTravelAngle.value
	fx.finish_independently = %FxIndependent.button_pressed
	fx.allow_overlap = %FxOverlap.button_pressed
	fx.offset = Vector2(%FxX.value, %FxY.value)
	fx.scale = Vector2(%FxScaleX.value, %FxScaleY.value)
	fx.rotation_degrees = %FxAngle.value
	fx.z_index = int(%FxLayer.value)
	_effects[selected] = fx
	_visibility(%FxVisible.button_pressed)
	_warn(fx)
	_commit()


func _delete() -> void:
	for group in preview.config.get_animation(preview.current_action).collisions:
		for box in group.shapes:
			if box.effect_id == _effects[selected].effect_id:
				%FxWarning.text = "Desvincule a hitbox %s antes de excluir." % box.id
				return
	_visibility(true)
	_effects.remove_at(selected)
	clear_selection()
	_commit()


func _commit() -> void:
	preview.replace_effects(_effects.duplicate())
	_refresh()
	effects_changed.emit()
