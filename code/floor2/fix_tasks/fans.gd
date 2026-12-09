extends "res://code/floor2/fix_tasks/_base.gd"

## **通风机 —— 四个风扇摆正**（用户令 2026-09-02）
##
## **十台**风扇（用户令 2026-09-02 从四台加到十台），排成 5 x 2。
## 开局各自随机转到 90/180/270 度（**不给 0**，不然可能一上来就有几台是好的）。
## 点一下顺时针转 90 度，十台全摆正才算好。
##
## 排两行不是一行：十台 x 150 = 1500，比任务区 1120 还宽。
## 5 x 2 是 750 宽 + 六道缝，正好铺满还留得下编号。
##
## ## 「正」= **机脚朝下**（用户令 2026-09-02）
##
## 贴图上那个机脚 + 出线管把四个朝向区分开了（见 art/svg/gen_fix_tasks.py）。
## 光画扇叶的话转 120 度看着一样，玩家根本判不出正没正。
##
## 机脚本来画在顶边，现在画在**底边** —— 改的是贴图，不是这儿的判定。
## 「底座朝下就是好的」不用教，真风扇就那样立着；而"机脚朝上算正"得先讲一遍规则。
## 贴图不转 = 机脚朝下 = 正确，所以下面仍然是 `_rot == 0` 算好，
## 开局照样只发 1..3。

const T_F := preload("res://2d/f2/tfan.png")
const T_FH := preload("res://2d/f2/tfan_hover.png")

const N := 10
const COLS := 5
const SZ := 150.0
const GAP_Y := 34.0

var _rot: Array = []        ## 每台转了几个 90 度，0..3
var _b: Array = []


func hint_key() -> String:
	return "F2_T2_H"


func build() -> void:
	clear_all()
	_b.clear()
	_rot = []
	var rows := int(ceil(N / float(COLS)))
	var gap := (AREA.size.x - COLS * SZ) / float(COLS + 1)
	var top := -(rows * SZ + (rows - 1) * GAP_Y) * 0.5 - 6.0
	for i in N:
		_rot.append(randi_range(1, 3))          # 1..3：绝不开局就是正的
		var c := i % COLS
		var r := i / COLS
		var x := AREA.position.x + gap * (c + 1) + c * SZ
		var y := top + r * (SZ + GAP_Y)
		var b := btn(T_F, T_FH, null, Rect2(x, y, SZ, SZ))
		b.pressed.connect(_tap.bind(i))
		_b.append(b)
		# 编号挪到**顶边**（2026-09-02）：机脚翻到底边之后，原来那个
		# "贴着下沿"的位置正好压在机脚上。顶边 y 9..31 那一条是空板面
		# （外壳圆环从 33 才开始），24 号字的字高约 17，摆正中不碰任何东西。
		lab("%d" % (i + 1), Rect2(x, y + 8.0, SZ, 26.0), PAGES.SZ_BODY,
				PAGES.C_DIM)
	_paint()


func is_done() -> bool:
	for r in _rot:
		if int(r) != 0:
			return false
	return not _rot.is_empty()


func progress() -> int:
	var n := 0
	for r in _rot:
		if int(r) == 0:
			n += 1
	return int(round(n * 100.0 / maxi(1, _rot.size())))


## 点一下转 90 度。**每一下都响**（用户令 2026-09-04，跟接线共用 `S_TAP`）——
## 这一关没有"点错"这回事，转过头了再转三下就是了，所以每次点击都算数。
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
		# 机脚朝下（不转）就是摆正了 —— 判据跟 `is_done()` 是同一条，
		# 别在这儿另写一个，两处会走散。
		mark_ok(c, int(_rot[i]) == 0)
