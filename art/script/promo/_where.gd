extends Node2D

## 探针：**user:// 到底落在哪个目录**（一句话的事，但值得有个现成的）
##
##     Godot --headless --path <项目> art/script/promo/_where.tscn
##
## user:// 的目录名 = project.godot 的 `application/config/name`，
## **不是工程文件夹名，而且它会改**。2026-09-08 项目名从
## `Five night's at NUILAI` 改成 `Five night's at NIULAI`（中间两个字母调了个个儿），
## user:// 当场换了一个目录 —— 旧目录连同旧存档还留在原地，两边都有 save.json，
## 看着一样其实差好几个小时的进度。
##
## 拿旧路径做校验会**一直报「存档没变」**，而游戏读写的根本是另一个：
## 这种错不报任何错，只会让你放心。碰 user:// 之前先跑这个。
func _ready() -> void:
	print("[where] 项目名   = ", ProjectSettings.get_setting("application/config/name"))
	print("[where] user://  = ", OS.get_user_data_dir())
	var d := DirAccess.open("user://")
	var fs: Array[String] = []
	if d != null:
		for f in d.get_files():
			if f.ends_with(".json") or f.ends_with(".cfg"):
				fs.append(f)
	fs.sort()
	print("[where] 存档文件 = ", fs)
	get_tree().quit()
