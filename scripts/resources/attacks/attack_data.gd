class_name AttackData
extends Resource

@export var attack_scene: PackedScene
@export var pattern: AttackPattern
@export var hit_policy: HitPolicy
@export var attack_id: StringName
@export var damage: float = 10.0
@export var knockback_force: float = 150.0

@export var cooldown: float = 0.5

@export var shape: ShapeData
@export var hit_shape: ShapeData

@export var attack_duration: float = 0.12
@export var hit_start: float = 0.2
@export var hit_end: float = 0.5

@export var crit_chance: float = 0.0
@export var crit_multiplier: float = 1.0

@export var chain_count: int = 0
@export var split_count: int = 0
@export var split_angle: float = 0.0

@export var swing_angle: float = 90.0


@export_group("Animation")
## Vazio preserva a cena, a duração e a janela legadas.
@export var animation_action: StringName
## Maior valor escolhe a pose. Empates preservam a execução mais antiga.
@export var pose_priority := 0
## Mesma máscara de áreas do Slash legado.
@export_flags_2d_physics var hit_mask := 16


@export_group("Projectile")
## Identificador da trilha Traveling na ação vinculada.
@export var projectile_effect_id: StringName
@export_range(0.0, 10000.0, 0.1, "or_greater", "suffix:px") var projectile_range := 0.0
@export_range(0.0, 60.0, 0.001, "or_greater", "suffix:s") var projectile_lifetime := 0.0

# Apenas na composição efetiva. A velocidade-base continua na trilha Traveling.
var projectile_speed_bonus := 0.0
var projectile_speed_factor := 1.0


func effective_projectile_speed(track: AnimationEffect) -> float:
	return (track.travel_speed + projectile_speed_bonus) * projectile_speed_factor
