extends Control

## 训练第四段：**人类偏好对齐**（用户令 2026-09-03）
##
## 「一开始是一排空格（10 个）。第一个数字会以 2 秒的速度从 0-9 循环播放，
##  右上角有一个随机目标数字 1-9，点击后停止当前数字。错了从 0 重新开始，
##  对了就第 2 个 1.9 秒，以此类推到第 10 个。全部完成后点『已对齐』。」
##
## ## 「2 秒的速度」= 转完一圈 2 秒
##
## 一位数字停 2 秒的话，转满 0-9 要 20 秒，10 格就是三分多钟纯等待 —— 那不是玩法。
## 所以按**一圈 2 秒**（每位 0.2 秒）实现，第 n 格 2.0 - 0.1*n 秒一圈，
## 到第 10 格是 1.1 秒一圈 = 每位 0.11 秒。这就是那条递增的难度曲线。
##
## ## 「错了」= **只有这一格重来**（用户令 2026-09-04）
##
## 第一版理解成"整排清空、回到第一格"，用户明确纠正：**是单个重来不是整个**。
## 所以停错之后：已经填好的格子**原样不动**，只有当前这一格的转轮回到 0 重转。
##
## **目标数字也不换**。换了等于换了一道题，读起来像判罚；不换才是"再试一次"，
## 而且玩家刚才已经在盯这个数了，换掉反而要重新找。
##
## ## 计时不吃 delta 累加的误差
##
## `_t` 累加 delta、用 `fmod` 取相位，而不是每帧 `-= delta` 再判零：
## 后者在掉帧时会漏掉整整一位，表现为"明明点在 7 上却判成 8"。

signal finished

const SLOTS := 10
## 第 i 格转一圈几秒。i=0 -> 2.0，i=9 -> 1.1。
const CYCLE0 := 2.0
const CYCLE_STEP := 0.1
## 目标数字的范围（用户令「随机目标数字 1-9」，不含 0）。
const TGT_MIN := 1
const TGT_MAX := 9

const C_KEY := Color(0.910, 0.659, 0.361)
const C_BODY := Color(0.588, 0.804, 0.824)
const C_DIM := Color(0.290, 0.408, 0.431)
const C_WARN := Color(0.847, 0.243, 0.227)
const C_OK := Color(0.541, 0.804, 0.541)

## 十个格子的底色。**停对之后整个格子变绿**，不只是里头多一个数字 ——
## 这一步是"你刚才那一下成了没有"的唯一反馈，光靠一个 72px 的数字
## 在 160x200 的框里太弱，实测会被读成"什么都没有"（用户 2026-09-04 反馈）。
const BOX_EMPTY := Color(0.07, 0.12, 0.14, 0.90)   ## 还没轮到
const BOX_NOW := Color(0.21, 0.16, 0.07, 0.95)     ## 正在填这一格
const BOX_OK := Color(0.09, 0.22, 0.13, 0.95)      ## 停对了
## 格子里数字的字号。**比原来的 44 大一档** —— 框是 160x200，
## 44 档（中文 72px）在里头显得很小。
const BOX_FONT := 56

@onready var slots: Control = $slots
@onready var reel: BaseButton = $reel
@onready var btn_finish: BaseButton = $finish

var _idx := 0                     ## 现在在填第几格（0..SLOTS）
var _got: Array[int] = []         ## 已经定下来的数字
var _target := 1
var _t := 0.0
var _done := false
var _msg := ""


func _ready() -> void:
	reel.pressed.connect(stop)
	btn_finish.pressed.connect(_finish)
	I18n.locale_changed.connect(_sync)
	_reset()


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_sync):
		I18n.locale_changed.disconnect(_sync)


func is_done() -> bool:
	return _done


func open() -> void:
	visible = true
	_sync("")


func close() -> void:
	visible = false


# ------------------------------------------------------------------ 转
func _cycle() -> float:
	return CYCLE0 - CYCLE_STEP * float(_idx)


## 这一瞬转到几。
func digit() -> int:
	var c := _cycle()
	if c <= 0.0:
		return 0
	return int(fmod(_t, c) / c * 10.0) % 10


func _process(delta: float) -> void:
	if not visible or _done or _idx >= SLOTS:
		return
	_t += delta
	_sync_reel()


func _reset() -> void:
	_idx = 0
	_got = []
	_t = 0.0
	_target = randi_range(TGT_MIN, TGT_MAX)
	_sync("")


## 点「停」。
func stop() -> void:
	if _done or _idx >= SLOTS:
		return
	var d := digit()
	_beep("miss" if d != _target else "tap")
	if d != _target:
		# **只有这一格重来**（用户令 2026-09-04）：填好的格子一个不动，
		# 转轮回到 0 重转，目标不变（理由见文件头）。
		_msg = tr("GR_MISS")
		print("[game_rlhf] 停在 %d，目标 %d —— 这一格重来（已填 %d 格不动）"
				% [d, _target, _got.size()])
		_t = 0.0
		_sync("")
		return
	_got.append(d)
	_idx += 1
	_t = 0.0
	_msg = ""
	if _idx < SLOTS:
		_target = randi_range(TGT_MIN, TGT_MAX)
	print("[game_rlhf] 第 %d 格对上 %d" % [_idx, d])
	_sync("")


## 声音走监控那块屏（mon_pages.beep）—— 配法和理由都写在那边
func _beep(kind: String) -> void:
	var p := get_parent()
	if p and p.has_method(&"beep"):
		p.call("beep", kind)


func _finish() -> void:
	if _done or _idx < SLOTS:
		return
	_done = true
	print("[game_rlhf] 已对齐")
	_sync("")
	finished.emit()


# ------------------------------------------------------------------ 界面
## 每帧只刷转轮那一个 Label —— 整页刷会在 60fps 下反复重设十几个字体覆盖。
func _sync_reel() -> void:
	var n := reel.get_node_or_null(^"num") as Label
	if n:
		n.text = str(digit())


func _sync(_code: String = "") -> void:
	_skin($title as Label, tr("GR_T"), 34, C_KEY)
	# 提示走**正文色和正文档**，不是暗青 24 ——
	# 暗青压在这块深灰屏上左半边几乎读不出来（截图量过）。
	_skin($hint as Label, tr("GR_HINT"), 26, C_BODY)
	_skin($tgt_lbl as Label, tr("GR_TARGET"), 26, C_BODY)
	_skin($tgt as Label, str(_target) if _idx < SLOTS else "-", 44, C_WARN)
	_skin(reel.get_node_or_null(^"num") as Label, str(digit()), 52, C_KEY)
	_skin(reel.get_node_or_null(^"cap") as Label,
			tr("GR_STOP") if _idx < SLOTS else "", 26, C_BODY)
	_skin(btn_finish.get_node_or_null(^"cap") as Label, tr("GR_FINISH"), 26, C_KEY)
	_skin($back/cap as Label, tr("WM_G_BACK"), 26, C_KEY)
	_skin($msg as Label, tr("WM_G_DONE") if _done else _msg, 26,
			C_OK if _done else C_WARN)

	for i in SLOTS:
		var l := slots.get_node_or_null(NodePath("d%d" % i)) as Label
		if l == null:
			continue
		# 已填的显示数字（格子也变绿），正在填的显示一条下划线当光标，后面的留空
		var txt := ""
		var col := C_DIM
		var box := BOX_EMPTY
		if i < _got.size():
			txt = str(_got[i])
			col = C_OK
			box = BOX_OK
		elif i == _idx:
			txt = "_"
			col = C_KEY
			box = BOX_NOW
		_skin(l, txt, BOX_FONT, col)
		# 底板跟着状态换色。**它是格子的兄弟节点不是子节点**
		# （子节点会画在数字上面，把数字盖掉）。
		var bgr := slots.get_node_or_null(NodePath("bg%d" % i)) as ColorRect
		if bgr:
			bgr.color = box

	var ok := _idx >= SLOTS
	reel.disabled = _done or ok
	btn_finish.disabled = not ok or _done
	btn_finish.modulate = Color(1, 1, 1, 1.0 if ok else 0.45)


func _skin(l: Label, txt: String, base: int, col: Color) -> void:
	if l == null:
		return
	l.text = txt
	I18n.apply_font(l, base)
	l.add_theme_color_override("font_color", col)
