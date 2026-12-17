class_name CharacterCollisionShapes
extends RefCounted

# Uma categoria por CollisionObject2D. Os nós originais ficam disponíveis como fallback.
var _target: CollisionObject2D
var _originals: Array[CollisionShape2D] = []
var _slots: Array[CollisionShape2D] = []
var _group: AnimationCollisionSet
var _basis := Transform2D.IDENTITY


func _init(target: CollisionObject2D) -> void:
	_target = target
	for child in target.get_children():
		if child is CollisionShape2D and not child.disabled:
			_originals.append(child)


func sync(body: CharacterBodyAnimation, kind: int) -> void:
	var group: AnimationCollisionSet
	if body.config and not body.current_action.is_empty():
		group = body.config.collision_group(body.current_action, body.current_direction, kind)
	var basis := _target.global_transform.affine_inverse() * body.global_transform
	if group == _group and _basis.is_equal_approx(basis):
		return
	_basis = basis
	_group = group
	for original in _originals:
		original.disabled = group != null
	var count := 0
	if group:
		for box in group.shapes:
			if not box or not box.enabled or not box.shape is Shape2D:
				continue
			if count == _slots.size():
				var slot := CollisionShape2D.new()
				_target.add_child(slot)
				_slots.append(slot)
			var shape := _slots[count]
			shape.shape = box.shape
			shape.transform = basis * box.local_pose()
			shape.disabled = false
			count += 1
	for i in range(count, _slots.size()):
		_slots[i].disabled = true
