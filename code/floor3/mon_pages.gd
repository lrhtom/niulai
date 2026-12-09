extends Control

## 挂在 wolf_fix.tscn 的 `mon/panel/body/screen` 上 —— **监控屏上那三页**
## （用户令 2026-09-03）
##
##   任务描述  今晚要干什么 + 机体那几行读数
##   训练任务  四段训练的入口和完成标记；进去之后这一页换成对应的小游戏
##   下班      四段全做完才点得动；点了 -> 兼职胜利页 -> 回 3F，奖金 150-250
##
## ## 三页的分工
##
## 屏上原来那四行读数（感染 / 抽搐 / 权重 / 链路）挪到了**任务描述**页 ——
## 那一页本来就是"现在什么情况、要你干什么"，读数放这儿比单开一页合适。
##
## ## 进度存在这儿，不进存档
##
## 四段的完成状态是**这一班的**：死了重来就得重做。存进 save.json 的话，
## 跳杀就没有代价了（反正训练进度还在）。发工资那一下才写盘，跟 days_off 一样。
##
## ## 四段是**按顺序解锁**的（用户令 2026-09-03）
##
## 「任务没做完，上一步不可以做下一步。」所以第 i 段要等第 i-1 段完成才点得动，
## 没解锁的那几行标「未解锁」、按钮变灰。
##
## **判定写在 `_enter()` 里，不只是把按钮设灰**：按钮的 disabled 只挡鼠标，
## 而 `_enter()` 还会被别的地方调（探针、以后可能的快捷键）。
## 灰按钮是给人看的，`_enter()` 里那道才是规则。
##
## ## 每个小游戏都有「返回」
##
## 用户没点名要，但**这是必需的**：进了某一关之后，你随时可能要退出去
## 放下监控、钻进机体杀毒（病毒可不等你）。没有返回键就只能靠切 tab 绕，
## 而切 tab 会让人以为进度丢了。返回只是回到四段的菜单，进度全留着。
##
## ## 时间压力是真的
##
## 拉起监控 = 进不了机体 = 杀不了毒，而病毒每 5-10 秒长一个、5 个跳杀。
## 所以四段训练必须**做一半能走**：每一关的状态都留在各自的脚本里，
## 收起监控、进机体清完毒、再拉起来，接着上次那儿做。

signal progress_changed

const GAMES := ["game_data", "game_pre", "game_sft", "game_rlhf"]

## ## 这块屏上的声音 —— **照 2F 蛇那间维修室配**（用户令 2026-09-12「参考蛇的那个房间 给我狼修理室的音效」）
##
## 两间屋是同一种活（工位上一台平板、几段小关、做完下班），同一家公司的设备该是同一套声：
##
##     2F 维修室                                  这里
##     平板页签 / 「打开」/ 任务「返回」 btn_back   三个页签 / 四段的「进入」/ 小关里的「返回」     S_BTN
##     「确定」做完了           btn_confirm          一段训练做完（四个小关的完成键都走 finished）  S_OK
##     「确定」没做完           tab_switch           词链没接上 / 点错格子 / 转轮停错数字           S_MISS
##     每一下操作（接线、转风机） wire_link           收集、丢牌、牌放进分类框、挑词放词、点对格子、停对数字  S_TAP
##
## **点错用 `tab_switch` 不用 `btn_error`**，跟 2F「没做完」是同一条理由（fix_panel.gd 那段）：
## 这几关点错**没有惩罚**，只是"再来"，报错音会让人以为按坏了什么。
##
## 四个小关**不各建播放器**，都来调这儿的 `beep()` —— 改素材只改这一处（同 2F 的 `_base.gd`）。
## **一个播放器、play() 掐掉上一声**：连着点格子、连着拖牌的时候听着是一串「嗒嗒」，
## 而不是几十声叠成一团（同 2F `_base.beep()` 那段说明）。
const S_BTN := preload("res://audio/ui/btn_back.ogg")
const S_OK := preload("res://audio/ui/btn_confirm.ogg")
const S_MISS := preload("res://audio/ui/tab_switch.ogg")
const S_TAP := preload("res://audio/ui/wire_link.mp3")
const SFX := {"btn": S_BTN, "ok": S_OK, "miss": S_MISS, "tap": S_TAP}
const G_KEY := ["WMT_G1", "WMT_G2", "WMT_G3", "WMT_G4"]

## 全做完的奖金（用户令「150-250」）。
const PAY_MIN := 150
const PAY_MAX := 250
## 下班之后走的那条链：胜利页 -> 回 3F。
const WIN_SCENE := "res://shift_win.tscn"
const BACK_SCENE := "res://floor_scene/f3/floor3.tscn"

const C_KEY := Color(0.910, 0.659, 0.361)
const C_BODY := Color(0.588, 0.804, 0.824)
const C_DIM := Color(0.290, 0.408, 0.431)
const C_WARN := Color(0.847, 0.243, 0.227)
const C_OK := Color(0.541, 0.804, 0.541)

@onready var tabs: Control = $tabs
@onready var page_brief: Control = $page_brief
@onready var page_train: Control = $page_train
@onready var page_off: Control = $page_off

var _tab := 0                     ## 0 任务描述 / 1 训练任务 / 2 下班
var _game := -1                   ## 训练页里正开着第几关；-1 = 四段的菜单
var _done := [false, false, false, false]
var _busy := false                ## 已经点了下班，别点第二次
var _sfx: AudioStreamPlayer       ## 这块屏上所有按键声（见 beep）
var _beeps := 0                   ## 响过几声（探针用）
var _last_beep := ""              ## 最后一声是哪种（探针用）


func _ready() -> void:
	for i in 3:
		var t := tabs.get_node_or_null(NodePath("t%d" % i)) as BaseButton
		if t == null:
			push_warning("mon_pages: 场景里缺 tabs/t%d" % i)
			continue
		t.toggled.connect(func(on: bool) -> void:
			if on:
				beep("btn")
				_tab = i
				_show())
	for i in GAMES.size():
		var g := get_node_or_null(NodePath(GAMES[i]))
		if g == null:
			push_warning("mon_pages: 场景里缺 %s" % GAMES[i])
			continue
		if g.has_signal(&"finished"):
			g.connect(&"finished", _on_game_done.bind(i))
		var back := g.get_node_or_null(^"back") as BaseButton
		if back:
			back.pressed.connect(_to_menu)
		var enter := page_train.get_node_or_null(
				NodePath("rows/g%d/btn" % i)) as BaseButton
		if enter:
			enter.pressed.connect(_enter.bind(i))
	var off := page_off.get_node_or_null(^"btn") as BaseButton
	if off:
		off.pressed.connect(_clock_out)

	I18n.locale_changed.connect(_on_locale)
	_show()
	_on_locale("")


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


# ------------------------------------------------------------------ 翻页
func _show() -> void:
	page_brief.visible = _tab == 0
	page_train.visible = _tab == 1 and _game < 0
	page_off.visible = _tab == 2
	for i in GAMES.size():
		var g := get_node_or_null(NodePath(GAMES[i]))
		if g == null:
			continue
		var want := _tab == 1 and _game == i
		# 走 open/close 而不是直接改 visible：小游戏自己要在这两处
		# 起停 _process、刷一遍界面。两边各改一半迟早会对不上。
		if want:
			g.call("open")
		else:
			g.call("close")
	_refresh_pages()


## 第 i 段解锁了没有。第 0 段永远开着；之后每段等上一段做完。
func unlocked(i: int) -> bool:
	return i <= 0 or _done[i - 1]


func _enter(i: int) -> void:
	if not unlocked(i):
		print("[mon_pages] 第 %d 段还没解锁（要先做完第 %d 段）" % [i + 1, i])
		return
	beep("btn")
	_game = i
	_show()


func _to_menu() -> void:
	beep("btn")
	_game = -1
	_show()


## 响一声。`kind` = btn / ok / miss / tap（对照表见 SFX 上面那段）。
## 四个小关从子节点调上来：`get_parent().call("beep", "tap")`。
func beep(kind: String) -> void:
	var st: AudioStream = SFX.get(kind)
	if st == null:
		push_warning("mon_pages.beep: 没有「%s」这种声" % kind)
		return
	if not is_instance_valid(_sfx):
		_sfx = AudioStreamPlayer.new()
		_sfx.name = "sfx"
		add_child(_sfx)
	if _sfx.stream != st:
		_sfx.stream = st
	_sfx.play()
	_beeps += 1
	_last_beep = kind


func _on_game_done(i: int) -> void:
	beep("ok")
	_done[i] = true
	_game = -1
	print("[mon_pages] 第 %d 段完成，共 %d/4" % [i + 1, done_count()])
	_show()
	progress_changed.emit()


func done_count() -> int:
	var n := 0
	for d in _done:
		if d:
			n += 1
	return n


func all_done() -> bool:
	return done_count() >= GAMES.size()


# ------------------------------------------------------------------ 下班
func _clock_out() -> void:
	if _busy or not all_done():
		return
	_busy = true
	var pay := randi_range(PAY_MIN, PAY_MAX)
	# **钱走邮箱，不直接加进 money** —— 跟 2F 那班同一条路
	# （code/floor2/days_off.gd）：结算页只是把数念出来，
	# 玩家在结算页关掉游戏，工钱也不该丢。
	PlayersData.post_mail("job", Global.night, pay)
	Global.shift_report = {
		"pay": pay,
		"back_scene": BACK_SCENE,
		"back_room": -1,
	}
	print("[mon_pages] 下班：奖金 %d -> 邮箱，去 %s" % [pay, WIN_SCENE])
	get_tree().change_scene_to_file(WIN_SCENE)


# ------------------------------------------------------------------ 读数
## 由 wolf_mon 每帧调（只在监控升到位时）。**只刷会变的那几行**。
func refresh() -> void:
	if not page_brief.visible:
		return
	var room := _room()
	var n: int = room.call("infection") if room else 0
	var cap: int = room.call("kill_at") if room else 5
	var hz: float = room.call("twitch_hz") if room else 0.0
	_row(0, tr("WM_R_INFECT"), "%d / %d" % [n, cap],
			C_KEY if n < cap - 1 else C_WARN)
	_row(1, tr("WM_R_TWITCH"), "%.2f Hz" % hz, C_KEY)
	# **不写「87%」**：term5x7.fnt 没有 % 这个字形，英文界面下是个豆腐块。
	# 写成 87 / 100 既躲开了它，又跟上面那行「感染 1 / 5」是同一种读法。
	_row(2, tr("WM_R_WEIGHT"), "87 / 100", C_KEY)
	_row(3, tr("WM_R_LINK"),
			tr("WM_LINK_BUSY") if n >= cap - 1 else tr("WM_LINK_OK"),
			C_WARN if n >= cap - 1 else C_BODY)


## 往上找那间屋。**不写死层数**：screen 到根中间隔着 body/panel/mon 四层，
## 以后版面一改就会错，而找方法名不会。
func _room() -> Node:
	var n: Node = self
	while n != null:
		if n.has_method(&"infection"):
			return n
		n = n.get_parent()
	return null


func _row(i: int, nm: String, val: String, col: Color) -> void:
	var r := page_brief.get_node_or_null(NodePath("rows/r%d" % i))
	if r == null:
		return
	_skin(r.get_node_or_null(^"nm") as Label, nm, 30, C_BODY)
	_skin(r.get_node_or_null(^"val") as Label, val, 30, col)


# ------------------------------------------------------------------ 界面
func _refresh_pages() -> void:
	# 训练页那四行的状态
	for i in GAMES.size():
		var row := page_train.get_node_or_null(NodePath("rows/g%d" % i))
		if row == null:
			continue
		var open := unlocked(i)
		# 没解锁的那几段连名字都压暗 —— 一眼看出"还轮不到这儿"
		_skin(row.get_node_or_null(^"nm") as Label, tr(G_KEY[i]), 30,
				C_BODY if open else C_DIM)
		var st_key := "WMT_DONE" if _done[i] else (
				"WMT_TODO" if open else "WMT_LOCKED")
		_skin(row.get_node_or_null(^"st") as Label, tr(st_key), 30,
				C_OK if _done[i] else (C_DIM if open else C_WARN))
		var b := row.get_node_or_null(^"btn") as BaseButton
		if b:
			b.disabled = not open
			b.modulate = Color(1, 1, 1, 1.0 if open else 0.35)
			_skin(b.get_node_or_null(^"cap") as Label, tr("WMT_ENTER"), 26,
					C_KEY)
	_skin(page_train.get_node_or_null(^"prog") as Label,
			"%s  %d / %d" % [tr("WMT_PROG"), done_count(), GAMES.size()], 30,
			C_OK if all_done() else C_KEY)

	# 下班页
	var ok := all_done()
	_skin(page_off.get_node_or_null(^"note") as Label,
			tr("WMO_OK") if ok else tr("WMO_LOCK"), 28,
			C_OK if ok else C_WARN)
	var ob := page_off.get_node_or_null(^"btn") as BaseButton
	if ob:
		ob.disabled = not ok
		ob.modulate = Color(1, 1, 1, 1.0 if ok else 0.4)


func _on_locale(_code: String) -> void:
	for i in 3:
		var t := tabs.get_node_or_null(NodePath("t%d" % i)) as BaseButton
		if t:
			_skin(t.get_node_or_null(^"cap") as Label,
					tr(["WM_TAB_BRIEF", "WM_TAB_TRAIN", "WM_TAB_OFF"][i]),
					26, C_KEY)
	_skin(page_brief.get_node_or_null(^"title") as Label, tr("WMB_T"), 44, C_KEY)
	for i in 4:
		_skin(page_brief.get_node_or_null(NodePath("l%d" % i)) as Label,
				tr("WMB_%d" % (i + 1)), 26, C_BODY)
	_skin(page_brief.get_node_or_null(^"pay") as Label, tr("WMB_PAY"), 28, C_KEY)
	_skin(page_train.get_node_or_null(^"title") as Label, tr("WMT_T"), 44, C_KEY)
	# 提示用正文色不用暗青：暗青压在这块深灰屏上读不出来，
	# 而且会跟上面标题的笔画糊在一起（四关的提示也是同一处改的）。
	_skin(page_train.get_node_or_null(^"hint") as Label, tr("WMT_HINT"), 26, C_BODY)
	_skin(page_off.get_node_or_null(^"title") as Label, tr("WMO_T"), 44, C_KEY)
	var ob := page_off.get_node_or_null(^"btn") as BaseButton
	if ob:
		_skin(ob.get_node_or_null(^"cap") as Label, tr("WMO_BTN"), 28, C_KEY)
	_refresh_pages()
	refresh()


func _skin(l: Label, txt: String, base: int, col: Color) -> void:
	if l == null:
		return
	l.text = txt
	I18n.apply_font(l, base)
	l.add_theme_color_override("font_color", col)
