extends WeaponBase

# Registra as execuções do WeaponBase sem efeitos visuais ou alvos na cena.
class Pattern extends AttackPattern:
	func execute(equipment, _player, attack: AttackData) -> void:
		equipment.executed.append(attack.attack_id)


var executed: Array[StringName] = []


func simulate_elapsed(seconds: float) -> void:
	executed.clear()
	_physics_process(seconds)
