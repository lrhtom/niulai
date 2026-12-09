extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _collect(directory: String, extension: String, targets: Array[String]) -> void:
	for filename in DirAccess.get_files_at(directory):
		if filename.get_extension() == extension:
			targets.append(directory.path_join(filename))
	for folder in DirAccess.get_directories_at(directory):
		if folder.begins_with(".") or folder in ["art", "promo", "tools"]:
			continue
		_collect(directory.path_join(folder), extension, targets)


func _run() -> void:
	var targets: Array[String] = []
	_collect("res://code", "gd", targets)
	_collect("res://", "tscn", targets)
	targets.sort()
	var failed := 0
	for path in targets:
		var resource := ResourceLoader.load(path)
		if resource == null or (resource is Script and not resource.can_instantiate()):
			failed += 1
			printerr("[resources] FAIL ", path)
	print("[resources] checked=", targets.size(), " failed=", failed)
	quit(0 if failed == 0 else 1)
