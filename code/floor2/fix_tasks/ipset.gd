extends "res://code/floor2/fix_tasks/_base.gd"

## **网络 —— 四个 IP、四对加减按钮**（用户令 2026-09-02）
##
## 四行，每行一个 IP 地址，最后一段可以用 −/+ 调。右边写着这一行**应该是**多少，
## 四行全调对就算好。
##
## ## 目标值一定看得见
##
## 不藏起来让玩家试 —— 这是抄配置表的活儿，不是猜数字。难度在"要按很多下"
## （随机偏差 12..40，一下一格），跟蛇的节奏对着算，同门禁锁那一关一个意思。
##
## 按住不放会连发（`_process` 里数着来），不然偏 40 就得点 40 下。

const T_M := preload("res://2d/f2/tminus.png")
const T_MH := preload("res://2d/f2/tminus_hover.png")
const T_P := preload("res://2d/f2/tplus.png")
const T_PH := preload("res://2d/f2/tplus_hover.png")

const N := 4
const SZ := 50.0
const REPEAT_DELAY := 0.35      ## 按住多久开始连发
const REPEAT_SECS := 0.06       ## 连发间隔

var _now: Array = []
var _want: Array = []
var _pre: Array = []            ## 每行 IP 的前三段，纯装饰
var _val: Array = []            ## 当前值那块 Label
var _mb: Array = []
var _pb: Array = []
var _held := -1                 ## 正按着第几颗；正数=加，负数=减（编码见 _process）
var _hold_t := 0.0


func hint_key() -> String:
	return "F2_T6_H"


func build() -> void:
	clear_all()
	_now = []
	_want = []
	_pre = []
	_val.clear()
	_mb.clear()
	_pb.clear()
	_held = -1
	var top := -200.0
	for i in N:
		var want := randi_range(20, 240)
		var d := randi_range(12, 40) * (1 if randi() % 2 == 0 else -1)
		_want.append(want)
		_now.append(clampi(want + d, 0, 255))
		_pre.append("10.%d.%d" % [randi_range(1, 9), randi_range(0, 9)])
		var y := top + i * 108.0
		lab("%s.%d" % [_pre[i], _now[i]], Rect2(-460.0, y, 420.0, 60.0),
				PAGES.SZ_BODY, PAGES.C_BODY)
		_val.append(get_child(get_child_count() - 1))
		var mb := btn(T_M, T_MH, null, Rect2(10.0, y + 5.0, SZ, SZ))
		mb.pressed.connect(_step.bind(i, -1))
		_mb.append(mb)
		var pb := btn(T_P, T_PH, null, Rect2(78.0, y + 5.0, SZ, SZ))
		pb.pressed.connect(_step.bind(i, 1))
		_pb.append(pb)
		lab(tr("F2_IP_WANT") % ("%s.%d" % [_pre[i], want]),
				Rect2(160.0, y, 460.0, 60.0), PAGES.SZ_BODY, PAGES.C_DIM)
	_sync()


func is_done() -> bool:
	for i in _want.size():
		if int(_now[i]) != int(_want[i]):
			return false
	return not _want.is_empty()


func progress() -> int:
	var n := 0
	for i in _want.size():
		if int(_now[i]) == int(_want[i]):
			n += 1
	return int(round(n * 100.0 / maxi(1, _want.size())))


## 加减一格。**每一格都响**（用户令 2026-09-04，跟接线共用 `S_TAP`），
## 包括按住连发那几十下 —— 素材才 96 ms，而连发间隔是 60 ms，
## 一声还没放完下一声就把它掐了，听感是一条**棘轮**，正好对上"值在飞快地跳"。
## 嫌吵的话是调 `REPEAT_SECS`，不是在这儿少响几次：
## 少响就变成"有几下没算数"，那是在骗玩家。
##
## 撞到 0 / 255 上限时值不动了但还是会响 —— 这跟按钮本身没禁用是一致的
## （手感上"我还在按"），要改得连 `_process` 那边一起改。
func _step(i: int, d: int) -> void:
	if not live:
		return
	_now[i] = clampi(int(_now[i]) + d, 0, 255)
	beep(S_TAP)
	_sync()


## 按住连发。用 `Input.is_mouse_button_pressed` + 悬停判定，不接 button_down/up ——
## 那两个信号在鼠标按住后滑出按钮时不会发 up，会一直连发下去。
func _process(delta: float) -> void:
	if not is_visible_in_tree() or not live \
			or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_held = -1
		_hold_t = 0.0
		return
	var who := -1
	var dir := 0
	for i in _mb.size():
		if hovering(_mb[i]):
			who = i
			dir = -1
		elif hovering(_pb[i]):
			who = i
			dir = 1
	if who < 0:
		_held = -1
		_hold_t = 0.0
		return
	var code := who * 2 + (1 if dir > 0 else 0)
	if _held != code:
		_held = code
		_hold_t = 0.0               # 刚按下：等 REPEAT_DELAY 再连发
		return                      # 第一下由 pressed 信号发，这儿不重复加
	_hold_t += delta
	while _hold_t >= REPEAT_DELAY:
		_hold_t -= REPEAT_SECS
		_step(who, dir)


func _sync() -> void:
	for i in _val.size():
		var l: Label = _val[i]
		l.text = "%s.%d" % [_pre[i], _now[i]]
		l.add_theme_color_override("font_color",
				PAGES.C_TITLE if int(_now[i]) == int(_want[i]) else PAGES.C_BODY)
