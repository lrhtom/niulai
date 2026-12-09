extends Node

## 探针：**存档玩家不可以同名**（用户令 2026-09-09）
##
##     Godot --path . --headless res://art/script/promo/_probe_names.tscn
##
## ## 它必须跑在**一个临时的 user 目录**里
##
## 这条规则要真的建号、删号、改名才验得出来，而那三件事全是往
## `user://` 写盘 —— 直接跑就是拿玩家的真存档做试验
## （memory/probe-deleted-user-save，这个坑这个项目栽过两次）。
##
## 所以要走 `art/script/run_name_probe.py`：它只给这一个 Godot 进程换掉 APPDATA 环境变量，
## user 目录整个落在 `%APPDATA%/niulai_nametest/` 里面，**工程里一个文件都不改**
## （2026-09-11 之前是往 project.godot 临时塞两行 —— 开着的编辑器会把它读进内存，
## 导出的发布版就写死了那个目录，见 run_isolated.py 文件头）。
## **别手动跑这个 tscn**，手动跑就落回真存档目录了。
## 探针自己也会在开头查一道：路径里没有 `/niulai_nametest/` 这一段就拒绝跑。

const GUARD := "niulai_nametest"

var _bad := 0


func _ready() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains("/" + GUARD + "/"):
		printerr("[names] 拒绝跑：user 目录是 %s，不是临时目录 %s。"
				% [dir, GUARD])
		printerr("        走 art/script/run_name_probe.py，别手动跑这个场景。")
		get_tree().quit(2)
		return
	print("[names] user 目录 = %s" % dir)

	# 干净起步：临时目录里可能留着上一次跑的东西
	for i in range(1, PlayersData.SLOTS + 1):
		if PlayersData.slot_exists(i):
			PlayersData.delete_slot(i)

	# 1) 建 1 号叫 Tom
	_ck("建 1 号 Tom", PlayersData.create_slot(1, "Tom"))
	_eq("1 号名字", PlayersData.slot_info(1).get("name", ""), "Tom")

	# 2) 2 号想叫 tom（只差大小写 + 尾空格）-> 必须被拒，而且**位子不能建出来**
	_ck("2 号叫 'tom ' 被拒", not PlayersData.create_slot(2, "tom "))
	_ck("被拒之后 2 号位仍然是空的", not PlayersData.slot_exists(2))

	# 3) 2 号留空 -> 默认名
	_ck("建 2 号（留空）", PlayersData.create_slot(2, ""))
	_eq("2 号名字", PlayersData.slot_info(2).get("name", ""),
			String(PlayersData.DEFAULT["name"]))

	# 4) 3 号也留空 -> **不许再是 Anonymous**，要自动接一个 2
	_ck("建 3 号（留空）", PlayersData.create_slot(3, ""))
	var n3 := String(PlayersData.slot_info(3).get("name", ""))
	_ck("3 号没跟 2 号撞名（%s）" % n3,
			n3.to_lower() != String(PlayersData.DEFAULT["name"]).to_lower())

	# 5) 改名撞车 -> 拒绝，而且**名字一个字节都不能动**
	PlayersData.use_slot(3)
	var before := PlayersData.player_name()
	_ck("3 号改名叫 TOM 被拒", not PlayersData.set_player_name("TOM"))
	_eq("被拒之后名字没变", PlayersData.player_name(), before)

	# 6) 改成一个没人用的名字 -> 该成
	_ck("3 号改名叫 Kay", PlayersData.set_player_name("Kay"))
	_eq("改完的名字", PlayersData.player_name(), "Kay")

	# 7) 改成**自己现在的名字** -> 不该被自己挡下来
	_ck("3 号再叫一次 Kay（自己不挡自己）",
			PlayersData.set_player_name("Kay"))

	# 8) 查询函数本身
	_ck("name_taken('tom') 从 3 号看是 true", PlayersData.name_taken("tom"))
	_ck("name_taken('Kay') 从 3 号看是 false（那是自己）",
			not PlayersData.name_taken("Kay"))
	_ck("name_taken('Nobody') = false", not PlayersData.name_taken("Nobody"))

	print("[names] 三个位现在是：")
	for s: Dictionary in PlayersData.slot_list():
		print("   %s" % str(s.get("name", "")))
	print("[names] 结论：", "全部通过" if _bad == 0 else "%d 条不合格" % _bad)
	get_tree().quit(0 if _bad == 0 else 1)


func _ck(what: String, ok: bool) -> void:
	print("   %s %s" % ["[ok]" if ok else "[NG]", what])
	if not ok:
		_bad += 1


func _eq(what: String, got: Variant, want: Variant) -> void:
	var ok := String(got) == String(want)
	print("   %s %s：%s%s" % ["[ok]" if ok else "[NG]", what, str(got),
			"" if ok else "（应为 %s）" % str(want)])
	if not ok:
		_bad += 1
