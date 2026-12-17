extends Node2D

# Montagem isolada para validar o conjunto de ataques sem trocar a espada inicial do jogo.
const BURST := preload("res://data/combat/wind_burst.tres")
const REFERENCE := "res://data/combat/shogar_wind_blast.tres"
const WIND := "res://assets/effects/wind/wind_blast/wind_blast_v5.tscn"

@onready var actor: Player = $Player
@onready var body: CharacterBodyAnimation = $Player/BodyAnimation
var weapon: WeaponBase


func _ready() -> void:
	actor.show_attack_debug = false
	if not body.config or not ResourceLoader.exists(WIND):
		return
	if not body.config.has_animation(BURST.animation_action):
		# Conservar storm_eye e dar preferência à ação salva pelo Lab quando existir.
		var reference := load(REFERENCE) as AnimationConfig
		if not reference:
			return
		body.config = body.config.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
		body.config.animations.append(reference)
	weapon = actor.equipment_manager.weapon_slot.equipments.front()
	var sword := weapon.data.duplicate(true) as WeaponData
	sword.attacks.append(BURST)
	weapon.setup(actor, sword)
