extends "res://code/floor2/fix_tasks/_base.gd"

## **总电线 —— 连连看**（用户令 2026-09-02）
##
## 左右各十个接线柱，各自**随机排序**的 1..10。点左边一个、再点右边一个就接一根线；
## 号码对上十对才算修好。按「确定」时才判 —— 所以接错了不会当场提示，
## 得自己核对（这一关的活儿就是核对）。
##
## ## 接不上错的（用户令 2026-09-02）
##
## 点了左边 7 号再去点右边 3 号，**什么都不会发生** —— 号码对不上就接不上。
## 所以这一关不存在"接完了才发现错了"，`确定` 那一下永远是通过。
##
## 这让它从"核对题"变成了纯粹的**找号 + 点击**：左右各十个乱序，
## 眼睛来回找二十次。难度在时间，不在正确性 —— 跟门禁锁那关一个性质。
##
## 点错了不清空选中：手还停在左边那根线上，可以直接再找一个右边的试。
##
## ## 进度**不会丢**（用户令 2026-09-02，推翻了同一天早些时候的"退出就断"）
##
## 一度做成过「按返回 / 收平板就把十根线全断掉」，理由是不让这一关变成
## 没有压力的存档点。用户否掉了：**接了的线一根都不许丢**。
##
## 所以现在没有 `on_leave` 这类钩子 —— 收平板去躲蛇、切页签去看声呐地图、
## 回列表看看还剩几关，回来接着接就行。这一关的压力只来自它本身有二十次点击，
## 不来自"中途不许离开"。
##
## 写在这儿是免得再绕回去：这条改过两轮，现在的答案是**留着**。
##
## ## 线画在 `_draw()` 里，不用 Line2D
##
## 十根线每帧都可能变（选中态、断开重接），十个 Line2D 节点建了删、删了建
## 反而更啰嗦。`_draw` 一次画完，改动时 `queue_redraw()`。

## 声音走基类的 `S_TAP` / `beep()`。
##
## 只在 `_tap_right()` 里**真接上**那一刻响 —— 点左柱（选中 / 取消 / 拆线）
## 和点号码对不上的右柱都不响：那些不是「连线」，是在找。这一关的活儿就是
## 左右各十个乱序里找号，二十次点击里只有十次是"接上了"，只给那十次配声，
## 才是在告诉玩家「这一下算数」。

const T_N := preload("res://2d/f2/tnode.png")
const T_NH := preload("res://2d/f2/tnode_hover.png")
const T_NO := preload("res://2d/f2/tnode_on.png")

const N := 10
## 十个槽得**整个落在 AREA 里**（-280..240），底下 262 起是返回/确定那一排。
## 第一版 SZ=50 / STEP=56 / TOP=-252 的最后一个槽下沿在 277，
## 正好压在确定按钮上 —— 实拍才看出来。现在最下沿 253，留 9 px。
const SZ := 46.0
const STEP := 54.0
const LX := -400.0          ## 左列左上角 x
const RX := 470.0           ## 右列
const TOP := -256.0         ## 第一个槽的中心 y

var _lnum: Array = []       ## 左边第 i 槽是几号
var _rnum: Array = []
var _link: Array = []       ## 左槽 i 接到右槽第几个；-1 = 没接
var _sel := -1              ## 现在选中的左槽
var _lb: Array = []
var _rb: Array = []


func hint_key() -> String:
	return "F2_T1_H"


func build() -> void:
	clear_all()
	_lb.clear()
	_rb.clear()
	_lnum = range(1, N + 1)
	_rnum = range(1, N + 1)
	_lnum.shuffle()
	_rnum.shuffle()
	_link = []
	for i in N:
		_link.append(-1)
	_sel = -1
	for i in N:
		var y := TOP + i * STEP - SZ * 0.5
		var bl := btn(T_N, T_NH, null, Rect2(LX, y, SZ, SZ))
		bl.pressed.connect(_tap_left.bind(i))
		_lb.append(bl)
		lab(str(_lnum[i]), Rect2(LX - 62.0, y, 52.0, SZ))
		var br := btn(T_N, T_NH, null, Rect2(RX, y, SZ, SZ))
		br.pressed.connect(_tap_right.bind(i))
		_rb.append(br)
		lab(str(_rnum[i]), Rect2(RX + SZ + 10.0, y, 52.0, SZ))
	queue_redraw()


func is_done() -> bool:
	for i in N:
		var j: int = _link[i]
		if j < 0 or int(_lnum[i]) != int(_rnum[j]):
			return false
	return true


func progress() -> int:
	var n := 0
	for i in N:
		var j: int = _link[i]
		if j >= 0 and int(_lnum[i]) == int(_rnum[j]):
			n += 1
	return int(round(n * 100.0 / N))


func _tap_left(i: int) -> void:
	if not live:
		return
	if _link[i] >= 0:
		_link[i] = -1               # 已经接了：先拆掉
		_sel = i
	elif _sel == i:
		_sel = -1                   # 再点一次自己 = 取消
	else:
		_sel = i
	_paint()


func _tap_right(j: int) -> void:
	if not live or _sel < 0:
		return
	# **号码对不上就接不上**（用户令）。不清 `_sel` —— 手还捏着那根线，
	# 直接再找下一个右柱试就行。
	if int(_lnum[_sel]) != int(_rnum[j]):
		return
	# 一个右柱只能有一根线：先把别人接到 j 上的拆掉
	# （接不上错的之后其实不会撞车，留着是防以后改规则时漏一处）
	for k in N:
		if _link[k] == j:
			_link[k] = -1
	_link[_sel] = j
	_sel = -1
	beep(S_TAP)
	_paint()


func _paint() -> void:
	for i in N:
		_lb[i].texture_normal = T_NO if (_link[i] >= 0 or _sel == i) else T_N
	var used := {}
	for i in N:
		if _link[i] >= 0:
			used[_link[i]] = true
	for j in N:
		_rb[j].texture_normal = T_NO if used.has(j) else T_N
	queue_redraw()


func _draw() -> void:
	if _lb.is_empty():
		return
	for i in N:
		var j: int = _link[i]
		if j < 0:
			continue
		draw_line(_lb[i].position + Vector2(SZ, SZ * 0.5),
				_rb[j].position + Vector2(0.0, SZ * 0.5),
				PAGES.C_BODY, 3.0, true)
	if _sel >= 0:
		# 选中的那根"半截线"跟着鼠标 —— 不画的话点了左边没有任何反馈
		var a: Vector2 = _lb[_sel].position + Vector2(SZ, SZ * 0.5)
		draw_line(a, get_local_mouse_position(), PAGES.C_TITLE, 2.0, true)


func _process(_dt: float) -> void:
	if _sel >= 0:
		queue_redraw()          # 只有拖着半截线的时候才每帧重画
