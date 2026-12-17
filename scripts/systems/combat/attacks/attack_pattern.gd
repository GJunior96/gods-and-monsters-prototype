class_name AttackPattern
extends Resource

func execute(equipment, player, attack: AttackData):
	pass


# Só padrões que suportam a timeline podem aceitar um vínculo explícito.
func start_linked(_actor: Node2D, _attack: AttackData) -> AttackExecution:
	return null


func apply_hits(targets: Array, attack: AttackData, source: WeakRef,
		hit_ids: Dictionary[int, bool]) -> void:
	if not attack.hit_policy:
		return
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
