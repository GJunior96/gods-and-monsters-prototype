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
	attack_instance.hit_detected.connect(apply_hits.bind(attack, weakref(player), hit_ids))
