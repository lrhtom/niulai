extends RefCounted

## 导出成网页 —— **`<项目文件夹>/export/`**（用户令 2026-09-08 起项目绑定磁盘目录，
## 导出物就摆在项目旁边，拷走整个项目文件夹连成品一起走）
##
##     index.html      **入口**（双击就能玩；不走 fetch，file:// 下也行）
##     engine.js       运行时（原样拷 res://engine_web/engine.js）
##     game.js         数据：`window.GAME = {...}`（项目字典去掉编辑器私有字段）
##     assets/         被引用到的图片 / 音频（没引用的不带）
##
## 导出前先过一遍 eng_model.validate() —— 有 error 就不写盘（用户令：
## 「使用图遍历保证监控室有会被进攻」，不合格的东西导出去也是个玩不了的壳）。
##
## **engine_web/ 那两个文件不是 Godot 资源**，打包 exe 时要靠
## export_presets.cfg 的 include_filter 带上（已经加了 `engine_web/*`）。

const MODEL := preload("res://code/engine/eng_model.gd")
const STORE := preload("res://code/engine/eng_store.gd")

const WEB_DIR := "res://engine_web"
const RUNTIME_FILES: Array[String] = ["index.html", "engine.js"]
const ENTRY := "index.html"

## 编辑器私有、导出时去掉的顶层字段
const PRIVATE_KEYS: Array[String] = ["counters", "id", "created", "modified", "version",
	"export_path"]


## 这个项目导出到哪个文件夹。**留空就是 `<项目文件夹>/export`**（用户令 2026-09-08
## 「可以设置导出路径」）。
static func target_dir(p: Dictionary) -> String:
	var custom := String(p.get("export_path", "")).strip_edges()
	if not custom.is_empty():
		return custom
	return STORE.export_dir(String(p["id"]))


## 返回 {"ok", "dir", "entry", "errors", "warnings", "assets", "missing"}。
static func export_project(p: Dictionary, out_dir := "") -> Dictionary:
	var v := MODEL.validate(p)
	var res := {"ok": false, "dir": "", "entry": "", "errors": v["errors"],
		"warnings": v["warnings"], "assets": 0, "missing": []}
	if not (v["errors"] as Array).is_empty():
		return res
	var dir := out_dir if not out_dir.is_empty() else target_dir(p)
	var abs := STORE.globalize(dir)
	STORE.rm_rf(abs.path_join("assets"))
	DirAccess.make_dir_recursive_absolute(abs.path_join("assets"))

	# ---- 运行时
	for fname in RUNTIME_FILES:
		var src := WEB_DIR + "/" + fname
		if not FileAccess.file_exists(src):
			(res["errors"] as Array).append({"key": "FE_V_NO_RUNTIME", "args": [fname]})
			return res
		var body := FileAccess.get_file_as_string(src)
		var f := FileAccess.open(abs.path_join(fname), FileAccess.WRITE)
		if f == null:
			(res["errors"] as Array).append({"key": "FE_V_WRITE_FAIL", "args": [abs.path_join(fname)]})
			return res
		f.store_string(body)
		f.close()

	# ---- 数据 + 资源
	var game: Dictionary = p.duplicate(true)
	for k in PRIVATE_KEYS:
		game.erase(k)
	var refs := MODEL.referenced_assets(p)
	var assets := {}
	for aid in refs.keys():
		var a: Variant = p["assets"].get(aid)
		if a == null:
			(res["missing"] as Array).append(aid)
			continue
		var src := STORE.asset_abs(p, aid)
		if src.is_empty() or not FileAccess.file_exists(src):
			(res["missing"] as Array).append(String(a["name"]))
			continue
		# 默认素材住在 assets/starter/<分组>/ 底下（eng_starter.gd），子文件夹要先建出来
		var dst := abs.path_join("assets").path_join(String(a["file"]))
		DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
		var err := DirAccess.copy_absolute(src, dst)
		if err != OK:
			(res["missing"] as Array).append(String(a["name"]))
			continue
		assets[aid] = {"file": "assets/" + String(a["file"]), "kind": String(a["kind"]),
			"name": String(a["name"]), "w": int(a.get("w", 0)), "h": int(a.get("h", 0))}
	game["assets"] = assets
	game["meta"] = {"name": String(p["name"]), "lang": String(p["lang"]), "version": 1,
		"engine": "fnaf-engine/1", "exported": Time.get_datetime_string_from_system()}
	_fill_labels(game)
	var f2 := FileAccess.open(abs.path_join("game.js"), FileAccess.WRITE)
	if f2 == null:
		(res["errors"] as Array).append({"key": "FE_V_WRITE_FAIL", "args": [abs.path_join("game.js")]})
		return res
	f2.store_string("window.GAME = " + JSON.stringify(game, "", false) + ";\n")
	f2.close()
	# 有资源拷不到不算失败（游戏照样能开，缺图的地方是棋盘格），但要告诉作者
	for m in res["missing"]:
		(res["warnings"] as Array).append({"key": "FE_V_ASSET_MISSING", "args": [String(m)]})
	res["ok"] = true
	res["dir"] = abs
	res["entry"] = abs.path_join(ENTRY)
	res["assets"] = assets.size()
	return res


## 主菜单四颗按钮没填字的，按项目语言给默认字。
static func _fill_labels(game: Dictionary) -> void:
	var en := String(game.get("lang", "zh")) == "en"
	var def := {
		"start": "START" if en else "开始游戏",
		"custom": "CUSTOM NIGHT" if en else "自定义夜",
		"extras": "EXTRAS" if en else "幕后",
		"quit": "QUIT" if en else "退出",
	}
	var btns: Dictionary = game["menu"]["buttons"]
	for k in def.keys():
		if btns.has(k) and String(btns[k].get("label", "")).strip_edges().is_empty():
			btns[k]["label"] = def[k]


## 导出目录里 index.html 的绝对路径（还没导出过就返回 ""）。
static func entry_for(p: Dictionary) -> String:
	var abs := STORE.globalize(target_dir(p))
	var e := abs.path_join(ENTRY)
	return e if FileAccess.file_exists(e) else ""
