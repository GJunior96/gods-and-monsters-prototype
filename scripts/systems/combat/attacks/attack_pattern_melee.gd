class_name MeleeAttack
extends AttackPattern


func start_linked(actor: Node2D, attack: AttackData) -> AttackExecution:
	return AttackExecution.launch(actor, attack, actor.attack_direction)


func execute(_equipment, player, attack: AttackData):
	if attack.animation_action:
		return start_linked(player, attack)
	var attack_instance = attack.attack_scene.instantiate()
	var forward = player.attack_direction.normalized()

	# A pose do golpe é global, independente da transformação do cenário.
	attack_instance.top_level = true
	player.get_parent().add_child(attack_instance)
	attack_instance.global_position = player.global_position
	attack_instance.setup(forward, attack)

	# A conexão mantém o histórico apenas durante a vida desta execução.
	var hit_ids: Dictionary[int, bool] = {}
	attack_instance.hit_detected.connect(_on_hit_detected.bind(attack, weakref(player), hit_ids))


func _on_hit_detected(targets: Array, attack: AttackData, source: WeakRef,
		hit_ids: Dictionary[int, bool]) -> void:
	for enemy in targets:
		var player := source.get_ref() as Node2D
		if player == null or not player.is_inside_tree() or player.is_queued_for_deletion():
			return
		if not is_instance_valid(enemy) or not enemy.is_inside_tree() or enemy.is_queued_for_deletion():
			continue
		if enemy is Enemy and enemy.dead:
			continue

		var id: int = enemy.get_instance_id()
		if hit_ids.has(id):
			continue
		hit_ids[id] = true

		var dir = (enemy.global_position - player.global_position).normalized()
		var context = {
			"damage": attack.damage,
			"knockback": attack.knockback_force,
			"source": player,
			"direction": dir
		}

		attack.hit_policy.apply(enemy, context)
