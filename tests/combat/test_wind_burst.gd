extends "res://tests/support/combat_case.gd"

const DEMO := preload("res://scenes/player/shogar_validation.tscn")
const SPEED := preload("res://tests/upgrades/projectile_speed_up.tres")

var demo := DEMO.instantiate()
var actor: Player
var body: CharacterBodyAnimation
var weapon: WeaponBase
var active: AttackExecution


func _ready() -> void:
	demo.child_entered_tree.connect(_record_slash)
	add_child(demo)
	actor = demo.actor
	body = demo.body
	weapon = demo.weapon
	if not weapon:
		print("SKIP Shogar sprites or WindBlast V5 unavailable")
		check(demo.BURST.pattern is ProjectileAttack, "attack loads without assets")
		finish()
		return
	var original := load(CharacterFrames.config_path(body.character_path)) as CharacterAnimationConfig
	var storm := original.get_animation(&"storm_eye")
	var sword := ItemDatabase.get_item(actor.starting_equipment_id) as WeaponData
	check(sword.attacks.size() == 1 and weapon.data != sword, "original sword unchanged")
	weapon.execution_started.connect(func(run: AttackExecution): active = run)
	UpgradeDatabase.get_by_id(SPEED.id)
	var catalog := UpgradeDatabase.upgrades
	check(UpgradeDatabase._index_upgrades([SPEED]).is_empty(), "test upgrade")
	if scenario == "manual":
		await physics_frames(60)
	for direction in CharacterFrames.DIRECTIONS:
		await _pair(direction)
		if failed:
			break
	UpgradeDatabase._index_upgrades(catalog.duplicate())
	check(original.get_animation(&"storm_eye") == storm and storm.segments.size() == 3
			and storm.segments[1].repeat_count == 3, "storm_eye preserved")
	actor.get_node("Camera2D").offset = Vector2.ZERO
	if scenario != "manual" or failed:
		finish()


func _pair(direction: String) -> void:
	var index := CharacterFrames.DIRECTIONS.find(direction)
	var aim := Vector2.DOWN.rotated(-index * PI / 4)
	var origin := Vector2(0, -54)
	# Enquadrar a trajetória vertical completa sem alterar o zoom do jogo.
	actor.get_node("Camera2D").offset = origin + aim * 55
	var target := place_enemy(aim * 145 + origin)
	target.xp_drop_scene = null
	var close := _slash_target(aim)
	await physics_frames(2)
	var count := slash_count
	EventBus.attack_requested.emit()
	check(is_instance_valid(active) and slash_count == count + 1, direction + " simultaneous launch")
	if failed:
		return
	check(body.current_direction == direction and body.current_action == "wind_blast", direction + " body")
	var fx := active.clock.action_config().find_effect(active.attack.projectile_effect_id)
	check(fx != null and fx.scene.resource_path == demo.WIND, direction + " V5")
	await physics_frames(12)
	check(not is_instance_valid(close) and target.life == 40, direction + " melee only")
	check(active.projectiles.has(1), direction + " launch frame crossed")
	if failed:
		return
	var first := active.projectiles[1] as LinearProjectile
	var wind: CharacterEffectPlayer.Instance = active.effects.instances[fx]
	check(first.velocity.distance_to(aim * 140) < 0.001, direction + " anchor orientation")
	check(wind.root.global_transform.is_equal_approx(first.global_transform), direction + " visual follows shot")
	actor.upgrade_manager.apply_upgrade(SPEED)
	await physics_frames(34)
	check(body.current_action == "idle" and target.life == 40, direction + " idle before impact")
	await physics_frames(9)
	check(target.life == 20, direction + " one ranged hit")
	close = _slash_target(aim)
	await physics_frames(2)
	EventBus.attack_requested.emit()
	check(is_instance_valid(active) and slash_count == count + 2, direction + " second launch")
	if failed:
		return
	await physics_frames(12)
	var fast := active.projectiles[1] as LinearProjectile
	var next: CharacterEffectPlayer.Instance = active.effects.instances[fx]
	check(not is_instance_valid(close) and target.life == 20, direction + " second slash")
	check(is_instance_valid(first) and first != fast and wind.root != next.root, direction + " overlap")
	check(first.velocity.distance_to(aim * 140) < 0.001 and fast.velocity.distance_to(aim * 280) < 0.001,
			direction + " upgrade isolated")
	check(wind.last_age > next.last_age and is_equal_approx(next.last_age, fast.age), direction + " separate ages")
	await physics_frames(42)
	check(not is_instance_valid(target) and body.current_action == "idle", direction + " second impact")
	check(is_instance_valid(next.root) and not is_instance_valid(fast), direction + " independent visual")
	await physics_frames(80)
	check(body.effects.continuing.is_empty() and not is_instance_valid(next.root), direction + " cleanup")
	actor.upgrade_manager.upgrades.clear()
	actor.upgrade_manager.rebuild()


func _slash_target(aim: Vector2) -> Enemy:
	var enemy := place_enemy(aim * 38)
	enemy.life = 10
	enemy.xp_drop_scene = null
	return enemy
