extends Node2D

## 探针：账号系统的端到端行为（建号 / 切号 / 删号 / 数据隔离）。
##
##     Godot --headless --path <项目> res://art/script/promo/_probe_account.tscn
##
## ## ⚠ 它会**真的写盘**，所以先把用户的存档搬开
##
## `PlayersData` 写的是 `user://`，那就是用户真实的存档目录
## （memory/probe-viewport-eats-clicks 那次就是没隔离，把赏金领掉了）。
## 这个探针开头把 `save*.json` / `account.cfg` / `os_*.png` 全部改名成
## `*.probebak`，跑完再改回来 —— **`_exit_tree` 里也还原一次**，
## 中途崩了或者超时也不会把用户的存档留在一边。
##
## **还原必须幂等**（`_restored` 那个标志）。不幂等的话第二次调用会把
## 第一次刚还原回来的真文件删掉 —— 2026-09-08 就是这么删掉用户存档的，
## 详见那个标志上面那段。
##
## 而且：**跑之前先在项目外面留一份拷贝**。搬开-还原这套只防"探针写脏"，
## 防不住"清理逻辑本身有 bug"。这个工程不是 git 仓库，删了没有回头路。

const FILES := ["save.json", "save_2.json", "save_3.json", "save_4.json", "save_5.json",
		"account.cfg",
		"os_face.png", "os_wall.png", "os_face_2.png", "os_wall_2.png",
		"os_face_3.png", "os_wall_3.png", "os_face_4.png", "os_wall_4.png",
		"os_face_5.png", "os_wall_5.png",
		# 2026-09-11 起每个存档正本旁边还有三个旁路文件（players_data.slot_files）。
		# **必须一起搬开** —— 不搬的话探针在 1 号位上写的东西会被拷成
		# 用户的 save.json.bak，哪天正本坏了，救回来的是探针造的那份。
		# 同一天存档位从 3 个加到 5 个（PlayersData.SLOTS），4、5 号也得在清单里。
		"save.json.tmp", "save.json.bak", "save.json.broken",
		"save_2.json.tmp", "save_2.json.bak", "save_2.json.broken",
		"save_3.json.tmp", "save_3.json.bak", "save_3.json.broken",
		"save_4.json.tmp", "save_4.json.bak", "save_4.json.broken",
		"save_5.json.tmp", "save_5.json.bak", "save_5.json.broken"]

var _moved: Array[String] = []
## 已经还原过了没有。**这个标志是拿用户的存档换来的（2026-09-08）**：
##
## 原来 `_run()` 末尾还原一次、`_exit_tree()` 又还原一次。第二次进 `_restore()`
## 时，删除那个循环把**刚刚还原回来的用户真文件**当成探针的残留删掉了，
## 而 `_moved` 已经被清空、没有 .probebak 可以再还原 —— 于是
## `save.json` / `os_face.png` / `os_wall.png` 三个文件当场消失。
## save.json 靠会话开头的备份找回来了，用户上传的那张头像没了。
##
## 教训不是"别调两次"，是**清理函数必须幂等**。
var _restored := false
var _ok := 0
var _bad := 0


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(30.0).timeout.connect(func() -> void:
			print("[probe] TIMEOUT")
			get_tree().quit(2))
		return
	_stash()
	_run()


func _exit_tree() -> void:
	if name == "runner":
		_restore()


# ---------------------------------------------------------------- 隔离
func _abs(f: String) -> String:
	return ProjectSettings.globalize_path("user://" + f)


func _stash() -> void:
	for f: String in FILES:
		var p := _abs(f)
		if FileAccess.file_exists("user://" + f):
			DirAccess.rename_absolute(p, p + ".probebak")
			_moved.append(f)
	print("[probe] 搬开 %d 个文件：%s" % [_moved.size(), ", ".join(_moved)])


## **幂等**：调多少次都只真正做一次。理由见 `_restored` 那段。
func _restore() -> void:
	if _restored:
		return
	_restored = true
	# 先把探针自己造出来的文件删干净，再把用户的搬回来
	for f: String in FILES:
		if FileAccess.file_exists("user://" + f):
			DirAccess.remove_absolute(_abs(f))
	for f: String in _moved:
		var p := _abs(f)
		if FileAccess.file_exists("user://" + f + ".probebak"):
			DirAccess.rename_absolute(p + ".probebak", p)
	print("[probe] 已还原 %d 个文件" % _moved.size())
	_moved.clear()
	# **内存也要跟着回来。** 文件还原了、内存里还留着探针那份数据的话，
	# 退出过程中任何一次 save_data() 都会把真存档再盖一遍。
	# 2026-09-09 二分出来的：这个探针跑一遍，玩家 1 号位的 rank / mail /
	# endings 就被写成了探针造的样子（靠项目外的备份找回来的）。
	#
	# **`slot` 也要归位** —— 探针中途 use_slot 到别的号上去过，
	# 不归位的话这一句读回来的是别人的存档。
	PlayersData.slot = PlayersData._read_current_slot()
	PlayersData.load_data()


## 把 user:// 下跟存档有关的文件列出来。跑完只该剩用户自己那几个。
func _list_dir() -> void:
	var d := DirAccess.open("user://")
	if d == null:
		return
	var left: Array[String] = []
	for f in d.get_files():
		if f.begins_with("save") or f.begins_with("account") 				or f.begins_with("os_"):
			left.append(f)
	left.sort()
	print("[probe] user:// 剩下：%s" % ", ".join(left))


# ---------------------------------------------------------------- 断言
func _eq(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		_ok += 1
		print("  ok   %-42s = %s" % [what, got])
	else:
		_bad += 1
		print("  FAIL %-42s = %s（应该是 %s）" % [what, got, want])


# ---------------------------------------------------------------- 正事
func _run() -> void:
	var P := PlayersData
	# 从一个干净的世界开始（文件都搬走了），但 autoload 早就 _ready 过了，
	# 所以手动回到初始状态。
	P.slot = 1
	P.data = P.DEFAULT.duplicate(true)

	print("[probe] --- 全新装机 ---")
	_eq("三个位都是空的", [P.slot_exists(1), P.slot_exists(2),
			P.slot_exists(3)], [false, false, false])

	print("[probe] --- 在 2 号位建号（1 号位不该被顺手创建）---")
	_eq("create_slot(2)", P.create_slot(2, "BOSS"), true)
	_eq("当前是 2 号", P.slot, 2)
	_eq("名字", P.player_name(), "BOSS")
	# 这一条是这个探针的**主要目的**：`create_slot` 里那句"先把当前号落盘"
	# 曾经会在全新装机时凭空造出一个 1 号存档（见 players_data._save_if_real）
	_eq("1 号位仍然是空的", P.slot_exists(1), false)
	_eq("2 号位的文件在", P.slot_exists(2), true)

	print("[probe] --- 两个号的数据互不串 ---")
	P.set_v("money", 777)
	P.set_v("night", 4)
	P.save_data()
	_eq("create_slot(1)", P.create_slot(1, "INTERN"), true)
	_eq("当前是 1 号", P.slot, 1)
	_eq("1 号的钱是默认值", P.money(), 0)
	_eq("1 号的夜数是默认值", int(P.get_v("night")), 1)
	P.set_v("money", 12)
	P.save_data()
	_eq("切回 2 号", P.use_slot(2), true)
	_eq("2 号的钱还在", P.money(), 777)
	_eq("2 号的夜数还在", int(P.get_v("night")), 4)
	_eq("切回 1 号", P.use_slot(1), true)
	_eq("1 号的钱还在", P.money(), 12)

	print("[probe] --- 摘要（账号页那三张卡读的就是它）---")
	var i2: Dictionary = P.slot_info(2)
	_eq("2 号摘要 name", String(i2["name"]), "BOSS")
	_eq("2 号摘要 money", int(i2["money"]), 777)
	_eq("2 号摘要 night", int(i2["night"]), 4)
	_eq("2 号不是当前号", bool(i2["current"]), false)
	_eq("空位摘要 exists", bool(P.slot_info(3)["exists"]), false)

	print("[probe] --- 已占用的位不许覆盖 ---")
	_eq("create_slot(2) 再来一次", P.create_slot(2, "X"), false)
	_eq("2 号名字没被改", String(P.slot_info(2)["name"]), "BOSS")

	print("[probe] --- 记忆消除器：清零，不是删号 ---")
	P.use_slot(2)
	P.set_v("money", 999)
	P.set_v("night", 5)
	P.save_data()
	P.reset()
	_eq("清零后这个位还在", P.slot_exists(2), true)
	_eq("钱归零了", P.money(), 0)
	_eq("夜数归零了", int(P.get_v("night")), 1)
	_eq("名字保留（是身份不是进度）", P.player_name(), "BOSS")
	_eq("别的号没被动", int(P.slot_info(1)["money"]), 12)

	print("[probe] --- 删号 ---")
	_eq("delete_slot(2)", P.delete_slot(2), true)
	_eq("2 号位空了", P.slot_exists(2), false)
	_eq("1 号位没受影响", P.slot_exists(1), true)
	_eq("1 号的钱没受影响", int(P.slot_info(1)["money"]), 12)
	_eq("删不存在的位", P.delete_slot(3), false)

	print("[probe] --- 删掉的是当前号 ---")
	P.use_slot(1)
	_eq("delete_slot(1)", P.delete_slot(1), true)
	# 删完内存里必须是干净的，不然下一次任何 save_data() 都会把它写回来
	_eq("内存已归零", P.money(), 0)
	P.save_data()
	_eq("而且写回去的是干净的", int(P.slot_info(1)["money"]), 0)

	print("[probe] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	_restore()
	# **还原完把目录列一遍**。2026-09-08 有一次探针把 `save_2.json` 落在了
	# 用户目录里没清掉，而当时只对了 `save.json` 的 md5 —— 多出来的那个号
	# 会在账号页上凭空冒出来。清理干不干净必须**看**，不能假设。
	_list_dir()
	get_tree().quit(0 if _bad == 0 else 1)
