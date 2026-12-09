extends "res://code/floor2/fix_tasks/_base.gd"

## **水循环 —— 水管方向匹配**（用户令 2026-09-02）
##
## **十段**水管（用户令 2026-09-02 从六段加到十段），排成 5 x 2。
## 每段**上方有一个目标方向标**（随机四选一）。
## 点一下管子顺时针转 90 度，十段全部转到跟自己头上那个标一致就算好。
##
## 排两行不是一行：十段一排的话 10 x 100 = 1000，任务区才 1120 宽，
## 只剩十来像素的缝，管子和管子会看成连在一起的一根。
## 5 x 2 每列还留得下 103 的空当，而且跟通风机那关的版面是同一个骨架。
##
## ## 为什么是"对着标转"而不是"接成一条通路"
##
## 接通路那种玩法要玩家在脑子里跑一遍水流，跟这一层别的任务比起来重太多 ——
## 而这六个是**值班顺手干的杂活**，不是解谜关。对标转向一眼就知道对没对，
## 难度全在"每一段都得转到位"这件事本身，跟用户说的"方向匹配"也字面对得上。

const T_P := preload("res://2d/f2/tpipe.png")
const T_PH := preload("res://2d/f2/tpipe_hover.png")
const T_A := preload("res://2d/f2/tarrow.png")

const N := 10
const COLS := 5
const SZ := 100.0
const ASZ := 50.0
const A_GAP := 10.0         ## 方向标和它下面那段管子之间的缝
const GAP_Y := 40.0         ## 两行之间的缝

var _want: Array = []       ## 目标方向，0..3（x90 度）
var _rot: Array = []        ## 现在的方向
var _b: Array = []


func hint_key() -> String:
	return "F2_T5_H"


func build() -> void:
	clear_all()
	_b.clear()
	_want = []
	_rot = []
	var gap := (AREA.size.x - COLS * SZ) / float(COLS + 1)
	# 一格 = 方向标 + 缝 + 管子；两行整体在任务区里居中
	var cell := ASZ + A_GAP + SZ
	var rows := int(ceil(N / float(COLS)))
	var top := -(rows * cell + (rows - 1) * GAP_Y) * 0.5
	for i in N:
		var w := randi_range(0, 3)
		_want.append(w)
		# 开局绝不给正确答案：随机一个跟目标不同的方向
		_rot.append((w + randi_range(1, 3)) % 4)
		var c := i % COLS
		var r := i / COLS
		var x := AREA.position.x + gap * (c + 1) + c * SZ
		var cy := top + r * (cell + GAP_Y)
		# 目标标在上面，管子在下面
		var a := TextureRect.new()
		a.texture = T_A
		a.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		a.stretch_mode = TextureRect.STRETCH_SCALE
		a.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(a)
		a.position = Vector2(x + (SZ - ASZ) * 0.5, cy)
		a.size = Vector2(ASZ, ASZ)
		a.pivot_offset = Vector2(ASZ, ASZ) * 0.5
		a.rotation = deg_to_rad(w * 90.0)
		var b := btn(T_P, T_PH, null, Rect2(x, cy + ASZ + A_GAP, SZ, SZ))
		b.pressed.connect(_tap.bind(i))
		_b.append(b)
	_paint()


func is_done() -> bool:
	for i in _want.size():
		if int(_rot[i]) != int(_want[i]):
			return false
	return not _want.is_empty()


func progress() -> int:
	var n := 0
	for i in _want.size():
		if int(_rot[i]) == int(_want[i]):
			n += 1
	return int(round(n * 100.0 / maxi(1, _want.size())))


## 点一下转 90 度。**每一下都响**（用户令 2026-09-04，跟接线共用 `S_TAP`）——
## 同通风机那关：转过头了再转三下就是了，没有"点错"，每次点击都算数。
func _tap(i: int) -> void:
	if not live:
		return
	_rot[i] = (int(_rot[i]) + 1) % 4
	beep(S_TAP)
	_paint()


func _paint() -> void:
	for i in _b.size():
		var c := _b[i] as Control
		c.rotation = deg_to_rad(int(_rot[i]) * 90.0)
		# 转到跟自己头上那个方向标一致就是对的 —— 同 `is_done()`。
		# **染的是管子不是那个标**：标是题面，管子才是玩家在动的东西。
		mark_ok(c, int(_rot[i]) == int(_want[i]))
