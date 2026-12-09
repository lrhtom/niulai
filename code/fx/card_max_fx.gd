extends Node2D

## 自定义夜：**哪只玩偶调到 20 了，那张卡就给个反馈**
## （用户令 2026-09-12：给全项目的静态画面加动态背景，这一屏点名要
##  「某只玩偶调到 20 的时候那张卡片给个反馈：轻微抖一下 / 边框发红脉动」）
##
## 只用在 `code/custom_night.gd`。
##
## ## 为什么这件事值得有个反馈
##
## 能调的那几只**全部** 20 才算「经理升职考核」（`_is_exam_set()`），
## 而屏幕上原本只有 ALL 20 那颗按钮会亮一下 —— 玩家一只一只往上推的时候
## 没有任何逐张的确认，最后那一下亮不亮全靠去瞄底下那颗键。
## 一张卡到顶就当场红一下，把"这只满了"就地说清楚。
##
## ## 两样东西，一次性的和常驻的
##
## **[假设] 用户令写的是「轻微抖一下 / 边框发红脉动」，两样之间是个斜杠。
## 这里两样都做了** —— 它们说的是两件不同的事：抖是"刚才那一下生效了"
## （一次性的确认），脉动是"这只现在是满的"（常驻的状态）。只留抖的话，
## 玩家推完第二只回头看第一只就没有任何记号；只留脉动的话，推到顶那一下
## 没有当场的反馈。要是用户只想要一样，删掉另一半就行，两段是分开的。
##
##     抖     只在**刚推到 20 的那一下**抖 SHAKE_SEC 秒，衰减到 0。
##            抖的是**头像**，不是整张卡 —— 底下压着加减档两颗键和数字 Label，
##            挪按钮就是「看到的 ≠ 点到的」（memory/perspective-pan-hotspots-flat）。
##            头像是纯装饰，挪它谁也点不着。
##     脉动   到顶期间边框一直慢慢明灭。慢（PULSE_SEC 一个来回），
##            因为可能六张卡同时在脉动 —— 快一点整屏就成了警报器。
##
## **抖完必须精确归位**（`face.position = base`，不是减回去）：
## 场景里那些 transform 是手摆的版面，浮点累加漂一两个像素就回不去了
## （memory/dont-fix-user-placed-transforms）。
##
## ## 卡的范围是**量出来的**
##
## 不写死六个矩形：`add_card()` 传进头像和那几个 Label / 按钮，
## 这边取它们的并集再往外撑 PAD。以后美术挪版面、加一只玩偶，这儿一个数都不用改。
##
## **量的是版面上写的那个框，不是节点此刻的 `size`** —— 见 `_authored()`。
## 字比框长时 Label 会自己顶宽，拿 `size` 量就会有一张卡的框莫名其妙大一圈
## （2026-09-12 用户报的「牛来爸的框突出了」）。
##
## ## 便宜
##
## 一个节点画六个框（不是六个节点），而且**没有卡到顶时 set_process(false)**，
## 一帧都不跑。`_draw` 里就是几个 draw_rect。

## 边框颜色。红 —— 跟事故单的 CAUSE 那行、结算页的 C_DEAD 是同一路红，
## 「这只已经拉满了」在这个作品里就该是那个颜色。
const COL := Color(0.851, 0.302, 0.251)
const BORDER := 4.0            ## 边框粗细（底图 2560x1600 的像素）
const PAD := 18.0              ## 框比卡的内容往外撑多少

## 脉动：一个来回多少秒 + 亮度在哪两档之间走。
## 下限不是 0 —— 落到全透明会读作"框在闪"，留一点底才是"它亮着，在呼吸"。
const PULSE_SEC := 1.6
const PULSE_LO := 0.30
const PULSE_HI := 0.85
## 框里那层极淡的底色。有它框才像"这一格被点亮了"，没它只是描了个边。
const WASH := 0.055

## 抖：多久、最大几个像素、一秒抖几个来回。
## **横着抖**：卡是竖长条，横抖看得见；竖抖会跟上下那两行字的行距混在一起。
const SHAKE_SEC := 0.30
const SHAKE_PX := 6.0
const SHAKE_HZ := 13.0

## 每张卡：{"rect": Rect2, "face": Sprite2D, "base": Vector2,
##          "on": bool, "shake": float}
var cards: Array[Dictionary] = []

## 给探针看：这会儿有几张在脉动、脉动到哪个相位了。
var live := 0
## 出厂就给最亮那一档：一张卡刚到顶的那一帧 `_process` 还没跑过，
## 留 0 的话框会先"不存在"一帧再浮出来。
var pulse := PULSE_HI

var _t := 0.0


## 挂一层到 `host` 底下。`index >= 0` 时摆到那一格 ——
## 这一层画的是**卡片框**，必须压在头像和字底下（同 terminal_fx 那条规矩）。
static func attach(host: Node, index := -1) -> Node2D:
	if host == null:
		return null
	var n := Node2D.new()
	n.name = "card_max_fx"
	n.set_script(load("res://code/fx/card_max_fx.gd"))
	host.add_child(n)
	if index >= 0:
		host.move_child(n, mini(index, host.get_child_count() - 1))
	n.set_process(false)
	return n


## 登记一张卡。`face` 是头像（抖它），`parts` 是这张卡上其余的节点
## （名字 / 减 / 数字 / 加）—— 只拿来量范围，不动它们。
func add_card(face: Sprite2D, parts: Array) -> void:
	var r := Rect2()
	var has := false
	if face != null and face.texture != null:
		var s := face.texture.get_size() * face.scale.abs()
		# Sprite2D 默认 centered，所以左上角 = 中心 - 半幅
		r = Rect2(face.position - s * 0.5, s)
		has = true
	for p: Control in parts:
		if p == null:
			continue
		var pr := _authored(p)
		r = pr if not has else r.merge(pr)
		has = true
	cards.append({
		"rect": r.grow(PAD),
		"face": face,
		"base": face.position if face != null else Vector2.ZERO,
		"on": false,
		"shake": 0.0,
	})


## 一个 Control **版面上写的**那个框，不是它此刻的 `size`。
##
## ## 为什么不能直接用 `position` / `size`
##
## Control 的 `size` 是 `max(版面给的框, 最小尺寸)` —— 一个不换行、不裁字的 Label，
## 最小宽度就是**这行字有多宽**。字比框长，Label 就自己顶宽，`size` 跟着变大。
##
## 2026-09-12 用户报「牛来爸的框突出了」就是这么来的：
## `custom_night.tscn` 里那一行名字烤着占位文本 `NIULAI PAPA`（11 个字符 @56 = 528 px），
## 版面给的框只有 440 —— 建框的时候 Label 正是 528 宽，六张卡里只有它被顶宽，
## 框就大了 88 像素。之后 `tr()` 把字换成「牛来爸」，Label 缩回 440，
## **可框已经量完存下来了**，于是中文界面下凭空多出一截。
##
## ## 为什么 `get_begin()` / `get_end()` 是干净的
##
## 那两个返回的就是 `offset_left/top` 和 `offset_right/bottom` 原值。
## 最小尺寸顶宽的是 `size`，**引擎不会回头去改 offset**
## （实测：Label 缩回去之后 `end` 还是版面写的 2140，没变成 2228）。
##
## 只在**四个 anchor 都是 0** 时用它 —— 那时候 offset 就是相对父节点左上角的坐标，
## 跟 `position` 同一个坐标系。anchor 非 0 的话 offset 是「离锚点多远」，
## 拿来当位置就错了，那种情况退回 `position` / `size`。
func _authored(p: Control) -> Rect2:
	if absf(p.anchor_left) + absf(p.anchor_top) 			+ absf(p.anchor_right) + absf(p.anchor_bottom) > 0.001:
		return Rect2(p.position, p.size)
	var a := p.get_begin()
	var b := p.get_end()
	if b.x - a.x < 1.0 or b.y - a.y < 1.0:
		return Rect2(p.position, p.size)
	return Rect2(a, b - a)


## 第 `i` 张卡到没到顶。**幂等** —— custom_night 的 `_refresh()` 每改一个数
## 就把六张全刷一遍，只有 false -> true 那一下才抖。
func set_max(i: int, on: bool) -> void:
	if i < 0 or i >= cards.size():
		return
	var c: Dictionary = cards[i]
	if bool(c["on"]) == on:
		return
	c["on"] = on
	if on:
		c["shake"] = SHAKE_SEC
	else:
		# 掉下来了：抖到一半也立刻收，位置精确还原（见文件头）
		c["shake"] = 0.0
		var f := c["face"] as Sprite2D
		if f != null:
			f.position = c["base"]
	_retally()


## 有没有人还要动。**一张都没有就整个停掉** —— 这一屏玩家可能停很久。
func _retally() -> void:
	live = 0
	var busy := false
	for c in cards:
		if bool(c["on"]):
			live += 1
			busy = true
		if float(c["shake"]) > 0.0:
			busy = true
	set_process(busy)
	queue_redraw()


func _process(dt: float) -> void:
	_t += dt
	pulse = PULSE_LO + (PULSE_HI - PULSE_LO) * (0.5 + 0.5 * sin(
			_t * TAU / PULSE_SEC))
	var still := false
	for c in cards:
		var s := float(c["shake"])
		if s <= 0.0:
			continue
		s = maxf(0.0, s - dt)
		c["shake"] = s
		var f := c["face"] as Sprite2D
		if f != null:
			var base: Vector2 = c["base"]
			if s <= 0.0:
				f.position = base               # **精确归位**，不是减回去
			else:
				var k := s / SHAKE_SEC          # 1 -> 0，幅度跟着衰减
				f.position = base + Vector2(
						sin(s * TAU * SHAKE_HZ) * SHAKE_PX * k, 0.0)
		still = still or s > 0.0
	queue_redraw()
	if not still and live == 0:
		set_process(false)


func _draw() -> void:
	for c in cards:
		if not bool(c["on"]):
			continue
		var r: Rect2 = c["rect"]
		draw_rect(r, Color(COL.r, COL.g, COL.b, WASH * pulse / PULSE_HI), true)
		draw_rect(r, Color(COL.r, COL.g, COL.b, pulse), false, BORDER)
