extends Node2D

## 挂在 floor4.tscn 的 `hud_top/tablet` 上 —— **横着的平板**
##
## 用户令 2026-09-04（一路改过来的，按最后一版做）：
##   「平板地图」「可以使用云雀在横着的平板上探测位置」
##   「看看 2 楼平板机制，参考制作这个楼层的，并且将氧气 / 电击棒电力 /
##     豹子的 hp 放进去」
##   「左边滑进来 并且是横向手机」-> 「改为平板 并且是上下」
##   -> 「**平板是由按钮鼠标碰触触发上下**」
##   -> 「**平板里面添加帮助、数据 和 氧气电力填充 3 个 tab**」
##   -> 「**标记 充电房和氧气室位置**」
##   -> 「**只有玩家在充电房和氧气室位置才可以充电或者吸氧**」
##   -> 「**充电吸氧都是鼠标移动到按钮即可**」「**0.05 秒回一格**」
##   -> 「**添加一个 tab 交付按钮，页面只有交付两个字**，点击后如果豹子 hp = 0
##     就直接切换场景到胜利打钱画面」
##   -> 2026-09-10「**补给页面按钮删掉** 然后当玩家到达氧气室的时候场景会出现
##     补充氧气的按钮 鼠标移动上去就可以补充 …… 充电也一样」
##     —— 补给 tab 整个拆掉了，按钮搬进屋里（`code/floor4/f4_fill.gd`）。
##
## ## 举起 / 收起：鼠标碰底边那条横条（不再是按键）
##
## 抄的是值班室那台监控平板（`code/cam.gd`）—— 这栋楼里"举起一块屏"
## 本来就是这个动作，FNAF 的监控也是这么翻的。三条规矩一条都不能省：
##
##   1. **同一个位置两条横条**：收着时露 `bar_up`，举着时露 `bar_dn`。
##      鼠标不用挪地方，一路碰下去就是"举起来看一眼、放下去"。
##   2. **刚露出来的那条要先「武装」**：鼠标已经压在上面就先不认，
##      等它移开一次再说。不然翻上来的瞬间新那条正好在鼠标底下，
##      会立刻又翻回去 —— 一秒钟抽十几下。
##   3. **翻的过程中不接受输入**：状态机只在 OUT / IN 两个稳定态收事件。
##
## **两条路**：底边那条横条（碰一下就翻）和 **TAB 键**。
## 2026-09-04 用户令「取消 tab 开关面板方式」把 TAB 删过一次，横条也因此拉到了视口宽的 90%
## （BAR_W_RATIO）—— 那会儿它是唯一的入口。2026-09-12 用户令「4楼的收起放下平板保留tab」把键加回来：
## 横条上那行字（`F4_TAB_IN` / `F4_TAB_OUT`）从头到尾都写着「举起平板 / TAB」，键没了字还在，按下去没反应。
## 现在字和键对上了，横条照旧留着。
##
## ## 屏幕分两半：左边地图，右边 3 个 tab
##
##     左   地图（**一直在**）。你在哪间屋、补给点在哪儿、云雀探到它在哪儿
##     右   帮助 / 数据 / 交付 —— 三个 tab 轮着看
##
## 地图不进 tab：它是这块平板存在的理由，切走了就等于没有地图。
## 三条表（氧气 / 电力 / 豹拉 HP）在「数据」里，通关那一下在「交付」里。
## 补给**不在平板上了**：站进氧气室 / 充电室，设备上会长出按钮（f4_fill.gd）。
##
## ## 交付页上**只有「交付」两个字**（用户令）
##
## 这一页故意什么都不解释。它是这一夜的句号 —— 电满 10 次把豹拉电倒之后，
## 翻到这一页按一下，才算交上去。上一版是电满**当场**跳胜利页，
## 最后一击和结算之间没有间隙，玩家看不清自己是怎么赢的。
##
## 唯一的"状态"是这颗键**灰不灰**：豹拉还没倒（HP > 0）就按不动。
## 不写一行"还差几次" —— 那个数就在隔壁的「数据」页上，
## 而这一页答应过只有两个字。
##
## （补给「鼠标压着就回、0.05 秒一格」那一套搬去了 f4_fill.gd，规矩没变。）
##
## ## 地图上不烤任何中文
##
## `map_4f.png` 是纯线稿（`gen_map_4f.py` 出的，一个字都没烤）。
## 屋名走 Label + tr()（memory/ui-text-label-i18n）。补给点在图上是
## **圈里加十字**（氧气）和**圈里加闪电**（充电）—— 图形不是字，不用翻译，
## 而且跟屋里那两件设备身上印的是同一个符号。

enum S { OUT, SLIDE_IN, IN, SLIDE_OUT }
## 三个 tab。顺序照用户说的：帮助 / 数据 / **交付**（「添加一个 tab 交付按钮，
## 页面只有交付两个字」）。原来夹在数据和交付中间的「补给」2026-09-10 拆了。
enum T { HELP, DATA, DELIVER }

const S_ECHO := preload("res://audio/sfx/echo_ping.mp3")
const S_FLIP := preload("res://audio/sfx/cam_up_down.ogg")
const S_TAB := preload("res://audio/ui/tab_switch.ogg")

## 翻进 / 翻出用多久（秒）。跟 2F 那台同一档 —— 收起来的动作不该让人等。
const T_IN := 0.38
const T_OUT := 0.30
## 完全退出画面之后再多留一点余量。
const MARGIN := 40.0

## 云雀的冷却（秒）和"闪多久"（秒）。
##
## 用户令 2026-09-04：「**云雀冷却 3 秒足以**」。3 秒之后还能不能连着放，
## 主要看电 —— 一发 5%，一块电池 20 发，而电还要留着电豹拉。
## 跟闪光灯一样，拦它的是电不是表。
const CD := 3.0
const SHOW := 2.6

## 屏幕多大（像素）。举起来之后它盖住屏幕的大半 —— **这是想要的**：
## 举着平板就看不见前面（`blocks_look()`），想读数据就得付这两秒。
const SCREEN := Vector2(1800, 1030)
const CASE_PAD := 34.0                              ## 机身比屏幕大一圈
## 右边那一条 tab 区占多宽。地图拿剩下的。
## **600 不是 520**：帮助页是"左键名右释义"的两栏，中文字号是英文的近一倍
## （`I18n.ui_font_size` 20 -> 36），520 时释义每条都折成三行，整页装不下、
## 最后一条被云雀按钮切掉。加宽 80 px 之后地图从 1.29 缩到 1.19 倍，
## 换来的是帮助页一屏读得完。
const GAUGE_W := 600.0
const PAD := 36.0                                   ## 右栏左右内边距
const TAB_H := 58.0                                 ## tab 条高
const ECHO_H := 74.0                                ## 云雀按钮高

## 底边那条横条。收着 / 举着**同一个位置** —— 鼠标不用挪地方。
##
## **宽度按视口比例算，不写死像素**（用户令 2026-09-04「将按钮直接延长到90%」）：
## 2560 宽的视口下就是 2304。取消 TAB 键之后这条横条是**唯一**的入口，
## 越宽越不容易摸不着 —— 鼠标往下一甩就撞上，不用去找屏幕正中那一小段。
const BAR_W_RATIO := 0.90
const BAR_H := 64.0

## 机身。**必须有** —— `map_4f.png` 是透明线稿，单放的话墙线是飘在车间画面上的，
## 读作"屏幕坏了"，不读作"我举着一台平板"。
const C_CASE := Color(0.055, 0.066, 0.078, 0.985)
const C_SCREEN := Color(0.031, 0.043, 0.051, 1.0)
const C_EDGE := Color(0.910, 0.659, 0.361, 0.55)
const C_SUNK := Color(0.086, 0.106, 0.118, 0.92)    ## 凹槽 / 按钮底

const C_YOU := Color(0.35, 0.72, 1.0)         ## 你：蓝
const C_BAO := Color(0.902, 0.239, 0.208)     ## 豹拉：红
const C_O2 := Color(0.588, 0.804, 0.824)      ## 氧气：青
const C_O2_LOW := Color(0.847, 0.243, 0.227)  ## 氧气告急：红
const C_PW := Color(0.910, 0.659, 0.361)      ## 电力：琥珀
const C_DIM := Color(0.290, 0.408, 0.431)
const C_BODY := Color(0.588, 0.804, 0.824)
const C_OFF := Color(0.235, 0.286, 0.318)     ## 这儿用不了：灰

## ---- 鼠标碰到门按钮 -> 图上那一格亮起来（用户令 2026-09-05）----
##
## 「鼠标碰到前进什么地方的按钮后 地图会有方格亮起代表通向位置」，
## 而且「整个项目里面涉及这种点击式移动并且有地图的 全部带上这个功能」。
##
## 这一层尤其需要：4F 是摸黑层，门牌上写着「烘道 前段」，但**它在这张图的
## 哪一头**得先把 21 间屋对一遍。悬停一下就直接指出来，省掉那一遍。
##
## 亮的框是那间屋的 `rect`（json 里的墙心矩形，跟画这张图用的是同一份几何，
## 见 `_m2px` 那段），所以亮起来的和图上印着的必然是同一格。
## 颜色用琥珀 —— 跟门牌那行字（`f4_doors.C_CAP`）同色。
const C_LINK := Color(0.910, 0.659, 0.361)
const LINK_FILL_A := 0.20
const LINK_EDGE := 2.0
const LINK_TICK := 14.0
const LINK_PULSE := 0.9
const SZ := 26
const SZ_SMALL := 22
const SZ_BAR := 34
## 「交付」那两个字的字号。**比屏上任何字都大** —— 一夜只按一次的键，
## 大到不可能按错，也不可能找不到。
const SZ_DELIVER := 48

## 地图上给**要紧的那几间**贴名字（用户令 2026-09-04：「地图上重要地方使用
## 文字显示」）。只贴 6 间：三个补气点、一个充电点、货梯（来路和退路）、
## 报废笼（这一夜的由头）。
##
## **不是 21 间全贴** —— 全贴上就是一堆字压在墙线上，反而看不出哪儿要紧。
## 西楼梯间故意**不贴**：它现在是纯死胡同，图上没名字本身就是信息。
## 地图的价值是"一眼看出该往哪儿跑"，那就只标该跑去的地方；剩下 15 间屋
## 你走进去，屏幕左上角自然会写它叫什么。
##
## 走 `tr()` 现画，**不烤进 `map_4f.png`**（memory/ui-text-label-i18n）：
## 那张图是纯线稿一个字都没有，中英切换才不用出两张图。
const MAP_TAGS := ["air", "ste", "ele"]
## 地图标签的字号档。比表头小两档 —— 它是贴在图上的注记，不该抢地图本身。
const SZ_TAG := 14

## 视锥画多长（地图像素）。地图 1 米 ≈ 27 px，所以 54 ≈ 2 米 ——
## 够看清朝向，又不会捅进隔壁屋里让人误会"我看得到那间"。
const FOV_R := 54.0

## 氧气跌破多少开始变红 —— 跟 `f4_eyes.O2_START` 是同一条线（视野开始蒙黑）。
const O2_LOW := 0.20

@onready var floor4: Node = get_tree().get_first_node_in_group("f4_floor")
@onready var map: Sprite2D = get_node_or_null(^"map") as Sprite2D

var state: S = S.OUT
## 开着哪个 tab。**默认「数据」** —— 举平板九成是为了看还剩多少气。
var tab: T = T.DATA
var _cd := 0.0
var _show := 0.0
var _found := ""                  ## 上一发云雀探到它在哪间屋
var _sfx: AudioStreamPlayer
var _screen: Node2D               ## 屏内画的一切（地图标记 + tab 内容）
var _lab: Label
var _btn_echo: Button
var _tabs: Array[Button] = []
var _btn_deliver: Button
var _bar_up: Control
var _bar_dn: Control
var _armed: Dictionary = {}       ## 横条武装了没有（见文件头第 2 条）
var _pos_in := Vector2.ZERO
var _pos_out := 0.0
var _tw: Tween


func _ready() -> void:
	# 编辑器里摆的那个位置就是「到位」（同 2F：位置是作品内容，脚本不覆盖，
	# 见 memory/dont-fix-user-placed-transforms）。场景里没摆就退回一个默认值。
	var vp := _viewport()
	_pos_in = position
	if _pos_in == Vector2.ZERO:
		_pos_in = Vector2(vp.x * 0.5, (SCREEN.y + CASE_PAD * 2.0) * 0.5 + 70.0)
	# 收起来：整机沉到屏幕下沿以外（**算**出来的，换尺寸不用回来改）
	_pos_out = vp.y + (SCREEN.y + CASE_PAD * 2.0) * 0.5 + MARGIN
	position = Vector2(_pos_in.x, _pos_out)

	_fit_map()
	_build_case()
	_build_screen()
	_build_tabs()
	_build_deliver()
	_build_bars()

	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx"
	add_child(_sfx)

	I18n.locale_changed.connect(_on_locale)
	_enter(S.OUT)
	_on_locale("")


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _viewport() -> Vector2:
	# **不用 get_viewport_rect()** —— headless 下它永远是 64x64
	# （memory/godot-verify-loop），平板会缩到看不见。走 ProjectSettings。
	return Vector2(
			float(ProjectSettings.get_setting(
					"display/window/size/viewport_width", 2560)),
			float(ProjectSettings.get_setting(
					"display/window/size/viewport_height", 1600)))


# ================================================================ 屏幕分区
func _map_rect() -> Rect2:
	## 屏幕左边留给地图的那一块（这个节点的局部坐标）。
	var half := SCREEN * 0.5
	return Rect2(-half, Vector2(SCREEN.x - GAUGE_W, SCREEN.y))


func _gauge_rect() -> Rect2:
	## 屏幕右边那一栏（tab 条 + tab 内容 + 云雀按钮）。
	var half := SCREEN * 0.5
	return Rect2(Vector2(half.x - GAUGE_W, -half.y), Vector2(GAUGE_W, SCREEN.y))


func _tabbar_rect() -> Rect2:
	var g := _gauge_rect()
	return Rect2(Vector2(g.position.x + PAD, g.position.y + 18.0),
			Vector2(g.size.x - PAD * 2.0, TAB_H))


func _body_rect() -> Rect2:
	## tab 内容那一块：tab 条底下、云雀按钮上面。
	var g := _gauge_rect()
	var top := _tabbar_rect().end.y + 26.0
	var bot := g.end.y - ECHO_H - 44.0
	return Rect2(Vector2(g.position.x + PAD, top),
			Vector2(g.size.x - PAD * 2.0, bot - top))


func _fit_map() -> void:
	if map == null:
		return
	map.centered = true
	var t := map.texture
	if t == null:
		return
	# 地图**等比缩放，别拉伸** —— 这张图的价值就在于"一米是一米"
	# （PPM 钉死 23，见 gen_map_4f.py），拉伸之后墙的比例就不对了。
	var r := _map_rect()
	var k: float = minf((r.size.x - 40.0) / t.get_width(),
			(r.size.y - 40.0) / t.get_height())
	map.scale = Vector2(k, k)
	map.position = r.get_center()


# ================================================================ 建
func _build_case() -> void:
	# 机身画在**最底下**：Node2D 的子节点按顺序画，所以建完要挪到 0 号位。
	var case := Node2D.new()
	case.name = "case"
	add_child(case)
	move_child(case, 0)
	case.draw.connect(_draw_case.bind(case))
	case.queue_redraw()


func _build_screen() -> void:
	_screen = Node2D.new()
	_screen.name = "screen"
	add_child(_screen)
	_screen.draw.connect(_draw_screen)

	_lab = Label.new()
	_lab.name = "cap"
	_lab.position = Vector2(_map_rect().position.x + 24.0, SCREEN.y * 0.5 - 54.0)
	_lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lab)

	var g := _gauge_rect()
	_btn_echo = _mk_button("echo",
			Rect2(Vector2(g.position.x + PAD, g.end.y - ECHO_H - 44.0),
					Vector2(g.size.x - PAD * 2.0, ECHO_H)))
	_btn_echo.pressed.connect(ping)


func _build_tabs() -> void:
	# 三个 tab 按钮。**平分一整条** —— 宽度一样意味着"这三样地位相同"，
	# 谁也不是主菜单谁也不是附属。
	var r := _tabbar_rect()
	var n := T.size()
	var w := (r.size.x - (n - 1) * 8.0) / float(n)
	for i in n:
		var b := _mk_button("tab%d" % i,
				Rect2(Vector2(r.position.x + i * (w + 8.0), r.position.y),
						Vector2(w, r.size.y)), SZ_SMALL)
		b.pressed.connect(_pick.bind(i as T))
		_tabs.append(b)


## 交付页：**整块 body 就是一颗键**，上面只有「交付」两个字（用户令）。
##
## 做得这么大是因为它一夜只按一次 —— 一夜里唯一不该按错、也不该找不到的键。
func _build_deliver() -> void:
	var r := _body_rect()
	_btn_deliver = _mk_button("deliver", r, SZ_DELIVER)
	_btn_deliver.pressed.connect(_do_deliver)


## 按下去。交不交得成由 `f4_floor.deliver()` 说了算（它查豹拉 HP）——
## **判断不在这儿**：那是这一层的规则，平板只是那颗键。
func _do_deliver() -> void:
	if floor4 != null:
		floor4.call("deliver")


func _mk_button(nm: String, rect: Rect2, sz: int = SZ) -> Button:
	var b := Button.new()
	b.name = nm
	# **一颗都不许拿键盘焦点**（用户 2026-09-12 报的 bug：「4 楼有些按钮会被空格触发」）。
	#
	# Godot 的 `BaseButton.focus_mode` 默认是 `FOCUS_ALL`：鼠标点一下就拿到焦点，
	# 之后**每一次空格**都会经 `ui_accept` 再按它一遍。而这一层的空格另有主人
	# （举着平板时是云雀，收着时是闪光灯）—— 于是「点一下页签，再按空格放云雀」
	# 会把那颗页签一起按了。最贵的是这两颗：
	#
	#     deliver   豹拉 HP 归零之后它是可用的 -> 空格 = 提前交付、这一夜当场结束
	#     echo      本来就该响应空格，但连按会变成"按一下放两发"
	#
	# 同一条坑 boss 战那边也踩过（`boss_monitor` 举 / 放那两条也设了 FOCUS_NONE）。
	# 这一屏全靠鼠标，没有键盘导航要保，所以一律关掉。
	b.focus_mode = Control.FOCUS_NONE
	b.position = rect.position
	b.size = rect.size
	# 按钮**不用 Godot 的默认灰皮**：这一屏是"平板上的键"，灰按钮会读成调试界面。
	# 深底 + 琥珀细边，跟这栋楼别处的按钮一套。
	# **必须用数组字面量 `[...]`**：GDScript 没有元组，写成 `("a","b")`
	# 会在逗号处直接 Parse Error，而且整个脚本静默不加载。
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.086, 0.106, 0.118, 0.95 if st == "normal" else 1.0)
		sb.border_color = C_EDGE if st == "normal" else Color(0.910, 0.659, 0.361)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", Color(0.910, 0.659, 0.361))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.86, 0.62))
	b.add_theme_color_override("font_disabled_color", C_OFF)
	b.set_meta(&"sz", sz)
	add_child(b)
	return b


func _build_bars() -> void:
	# 底边那两条横条。**挂到父节点上**（跟平板本体分开）——
	# 平板滑出画面时"举起"那条得留在屏幕上，不然玩家没有任何入口。
	#
	# **必须 call_deferred**：这会儿父节点（hud_top）正在建自己的子节点，
	# 直接 add_child 会被 Godot 拒掉并打一行「Parent node is busy setting up
	# children」—— 而且**只是打错误不抛异常**，表现是"底下那条横条凭空消失"。
	var host := get_parent()
	if host == null:
		return
	var vp := _viewport()
	var bw := vp.x * BAR_W_RATIO
	var rect := Rect2(Vector2((vp.x - bw) * 0.5, vp.y - BAR_H - 10.0),
			Vector2(bw, BAR_H))
	_bar_up = _mk_bar("tab_raise", rect, true)
	_bar_dn = _mk_bar("tab_lower", rect, false)
	host.add_child.call_deferred(_bar_up)
	host.add_child.call_deferred(_bar_dn)


func _mk_bar(nm: String, rect: Rect2, up: bool) -> Control:
	var c := Control.new()
	c.name = nm
	c.position = rect.position
	c.size = rect.size
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	var l := Label.new()
	l.name = "cap"
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(l)
	c.draw.connect(_draw_bar.bind(c))
	# 武装/解除：鼠标从上次翻转结束起就没离开过的话，这条不认（见文件头第 2 条）
	_armed[c] = true
	c.mouse_exited.connect(func() -> void: _armed[c] = true)
	c.mouse_entered.connect(_on_bar.bind(up, c))
	return c


# ================================================================ 举起 / 收起
## 鼠标碰到横条（用户令 2026-09-04：「平板是由按钮鼠标碰触触发上下」）。
func _on_bar(up: bool, who: Control) -> void:
	if not bool(_armed.get(who, false)):
		return                       # 还没武装：鼠标从上次翻转结束起就没离开过
	if up:
		raise()
	else:
		lower()


## **TAB 收放平板**（用户令 2026-09-12「4楼的收起放下平板保留tab」；2026-09-04 删过一次，见文件头）。
## 底边那条横条照旧管用，两条路都在。想在代码/探针里开关平板，直接调 `toggle()` / `raise()` / `lower()`。
##
## **TAB 走 `_input` 而不是 `_unhandled_key_input`**：平板上那几颗键（三个页签 / 云雀 / 交付）是能拿焦点的，
## 焦点一落在按钮上，TAB 就先被 Godot 的「跳到下一个焦点」吃掉 —— 键会时灵时不灵。`_input` 在界面之前，
## 吃掉之后焦点也不会跳。别的键照旧走 `_unhandled_key_input`（焦点在控件上时该归控件）。
## 工程里没有 InputMap（project.godot 没有 [input] 段），所以认 keycode。
func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or k.keycode != KEY_TAB:
		return
	get_viewport().set_input_as_handled()
	toggle()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode == KEY_SPACE and state == S.IN:
		# 举着的时候空格改放云雀。收着的时候空格归闪光灯（f4_hud 处理）——
		# 这儿**必须限定 state == IN**，不然收着的时候也会被吃掉，
		# 表现是"按空格屋子不亮"，而且完全看不出为什么。
		ping()
		get_viewport().set_input_as_handled()


func raise() -> void:
	if state == S.OUT:
		_move(S.SLIDE_IN, _pos_in.y, T_IN, Tween.TRANS_BACK, Tween.EASE_OUT, S.IN)


func lower() -> void:
	if state == S.IN:
		_move(S.SLIDE_OUT, _pos_out, T_OUT, Tween.TRANS_CUBIC, Tween.EASE_IN, S.OUT)


func toggle() -> void:
	# 翻的过程中按不动：状态机只在 OUT / IN 两个稳定态接受输入。
	# 中途反向要处理 tween 打架，而这个动作只有 0.3 秒，不值当。（同 2F）
	if state == S.OUT:
		raise()
	elif state == S.IN:
		lower()


## **动的是 y 不是 x**（用户令：改成上下）。翻上来用 TRANS_BACK ——
## 到位时会轻轻过冲再回弹，读作"举起来顿了一下"；收下去用 CUBIC 直接沉，
## 不回弹：放下东西不该有弹簧感。
func _move(during: S, to_y: float, dur: float, trans: Tween.TransitionType,
		ease: Tween.EaseType, after: S) -> void:
	_enter(during)
	_sfx.stream = S_FLIP
	_sfx.play()
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "position:y", to_y, dur).set_trans(trans).set_ease(ease)
	_tw.finished.connect(func() -> void: _enter(after))


func _enter(s: S) -> void:
	state = s
	# **翻到位之后才亮屏**（同 2F 的 map 显隐）：滑动过程中只看得见机身。
	# 半路就把地图和三条表画出来，读起来像屏幕在被拖着走。
	var lit := s == S.IN
	if map != null:
		map.visible = lit
	if _screen != null:
		_screen.visible = lit
	if _lab != null:
		_lab.visible = lit
	if _btn_echo != null:
		_btn_echo.visible = lit
	for b in _tabs:
		b.visible = lit
	_sync_tab_vis()
	# 停下来的两个状态把位置钉死，免得 tween 被中途 kill 之后停在半路
	if s == S.OUT:
		position.y = _pos_out
	elif s == S.IN:
		position.y = _pos_in.y
	_sync_bars()


## 底下那两条横条谁该露出来 + 刚露出来的那条要重新武装。
##
## **重新露出来时必须重算武装**：条子被藏起来的时候 Godot 会补发一个
## mouse_exited（把它武装上了），可鼠标其实一动没动 —— 不重算的话，
## 平板刚翻上来玩家随便挪一下鼠标就会立刻又翻下去。（同 cam.gd）
func _sync_bars() -> void:
	_show_bar(_bar_up, state == S.OUT)
	_show_bar(_bar_dn, state == S.IN)


func _show_bar(b: Control, want: bool) -> void:
	if b == null or b.visible == want:
		return
	b.visible = want
	if want:
		_armed[b] = not b.get_global_rect().has_point(b.get_global_mouse_position())
	b.queue_redraw()


# ================================================================ tab
func _pick(t: T) -> void:
	if tab == t:
		return
	tab = t
	_sfx.stream = S_TAB
	_sfx.play()
	_sync_tab_vis()
	_on_locale("")


func _sync_tab_vis() -> void:
	if _btn_deliver != null:
		_btn_deliver.visible = state == S.IN and tab == T.DELIVER
	for i in _tabs.size():
		var b := _tabs[i]
		var sel := i == int(tab)
		var sb := b.get_theme_stylebox("normal") as StyleBoxFlat
		if sb != null:
			sb.bg_color = Color(0.145, 0.118, 0.075, 1.0) if sel \
					else Color(0.086, 0.106, 0.118, 0.95)
			sb.border_color = Color(0.910, 0.659, 0.361) if sel else C_EDGE
		b.add_theme_color_override("font_color",
				Color(1.0, 0.86, 0.62) if sel else C_DIM)


# ================================================================ 云雀
## 放一发。返回真表示**真的放出去了**（冷却中 / 没举起来 / 没电都算没放）。
##
## 只在真放出去那一下响 —— 早退的两条路一声不出。它们本来就没放出波，
## 给声音等于说"放了"。（跟 f3_echo.gd 的规矩一致。）
func ping() -> bool:
	if state != S.IN or _cd > 0.0 or floor4 == null:
		return false
	# **不耗电**（用户令 2026-09-04 二改：「云雀探测和闪光灯不需要耗电」）。
	# 中间那一版扣 5% —— 现在电池只喂电击棒，找它是免费的，
	# 拦它的只剩那 3 秒冷却。
	_cd = CD
	_show = SHOW
	_sfx.stream = S_ECHO
	_sfx.play()
	# **瘫痪了就探不到**（用户令 2026-09-04：「让监控也无法探测它，
	# 毕竟已经成功瘫痪了」）。波照样放出去、照样响 —— 只是回来是空的，
	# 而"空的"本身就是消息：它躺下了，该去交付了。
	var b: Node = floor4.get_node_or_null(^"bg/baozi")
	var down: bool = b == null or int(b.get("hp")) <= 0
	_found = "" if down else String(b.get("room"))
	return true


func can_ping() -> bool:
	return state == S.IN and _cd <= 0.0 and floor4 != null


# ================================================================ 每帧
func _process(delta: float) -> void:
	_cd = maxf(0.0, _cd - delta)
	if _show > 0.0:
		_show = maxf(0.0, _show - delta)
	if _screen != null and _screen.visible:
		_screen.queue_redraw()
		_caption()
	if _btn_echo != null and _btn_echo.visible:
		_btn_echo.disabled = not can_ping()
	# 豹拉还没电倒 -> 交付键灰着。**灰掉不是加字**：这一页答应过只有两个字，
	# 而一颗按下去什么都不发生的键会被读成"这游戏坏了"。
	if _btn_deliver != null and _btn_deliver.visible:
		_btn_deliver.disabled = floor4 == null or not bool(floor4.call("can_deliver"))


# ================================================================ 画
## 米 -> 地图像素 -> 这个节点的局部坐标。
## 换算的两个数（`ppm` / `origin`）在 rooms.json 里，由 `export_f4_meta.py`
## 直接从 `gen_map_4f.py` 抄过来 —— **不许在这儿再写一遍**，
## 抄错的表现是"点飘在墙里"，而且只在楼层边上才看得出来。
func _m2px(mx: float, my: float) -> Vector2:
	if floor4 == null or map == null:
		return Vector2.ZERO
	var mp: Dictionary = (floor4.get("meta") as Dictionary).get("map", {})
	var ppm := float(mp.get("ppm", 23.0))
	var org: Array = mp.get("origin", [52, 62])
	var w := float(mp.get("w", 960))
	var h := float(mp.get("h", 760))
	var px := Vector2(float(org[0]) + mx * ppm, float(org[1]) + my * ppm)
	# 地图贴图是居中的：减去半张图、乘缩放，再加上它自己在屏上的位置
	return (px - Vector2(w, h) * 0.5) * map.scale + map.position


func _room_center_px(rid: String) -> Vector2:
	var r: Dictionary = floor4.call("info", rid) if floor4 else {}
	var c: Array = r.get("center", [0, 0])
	return _m2px(float(c[0]), float(c[1]))


## 一间屋在图上占的方框（本节点局部坐标）。走的是跟 `_room_center_px`
## 同一条换算，只是把两个角点都过一遍 `_m2px`。
func _room_rect_px(rid: String) -> Rect2:
	var r: Dictionary = floor4.call("info", rid) if floor4 else {}
	var q: Array = r.get("rect", [])
	if q.size() < 4:
		return Rect2()
	var a := _m2px(float(q[0]), float(q[1]))
	var b := _m2px(float(q[2]), float(q[3]))
	return Rect2(a, b - a)


## 鼠标压着的那扇门，在图上对应的一格。理由见 C_LINK 那段。
##
## 画**填充 + 边框 + 四角括号**三样：这块屏很暗，单画一条框看不见；
## 填充负责"这一块变了"，四角括号负责"这是被选中的一格"
## （跟屏幕上门标那个方框是同一个视觉语言）。
func _draw_link() -> void:
	if floor4 == null:
		return
	var doors: Variant = floor4.get("doors")
	if not (doors is Node) or not (doors as Node).has_method(&"hovered_to"):
		return
	var to := String((doors as Node).call("hovered_to"))
	if to.is_empty():
		return
	var box := _room_rect_px(to)
	if box.size == Vector2.ZERO:
		return
	var k := 0.62 + 0.38 * (0.5 + 0.5 * sin(
			Time.get_ticks_msec() / 1000.0 * TAU / LINK_PULSE))
	var c := C_LINK
	_screen.draw_rect(box, Color(c.r, c.g, c.b, LINK_FILL_A * k), true)
	_screen.draw_rect(box, Color(c.r, c.g, c.b, k), false, LINK_EDGE)
	var t := minf(LINK_TICK, minf(box.size.x, box.size.y) * 0.4)
	var cc := Color(c.r, c.g, c.b, minf(1.0, k + 0.2))
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var o := box.get_center() + Vector2(
					sx * box.size.x * 0.5, sy * box.size.y * 0.5)
			_screen.draw_line(o, o - Vector2(sx * t, 0.0), cc, LINK_EDGE + 1.5)
			_screen.draw_line(o, o - Vector2(0.0, sy * t), cc, LINK_EDGE + 1.5)


## 机身：一块不透明的板 + 一圈琥珀边 + 屏幕底色 + 顶上一条听筒缝。
## **不做成贴图**：尺寸要跟 `SCREEN` 一起走，做成图就得每次改尺寸都重出一张。
func _draw_case(node: Node2D) -> void:
	var half := SCREEN * 0.5
	var body := Rect2(-half - Vector2(CASE_PAD, CASE_PAD),
			SCREEN + Vector2(CASE_PAD, CASE_PAD) * 2.0)
	node.draw_rect(body, C_CASE, true)
	node.draw_rect(body, C_EDGE, false, 2.0)
	node.draw_rect(Rect2(-half, SCREEN), C_SCREEN, true)
	node.draw_rect(Rect2(-half, SCREEN), Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, 0.28),
			false, 1.0)
	# 听筒缝：机身上唯一的"这是台平板"的记号
	node.draw_rect(Rect2(-46.0, -half.y - CASE_PAD * 0.62, 92.0, 5.0),
			Color(0.290, 0.408, 0.431, 0.7), true)
	# 地图区和右栏之间那条分隔线
	var gx := _gauge_rect().position.x
	node.draw_line(Vector2(gx, -half.y + 18.0), Vector2(gx, half.y - 18.0),
			Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, 0.35), 2.0)


func _draw_screen() -> void:
	_draw_marks()
	match tab:
		T.HELP:
			_draw_help()
		T.DATA:
			_draw_gauges()
		T.DELIVER:
			pass          # 整页就是那颗键，`_screen` 上一笔都不画


# ---------------------------------------------------------------- 地图标记
func _draw_marks() -> void:
	if floor4 == null:
		return
	# **画在最底下**：它比补给点、比"你在这"都低一级，谁都不该被它盖住
	_draw_link()
	var meta: Dictionary = floor4.get("meta") as Dictionary
	# ---- 补给点：地图上本来就烤了符号（氧气是圈+十字、充电是圈+闪电），
	# 这一层是给它加一个会呼吸的环。
	#
	# **已经用不上的那个不呼吸**：氧气到 50% 了，楼梯间那两个 45% 的点
	# 就再也帮不上忙 —— 环暗下去，一眼就知道"这两个别跑了"。
	# 这条信息是数据自己长出来的，不用另写规则。
	var o2 := float(floor4.get("o2"))
	for rid_any in (meta.get("o2", {}) as Dictionary).keys():
		var rid := String(rid_any)
		var cap := float((meta.get("o2", {}) as Dictionary).get(rid, 0.0))
		_supply_ring(_room_center_px(rid), C_O2, o2 < cap - 0.001)
	var pw := float(floor4.get("power"))
	for rid_any2 in (meta.get("power", {}) as Dictionary).keys():
		var rid2 := String(rid_any2)
		var cap2 := float((meta.get("power", {}) as Dictionary).get(rid2, 0.0))
		_supply_ring(_room_center_px(rid2), C_PW, pw < cap2 - 0.001)
	_draw_tags()
	# ---- 你在这儿：视锥 + 蓝点 + 一圈
	var you := String(floor4.get("room"))
	if you != "":
		var p := _room_center_px(you)
		_draw_facing(p, you)          # **先画视锥**，点压在它上面
		_screen.draw_circle(p, 9.0, C_YOU)
		_screen.draw_arc(p, 16.0, 0.0, TAU, 24,
				Color(C_YOU.r, C_YOU.g, C_YOU.b, 0.55), 2.0)
	# ---- 上一发云雀探到的那间屋：红，会**淡出**
	#
	# 淡出不是装饰：它表达"这是几秒钟**之前**的位置"。常亮的话玩家会当成
	# 实时追踪，而豹拉一直在动 —— 追着一个过期的点跑却以为是实时的，
	# 那不是紧张是被骗。
	if _show > 0.0 and _found != "":
		var a: float = clampf(_show / SHOW, 0.0, 1.0)
		var p2 := _room_center_px(_found)
		var col := Color(C_BAO.r, C_BAO.g, C_BAO.b, a)
		_screen.draw_circle(p2, 11.0, col)
		_screen.draw_arc(p2, 16.0 + (1.0 - a) * 22.0, 0.0, TAU, 28, col, 3.0)


## 你正朝哪儿（用户令 2026-09-04：「地图会显示玩家朝向」）。
##
## ## 角度是问来的，不是估的
##
## `floor2_player` 早就把这两个开出去了，注释里就写着"小地图上的视锥要照这个
## 画才不骗人"：
##
##     current_yaw()   现在朝向**图上**哪个角度（0 = 全景的正中）
##     screen_fov()    屏幕一次看到多少度（缩放 2 时是 160 度，不是常量）
##
## 图上角度要减掉这间屋的 `heading` 才是**房间局部方位** —— 每间屋的全景
## 正中对着哪儿是渲染时按"哪个朝向不会把门切到接缝上"定的（HEADING_LOCK），
## 21 间屋各不相同。这一步是 `f4_baozi._place()` 那条式子的反函数：
##
##     _place:  全景角度 = atan2(局部x, 局部y) + heading
##     这儿:    局部方位 = 图上角度 - heading
##
## 再换到地图坐标：局部 +y 是**北**（build_f4 的 `_wp` 里 "N" = +y），
## 而地图 +y 是**南**（图像坐标 y 向下）—— 所以 y 要翻个号。
##
##     地图方向 = (sin θ, -cos θ)
##
## ## 为什么画的是扇形不是箭头
##
## 160 度是真的很宽 —— 画成箭头会让玩家以为自己只看得见一条线，
## 于是白白多转好几次头。扇形淡淡地铺开是实情：**这一眼能看到这么多**。
## 中间那个实心箭头才是"正对着哪儿"，两件事分两个记号说。
func _draw_facing(p: Vector2, rid: String) -> void:
	var cam := floor4.get_node_or_null(^"f4_player")
	if cam == null or not cam.has_method(&"current_yaw"):
		return
	var head := float((floor4.call("info", rid) as Dictionary).get("heading", 0.0))
	var th := deg_to_rad(float(cam.call("current_yaw")) - head)
	var half := deg_to_rad(clampf(float(cam.call("screen_fov")), 10.0, 200.0) * 0.5)
	var d := Vector2(sin(th), -cos(th))
	# ---- 扇形：一眼能看到这么宽
	var pts := PackedVector2Array([p])
	var n := 20
	for i in n + 1:
		var a: float = th - half + 2.0 * half * float(i) / float(n)
		pts.append(p + Vector2(sin(a), -cos(a)) * FOV_R)
	_screen.draw_colored_polygon(pts, Color(C_YOU.r, C_YOU.g, C_YOU.b, 0.13))
	# 两条边界线 —— 只有填充的话，扇形在密的墙线上会看不出边在哪儿
	for sgn in [-1.0, 1.0]:
		var a2: float = th + sgn * half
		_screen.draw_line(p, p + Vector2(sin(a2), -cos(a2)) * FOV_R,
				Color(C_YOU.r, C_YOU.g, C_YOU.b, 0.34), 1.5)
	# ---- 正对着哪儿：一个实心箭头，压在圈外面
	var s := Vector2(d.y, -d.x)
	_screen.draw_colored_polygon(PackedVector2Array([
			p + d * 34.0, p + d * 15.0 + s * 8.5, p + d * 15.0 - s * 8.5]), C_YOU)


## 给要紧的那几间贴名字。见 `MAP_TAGS` 的说明。
##
## 补给点的字贴在环**底下**（环半径 20），货梯和报废笼没有环，贴在正中。
## 每条字底下垫一块暗底：地图是白墙线，字直接压上去会被墙线切碎。
func _draw_tags() -> void:
	var f := _font()
	if f == null or floor4 == null:
		return
	var meta: Dictionary = floor4.get("meta") as Dictionary
	var o2: Dictionary = meta.get("o2", {})
	var pw: Dictionary = meta.get("power", {})
	var sz := I18n.ui_font_size(SZ_TAG)
	var h := f.get_height(sz)
	for rid in MAP_TAGS:
		var txt := tr("F4_M_" + String(rid).to_upper())
		if txt == "" or txt.begins_with("F4_M_"):
			continue
		# 颜色按**它给你什么**分：氧气青、电力琥珀、别的暗 ——
		# 跟右栏那两条表、跟环的颜色是同一套，不用再学一遍。
		var col := C_DIM
		if o2.has(rid):
			col = C_O2
		elif pw.has(rid):
			col = C_PW
		var p := _room_center_px(String(rid))
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		var dy: float = 30.0 if (o2.has(rid) or pw.has(rid)) else -h * 0.5
		var at := Vector2(p.x - w * 0.5, p.y + dy)
		_screen.draw_rect(Rect2(at - Vector2(6.0, 2.0),
				Vector2(w + 12.0, h + 4.0)), Color(0.031, 0.043, 0.051, 0.82), true)
		_screen.draw_string(f, Vector2(at.x, at.y + f.get_ascent(sz)), txt,
				HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


func _supply_ring(p: Vector2, col: Color, useful: bool) -> void:
	if useful:
		var a: float = 0.45 + 0.25 * sin(Time.get_ticks_msec() * 0.0016)
		_screen.draw_circle(p, 20.0, Color(col.r, col.g, col.b, a * 0.30))
		_screen.draw_arc(p, 20.0, 0.0, TAU, 26, col, 2.5)
	else:
		_screen.draw_arc(p, 20.0, 0.0, TAU, 26,
				Color(col.r, col.g, col.b, 0.22), 1.5)


# ---------------------------------------------------------------- 数据 tab
## 三条表（用户令 2026-09-04：氧气 / 电击棒电力 / 豹子的 hp）。
##
## 三条**长得不一样**是故意的：
##   氧气    连续条 + 两道刻度（45% 补气上限、20% 视野开始黑）
##   电力    切成 10 格 —— 一格 1%x10，也就是"还能电几下"
##   HP      10 颗点 —— 整数，画成条会让人以为它是连续掉血的
## 一眼扫过去就知道哪条是哪条，不用读字。
func _draw_gauges() -> void:
	if floor4 == null:
		return
	var r := _body_rect()
	var x := r.position.x
	var w := r.size.x
	var y := r.position.y
	var th := _lh(22)                   ## 表头行高（中文 36 / 英文 22）
	var gap := maxf(26.0, th * 0.7)     ## 两组之间留多少 —— 跟字号一起走

	# ---- 氧气
	var o2 := float(floor4.get("o2"))
	var low := o2 <= O2_LOW
	var c_o2 := C_O2_LOW if low else C_O2
	_title(x, y, tr("F4_O2"), C_DIM)
	_num(x + w, y, "%d%%" % int(round(o2 * 100.0)), c_o2)
	y += th + 8.0
	_bar(x, y, w, 30.0, o2, c_o2)
	# 一道刻度：20%，视野从这儿开始发黑。
	# （原来还有一道 45% —— 楼梯间那两个半瓶点的上限。用户令 2026-09-04
	# 把半瓶点取消了，氧气只剩一个 100% 的氧气室，那道线跟着删。）
	var tx: float = x + w * O2_LOW
	_screen.draw_line(Vector2(tx, y - 5.0), Vector2(tx, y + 35.0),
			Color(C_PW.r, C_PW.g, C_PW.b, 0.8), 2.0)
	y += 30.0 + gap

	# ---- 电力：切成"还能电几下"那么多格
	var pw := float(floor4.get("power"))
	# 一次电击多少电**问 floor4 要**，别在这儿抄一个数（见 f4_floor.cost）
	var cost: float = float(floor4.call("cost", &"shock"))
	var seg := maxi(1, int(round(1.0 / maxf(cost, 0.01))))
	_title(x, y, tr("F4_POWER"), C_DIM)
	_num(x + w, y, "%d%%" % int(round(pw * 100.0)),
			C_O2_LOW if pw < cost else C_PW)
	y += th + 8.0
	var sw := (w - (seg - 1) * 6.0) / float(seg)
	for i in seg:
		var lo := float(i) / float(seg)
		var fill: float = clampf((pw - lo) * float(seg), 0.0, 1.0)
		var rr := Rect2(x + i * (sw + 6.0), y, sw, 26.0)
		_screen.draw_rect(rr, C_SUNK, true)
		_screen.draw_rect(rr, Color(C_PW.r, C_PW.g, C_PW.b, 0.35), false, 2.0)
		if fill > 0.0:
			_screen.draw_rect(Rect2(rr.position, Vector2(rr.size.x * fill, rr.size.y)),
					C_PW, true)
	y += 26.0 + 18.0
	# 一格是什么 —— 电池现在只喂电击棒这一样，所以这行说的就是它。
	# **按栏宽换行**：英文这句比中文长一倍，写死一行会画到机身外面（见 _small_wrap）。
	y += _small_wrap(x, y, w, tr("F4_COST") % int(round(cost * 100.0)), C_DIM) + gap

	# ---- 豹拉 HP：10 颗点
	var b: Node = floor4.get_node_or_null(^"bg/baozi")
	var hp: int = int(b.get("hp")) if b != null else 10
	var mx: int = int(b.call("hp_max")) if b != null else 10
	_title(x, y, tr("F4_HP"), C_DIM)
	_num(x + w, y, "%d/%d" % [hp, mx], C_BAO)
	y += th + 14.0
	var pr := 11.0
	var step := (w - pr * 2.0) / float(maxi(1, mx - 1))
	for i in mx:
		var p := Vector2(x + pr + i * step, y + pr)
		if i < hp:
			_screen.draw_circle(p, pr, C_BAO)
		else:
			_screen.draw_arc(p, pr, 0.0, TAU, 18,
					Color(C_BAO.r, C_BAO.g, C_BAO.b, 0.30), 2.0)


# ---------------------------------------------------------------- 帮助 tab
## 一句目标 + 键位表 + 三条规则。
##
## 键位做成**左键右义的两栏**，不是一段话 —— 玩家翻到这一页是来查
## "那个键是干嘛的"。但最上面那句是例外：它答的是"我到底该干嘛"，
## 所以单独一行、亮色、压在所有键位前面。
func _draw_help() -> void:
	var r := _body_rect()
	var x := r.position.x
	var y := r.position.y
	var th := _lh(20)
	# ---- **这一夜要干什么**（用户令 2026-09-04：「在帮助里面说明我们的目标是
	# 瘫痪豹子使其可以乖乖接受调查」）。
	#
	# 摆在最上面、用亮色 —— 它是目标，不是操作说明。翻到这一页的人
	# 十有八九是想搞清楚"我到底该干嘛"，那句话就该是第一眼看见的。
	y += _wrap(x, y, r.size.x, tr("F4_HELP_GOAL"), C_BODY) + 14.0
	_screen.draw_line(Vector2(x, y), Vector2(x + r.size.x, y),
			Color(C_PW.r, C_PW.g, C_PW.b, 0.45), 1.0)
	y += 18.0
	# 左栏宽 = **量出来的最长那个键名** + 框内边距 + 到正文的间距。
	# 写死一个比例的话，中文那几个键名（「底边横条」4 个字 x 36 px）会顶出框外，
	# 而英文（"BOTTOM BAR"）又浪费半栏 —— 量一遍两边都对。
	var f := _font()
	var ksz := I18n.ui_font_size(20)
	var kw := 0.0
	for i in range(1, 6):
		kw = maxf(kw, f.get_string_size(tr("F4_HELP_K%d" % i),
				HORIZONTAL_ALIGNMENT_LEFT, -1, ksz).x)
	kw += 44.0
	for i in range(1, 6):
		# 键名装在一个框里 —— 一眼分得出"这是要按的东西"
		var box := Rect2(x, y - 4.0, kw - 24.0, th + 8.0)
		_screen.draw_rect(box, C_SUNK, true)
		_screen.draw_rect(box, Color(C_PW.r, C_PW.g, C_PW.b, 0.45), false, 2.0)
		_small(x + 10.0, y, tr("F4_HELP_K%d" % i), C_PW)
		var h := _wrap(x + kw, y, r.size.x - kw, tr("F4_HELP_D%d" % i), C_BODY)
		y += maxf(th, h) + 13.0
	y += 8.0
	_screen.draw_line(Vector2(x, y), Vector2(x + r.size.x, y),
			Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.5), 1.0)
	y += 18.0
	for k in ["F4_HELP_O2", "F4_HELP_PW", "F4_HELP_FILL"]:
		y += _wrap(x, y, r.size.x, tr(k), C_DIM) + 9.0


# ---------------------------------------------------------------- 画字
func _font() -> Font:
	return I18n.ui_font()


## 一行字有多高。**必须现场量，不能拿 base 当高度用** ——
## `I18n.ui_font_size()` 会把英文那一档换算成中文那一档（20 -> 36，见 i18n.gd），
## 中英差着近一倍。按 base 排版的话，中文界面下每一行都会压到下一行身上。
## 这一屏所有的竖向节奏都从这儿来。
func _lh(base: int) -> float:
	var f := _font()
	return 0.0 if f == null else f.get_height(I18n.ui_font_size(base))


## 画一行字，**y 是这一行的顶**（不是基线）。返回这一行占的高度。
## draw_string 认的是基线，所以这儿要自己加 ascent —— 把"顶"换算成基线，
## 排版时只要一路 `y += 返回值` 就不会串行。
func _line(x: float, y: float, txt: String, col: Color, base: int,
		right: float = -1.0) -> float:
	var f := _font()
	if f == null:
		return 0.0
	var sz := I18n.ui_font_size(base)
	var px := x
	if right >= 0.0:                # 右对齐（表头那一行的读数）
		px = right - f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	_screen.draw_string(f, Vector2(px, y + f.get_ascent(sz)), txt,
			HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)
	return f.get_height(sz)


## 表头 / 板头。**走 draw_string 不摆 Label**：位置跟着布局算出来，
## 摆成节点的话改一次布局要挪十几个节点。字体照样走 I18n（中英是配对档）。
func _title(x: float, y: float, txt: String, col: Color) -> float:
	return _line(x, y, txt, col, 22)


func _small(x: float, y: float, txt: String, col: Color) -> float:
	return _line(x, y, txt, col, 20)


## 会**自动换行**的小字。`w` 是可用宽度，返回这一段真正占了多高
## （所以调用方要 `y += 返回值`，不能再拿 `_lh(20)` 当高度用）。
##
## 2026-09-09 加的：右栏那行「电击 N% —— 电池只喂这一样」中文刚好塞得下，
## 英文 "SHOCK 10% - THE BATTERY FEEDS NOTHING ELSE" 是 42 个字符、
## 20 号下约 720px，而右栏内宽只有 528 —— 一路画到机身外面去了（用户截图）。
##
## **没走 I18n.fit_size 那条缩字号的路**：那条的下限是 FONT_MIN = 21，
## 这行本来就是 20，一档都缩不动。而且这是脚注，换行比缩小更该发生 ——
## 右栏底下本来就空着一大片。
##
## 用 `draw_multiline_string` 不自己切词：它认英文的单词边界，也认 CJK
## 的逐字断行，两门不用各写一套。
func _small_wrap(x: float, y: float, w: float, txt: String, col: Color) -> float:
	var f := _font()
	if f == null:
		return 0.0
	var sz := I18n.ui_font_size(20)
	_screen.draw_multiline_string(f, Vector2(x, y + f.get_ascent(sz)), txt,
			HORIZONTAL_ALIGNMENT_LEFT, w, sz, -1, col)
	return f.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, w, sz).y


## 右对齐的数字（表头那一行的读数）。
func _num(right: float, y: float, txt: String, col: Color) -> float:
	return _line(0.0, y, txt, col, 22, right)


## 折行画一段话，返回**占了多高**。
##
## 自己折不用 Label 的 autowrap：这一屏是 draw_string 画的，混一个 Label
## 进来就得为它单独算坐标。折的规则是"能在空格处断就在空格处断，
## 断不了就逐字断" —— 中文没有空格，英文不该拦腰劈开，两边都照顾到。
func _wrap(x: float, y: float, w: float, txt: String, col: Color) -> float:
	var f := _font()
	if f == null or txt == "":
		return 0.0
	var sz := I18n.ui_font_size(20)
	var lh := f.get_height(sz) + 2.0
	var line := ""
	var n := 0
	for i in txt.length():
		var ch := txt[i]
		var probe := line + ch
		if f.get_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > w 				and line != "":
			var cut := line.rfind(" ")
			var rest := ""
			if cut > 0 and line.length() - cut < 14:
				rest = line.substr(cut + 1)
				line = line.left(cut)
			_line(x, y + n * lh, line, col, 20)
			n += 1
			line = rest + ch
		else:
			line = probe
	if line != "":
		_line(x, y + n * lh, line, col, 20)
		n += 1
	return maxf(lh, n * lh)


func _bar(x: float, y: float, w: float, h: float, v: float, col: Color) -> void:
	_screen.draw_rect(Rect2(x - 3.0, y - 3.0, w + 6.0, h + 6.0), C_SUNK, true)
	_screen.draw_rect(Rect2(x - 3.0, y - 3.0, w + 6.0, h + 6.0), C_DIM, false, 2.0)
	var fw: float = w * clampf(v, 0.0, 1.0)
	if fw > 1.0:
		_screen.draw_rect(Rect2(x, y, fw, h), col, true)


## 底边那条横条自己画：深底 + 琥珀边 + 顶上一排小三角（指着它该去的方向）。
func _draw_bar(c: Control) -> void:
	var up := c == _bar_up
	var r := Rect2(Vector2.ZERO, c.size)
	c.draw_rect(r, C_CASE, true)
	c.draw_rect(r, Color(C_PW.r, C_PW.g, C_PW.b, 0.55), false, 2.0)
	# 三角形指向：收着的时候朝上（举起来），举着的时候朝下（收下去）
	var sy: float = -1.0 if up else 1.0
	for k in 3:
		var cx: float = c.size.x * 0.5 + (k - 1) * 190.0
		var cy: float = c.size.y * 0.5
		c.draw_colored_polygon(PackedVector2Array([
				Vector2(cx - 11.0, cy - sy * 5.0),
				Vector2(cx + 11.0, cy - sy * 5.0),
				Vector2(cx, cy + sy * 8.0)]),
				Color(C_PW.r, C_PW.g, C_PW.b, 0.75))


# ================================================================ 文字
func _caption() -> void:
	if _lab == null:
		return
	var txt := ""
	var col := C_DIM
	if _cd > 0.0:
		txt = tr("F4_ECHO_CD") % int(ceil(_cd))
	elif _show > 0.0 and _found == "":
		# 放出去了但什么都没回来 —— 它已经瘫痪
		txt = tr("F4_ECHO_NONE")
		col = C_PW
	elif _show > 0.0 and _found != "":
		var nm := tr("F4_R_" + _found.to_upper())
		if nm.begins_with("F4_R_"):
			nm = String((floor4.call("info", _found) as Dictionary).get("name_cn", _found))
		txt = tr("F4_ECHO_AT") % nm
		col = C_BAO
	else:
		txt = tr("F4_ECHO_READY")
		col = C_BODY
	_lab.text = txt
	_lab.add_theme_color_override("font_color", col)


## 举着平板时不许转头 —— `floor2_player` 会自己找带这个方法的节点
## （它开局扫一遍 `_collect_blockers`）。
##
## **滑动中也算挡着**：那 0.38 秒里画面已经被机身盖住大半，
## 还能转头的话会读成"平板在飘"。
func blocks_look() -> bool:
	return state != S.OUT


func is_busy() -> bool:
	return state == S.SLIDE_IN or state == S.SLIDE_OUT


func _skin(l: Label, sz: int, col: Color) -> void:
	var f := _font()
	if f == null:
		l.remove_theme_font_override("font")
	else:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", I18n.ui_font_size(sz))
	l.add_theme_color_override("font_color", col)


func _on_locale(_code: String) -> void:
	if _lab != null:
		_skin(_lab, SZ, C_BODY)
	if _btn_echo != null:
		_btn_echo.text = tr("F4_ECHO")
		var f := _font()
		if f != null:
			_btn_echo.add_theme_font_override("font", f)
		_btn_echo.add_theme_font_size_override("font_size", I18n.ui_font_size(SZ))
	for i in _tabs.size():
		var b := _tabs[i]
		b.text = [tr("F4_TAB_HELP"), tr("F4_TAB_DATA"), tr("F4_TAB_DELIVER")][i]
		var f2 := _font()
		if f2 != null:
			b.add_theme_font_override("font", f2)
		b.add_theme_font_size_override("font_size",
				I18n.ui_font_size(int(b.get_meta(&"sz", SZ))))
	if _btn_deliver != null:
		_btn_deliver.text = tr("F4_DELIVER")
		var f3 := _font()
		if f3 != null:
			_btn_deliver.add_theme_font_override("font", f3)
		_btn_deliver.add_theme_font_size_override("font_size",
				I18n.ui_font_size(SZ_DELIVER))
	for pair in [[_bar_up, "F4_TAB_IN"], [_bar_dn, "F4_TAB_OUT"]]:
		var c: Control = pair[0]
		if c == null:
			continue
		var l := c.get_node_or_null(^"cap") as Label
		if l != null:
			l.text = tr(String(pair[1]))
			_skin(l, SZ_BAR, C_PW)
	_sync_tab_vis()
	_caption()
