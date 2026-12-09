extends SceneTree

## 撤回 / 恢复（`code/engine/eng_undo.gd`）的无人值守检查 —— headless，不开窗口、不碰任何项目：
##
##     Godot --headless --path . -s art/script/promo/_probe_engine_undo.gd
##
## 退出码 0 = 全过。这里查的是**一步有多大**和**两个栈怎么走**；界面那一半
## （Ctrl+Z 真的撤回、跳回做那一步的那一页、编号只往上走、框选一起挪之后一次撤回）
## 在 engine_interact.tscn 里用合成按键跑。

var U  # 不标类型：标成 GDScript 的话 U.snap() 这种静态函数过不了静态检查
var _bad := 0


func _ok(cond: bool, msg: String) -> void:
	if cond:
		print("[undo] PASS  ", msg)
	else:
		_bad += 1
		printerr("[undo] FAIL  ", msg)


func _init() -> void:
	U = load("res://code/engine/eng_undo.gd")
	if U == null or not U.can_instantiate():
		printerr("[undo] eng_undo.gd 载不进来（有解析错误）")
		quit(1)
		return
	var quiet := float(U.get_script_constant_map()["QUIET"])
	var limit := int(U.get_script_constant_map()["LIMIT"])
	var u: Variant = U.new()
	var p := {"name": "a", "rooms": {"r1": {"pos": {"x": 0, "y": 0}}}, "counters": {"room": 1},
		"modified": "t0"}
	u.reset(p)

	# ---- 1. 拖动：按着鼠标期间改了好几次，松手收成一步
	for i in 5:
		p["rooms"]["r1"]["pos"]["x"] = i + 1
		p["modified"] = "t%d" % i
		u.changed("rooms")
		u.tick(p, 0.1, true)
	_ok(u.undo_stack.size() == 0, "按着鼠标的时候不收")
	u.tick(p, 0.016, false)
	_ok(u.undo_stack.size() == 1, "松手收成一步（中间改了 5 次也只算一步）")
	_ok(String(u.undo_stack[0]["page"]) == "rooms", "这一步记着是在 rooms 页做的")
	_ok(int(u.undo_stack[0]["state"]["rooms"]["r1"]["pos"]["x"]) == 0, "存的是拖之前的样子（x = 0）")

	# ---- 2. 点一下没改：不进栈（时间戳变了也不算）
	p["modified"] = "t9"
	u.changed("rooms")
	u.tick(p, 0.016, true)
	u.tick(p, 0.016, false)
	_ok(u.undo_stack.size() == 1, "只动了时间戳（点了一下没挪）不算一步")

	# ---- 3. 打字：不按鼠标，停够 QUIET 秒才收；连着打的算一步
	p["name"] = "ab"
	u.changed("settings")
	u.tick(p, quiet * 0.4, false)
	p["name"] = "abc"
	u.changed("settings")
	u.tick(p, quiet * 0.4, false)
	_ok(u.undo_stack.size() == 1, "连着打字、还没停够：不收")
	u.tick(p, quiet + 0.01, false)
	_ok(u.undo_stack.size() == 2, "停够 QUIET 秒：收成一步")

	# ---- 4. 撤回 / 恢复（engine.gd 会把项目换成那一格的 state 再 rebase，这里照做）
	var e: Dictionary = u.undo(p)
	_ok(not e.is_empty() and String(e["state"]["name"]) == "a", "撤回一步 = 回到打字之前（name = a）")
	_ok(not e.is_empty() and String(e["page"]) == "settings", "撤回那一格记着 settings 页（要跳回去）")
	p = (e["state"] as Dictionary).duplicate(true)
	u.rebase(p)
	var r: Dictionary = u.redo(p)
	_ok(not r.is_empty() and String(r["state"]["name"]) == "abc", "恢复 = 又回到 abc")
	p = (r["state"] as Dictionary).duplicate(true)
	u.rebase(p)
	_ok(u.redo_stack.is_empty() and u.undo_stack.size() == 2, "恢复完：恢复栈空了、撤回栈还是两步")
	e = u.undo(p)
	p = (e["state"] as Dictionary).duplicate(true)
	u.rebase(p)
	p["name"] = "zzz"
	u.changed("settings")
	_ok(u.redo_stack.is_empty(), "撤回之后又改了别的：恢复栈清空（接不上了）")
	# 手上还有一步没收（刚改完就按 Ctrl+Z）：先收再撤，撤掉的正是刚改的那一下
	e = u.undo(p)
	_ok(not e.is_empty() and String(e["state"]["name"]) == "a", "没收的那一步也能马上撤（zzz -> a）")
	p = (e["state"] as Dictionary).duplicate(true)
	u.rebase(p)
	var n_left: int = u.undo_stack.size()
	for i in n_left:
		e = u.undo(p)
		p = (e["state"] as Dictionary).duplicate(true)
		u.rebase(p)
	_ok(u.undo(p).is_empty(), "撤到头了：返回空（engine.gd 就提示「没有可以撤回的了」）")
	_ok(int(p["rooms"]["r1"]["pos"]["x"]) == 0, "撤到头 = 最开始的样子")

	# ---- 5. hush：切页 / 撤回之后页面顺手补的字段不算一步
	u.reset(p)
	u.hush += 1
	p["name"] = "auto"
	u.changed("toys")
	u.hush -= 1
	u.tick(p, 1.0, false)
	_ok(u.undo_stack.is_empty() and not u.open, "hush 期间的改动不算一步")

	# ---- 6. 最多存 LIMIT 步，最老的先扔
	u.reset(p)
	for i in limit + 10:
		p["name"] = "n%d" % i
		u.changed("logo")
		u.close(p)
	_ok(u.undo_stack.size() == limit, "最多存 LIMIT 步（%d）" % limit)
	_ok(String(u.undo_stack[0]["state"]["name"]) == "n9", "扔掉的是最老的那几步")

	# ---- 7. same()：不看时间戳，但深处的改动看得出来
	var a := {"x": {"y": [1, 2, {"z": "q"}]}, "modified": "1"}
	var b: Dictionary = U.snap(a)
	_ok(not b.has("modified"), "快照里不存时间戳")
	a["modified"] = "2"
	_ok(U.same(a, b), "只差时间戳 = 一样")
	a["x"]["y"][2]["z"] = "w"
	_ok(not U.same(a, b), "三层深处改了一个字 = 不一样")
	a["x"]["y"][2]["z"] = "q"
	a["extra"] = 1
	_ok(not U.same(a, b), "多了一个键 = 不一样")

	print("[undo] 不合格 %d 条" % _bad)
	quit(1 if _bad > 0 else 0)
