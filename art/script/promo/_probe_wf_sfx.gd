extends Node

## 探针：3F 狼的维修室的 UI 音效 —— **照 2F 蛇那间维修室配**（用户令 2026-09-12「参考蛇的那个房间 给我狼修理室的音效」）—— headless
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_wf_sfx.tscn --headless --audio-driver Dummy
##
## 查什么（配法和理由在 `code/floor3/mon_pages.gd` 的 SFX 上面那段）：
##
##   同一套    这边四种声跟 2F 维修室用的是**同一个文件**（2F 换了素材、这边没跟上，这条会红）
##   页签      点页签 -> btn；点「进入」-> btn；小关里「返回」-> btn
##   每一下    数据收集 / 丢牌 / 牌放进分类框 / 挑词 / 放词 / 点对格子 / 停对数字 -> tap
##   点错      词链没接上 / 点错格子 / 停错数字 -> miss；**不是报错音**
##   做完      一段训练做完 -> ok
##   不乱响    空链格、手上没拿词，点了什么都没发生 -> 不响
##   机体      钻进狼 -> 响；断开 -> 响；本来就没在机体里再断一次 -> 不响
##
## 全部走**玩家那条路**：按钮发 `pressed` / 页签改 `button_pressed`，小关调它自己的处理函数。
##
## **怎么确认它真在测**：在 `mon_pages.beep()` 第一行加一句 `return`（= 什么声都没接），
## 页签 / 小关那 17 条全红，「同一套」「机体」那几条不受影响（2026-09-12 这么验过）。

const PAGES := preload("res://code/floor3/mon_pages.gd")
const FIX_PANEL := preload("res://code/floor2/fix_panel.gd")
const FIX_BASE := preload("res://code/floor2/fix_tasks/_base.gd")

var _ok := 0
var _bad := 0
var scr: Node


func _ready() -> void:
	_run()


func _check(what: String, ok: bool, note := "") -> void:
	if ok:
		_ok += 1
		print("  ok   %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])
	else:
		_bad += 1
		print("  BAD  %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])


## 做一件事，查响没响、响的是哪种
func _expect(what: String, want: String, act: Callable) -> void:
	var n0 := int(scr.get(&"_beeps"))
	act.call()
	var n1 := int(scr.get(&"_beeps"))
	var last := String(scr.get(&"_last_beep"))
	if want.is_empty():
		_check(what + " -> 不响", n1 == n0, "响了 %d 声" % (n1 - n0))
	else:
		_check(what + " -> " + want, n1 > n0 and last == want,
				"响了 %d 声，最后一声 %s" % [n1 - n0, last if n1 > n0 else "-"])


func _run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/niulai_probe/"):
		printerr("[wfsfx] 拒绝跑：走 run_isolated.py")
		get_tree().quit(2)
		return
	print("[wfsfx] ---- 跟 2F 维修室是同一套")
	_check("页签 / 进入 / 返回 = 2F 平板页签那一声", PAGES.S_BTN.resource_path == FIX_PANEL.S_BTN.resource_path,
			PAGES.S_BTN.resource_path)
	_check("做完 = 2F「确定」做完那一声", PAGES.S_OK.resource_path == FIX_PANEL.S_OK.resource_path,
			PAGES.S_OK.resource_path)
	_check("点错 = 2F「确定」没做完那一声", PAGES.S_MISS.resource_path == FIX_PANEL.S_NOT_DONE.resource_path,
			PAGES.S_MISS.resource_path)
	_check("每一下操作 = 2F 小关的通用操作音", PAGES.S_TAP.resource_path == FIX_BASE.S_TAP.resource_path,
			PAGES.S_TAP.resource_path)

	var room: Node = (load("res://floor_scene/f3/wolf_fix.tscn") as PackedScene).instantiate()
	add_child(room)
	for i in 4:
		await get_tree().process_frame
	scr = room.get_node_or_null(^"mon/panel/body/screen")
	_check("找到监控那块屏", scr != null and scr.has_method(&"beep"))
	if scr == null:
		_finish()
		return

	print("[wfsfx] ---- 页签 / 进入 / 返回")
	var t1 := scr.get_node(^"tabs/t1") as BaseButton
	_expect("点「训练任务」页签", "btn", func() -> void: t1.button_pressed = true)
	var enter0 := scr.get_node(^"page_train/rows/g0/btn") as BaseButton
	_expect("点第 1 段的「进入」", "btn", func() -> void: enter0.pressed.emit())

	print("[wfsfx] ---- 数据准备")
	var gd: Node = scr.get_node(^"game_data")
	_expect("点「数据收集」", "tap", func() -> void: (gd.get(&"btn_collect") as BaseButton).pressed.emit())
	var cards: Array = (gd.get(&"board") as Node).get_children().filter(
			func(c: Node) -> bool: return c.get(&"kind") != null)
	_check("撒出来了牌", cards.size() >= 3, "%d 张" % cards.size())
	if cards.size() >= 2:
		var c0: Node = cards[0]
		_expect("牌拖进它那一类的框", "tap", func() -> void: gd.call(&"accept", c0, String(c0.get(&"kind"))))
		var c1: Node = cards[1]
		_expect("点牌左上角的 ×", "tap", func() -> void: c1.call(&"discard"))
	var back0 := gd.get_node(^"back") as BaseButton
	_expect("小关里点「返回」", "btn", func() -> void: back0.pressed.emit())
	# 做完这一段：分类框全塞满再点完成（完成键是 finished 信号那条路）
	var cnt: Dictionary = gd.get(&"_count")
	for k in cnt.keys():
		cnt[k] = int(gd.get(&"NEED"))
	_expect("数据准备做完", "ok", func() -> void: gd.call(&"_finish"))

	print("[wfsfx] ---- 预训练（词链）")
	_expect("点第 2 段的「进入」", "btn", func() -> void: (scr.get_node(^"page_train/rows/g1/btn") as BaseButton).pressed.emit())
	var gp: Node = scr.get_node(^"game_pre")
	_expect("空链格、手上没拿词，点一下", "", func() -> void: gp.call(&"_put", 0))
	_expect("挑一个词", "tap", func() -> void: gp.call(&"_pick_tile", 0))
	_expect("把词放上链", "tap", func() -> void: gp.call(&"_put", 0))
	_expect("链没摆满就点「探测」", "miss", func() -> void: (gp.get(&"btn_probe") as BaseButton).pressed.emit())

	print("[wfsfx] ---- 监督微调（找不同）")
	scr.call(&"_on_game_done", 1)          # 解锁第 3 段（这一句本身也会响 ok，不单独算）
	_expect("点第 3 段的「进入」", "btn", func() -> void: (scr.get_node(^"page_train/rows/g2/btn") as BaseButton).pressed.emit())
	var gs: Node = scr.get_node(^"game_sft")
	var odd := int(gs.get(&"_odd"))
	# grid 底下是「色块、透明按钮」一对一对摆的（game_sft._build），点的是**按钮** ——
	# 按第 i 颗按钮发 pressed 就是玩家点第 i 块。第一版直接拿子节点下标去调 _hit，
	# 碰上按钮就类型不对报错，碰上色块又能过，同一份代码时红时绿
	var tiles: Array = (gs.get(&"grid") as Node).get_children().filter(
			func(c: Node) -> bool: return c is Button and not c.is_queued_for_deletion())
	var wrong := 0 if odd != 0 else 1
	if tiles.size() > maxi(odd, wrong):
		_expect("点错格子", "miss", func() -> void: (tiles[wrong] as Button).pressed.emit())
		_expect("点对格子", "tap", func() -> void: (tiles[odd] as Button).pressed.emit())
	else:
		_check("找不同那一关铺出了格子", false, "%d 颗按钮，异色是第 %d 块" % [tiles.size(), odd])

	print("[wfsfx] ---- 人类偏好对齐（转轮）")
	scr.call(&"_on_game_done", 2)
	_expect("点第 4 段的「进入」", "btn", func() -> void: (scr.get_node(^"page_train/rows/g3/btn") as BaseButton).pressed.emit())
	var gr: Node = scr.get_node(^"game_rlhf")
	gr.set(&"_target", (int(gr.call(&"digit")) + 5) % 10)
	_expect("停错数字", "miss", func() -> void: gr.call(&"stop"))
	gr.set(&"_target", int(gr.call(&"digit")))
	_expect("停对数字", "tap", func() -> void: gr.call(&"stop"))

	print("[wfsfx] ---- 钻进机体 / 断开")
	var v0 := int(room.get(&"_views"))
	room.call(&"_enter_wolf")
	_check("钻进狼的机体 -> 响", int(room.get(&"_views")) == v0 + 1)
	room.call(&"exit_wolf")
	_check("断开连接 -> 响", int(room.get(&"_views")) == v0 + 2)
	room.call(&"exit_wolf")
	_check("本来就不在机体里再断一次 -> 不响", int(room.get(&"_views")) == v0 + 2)

	room.queue_free()
	await get_tree().process_frame
	_finish()


func _finish() -> void:
	print("")
	if _bad == 0:
		print("通过 %d 项" % _ok)
		print("全部通过")
		get_tree().quit(0)
	else:
		printerr("通过 %d 项，**%d 项没过**" % [_ok, _bad])
		get_tree().quit(1)
