extends Node2D
## Um processo por caso. Os metadados sobrevivem às recargas da mesma sessão.

var failed := false
var scenario := "default"


func _enter_tree() -> void:
	seed(190)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		scenario = args[0]


func check(condition: bool, label: String) -> void:
	var tree := get_tree()
	tree.set_meta("test_checks", tree.get_meta("test_checks", 0) + 1)
	if not condition:
		failed = true
		tree.set_meta("test_failed", true)
		print("TEST_FAIL ", label, " (frame ", Engine.get_process_frames(), ")")


func frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func physics_frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func finish() -> void:
	var tree := get_tree()
	var checks: int = tree.get_meta("test_checks", 0)
	if checks == 0:
		check(false, "Nenhuma verificação executada")
	print("TEST_DONE ", checks)
	tree.quit(1 if tree.get_meta("test_failed", false) else 0)
