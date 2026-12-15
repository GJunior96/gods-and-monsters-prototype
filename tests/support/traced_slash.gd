extends SlashAttack

var transitions := []


func _set_hit_active(active: bool) -> void:
	if active != _hit_active:
		transitions.append([snappedf(_time, 0.0001), active])
	super._set_hit_active(active)
