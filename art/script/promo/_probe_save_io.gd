extends Node2D

## 存档读写体检（2026-09-11 用户令「检测存档数据储存 看看有没有异常」）。
##
## 两段：
##
##   A. 写盘 / 读档 / 兜底（.tmp 换名、.bak、.broken）—— 全在 9 号位
##      （`user://save_9.json`，游戏里不存在的位），任何时候跑都碰不到
##      玩家那三个号。
##   B. 账号页那一层（建号 / 删号 / reset / 坏档那张卡）—— 必须用真的
##      1..3 号位，所以**只在单独的 user 目录里跑**（路径里有 `/niulai_probe/`），
##      检测不到就整段跳过 —— **绝不在玩家的真目录里动 1..3 号位**
##      （这个工程的探针删过、盖过两次用户存档，见 memory/probe-deleted-user-save）。
##
## 跑法：
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_save_io.tscn --headless --audio-driver Dummy
##
## **2026-09-11 之前是往项目根临时放一个 override.cfg**（把 user:// 指到
## `%APPDATA%/niulai_probe_sandbox/`，跑完删掉）。不能再这么做：它在的那几分钟里
## 用户在编辑器里按 F5，看到的是沙箱里的空存档 —— 用户令「永远永远不要动数据位置」。
## run_isolated.py 只给这一个 Godot 子进程换 APPDATA 环境变量，工程里一个文件都不放。
##
## 不带 --headless 跑会顺手截账号页（坏档那张卡、删完之后），中英各一张，
## 落在那个单独目录的 user://saveio/。
##
## 判「过没过」要两层：最后那行「N 通过 / 0 失败」+ stderr 里没有 SCRIPT ERROR。
## A7 / A8 故意把文件堵死，那两格会有预期内的 push_warning（「存档写不进去」
## 「换名、直写都失败」），不算错。

const SCRATCH := 9
## 单独 user 目录的记号：run_isolated.py 把 APPDATA 换成 %APPDATA%/niulai_probe，
## user 目录的路径里就有这一段（niulai_probe_sandbox 那种旧沙箱不会误中）
const SANDBOX := "/niulai_probe/"
const ACCOUNTS := preload("res://code/gate_accounts.gd")
const SHOT_DIR := "user://saveio"

var _ok := 0
var _bad := 0


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func() -> void:
		print("[save] TIMEOUT")
		get_tree().quit(2))
	await get_tree().process_frame
	print("[save] user:// = %s" % OS.get_user_data_dir())
	_part_a()
	_wipe(SCRATCH)
	if OS.get_user_data_dir().replace("\\", "/").contains(SANDBOX):
		await _part_b()
	else:
		print("[save] 不在沙箱里 —— B 段（真 1..3 号位）跳过")
	# **内存归位**（_probe_account 的教训：文件对了、内存还是探针那份的话，
	# 退出途中任何一次 save_data() 都会写回去）。
	PlayersData.slot = PlayersData._read_current_slot()
	PlayersData.load_data()
	print("[save] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)


# ---------------------------------------------------------------- 小工具
func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p)


func _put(p: String, txt: String) -> void:
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(txt)
	f.close()


func _txt(p: String) -> String:
	return FileAccess.get_file_as_string(p) if FileAccess.file_exists(p) else ""


func _has(p: String) -> bool:
	return FileAccess.file_exists(p)


func _rm(p: String) -> void:
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(_abs(p))


## 幂等；正本 + 三个旁路一起删。
func _wipe(n: int) -> void:
	for p: String in PlayersData.slot_files(n):
		_rm(p)


## 某个文件里存的钱。读不出来 = -1。
func _money_in(p: String) -> int:
	var d: Variant = PlayersData._read_dict(p)
	return -1 if d == null else int((d as Dictionary).get("money", -1))


## 第 n 号位还剩哪几个文件（文件名）。
func _left(n: int) -> Array:
	var out := []
	for p: String in PlayersData.slot_files(n):
		if _has(p):
			out.append(p.get_file())
	return out


func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-44s %s" % [what, extra])
	else:
		_bad += 1
		print("  FAIL %-44s %s" % [what, extra])


# ================================================================ A
func _part_a() -> void:
	print("[save] --- A. 写盘 / 读档 / 兜底（%d 号位）---" % SCRATCH)
	var P := PlayersData
	_wipe(SCRATCH)
	P.slot = SCRATCH
	var main := P.slot_path(SCRATCH)
	var tmp := main + P.TMP_EXT
	var bak := main + P.BAK_EXT
	var broken := main + P.BROKEN_EXT

	# A1 首次写盘
	P.data = P.DEFAULT.duplicate(true)
	P.save_data()
	_check("A1 首次写盘：正本在", _has(main))
	_check("A1 不留 .tmp", not _has(tmp))
	_check("A1 没有旧正本就不出 .bak", not _has(bak))

	# A2 第二次写盘：旧正本原样拷成 .bak
	var first := _txt(main)
	P.data["money"] = 123
	P.data["name"] = "测试员 Tom"
	P.data["endings"] = ["boss"]
	P.save_data()
	_check("A2 .bak = 上一份正本（逐字）", _txt(bak) == first)
	_check("A2 正本是新的", _money_in(main) == 123)
	_check("A2 仍然不留 .tmp", not _has(tmp))

	# A3 读回
	P.data = {}
	P.load_data()
	_check("A3 读回：钱", P.money() == 123, str(P.money()))
	_check("A3 读回：中文名", P.player_name() == "测试员 Tom", P.player_name())
	_check("A3 读回：结局", P.has_ending("boss"))
	_check("A3 读回：DEFAULT 里的新键补齐",
			P.data.has("jailed") and P.data.has("doc_del") and P.data.has("exam_passed"))

	# A4 正本被截成半截（老写法写到一半崩 / 外部损坏）-> 从 .bak 救
	P.data["money"] = 456
	P.save_data()                       # 正本 456，.bak 123
	var full := _txt(main)
	_put(main, full.substr(0, full.length() / 2))
	P.load_data()
	_check("A4 半截正本 -> 从 .bak 救回上一份", P.money() == 123, str(P.money()))
	_check("A4 救回后正本当场写好", _money_in(main) == 123)
	_check("A4 .bak 没被坏正本顶掉", _money_in(bak) == 123)
	_check("A4 救回来了就不出 .broken", not _has(broken))

	# A5 写盘停在换名那一瞬：正本不在、.tmp 完整
	P.data["money"] = 789
	_put(tmp, JSON.stringify(P.data, "\t"))
	_rm(main)
	_check("A5 正本不在、.tmp 在 -> 位不算空", P.slot_exists(SCRATCH))
	P.load_data()
	_check("A5 从 .tmp 救回", P.money() == 789, str(P.money()))
	_check("A5 正本补回来了", _money_in(main) == 789)
	_check("A5 .tmp 用掉了", not _has(tmp))

	# A6 写 .tmp 写到一半崩了：正本完好，.tmp 是半截
	_put(tmp, "{\n\t\"money\": 99")
	P.load_data()
	_check("A6 半截 .tmp 不理，读正本", P.money() == 789, str(P.money()))
	P.save_data()
	_check("A6 下一次写盘把半截 .tmp 用掉", not _has(tmp))
	_check("A6 正本照旧", _money_in(main) == 789)

	# A7 .tmp 写不进去（拿一个同名目录堵住）-> 正本一个字节不动
	var before := _txt(main)
	DirAccess.make_dir_absolute(_abs(tmp))
	P.data["money"] = 1
	P.save_data()                       # 预期内的 push_warning
	_check("A7 .tmp 写不进去 -> 正本一个字节不动", _txt(main) == before)
	DirAccess.remove_absolute(_abs(tmp))

	# A8 换名、直写都失败（正本被同名目录堵住）-> .tmp 留着当唯一拷贝
	_rm(main)
	DirAccess.make_dir_absolute(_abs(main))
	P.data["money"] = 321
	P.save_data()                       # 预期内的 push_warning
	_check("A8 两条路都失败 -> .tmp 留着且完整", _money_in(tmp) == 321)
	DirAccess.remove_absolute(_abs(main))
	P.load_data()
	_check("A8 堵的东西拿掉之后从 .tmp 救回", P.money() == 321, str(P.money()))
	_check("A8 正本补回来了", _money_in(main) == 321)

	# A9 全坏：正本、.bak 都读不出来 -> 默认值 + 坏正本原样留底
	_put(main, "garbage{")
	_put(bak, "also bad")
	_rm(tmp)
	P.load_data()
	_check("A9 全坏 -> 退回默认值",
			P.money() == 0 and P.player_name() == "Anonymous", P.player_name())
	_check("A9 坏正本原样留底 .broken", _txt(broken) == "garbage{")
	var info: Dictionary = P.slot_info(SCRATCH)
	_check("A9 slot_info：exists=true（不是空位）", bool(info["exists"]))
	_check("A9 slot_info：broken=true", bool(info.get("broken", false)))
	_put(main, "garbage 2")
	P.load_data()
	_check("A9 再坏一次不叠 —— .broken 还是第一份", _txt(broken) == "garbage{")

	# A10 玩家自己删掉正本想重开：.bak 在也不复活
	_wipe(SCRATCH)
	P.data = P.DEFAULT.duplicate(true)
	P.data["money"] = 5
	P.save_data()
	P.save_data()
	_check("A10 前提：.bak 在", _has(bak))
	_rm(main)
	_check("A10 正本删了 -> 位算空", not P.slot_exists(SCRATCH))
	P.load_data()
	_check("A10 不从 .bak 复活", P.money() == 0, str(P.money()))

	# A11 数字类型：JSON 读回来全是 float，入口函数要给 int
	P.data["money"] = 7
	P.data["rank"] = 3
	P.save_data()
	P.load_data()
	_check("A11 读回的数是 float（JSON 本性）", typeof(P.data["money"]) == TYPE_FLOAT)
	_check("A11 money() / rank() 给回 int",
			typeof(P.money()) == TYPE_INT and P.rank() == P.Rank.BOSS)


# ================================================================ B（只在沙箱）
func _part_b() -> void:
	print("[save] --- B. 账号页那一层（沙箱）---")
	var P := PlayersData
	for n in range(1, P.SLOTS + 1):
		_wipe(n)
	_rm(P.account_cfg())
	P.slot = 1
	P.data = P.DEFAULT.duplicate(true)

	# B1 建号 / 写盘 / 删号：旁路文件同生同死
	_check("B1 create_slot(1)", P.create_slot(1, "A"))
	P.set_v("money", 10)
	_check("B1 1 号写过两次 -> 有 .bak", _has(P.slot_path(1) + P.BAK_EXT))
	_check("B1 create_slot(2)", P.create_slot(2, "B"))
	P.set_v("money", 20)
	_put(P.slot_path(2) + P.BROKEN_EXT, "x")      # 装作以前坏过一次
	_check("B1 delete_slot(2)", P.delete_slot(2))
	_check("B1 删号连 .tmp/.bak/.broken 一起删", _left(2).is_empty(), str(_left(2)))

	# B2 reset()：清零之后 .bak 里不许还藏着上一条命
	P.use_slot(1)
	P.set_v("money", 999)
	P.reset()
	_check("B2 reset 后正本归零", _money_in(P.slot_path(1)) == 0)
	_check("B2 reset 后 .bak 里也没有 999",
			_money_in(P.slot_path(1) + P.BAK_EXT) != 999,
			str(_money_in(P.slot_path(1) + P.BAK_EXT)))
	_check("B2 reset 保留名字", P.player_name() == "A", P.player_name())

	# B3 坏档：3 号位正本和 .bak 都读不出来
	_put(P.slot_path(3), "{ this is not json")
	_put(P.slot_path(3) + P.BAK_EXT, "nor this")
	var info: Dictionary = P.slot_info(3)
	_check("B3 坏档 slot_info：exists", bool(info["exists"]))
	_check("B3 坏档 slot_info：broken", bool(info["broken"]))
	_check("B3 坏档不占 Anonymous 这个名字", not P.name_taken("Anonymous", 2))
	_check("B3 坏档位上 create_slot 仍然拒（不许盖）", not P.create_slot(3, "C"))
	_check("B3 拒完坏档原样", _txt(P.slot_path(3)) == "{ this is not json")

	# B4 账号页：坏档那张卡只给「删除」
	var acc: CanvasLayer = ACCOUNTS.new()
	add_child(acc)
	await get_tree().create_timer(0.5).timeout
	var c3 := _card(acc, 3)
	_check("B4 坏档卡：有删除", "del" in _roles(c3), str(_roles(c3)))
	_check("B4 坏档卡：没有新建 / 继续",
			not ("new" in _roles(c3)) and not ("play" in _roles(c3)), str(_roles(c3)))
	_check("B4 坏档卡：名字行写着「存档损坏」", _name_text(c3) == tr("ACC_BROKEN"),
			_name_text(c3))
	_check("B4 坏档卡：整张不可点", not _clickable(c3))
	_check("B4 好档卡（1 号）照常有继续 + 可点",
			"play" in _roles(_card(acc, 1)) and _clickable(_card(acc, 1)))
	await _shots(acc, "broken")

	# B5 真的点删除 -> 确认框里点确认
	acc._ask_del(3)
	await get_tree().process_frame
	var okb := _modal_ok(acc)
	_check("B5 删除确认框弹出来了", okb != null)
	_check("B5 确认框里印的是「存档损坏」而不是默认名",
			_modal_has_text(acc, tr("ACC_BROKEN")))
	if okb != null:
		okb.pressed.emit()
	for i in 3:
		await get_tree().process_frame
	_check("B5 删完 3 号位一个文件都不剩", _left(3).is_empty(), str(_left(3)))
	_check("B5 那张卡变回空位（有新建）", "new" in _roles(_card(acc, 3)))
	await _shots(acc, "after_del")
	acc.queue_free()
	await get_tree().process_frame


func _card(acc: Node, n: int) -> Control:
	for c: Control in acc._cards:
		if int(c.get_meta(&"slot")) == n:
			return c
	return null


func _roles(card: Control) -> Array:
	var out := []
	for c in card.get_children():
		var r := String(c.get_meta(&"role", ""))
		if r != "":
			out.append(r)
	return out


func _name_text(card: Control) -> String:
	for c in card.get_children():
		if String(c.get_meta(&"role", "")) == "name" and c is Label:
			return (c as Label).text
	return ""


## 整张卡的底（meta fill 那颗 Button）接没接点击。
func _clickable(card: Control) -> bool:
	for c in card.get_children():
		if c is Button and c.has_meta(&"fill"):
			return not (c as Button).pressed.get_connections().is_empty()
	return false


func _modal_ok(acc: Node) -> Button:
	if acc._modal == null:
		return null
	for b in acc._modal.find_children("*", "Button", true, false):
		if String(b.get_meta(&"role", "")) == "ok":
			return b
	return null


func _modal_has_text(acc: Node, s: String) -> bool:
	if acc._modal == null:
		return false
	for l in acc._modal.find_children("*", "Label", true, false):
		if (l as Label).text.contains(s):
			return true
	return false


## 不带 --headless 跑时截账号页，中英各一张。headless 是空渲染器，跳过。
func _shots(acc: Node, tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(_abs(SHOT_DIR))
	var keep := TranslationServer.get_locale()
	for loc: String in ["zh_CN", "en"]:
		I18n._set_locale_internal(loc, false)
		acc.refresh()
		await get_tree().create_timer(0.3).timeout
		await RenderingServer.frame_post_draw
		var p := "%s/acc_%s_%s.png" % [SHOT_DIR, tag, loc]
		get_viewport().get_texture().get_image().save_png(p)
		print("[save] 截图 %s" % _abs(p))
	I18n._set_locale_internal(keep, false)
	acc.refresh()
