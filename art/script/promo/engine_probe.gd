extends Node

## 制作引擎的无人值守验收 —— 建示例工程 -> 校验 -> 导出网页，全程 headless。
##
##     Godot --headless --path . art/script/promo/engine_probe.tscn -- demo
##     Godot --headless --path . art/script/promo/engine_probe.tscn -- export <pid>
##     Godot --headless --path . art/script/promo/engine_probe.tscn -- list
##
## 出来的东西在 `<项目文件夹>/export/`，入口 index.html。
## 之后拿 `python -m http.server` 起在那个目录，浏览器里走一遍
## （engine.js 暴露了 window.FNAF.advance()，可以手动推时间）。
##
## 退出码：0 = 导出成功，1 = 校验有 error / 导出失败，2 = 参数错。

const MODEL := preload("res://code/engine/eng_model.gd")
const STORE := preload("res://code/engine/eng_store.gd")
const EXPORT := preload("res://code/engine/eng_export.gd")
const DEMO := preload("res://code/engine/eng_demo.gd")


func _ready() -> void:
	# 保险：卡住了也别挂一整夜
	get_tree().create_timer(120.0).timeout.connect(func(): printerr("[probe] 超时"); get_tree().quit(3))
	var a := OS.get_cmdline_user_args()
	var mode: String = a[0] if a.size() > 0 else "demo"
	await get_tree().process_frame
	var code := 2
	match mode:
		"demo":
			code = _demo()
		"export":
			code = _export(a[1] if a.size() > 1 else "")
		"list":
			for it in STORE.list_projects():
				print("[probe] %s  %s  %s  rooms=%d toys=%d" % [it["id"], it["name"], it["modified"],
						int(it["rooms"]), int(it["toys"])])
			code = 0
		_:
			printerr("[probe] 不认识的模式 ", mode)
	get_tree().quit(code)


func _demo() -> int:
	# **只清探针自己那一个文件夹**，绝不按名字去扫别的项目 ——
	# 玩家自己那份示例是他改过的作品，探针把它删了就找不回来了。
	# 也不往玩家的「文档」里塞东西（游戏里那颗「示例工程」按钮才走默认根目录）。
	var dir := STORE.globalize(STORE.ROOT + "/_probe_sample")
	STORE.delete_project(dir, true)
	var p := DEMO.build("", "zh", dir)
	if p.is_empty():
		printerr("[probe] 示例工程建不出来（文件夹被占？）")
		return 1
	print("[probe] demo project %s  rooms=%d toys=%d assets=%d" % [p["id"], p["rooms"].size(),
			p["toys"].size(), p["assets"].size()])
	return _export_p(p)


func _export(pid: String) -> int:
	var p := STORE.load_project(pid)
	if p.is_empty():
		printerr("[probe] 没有项目 ", pid)
		return 2
	return _export_p(p)


func _export_p(p: Dictionary) -> int:
	var v := MODEL.validate(p)
	for s in MODEL.describe(v["errors"]):
		print("[probe] ERROR  ", s)
	for s in MODEL.describe(v["warnings"]):
		print("[probe] warn   ", s)
	var r := EXPORT.export_project(p)
	print("[probe] export ok=%s assets=%d dir=%s" % [str(r["ok"]), int(r["assets"]), String(r["dir"])])
	print("[probe] entry=", r["entry"])
	# 顺手把 game.js 读回来核一遍：能 parse、玩偶都在
	if r["ok"]:
		var js := FileAccess.get_file_as_string(String(r["dir"]).path_join("game.js"))
		var body := js.trim_prefix("window.GAME = ").strip_edges().trim_suffix(";")
		var g: Variant = JSON.parse_string(body)
		if g is Dictionary:
			print("[probe] game.js parse ok: rooms=%d toys=%d assets=%d" % [(g["rooms"] as Dictionary).size(),
					(g["toys"] as Dictionary).size(), (g["assets"] as Dictionary).size()])
		else:
			printerr("[probe] game.js 解析失败")
			return 1
	return 0 if r["ok"] else 1
