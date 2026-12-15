extends WeaponBase

# Registra as execuções do WeaponBase sem efeitos visuais ou alvos na cena.
class Pattern extends AttackPattern:
	func execute(equipment, _player, attack: AttackData) -> void:
		equipment.executed.append(attack.attack_id)


var executed: Array[StringName] = []


func simulate_elapsed(seconds: float) -> float:
	executed.clear()
	var previous := Time.get_ticks_msec() / 1000.0 - seconds
	for id in _attack_last_times:
		_attack_last_times[id] = previous
	return previous
