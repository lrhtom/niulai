extends Node2D

## 数码管读数的**打字机进场 + 方块光标** —— 通关屏和死亡屏共用
## （用户令 2026-09-12：给全项目的静态画面加动态背景）
##
##     code/you_win_demo.gd   撑到 6 点的通关屏
##     code/game_over.gd      死亡结算屏
##
## 这两屏是**对称的两屏**（两边的文件头都写着这句），底图是烤好的
## 2560x1600 静态事故单，1:1 不缩放，整幅上唯一动态的内容就是那行
## `HH:MM AM` 的数码管读数。所以"让它动起来"只有一处可做：让它**打出来**。
##
## ## 一格一格点亮，连冒号和 AM 一起
##
## **[假设]** 用户令只说了「那行数码管读数打字机式一位一位点亮」，
## 没说冒号和 AM 算不算一位。这里算 —— 理由在下面那段。要改成只点四个数字，
## 把调用方传进来的数组去掉 `$colon` 和 `$am` 就行，这个脚本一个字都不用动。
##
## 打字机的顺序就是读的顺序 `h10 h01 : m10 m01 AM` —— 六格全算，
## 不是只点四个数字。冒号和 AM 跳过的话读作"数字在闪"，
## 六格一起走才读作"终端正在把这一行打出来"。
##
## 一格用 STEP 秒。**前面留 DELAY 秒**：这两屏都是接在一段黑幕后面出现的
## （通关屏 scene_fade 1.2 秒、死亡屏是硬切），太早开打会打在黑幕底下。
##
## ## 光标在读数后面一直闪
##
## 打完之后停一个方块光标在 AM 右边，0.55 亮 / 0.45 灭 —— 老终端的节拍。
## 它是这两屏**唯一一个永远在动的东西**，告诉玩家"这机器还连着，
## 只是没有下一行可打了"。这正好是这两屏要说的话。
##
## ## 光标的位置和大小是**量出来的**，不是写死的
##
## 两屏的读数 x 坐标不一样（通关屏 928 起、死亡屏 1008 起，底图版面不同），
## 写死就是两份常量、迟早漏改一处。这里按传进来的最后一格（AM）的右边缘 +
## 一个数字格的宽度换算，两屏各自算各自的。
## 数字格：seg_strip.png 是 720x104 / hframes=10 = 72x104，场景里 scale 1.5。
##
## ## 为什么是 `_draw` 不是一个 ColorRect
##
## 光标只在亮灭切换的那一刻 `queue_redraw()`，一秒两次；挂 ColorRect 的话
## 要么每帧改 modulate、要么再养一条 Tween。一个 draw_rect 更便宜也更直白。

## 开打之前先等多久（秒）。见文件头：黑幕还在的时候别开打。
const DELAY := 0.45
## 一格多久。六格 x 0.17 = 1.02 秒打完，跟通关屏那 1.2 秒的淡入基本同步。
const STEP := 0.17
## 每一格点亮的那一下有多长。**不能是 0**：硬切在点阵字边缘会"啪"一下，
## 一点点淡入读作"这一格亮起来了"（同 gate_anim 的 WIN_FADE 那条注释）。
const LIGHT := 0.07

## 光标的节拍。亮的比灭的长一点点 —— 等长读作节拍器，不像光标。
const CUR_ON := 0.55
const CUR_OFF := 0.45

## 光标相对一个数字格的几何：往右让 0.30 格、宽 0.52 格、高 0.80 格、
## 顶上留 0.10 格。**比数字窄**：跟数字一样宽就成了第七个字符。
const CUR_GAP := 0.30
const CUR_W := 0.52
const CUR_H := 0.80
const CUR_TOP := 0.10

## 光标的颜色 = 数码管那串数字的墨色（seg_strip.png 的 127,214,198）。
## 两屏共用一个值：光标是"同一台终端的光标"，不该一屏一个颜色。
const CUR_COLOR := Color(0.498, 0.839, 0.776, 0.92)

## 要一格一格点亮的那几件，**按读的顺序**。调用方填。
var cells: Array[CanvasItem] = []

## 给探针看：点亮了几格、光标这会儿亮着没、打完了没。
var lit := 0
var cursor_on := false
var done := false

var _t := 0.0
var _done_t := 0.0
var _cur := Rect2()


## 挂一层到 `host` 底下。
##
## `order` 是按读的顺序排好的那几个 Sprite2D（h10 h01 colon m10 m01 am），
## `unit` 是拿来当尺子的那一格（随便哪个数字位都行，取它的单格宽高）。
##
## **摆在最后一个孩子**（默认 add_child）：它只画一个小光标，压在谁上面都无所谓，
## 而摆到底下反倒可能被 MAIN MENU 那颗按钮的贴图边缘压住。
static func attach(host: Node, order: Array, unit: Sprite2D) -> Node2D:
	if host == null or order.is_empty() or unit == null:
		return null
	var n := Node2D.new()
	n.name = "seg_type"
	n.set_script(load("res://code/fx/seg_type.gd"))
	var arr: Array[CanvasItem] = []
	for c: CanvasItem in order:
		if c != null:
			arr.append(c)
	n.set("cells", arr)
	host.add_child(n)
	n.call("_measure", unit)
	return n


## 量光标该画在哪。**在 add_child 之后才能调** —— 要读 cells 的实际位置。
func _measure(unit: Sprite2D) -> void:
	# 一个数字格在屏幕上的尺寸：贴图宽 / hframes，再乘 scale
	var u := unit.texture.get_size()
	if unit.hframes > 1:
		u.x /= float(unit.hframes)
	u *= unit.scale.abs()
	# 最后一格（AM）的右边缘。Sprite2D 默认 centered，所以右边缘 = 中心 + 半宽。
	var last := cells[cells.size() - 1] as Sprite2D
	var r := Vector2.ZERO
	var top := 0.0
	if last != null and last.texture != null:
		var ls := last.texture.get_size() * last.scale.abs()
		r = last.position + Vector2(ls.x * 0.5, -ls.y * 0.5)
		top = r.y
	else:
		# 退路：没量到就贴着 unit 走，至少不会画到屏幕外面去
		r = unit.position + Vector2(u.x * 0.5, -u.y * 0.5)
		top = r.y
	_cur = Rect2(r.x + u.x * CUR_GAP, top + u.y * CUR_TOP,
			u.x * CUR_W, u.y * CUR_H)
	# 先全部灭掉，等着一格一格点。**放在这儿而不是 _ready** ——
	# 调用方是在 _ready 里先填好 frame 再 attach 的，晚一帧灭会闪一下原样。
	for c in cells:
		c.modulate.a = 0.0


func _process(dt: float) -> void:
	_t += dt
	if not done:
		# **用累加时间算"该亮到第几格"，不是每帧点一格** —— 后者的速度
		# 会跟着帧率变（同 custom_night 的连发、home_anim 的风）。
		var want := clampi(int(floor((_t - DELAY) / STEP)) + 1, 0, cells.size())
		while lit < want:
			_light(lit)
			lit += 1
		if lit < cells.size():
			return                    # 还没打完，光标先不出来
		done = true
		_done_t = _t
	var u := fmod(_t - _done_t, CUR_ON + CUR_OFF)
	var on := u < CUR_ON
	if on != cursor_on:
		cursor_on = on
		queue_redraw()                # 一秒两次，不是每帧


func _light(i: int) -> void:
	var c := cells[i]
	var tw := create_tween()
	tw.tween_property(c, "modulate:a", 1.0, LIGHT)


func _draw() -> void:
	if cursor_on:
		draw_rect(_cur, CUR_COLOR)


## 让探针（和以后可能的"跳过动画"）一步到位。
func finish() -> void:
	for c in cells:
		c.modulate.a = 1.0
	lit = cells.size()
	done = true
	_done_t = _t
