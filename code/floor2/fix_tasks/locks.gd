extends "res://code/floor2/fix_tasks/_base.gd"

## **门禁锁 —— 30 颗锁全点一遍**（用户令 2026-09-02）
##
## 十列三排。点一颗就开一颗，**开了就不会再关** —— 用户说的是"全部点击一遍
## 即可"，能来回切的话就多了一个"我刚才点没点过"的记忆负担，
## 而这一关的意思本来就是"挨个走一遍"。
##
## 没有难度，只有时间成本：三十次点击，而蛇每 4-6 秒挪一格。
## 中途关灯躲蛇的话这一关就得停下来（灯灭不能操作）。

## **开一颗锁**那一下的声音（用户令 2026-09-04，素材是用户给的）。
##
## **六关里唯一不用基类 `S_TAP` 的**：这一关的动作是"开锁"，配一段真锁舌声
## 才对得上；别的五关是"点一下计一次数"，共用那个短促的接线声。
##
## 只在真开了那一刻响 —— 点已经开着的那颗被 `_tap` 头两行挡掉，不响。
## 三十颗就是三十声，一颗一声，这一关的进度全靠这个反馈。
const S_LOCK := preload("res://audio/sfx/lock_click.mp3")

const T_L := preload("res://2d/f2/tlock.png")
const T_LH := preload("res://2d/f2/tlock_hover.png")
const T_LO := preload("res://2d/f2/tlock_on.png")

const COLS := 10
const ROWS := 3
const SZ := 75.0

var _open: Array = []
var _b: Array = []


func hint_key() -> String:
	return "F2_T3_H"


func build() -> void:
	clear_all()
	_b.clear()
	_open = []
	var gx := (AREA.size.x - COLS * SZ) / float(COLS + 1)
	var gy := 42.0
	var top := -(ROWS * SZ + (ROWS - 1) * gy) * 0.5 - 10.0
	for r in ROWS:
		for c in COLS:
			var i := r * COLS + c
			_open.append(false)
			var x := AREA.position.x + gx * (c + 1) + c * SZ
			var y := top + r * (SZ + gy)
			var b := btn(T_L, T_LH, null, Rect2(x, y, SZ, SZ))
			b.pressed.connect(_tap.bind(i))
			_b.append(b)


func is_done() -> bool:
	for v in _open:
		if not bool(v):
			return false
	return not _open.is_empty()


func progress() -> int:
	var n := 0
	for v in _open:
		if bool(v):
			n += 1
	return int(round(n * 100.0 / maxi(1, _open.size())))


func _tap(i: int) -> void:
	if not live or bool(_open[i]):
		return
	_open[i] = true
	beep(S_LOCK)
	var b: TextureButton = _b[i]
	b.texture_normal = T_LO
	b.texture_hover = T_LO
