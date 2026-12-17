class_name AttackPattern
extends Resource

func execute(equipment, player, attack: AttackData):
	pass


# Só padrões que suportam a timeline podem aceitar um vínculo explícito.
func start_linked(_actor: Node2D, _attack: AttackData) -> AttackExecution:
	return null
