extends Player
## Conta também as tentativas bloqueadas sem substituir a lógica real.
var attempts := 0


func take_damage(amount: int):
	attempts += 1
	super.take_damage(amount)
