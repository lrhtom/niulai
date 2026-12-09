extends Control

## 挂在 floor4.tscn 的 `hud_top/panel` 上 —— **屏外只剩三样 + 全部键位**
##
##     房间名      你现在站在哪间屋
##     闪光灯充电   还有多久能再闪一下
##     补给提示    只在站在补给点（氧气室 air / 充电室 ste）时出现
##
## **屏幕角上那颗红色电击键删掉了**（用户令 2026-09-04）。电击只走 S 键 ——
## 一个动作两个入口，本来就是多余的；而且它一直挂在画面上，
## 在这一层唯一"永远亮着的东西"应该是电梯那颗门牌，不是一个键。
##
## 「下班」**不在这儿** —— 用户令 2026-09-04 二改：「电梯房这个地方不再需要，
## 点击直接回 start 4 楼」。所以下班是**点电梯那扇门**，
## 归 `f4_doors.gd` + `f4_floor.go()` 管，屏外不再有那颗键。
##
## ## 氧气 / 电力 / HP 三条表**不在这儿**，在平板上
##
## 用户令 2026-09-04：「将氧气、电击棒电力和豹子的 hp 放进去（平板）」。
## 所以想知道自己还剩多少气，就得按 TAB 举起平板 —— 而举着平板的那两秒
## **看不见前面**。这跟 2F 把地图只放在手机上是同一条设计：
## 信息不是免费的，读它要付时间。
##
## 屏外留下的这三样是"不该付代价的"：
##
##   房间名      不给的话玩家连自己在哪都不知道，那不是紧张是迷路
##   补给提示    站到了补给点却不知道能补，等于这个点不存在
##   闪光灯充电   空格是这一夜按得最多的键，它的反馈必须在余光里
##
## ## 键位（用户令 2026-09-04）
##
##     空格   **闪光灯** —— 闪一下全屏再淡出，这一层唯一的光。**不耗电**
##     S      **电击** —— 白幕直接显示再淡出（**扣 10% 电，全层唯一的耗电**）。
##            **空放也算**：豹拉不在这间屋照样响、照样扣电，只是没打着
##     TAB    举起 / 收起平板；举着的时候空格改成放云雀。**不耗电**
##
## 补气和充电**没有键**（用户令 2026-09-04：「充电吸氧都是鼠标移动到按钮即可」）——
## 它们是平板第三个 tab 里的两个按钮，鼠标压上去就一格一格地回。
## 平板本身也不必按键：屏幕底边那条横条鼠标一碰就升起来。
##
## 空格一键两用是故意的：**举着平板的时候你本来就看不见前面**
## （`blocks_look()`），那一刻闪光灯没有意义，正好把键让给云雀。
## 平板自己会先吃掉那一下（它在树里排在这个节点后面，
## `_unhandled_key_input` 是倒着走的），这儿再挡一道当保险。
##
## ## 补气那个键被删掉了
##
## 第一版是按 F 一下补满。用户令改成「鼠标移动到按钮即可 / 0.05 秒回一格」之后，
## 那个键**必须删掉**：留着的话它是严格更优的（一下补满 vs 按住五秒），
## 平板里那两个按钮就成了摆设。
##
## ## HUD 只有这几样
##
## 这一层的信息几乎全在画面里：门靠闪光灯照、豹拉靠云雀探、自己在哪儿靠平板。
## HUD 只留"画面里表达不出来的" —— 肺里还剩多少气、灯充好了没有、还要电几下。
##
## ## 低氧的表达有三层，缺一层都不够狠
##
##   1. 条变红            —— 看得见
##   2. 条开始一呼一吸    —— 余光也能察觉（不用一直盯着 HUD）
##   3. **整个视野蒙黑**  —— 在 `f4_eyes.gd` 里做，可见性 = 氧气 x 5
##
## 只有第 1 层的话，玩家会一直分神去瞄那个条；有了 2、3 两层就能一直看画面。

const C_OK := Color(0.588, 0.804, 0.824)      ## 青蓝：正常
const C_BACK := Color(0.086, 0.106, 0.118, 0.85)
const C_EDGE := Color(0.290, 0.408, 0.431)
const C_KEY := Color(0.910, 0.659, 0.361)     ## 琥珀：提示
const C_FLASH := Color(0.92, 0.95, 1.0)       ## 冷白：闪光灯充电条
const C_LOW := Color(0.847, 0.243, 0.227)     ## 红：没电了，这一下闪不出去

## 闪光灯充电条（屏幕像素，左上角起算）。**很细** —— 它是余光信息，
## 不该抢画面；这一层的画面本来就只有一小块是亮的。
const FBAR := Rect2(64, 84, 360, 12)

const SZ_LABEL := 26
## 提示框里的字号（英文那一档，7 的倍数）。
const SZ_ASK_T := 42          ## 标题
const SZ_ASK_B := 28          ## 正文
const SZ_ASK_K := 28          ## 两颗键
## 框有多宽。**按视口比例算不写死** —— 这一屏在宽屏下会拿到更宽的逻辑视口。
const ASK_W := 0.62
## 框内四周和各段之间留多少。高度**不写死，按内容量出来**（见 `_layout_ask`）：
## 中文正文一行、英文两行，写死一个高度必然一边空一大块、另一边压到键上。
const ASK_PAD := 46.0        ## 上下左右边距
const ASK_GAP := 26.0        ## 标题 -> 正文
const ASK_MID := 44.0        ## 正文 -> 两颗键

@onready var floor4: Node = get_tree().get_first_node_in_group("f4_floor")

var _lab_room: Label
## 提示框。**自己占一层 CanvasLayer**，不挂在 `hud_top/panel` 底下 ——
## 平板（`hud_top/tablet`）在场景里排在 panel **后面** = 画在上面，
## 挂在 panel 底下的话，举着平板时这个框会被平板整个盖住。
var _ask: CanvasLayer
var _ask_yes: Callable = Callable()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lab_room = _mk("room", Vector2(FBAR.position.x, FBAR.position.y - 52))
	if floor4 != null and floor4.has_signal(&"room_changed"):
		floor4.connect(&"room_changed", _on_room)
	I18n.locale_changed.connect(_on_locale)
	_on_locale("")


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _mk(nm: String, at: Vector2, sz: int = SZ_LABEL) -> Label:
	var l := Label.new()
	l.name = nm
	l.position = at
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_meta(&"sz", sz)
	add_child(l)
	return l


func _skin(l: Label, txt: String, col: Color) -> void:
	if l == null:
		return
	l.text = txt
	var f := I18n.ui_font()
	if f == null:
		l.remove_theme_font_override("font")
	else:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size",
			I18n.ui_font_size(int(l.get_meta(&"sz", SZ_LABEL))))
	l.add_theme_color_override("font_color", col)


# ================================================================ 场上那几个节点
func _flash() -> Node:
	return floor4.get_node_or_null(^"flash_light") if floor4 else null


func _eyes() -> Node:
	return floor4.get_node_or_null(^"eyes") if floor4 else null


func _tablet() -> Node:
	return floor4.get_node_or_null(^"hud_top/tablet") if floor4 else null


func _baozi() -> Node:
	return floor4.get_node_or_null(^"bg/baozi") if floor4 else null


# ================================================================ 键
func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_SPACE:
			# 举着平板的时候空格归云雀（平板在树里排在后面，正常情况下
			# 它已经先吃掉了）。这儿再挡一道 —— 万一以后节点顺序变了，
			# 表现会是"举着平板按空格屋子亮了一下"，很难查。
			var tb := _tablet()
			if tb != null and bool(tb.call("blocks_look")):
				return
			_do_flash()
		KEY_S:
			_do_shock()
		_:
			return
	get_viewport().set_input_as_handled()


## 闪一下。**这一层唯一的光**（用户令：不是手电筒，是按空格闪一下再淡出）。
##
## **不耗电**（用户令 2026-09-04 二改：「云雀探测和闪光灯不需要耗电」）。
## 中间那一版扣 1% —— 现在电池只喂电击棒，看路是免费的。
## 拦它的只剩 1 秒冷却（`f4_flash.recharge`）。
func _do_flash() -> void:
	var fl := _flash()
	if fl != null:
		fl.call("fire")


## 电一下（用户令 2026-09-04：「**豹子不在玩家位置也可以电击，
## 只不过是浪费电**」）。
##
## 所以这一下**永远放得出去**，只要电够、只要充好了：
##
##     白幕 + 电击声    照闪照响 —— 那是**你手里的电击棒**，跟它在不在没关系
##     扣 10% 电        照扣
##     豹拉 HP -1       **只有它真在这间屋**才掉
##
## 上一版是"它不在就整个不响、也不扣电"，那等于电击棒自己知道目标在哪儿 ——
## 而这一夜的全部难处就是**你不知道它在哪儿**。空放要付代价，"摸黑乱电"
## 才真的是个坏主意；不然玩家会一路走一路按，反正不要钱。
##
## 顺序：先看充好没有 -> 再扣电 -> 再放（白幕+声音）-> 最后看打没打着。
## 反过来的话冷却期间乱按会把电刷光而画面上什么都没有。
func _do_shock() -> void:
	if floor4 == null or not bool(floor4.call("can_fire_shock")):
		return
	if not bool(floor4.call("spend_power", floor4.call("cost", &"shock"))):
		return                          # 没电了，这一下放不出去
	floor4.call("start_shock_cd")
	# **电击棒响了就是响了** —— 空放也一样。这是它唯一的反馈，
	# 少了它玩家分不出"没电"和"没打着"。
	var e := _eyes()
	if e != null:
		e.call("shock")
	# 打没打着：豹拉在这间屋（而且它自己不在抽搐里）才掉 HP
	var b := _baozi()
	if b != null and b.has_method(&"can_shock") and bool(b.call("can_shock")):
		b.call("shock")
	_refresh()


# ================================================================ 事件
## 弹一个**提示框**：空手回电梯没工钱（用户令 2026-09-09）。
##
## `on_yes` = 玩家还是要走的时候调什么。
##
## ## 为什么是框不是飘一行字
##
## 第一版做成屏幕中下方一行红字 + "再点一次电梯就走"。字是看得见，
## 但"再点一次"是**暗规则** —— 屏幕上没有任何东西告诉玩家还有第二下，
## 而他正想做的事（回去交付）也没有一个可以点的地方。
## 换成框之后两条路都摆在脸上，选哪条是明说的。
##
## 框自己吃鼠标（`MOUSE_FILTER_STOP` 的全屏底），所以开着的时候点不到
## 后面的门 —— 不用再另外记"现在是不是正在问"。
func ask_leave(on_yes: Callable) -> void:
	if _ask != null:
		return                      # 已经开着了，别叠第二个
	_ask_yes = on_yes
	_ask = CanvasLayer.new()
	_ask.name = "ask"
	# **比 hud_top(3) 和平板都高**：举着平板的时候点电梯也要看得见这个框。
	_ask.layer = 6
	add_child(_ask)

	var scrim := ColorRect.new()
	scrim.name = "scrim"
	scrim.color = Color(0, 0, 0, 0.62)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ask.add_child(scrim)

	var box := Control.new()
	box.name = "box"
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.add_child(box)

	var pan := Panel.new()
	pan.name = "pan"
	pan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.030, 0.038, 0.045, 0.96)
	sb.border_color = C_KEY
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(10)
	pan.add_theme_stylebox_override("panel", sb)
	box.add_child(pan)

	var ti := _ask_label("t", SZ_ASK_T, C_KEY)
	var bo := _ask_label("b", SZ_ASK_B, C_OK)
	box.add_child(ti)
	box.add_child(bo)
	_ask_btn(box, "no", "F4_LEAVE_NO", C_OK)
	_ask_btn(box, "yes", "F4_LEAVE_YES", C_LOW)
	_ask_text()
	_layout_ask()
	# **下一帧再排一次**：`add_theme_font_override()` 当帧量不到新字体的
	# 高度，同一帧 `reset_size()` 拿到的是默认字体的尺寸，两颗键会错位。
	# 同 gate_accounts._open_modal 那段。
	_layout_ask.call_deferred()


func _ask_label(nm: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.name = nm
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_meta(&"sz", sz)
	l.add_theme_color_override("font_color", col)
	return l


func _ask_btn(box: Control, nm: String, key: String, col: Color) -> Button:
	var b := Button.new()
	b.name = nm
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.set_meta(&"key", key)
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.086, 0.106, 0.118, 0.9 if st == "normal" else 1.0)
		sb.border_color = col
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 30
		sb.content_margin_right = 30
		sb.content_margin_top = 14
		sb.content_margin_bottom = 14
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.pressed.connect(_on_ask.bind(nm == "yes"))
	box.add_child(b)
	return b


## 框里的字。**单独一个函数**，切语言时要原地重刷。
func _ask_text() -> void:
	if _ask == null:
		return
	var box := _ask.get_node_or_null(^"scrim/box") as Control
	if box == null:
		return
	(box.get_node(^"t") as Label).text = tr("F4_LEAVE_T")
	(box.get_node(^"b") as Label).text = tr("F4_LEAVE_WARN")
	for l in [box.get_node(^"t") as Label, box.get_node(^"b") as Label]:
		_skin(l, l.text, l.get_theme_color(&"font_color"))
	for nm in ["no", "yes"]:
		var b := box.get_node(NodePath(nm)) as Button
		b.text = tr(String(b.get_meta(&"key", "")))
		I18n.apply_font(b, SZ_ASK_K)


func _layout_ask() -> void:
	if _ask == null:
		return
	var box := _ask.get_node_or_null(^"scrim/box") as Control
	if box == null:
		return
	var vp := get_viewport_rect().size
	var w: float = minf(1500.0, vp.x * ASK_W)
	var inner := w - ASK_PAD * 2.0

	# **先量再摆。** 两颗键要 reset_size 才知道多宽多高；两行字要先给宽度，
	# autowrap 才决定得了换不换行、也才算得出高度。
	var no := box.get_node(^"no") as Button
	var yes := box.get_node(^"yes") as Button
	for b: Button in [no, yes]:
		b.size = Vector2.ZERO
		b.reset_size()
	var ti := box.get_node(^"t") as Label
	var bo := box.get_node(^"b") as Label
	ti.size = Vector2(inner, 0.0)
	bo.size = Vector2(inner, 0.0)
	var th := ti.get_minimum_size().y
	var bh := bo.get_minimum_size().y
	var kh: float = maxf(no.size.y, yes.size.y)
	var h := ASK_PAD + th + ASK_GAP + bh + ASK_MID + kh + ASK_PAD

	box.position = Vector2((vp.x - w) * 0.5, (vp.y - h) * 0.5)
	box.size = Vector2(w, h)
	(box.get_node(^"pan") as Control).size = Vector2(w, h)
	ti.position = Vector2(ASK_PAD, ASK_PAD)
	bo.position = Vector2(ASK_PAD, ASK_PAD + th + ASK_GAP)
	no.position = Vector2(ASK_PAD, h - ASK_PAD - no.size.y)
	yes.position = Vector2(w - ASK_PAD - yes.size.x, h - ASK_PAD - yes.size.y)


func _on_ask(go: bool) -> void:
	var cb := _ask_yes
	_ask_yes = Callable()
	if _ask != null:
		_ask.queue_free()
		_ask = null
	# **先把框收掉再调回调**：回调那边会淡黑切场景，框留着会跟着一起淡，
	# 看起来像"框自己飘走了"。
	if go and cb.is_valid():
		cb.call()


func _on_room(_rid: String) -> void:
	_refresh()


func _on_locale(_code: String) -> void:
	_refresh()


# ================================================================ 刷新
func _refresh() -> void:
	if floor4 == null:
		return
	var rid := String(floor4.get("room"))
	var nm := tr("F4_R_" + rid.to_upper())
	if nm == "F4_R_" + rid.to_upper():
		nm = String((floor4.call("info", rid) as Dictionary).get("name_cn", rid))
	_skin(_lab_room, nm, C_OK)
	# 提示框**正开着的时候**也要跟着换语言，不然切一次语言它就卡在旧文案上。
	_ask_text()
	_layout_ask()


# ================================================================ 每帧
func _process(_delta: float) -> void:
	queue_redraw()          # 充电条一直在动


func _draw() -> void:
	# ---- 闪光灯充电
	var fl := _flash()
	if fl == null:
		return
	draw_rect(FBAR.grow(2.0), C_BACK, true)
	var cd := float(fl.call("cooldown"))
	var full := float(fl.get("recharge"))
	var k: float = 1.0 if full <= 0.0 else clampf(1.0 - cd / full, 0.0, 1.0)
	# 充满那一下**整条发白**，没充满是暗的一段 —— 余光就能判断"能不能闪"，
	# 不用低头读数字。
	var fc := C_FLASH if k >= 1.0 else Color(C_FLASH.r, C_FLASH.g, C_FLASH.b, 0.45)
	# （中间有一版会在没电时把整条画红 —— 那时候闪一下要 1% 电。
	# 现在闪光灯不耗电了，这条永远亮得起来，那段判断跟着删了。）
	if k > 0.0:
		draw_rect(Rect2(FBAR.position, Vector2(FBAR.size.x * k, FBAR.size.y)),
				fc, true)
