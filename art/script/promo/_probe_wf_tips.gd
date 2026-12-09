extends Node

## 探针：狼的维修室那层**点击提示**（`code/floor3/wf_tips.gd`）—— headless
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_wf_tips.tscn --headless --audio-driver Dummy
##
## 用户令 2026-09-12：「3楼狼的维修室内添加点击进入」「3 楼狼的维修室全部按钮都添加点击提示」
##
## 查什么：
##   接上了   屋里每颗 BaseButton 都接了提示（底边那两条**扫过**就翻的横条除外）
##   说什么   狼 -> 点击：进入机体（监控举着时改成「先把监控放下才进得去」）；页签 -> 点击：翻到这一页；
##            机体里那颗 -> 点击：断开连接；其余有字的键 -> 「点击：<键上的字>」
##   摆哪儿   提示牌夹在屏幕里、压在监控和机体那两层上面（layer 12）

const TIPS := preload("res://code/floor3/wf_tips.gd")
var _ok := 0
var _bad := 0


func _ready() -> void:
	_run()


func _check(what: String, ok: bool, note := "") -> void:
	if ok:
		_ok += 1
		print("  ok   %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])
	else:
		_bad += 1
		print("  BAD  %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])


func _all_btns(n: Node, out: Array) -> void:
	if n is BaseButton:
		out.append(n)
	for c in n.get_children():
		_all_btns(c, out)


func _run() -> void:
	I18n.call("_set_locale_internal", "zh_CN", false)
	var room: Node = (load("res://floor_scene/f3/wolf_fix.tscn") as PackedScene).instantiate()
	add_child(room)
	await get_tree().process_frame
	var tips: CanvasLayer = room.get_node_or_null(^"tips")
	_check("屋里有那层点击提示、压在监控和机体上面", tips != null and tips.layer == 12,
			"layer %d" % (tips.layer if tips else -1))
	var btns: Array = []
	_all_btns(room, btns)
	var missed := []
	for b: BaseButton in btns:
		var skip: bool = TIPS.SKIP.has(String(b.name))
		var wired := b.mouse_entered.get_connections().size() > 0
		if skip:
			continue
		if not wired:
			missed.append(String(b.name))
	_check("屋里 %d 颗键（除两条悬停横条）全接上了提示" % (btns.size() - TIPS.SKIP.size()), missed.is_empty(), str(missed))

	var panel: PanelContainer = tips.get_node_or_null(^"tip")
	var lbl: Label = panel.get_node_or_null(^"text") if panel else null
	_check("提示牌一开始不露", panel != null and not panel.visible)
	# 狼：点击进入机体
	var hit: BaseButton = room.get_node_or_null(^"wolf/hit")
	tips.call("_on_enter", hit)
	await get_tree().process_frame
	_check("扫到狼：点击：进入机体", panel.visible and lbl.text == tr("WF_TIP_WOLF"), lbl.text)
	var vp := Vector2(get_viewport().get_visible_rect().size)
	var r := Rect2(panel.position, panel.size)
	_check("提示牌夹在屏幕里", r.position.x >= 0.0 and r.position.y >= 0.0
			and r.end.x <= vp.x + 1.0 and r.end.y <= vp.y + 1.0, str(r))
	# 监控举起来：这时候点狼没用，提示要直说
	var mon: Node = room.get_node_or_null(^"mon")
	mon.call("_on_hover", true)
	await get_tree().create_timer(0.6).timeout
	await get_tree().process_frame
	_check("监控举着的时候扫狼：先把监控放下才进得去",
			bool(room.call("mon_busy")) and lbl.text == tr("WF_TIP_WOLF_BUSY"), lbl.text)
	tips.call("_on_exit", hit)
	await get_tree().process_frame
	_check("鼠标移开就收", not panel.visible)
	# 页签（监控举着的时候才看得见）
	var t0: BaseButton = room.get_node_or_null(^"mon/panel/body/screen/tabs/t0")
	tips.call("_on_enter", t0)
	await get_tree().process_frame
	_check("扫到监控页签：点击：翻到这一页", lbl.text == tr("WF_TIP_TAB"), lbl.text)
	# 兜底：表里没写的键用**键自己的字**。
	# 屋里那几颗带字的键（训练任务那几行 / 小游戏里的返回、完成）要有任务数据才露面，
	# 空存档下这一屏只看得见狼、三个页签和那条横条 —— 所以这儿现造一颗来问 `_text_for`
	var tmp := Button.new()
	tmp.name = "probe_btn"
	tmp.text = "测试"
	room.add_child(tmp)
	_check("表里没写的键：用键自己的字（点击：测试）",
			String(tips.call("_text_for", tmp)) == tr("WF_TIP_FMT") % "测试", String(tips.call("_text_for", tmp)))
	var tmp2 := Button.new()
	tmp2.name = "probe_btn_blank"
	room.add_child(tmp2)
	_check("键上没字就只写「点击」", String(tips.call("_text_for", tmp2)) == tr("WF_TIP_CLICK"),
			String(tips.call("_text_for", tmp2)))
	tmp.queue_free()
	tmp2.queue_free()
	# 放下监控 -> 狼那句回到"进入机体"
	mon.call("_on_hover", false)
	await get_tree().create_timer(0.6).timeout
	tips.call("_on_enter", hit)
	await get_tree().process_frame
	_check("放下监控之后扫狼：又变回 点击：进入机体",
			not bool(room.call("mon_busy")) and lbl.text == tr("WF_TIP_WOLF"), lbl.text)
	# 钻进机体：那颗断开连接的键这会儿才看得见
	room.call("_enter_wolf")
	await get_tree().create_timer(0.4).timeout
	var ex: BaseButton = room.get_node_or_null(^"pov/ui/exit")
	_check("钻进机体了", bool(room.call("in_wolf")) and ex != null and ex.is_visible_in_tree())
	tips.call("_on_enter", ex)
	await get_tree().process_frame
	_check("扫到机体里那颗：点击：断开连接", lbl.text == tr("WF_TIP_EXIT"), lbl.text)
	room.call("exit_wolf")
	await get_tree().process_frame
	# 换英文
	I18n.call("_set_locale_internal", "en", false)
	tips.call("_on_enter", hit)
	await get_tree().process_frame
	_check("换英文跟着换", lbl.text == tr("WF_TIP_WOLF") and lbl.text.contains("CLICK"), lbl.text)
	I18n.call("_set_locale_internal", "zh_CN", false)
	room.queue_free()
	await get_tree().process_frame
	print("[wftips] ==== %d ok / %d bad" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)
