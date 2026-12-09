extends Node2D

## 挂在 `home-behind_the_screen.tscn` 的根上 —— **「回家」那间屋**。
##
## start.tscn 里那扇「回家」的门通到这儿（code/start.gd 的 `HOME_SCENE` /
## `_on_home()`）。屋子本身是一张 2880x960 的等距柱状全景
## （`2d/home/room.png`，由 art/script/build_home.py 渲、post_home.py 搬过来），
## 玩家在上面转头看。
##
## ## 屋里能点两样东西，**都是屋里的实物，不是浮在屏幕上的按钮**
##
##     那扇白门       -> 回去上班（回 start.tscn）
##     桌上那台笔记本 -> 牛来操作系统（niulai_os.tscn）
##
## 两条都是用户令（2026-09-06）：「将回去上班放门那里」「将 start 里面
## 员工档案重命名为牛来操作系统放到家里面的电脑上面」。
##
## **坐标不写在这个文件里，也不烤进 .tscn** —— 从 `2d/home/hotspots.json`
## 读，那份是 `build_home.py` 渲图的同一趟按全景相机投影算出来的
## （`export_hotspots()`）。跟 4F/5F 的门按钮同一个路子：
## 家具一挪，图和按钮一起变。烤死坐标的话，改一次图就得手动对一次，
## 而对不上的表现是「点了没反应」，比图错难查得多。
##
## 按钮**挂在 `bg` 底下**，用的是 `bg` 的局部坐标（图是 centered 的，
## 所以像素 (px, py) -> 局部 (px - 半宽, py - 半高)）。挂在 CanvasLayer 上
## 就成了钉在屏幕上的浮标，转头的时候门走了按钮不走。
##
## ## 转头不归它管
##
## `look` 那个 Camera2D 挂的是 `code/floor2/floor2_player.gd`，一个字没改。
## 那个脚本的文件头自己写着「换一间屋只要在场景里换张图，脚本一个字不用改」，
## 2F / 5F / 维修室已经这么复用过三回了。
##
## ## 回去**不带 `Global.board_from`**
##
## 4F / 5F / 3F 那几处回 start.tscn 都会先设 `Global.board_from = "5F"`，
## 让玩家直接站进轿厢、轿厢停在对应楼层 —— 因为那几层是**坐电梯**上去的。
## 家不是。「回家」那扇门开在大厅、是安全出口的镜像位置（start.gd 的注释），
## 走回来就该还站在大厅门口，不该凭空出现在电梯里。

const BACK_SCENE := "res://start.tscn"
## 牛来操作系统（原「员工档案」，用户令 2026-09-06 改名并挪到家里的电脑上）。
##
## **2026-09-07 换了场景**：原来是 `staff.tscn`（一屏四行数据 + 两颗跳转键），
## 现在是 `niulai_os.tscn` —— 一整个 Windows 味的桌面，档案 / 商店 / 邮箱 /
## 浏览器 / 系统设置各是一个能拖能叠的窗口（用户令：「将相关页面全部重写为
## 类似 windows 系统布局」）。老那三个 .tscn 已删。
const OS_SCENE := "res://niulai_os.tscn"
const HOTSPOTS := "res://2d/home/hotspots.json"

## 离场淡黑的时长。**3.0 是这个游戏定死的档** —— settings / staff / start
## 三处的 LEAVE_FADE 都是 3.0，`scene_fade.DEFAULT_OUT_SECS` 也是 3.0。
## 进门（start.gd 的 `_leave`）用了 3 秒，出门就得是同一个 3 秒，
## 不然一进一出两头节奏对不上。
const LEAVE_FADE := 3.0
## 开笔记本**不是出门**，用短的那一档（跟 staff.gd 去商店/邮箱那两下同一个理由：
## 同一间屋里换一块屏，黑三秒会读成"又跑了一趟别的地方"）。
const OPEN_FADE := 0.8
## 进场从黑里淡出来。比离场快得多 —— 那 3 秒黑幕表达的是"我走出去了"，
## 到了这边只要"我到家了"，拖长了是干等。
const ENTER_FADE := 0.8

const SCENE_FADE := preload("res://code/scene_fade.gd")
## 屋里会动的那几样（code/home_anim.gd）。
const HOME_ANIM := preload("res://code/home_anim.gd")

## 关门声。跟 start.gd 推开「回家」那扇门用的是**同一段** ——
## 出门和进门是同一扇门，两头用两个音效会读成两扇门。
const S_DOOR := preload("res://audio/sfx/door_close.mp3")

## 文案的字号基准档。走 `I18n.ui_font_size()` 折算，
## 英文 term5x7 / 中文 cjk 会自动各取各的档（memory/ui-text-label-i18n）。
## **35 不是随手挑的**：term5x7 是点阵字、只能用 7 的整数倍，
## cjk.ttf 是 12px 网格、只能用 12 的整数倍。
## 35 = 5x7，换算到中文是 35 x 96/56 = 60 = 5x12 —— 两边都正好整数倍。
const HINT_SIZE := 35
const CAP_SIZE := 35

## 热点标签底板的颜色。**不用引擎默认主题** —— 那块灰方块跟这屋子
## （暖灯 + 苹果绿 + 木地板）不是一套。描边取的是屋里那盏吊灯的暖白。
const C_BG := Color(0.055, 0.052, 0.048, 0.72)
const C_BG_HOVER := Color(0.115, 0.100, 0.078, 0.88)
const C_LINE := Color(0.92, 0.80, 0.58)
const C_LINE_HOVER := Color(1.00, 0.90, 0.70)

## 热点按钮**比物件本身四周各放宽这么多像素**（成品图坐标）。
## 门那块本来就大，笔记本只有 116x84 —— 不放宽的话在屏幕上是个
## 一指宽的小块，鼠标得瞄准了才点得到。
const PAD := 26.0
## 牌子跟物件之间留多少（图坐标）。
##
## **牌子在物件上方，不在下方。** 挂下方时两块牌子都压在屏幕最底下那行
## 双语提示上（门那块尤其明显）—— 提示是屏幕空间的、钉在底边，
## 牌子是世界空间的、跟着图走，两者在这两个朝向上正好重叠。
## 挂上方之后牌子落在画面中上部，跟提示彻底分开，
## 而且不会盖住物件本身最好认的那部分（门上的镜子、笔记本的屏）。
const CAP_GAP := 14.0
## 牌子左右**离图边至少留这么多**（图坐标）。
##
## 相机转到头也只能看到图的 [-1432, 1432]（`floor2_player._recalc()` 里
## 那个 span 还扣掉了待机飘移的余量）。笔记本在图上 x=246、牌子 524 宽，
## 居中之后左沿落在 -1399 —— 转到头时正好贴着屏幕左边、还差 4 px 露不全。
## 100 的留白保证任何朝向下牌子都整块在画面里。
const CAP_KEEP := 100.0
## 牌子的高。**按中文那档留**：cjk@60 行高 60，上下各留 18 的内边距 = 96
## （memory/ui-text-label-i18n：版面一律按中文排）。
## 宽**不写死** —— 见 `_layout_caps()`。
const CAP_H := 96.0

@onready var bg: Sprite2D = $bg
@onready var hint: Label = $ui/hint

var _leaving := false
var _sfx: AudioStreamPlayer = null
## key -> [物件按钮, 牌子按钮, 牌子该对齐的锚点]，切语言时要整批重刷
var _spots := {}
## 全景图的半幅（图坐标）。`_layout_caps()` 拿它把牌子夹回图内。
var _half := Vector2(1440.0, 480.0)
## key -> 现在有几颗按钮罩着鼠标（物件那颗 + 牌子那颗），见 _enter/_exit
var _hot := {}


func _ready() -> void:
	## **无条件放开鼠标**，跟 `staff.gd` / `shop.gd` 那两屏一模一样的一句。
	##
	## 从 start.tscn 过来的时候 `roam.gd` 的 `_exit_tree()` 已经放过一次了，
	## 但 `Input.mouse_mode` 是挂在 DisplayServer 上的**全局状态、换场景不重置** ——
	## 万一以后从别的漫游屏跳进来，鼠标还锁着的话这一屏的两个热点根本点不中，
	## 而症状（"点了没反应"）跟真的按钮坏了一模一样，查起来很绕。
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_sfx = AudioStreamPlayer.new()
	_sfx.stream = S_DOOR
	_sfx.bus = "Master"
	add_child(_sfx)

	# 屋里会动的那几样（窗帘被风吹 / 灯光呼吸 / 烟感红灯），用户令 2026-09-10。
	# **排在 bg 的第一个孩子**：热点按钮是后加的，画在它上面，点击不受影响。
	var anim := Node2D.new()
	anim.name = "anim"
	anim.set_script(HOME_ANIM)
	bg.add_child(anim)
	bg.move_child(anim, 0)

	_build_spots()
	_style()
	_refresh()
	I18n.locale_changed.connect(_on_locale)
	SCENE_FADE.play(self, ENTER_FADE)


## **必须断开** —— I18n 是 autoload，活得比这个场景久。
## 不断开的话下次切语言就是 "Attempt to call function on a previously
## freed instance"（memory/ui-text-label-i18n）。
func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _unhandled_input(e: InputEvent) -> void:
	if _leaving:
		return
	if e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()


# ================================================================ 热点
## 从 `2d/home/hotspots.json` 建那两颗按钮。
##
## 表读不到就**什么都不建**（不是崩，也不是退回一颗浮在屏幕上的按钮）：
## 那说明 `post_home.py` 还没跑过，图和坐标本来就对不上，
## 这时候摆按钮只会摆在错的地方。ESC 那条退路一直在，玩家不会被关在屋里。
func _build_spots() -> void:
	var d := _read_json()
	if d.is_empty():
		push_warning("home: 没有 %s，屋里的热点这一趟不建（ESC 仍然能退出）"
				% HOTSPOTS)
		return
	var pano: Array = d.get("pano", [2880, 960])
	_half = Vector2(float(pano[0]), float(pano[1])) * 0.5
	var rects: Dictionary = d.get("rects", {})
	for key: String in ["door", "laptop"]:
		if not rects.has(key):
			push_warning("home: 热点表里没有 %s" % key)
			continue
		var r: Dictionary = rects[key]
		var o_pos := Vector2(float(r["x"]), float(r["y"])) - _half
		var o_sz := Vector2(float(r["w"]), float(r["h"]))
		# ---- 物件本身那块（门 / 笔记本），四周放宽 PAD
		var obj := _make_btn("spot_" + key, key)
		obj.position = o_pos - Vector2(PAD, PAD)
		obj.size = o_sz + Vector2(PAD, PAD) * 2.0
		# ---- 牌子那块：**它自己就是一颗带字的按钮**
		var cap := _make_btn("cap_" + key, key, false)
		cap.custom_minimum_size = Vector2(0.0, CAP_H)
		_spots[key] = [obj, cap,
				Vector2(o_pos.x + o_sz.x * 0.5, o_pos.y - CAP_H - CAP_GAP)]
	_hover("", false)          # 建完先按"没悬停"刷一遍底色


## 牌子的大小和位置。**每次换文案 / 换语言都要重排** ——
## 宽是按字算出来的，中文「牛来操作系统」和英文 "NIULAI OS" 差着一百多像素。
##
## ## 为什么牌子必须是按钮本身，不能是"按钮里挂个 Label"
##
## 这就是用户 2026-09-07 报的「两个按钮点下去没有反应」。
## 原来的做法是：命中框贴着物件（门 201x409 / 笔记本 218x188），
## 牌子是一个 600 宽的 Label **吊在框外面**、而且 `MOUSE_FILTER_IGNORE`。
## 于是玩家眼里那块带边框写着字的牌子 —— 也就是**唯一看着能点的东西** ——
## 整个是死的：门那块的牌子中心 `gui_get_hovered_control()` 返回 `<null>`，
## 笔记本那块 600 宽的牌子左右各有 190 px 悬空。
##
## 现在牌子 = `Button` + 它自己的 `text` + StyleBox（跟 f5_hud 那颗一个做法），
## **画出来的边框就是命中框**，不可能再对不上。
func _layout_caps() -> void:
	for k: String in _spots:
		var cap: Button = _spots[k][1]
		var at: Vector2 = _spots[k][2]
		cap.size = Vector2.ZERO
		cap.reset_size()
		var sz := cap.size
		var x := clampf(at.x - sz.x * 0.5, -_half.x + CAP_KEEP,
				_half.x - sz.x - CAP_KEEP)
		cap.position = Vector2(x, at.y)


## 建一颗热点按钮。**它自己不画任何东西** —— 底板画在按钮上就成了
## "门上贴着一块牌子"；看得见的那层是牌子那颗按钮里的 Label 的 StyleBox。
func _make_btn(nm: String, key: String, flat := true) -> Button:
	var b := Button.new()
	b.name = nm
	## `flat = true` = **这颗按钮什么都不画**，只当命中区用（罩在门/笔记本上那颗）。
	## 牌子那颗必须 `false` —— Button 的 `flat` 会把 StyleBox 整个跳过，
	## 开着的话牌子就只剩光秃秃的字、没有底板和边框（踩过一次）。
	b.flat = flat
	b.focus_mode = Control.FOCUS_NONE
	# 光标换成"能点"那只手。**这游戏是自绘光标**（Global.apply_cursor()，
	# 五个形状一起换，见 memory/custom-mouse-cursor）—— 换形状不会跳回
	# 系统白手形。不设的话热点跟空墙一个光标，玩家只能靠字去猜哪儿能点。
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	bg.add_child(b)
	b.pressed.connect(_on_spot.bind(key))
	b.mouse_entered.connect(_enter.bind(key))
	b.mouse_exited.connect(_exit.bind(key))
	return b


## 一个热点现在有**两颗**按钮，鼠标从物件滑到牌子会先 exit 再 enter。
## 拿个计数器兜着，不然中间那一帧会灭一下。
func _enter(key: String) -> void:
	_hot[key] = int(_hot.get(key, 0)) + 1
	_hover(key, true)


func _exit(key: String) -> void:
	_hot[key] = maxi(0, int(_hot.get(key, 0)) - 1)
	if int(_hot[key]) == 0:
		_hover("", false)


func _read_json() -> Dictionary:
	# 两个都探（抄 f5_floor.gd 那一行）：导出成 pck 之后 .json 是
	# **没被引擎导入的普通文件**，只有 FileAccess 找得到；
	# 编辑器里跑的时候 ResourceLoader 那条更快。
	if not ResourceLoader.exists(HOTSPOTS) and not FileAccess.file_exists(HOTSPOTS):
		return {}
	var f := FileAccess.open(HOTSPOTS, FileAccess.READ)
	if f == null:
		return {}
	var v: Variant = JSON.parse_string(f.get_as_text())
	return v if v is Dictionary else {}


## 悬停：**只换牌子那块底板和字色**，物件本身不动。
## 门和笔记本是画在底图上的实物，加不了描边高亮 —— 牌子亮一档就是全部反馈。
## 物件那颗和牌子那颗**共用一个 key**，扫哪颗都亮同一块牌子。
func _hover(key: String, on: bool) -> void:
	for k: String in _spots:
		var cap: Button = _spots[k][1]
		var lit: bool = on and k == key
		for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = C_BG_HOVER if lit else C_BG
			sb.border_color = C_LINE_HOVER if lit else C_LINE
			sb.set_border_width_all(3 if lit else 2)
			sb.set_corner_radius_all(8)
			sb.content_margin_left = 22.0
			sb.content_margin_right = 22.0
			sb.content_margin_top = 8.0
			sb.content_margin_bottom = 8.0
			cap.add_theme_stylebox_override(st, sb)
		for cn: String in ["font_color", "font_hover_color",
				"font_pressed_color", "font_focus_color"]:
			cap.add_theme_color_override(cn, C_LINE_HOVER if lit else C_LINE)


func _on_spot(key: String) -> void:
	match key:
		"door": _go_back()
		"laptop": _open_os()


# ================================================================ 文案
## 文字全部走 `tr()`，贴图里一个字都没有（memory/ui-text-label-i18n）。
## key 在 i18n/ui.csv：`HOME_HINT` / `HOME_BACK` / `MENU_STAFF`。
##
## 英文那几句只用了 term5x7 画得出的字符（空格 + A-Z）——
## 那套字**没有逗号、没有括号叹号**，写英文文案前先对一遍那张表。
func _refresh() -> void:
	hint.text = tr("HOME_HINT")
	if _spots.has("door"):
		(_spots["door"][1] as Button).text = tr("HOME_BACK")
	if _spots.has("laptop"):
		# 邮箱里有没读的信就在后面挂一个感叹号 —— 这条**是从 start.tscn 那块
		# 「员工档案」牌子搬过来的**（用户令 2026-08-30 加的提示）。
		# 那块牌子 2026-09-06 删了，不搬过来就等于悄悄取消了这个提示。
		#
		# **英文档不能用 `!`**：term5x7 那 69 个字形里没有它，画出来是豆腐块。
		# 退回用 `?`。中文走 cjk.ttf，全角 `！` 有。
		var t := tr("MENU_STAFF")
		if PlayersData.has_unread():
			t += "  ！" if I18n.is_cjk() else "  ?"
		(_spots["laptop"][1] as Button).text = t
	# **改完文案必须重排** —— 牌子的宽是按字算的（见 _layout_caps）
	_layout_caps()


## 字体和字号**必须一起换**，只换字体会一边大一边小
## （英文 term5x7@56 ↔ 中文 cjk.ttf@96 是配对档）。
func _style() -> void:
	var f := I18n.ui_font()
	var caps: Array[Control] = [hint]
	for k: String in _spots:
		caps.append(_spots[k][1] as Control)
	for c: Control in caps:
		if f == null:
			c.remove_theme_font_override("font")
		else:
			c.add_theme_font_override("font", f)
	hint.add_theme_font_size_override("font_size", I18n.ui_font_size(HINT_SIZE))
	for k: String in _spots:
		(_spots[k][1] as Button).add_theme_font_size_override(
				"font_size", I18n.ui_font_size(CAP_SIZE))

	## 提示那行要**投影，不要描边**。
	## Label 的 `outline_size` 对 term5x7 这种 BMFont 点阵字是不生效的
	## （没有轮廓可以扩），而这一行在中英两档下会分别用 cjk / term5x7 ——
	## 只有投影是两种字体都吃的。
	hint.add_theme_color_override("font_color", Color(0.97, 0.95, 0.89, 0.92))
	hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.72))
	hint.add_theme_constant_override("shadow_offset_x", 3)
	hint.add_theme_constant_override("shadow_offset_y", 3)
	hint.add_theme_constant_override("shadow_outline_size", 6)


func _on_locale(_code: String) -> void:
	_style()
	_hover("", false)
	# **`_refresh()` 放最后** —— 它末尾会 `_layout_caps()`，
	# 而牌子的宽要等字体（_style）和内边距（_hover 里那套 StyleBox）都定了才算得准。
	_refresh()


# ================================================================ 走人
## **先响再淡**：`play_out` 里那句 await 一等就是三秒，写在它后面那行
## 根本轮不到执行 —— 那会儿场景已经换掉了。同 start.gd 的 `_on_home()`。
##
## `_leaving` 是防重入：三秒黑幕由 `scene_fade` 那层 ColorRect 吃鼠标，
## 但键盘的 ESC 吃不掉，不挡的话连按两下会切两次场景。
func _go_back() -> void:
	if _leaving:
		return
	_leaving = true
	if _sfx != null:
		_sfx.play()
	await SCENE_FADE.play_out(self, LEAVE_FADE)
	get_tree().change_scene_to_file(BACK_SCENE)


## 开笔记本 -> 牛来操作系统。**不放关门声** —— 人没出门，只是坐下开了台电脑。
func _open_os() -> void:
	if _leaving:
		return
	if not ResourceLoader.exists(OS_SCENE):
		push_warning("%s 不存在，笔记本这一下暂时不跳转" % OS_SCENE)
		return
	_leaving = true
	await SCENE_FADE.play_out(self, OPEN_FADE)
	get_tree().change_scene_to_file(OS_SCENE)
