class_name ProjectileAttack
extends AttackPattern


func execute(_weapon, actor, attack: AttackData):
	return start_linked(actor, attack)


func start_linked(actor: Node2D, attack: AttackData) -> AttackExecution:
	if not attack.animation_action or not attack.projectile_effect_id:
		return null
	if not is_finite(attack.projectile_range) or attack.projectile_range <= 0.0 \
			or not is_finite(attack.projectile_lifetime) or attack.projectile_lifetime <= 0.0:
		return null
	var body := actor.get_node_or_null("BodyAnimation") as CharacterBodyAnimation
	if not body or not body.config:
		return null
	var action := body.config.get_animation(attack.animation_action)
	if not action:
		return null
	var track := action.find_effect(attack.projectile_effect_id)
	if not track or not track.enabled or track.placement != AnimationEffect.Placement.TRAVELING:
		return null
	if not track.scene or not track.scene.can_instantiate() or not is_finite(track.travel_speed) \
			or track.travel_speed <= 0.0 or not is_finite(track.travel_angle_degrees):
		return null
	return AttackExecution.launch(actor, attack, actor.attack_direction, track)
