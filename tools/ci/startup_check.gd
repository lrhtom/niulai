extends SceneTree

const TIMEOUT_MS := 30000


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var error := change_scene_to_file("res://boot.tscn")
	if error != OK:
		printerr("[startup] FAIL could not open boot: ", error)
		quit(1)
		return
	var deadline := Time.get_ticks_msec() + TIMEOUT_MS
	while Time.get_ticks_msec() < deadline:
		if current_scene != null and current_scene.scene_file_path == "res://gate.tscn":
			# Let the menu intro finish before terminating the process.
			await create_timer(5.0).timeout
			print("[startup] PASS boot -> gate")
			# Stop fixture activity before the dummy rendering/audio servers shut down.
			root.process_mode = Node.PROCESS_MODE_DISABLED
			_stop_audio(root)
			current_scene.queue_free()
			await process_frame
			await process_frame
			await create_timer(0.5).timeout
			RenderingServer.force_sync()
			quit(0)
			return
		await create_timer(0.05).timeout
	printerr("[startup] FAIL main menu was not reached within 30 seconds")
	quit(1)


func _stop_audio(node: Node) -> void:
	if node is AudioStreamPlayer:
		node.stop()
		node.stream = null
	for child in node.get_children():
		_stop_audio(child)
