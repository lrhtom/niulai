extends CanvasLayer

## 主菜单上那层**选玩家**的面板（用户令 2026-09-08「添加不同玩家的账号管理」）
##
## 由 `code/gate.gd` 在按下「开始游戏」时 `new()` 出来，选完或退出就 `queue_free()`。
## **不是一个独立场景**：做成场景的话，"返回"要把主菜单那段三秒开场再演一遍。
##
## ## 一个账号 = 一份完整存档
##
## 存档层在 `code/players_data.gd` 的「账号」那一段：3 个位，
## **1 号位就是原来那个 `user://save.json`** —— 加账号之前的存档天然变成
## 1 号玩家，不用写迁移、也不可能迁移到一半失败。2/3 号是新文件。
## 头像和壁纸也跟着账号走（`face_file()` / `wall_file()`）。
##
## 这里只做界面，一条存档规则都不自己实现 —— 增删切全调 PlayersData。
##
## ## 三种卡片状态
##
##     空位     一行「空存档位」+ 一颗「新建玩家」
##     有存档   名字 / 进度第几夜 / 资金 / 职级 + 「继续游戏」+「删除」
##     当前号   同上，但左边多一条青蓝竖条（"上次玩的就是这个"）
##
## ## 删号要**二次确认**，而且确认框上要写清楚丢什么
##
## 删存档不可逆。只写「确定吗」的话，玩家分不清删的是存档还是账号名 ——
## 所以第二行明写「进度 资金 邮件会全部消失」。
## 这一条跟商店那个记忆消除器（`app_shop.gd` 调 `PlayersData.reset()`）
## 是两回事：那个是把**当前这个号**归零、号还在；这个是把号整个抹掉。

signal closed                       ## 玩家按了返回
signal picked                       ## 选定了某个号，gate.gd 该换场景了

const SZ_TITLE := 56
const SZ_NAME := 56
const SZ_META := 35
const SZ_BTN := 35

const C_TEXT := Color(0.90, 0.93, 0.96)
const C_DIM := Color(0.60, 0.64, 0.68)
const C_HOT := Color(0.42, 0.86, 0.95)
## 删除那颗按钮用导视橙。**不用红** —— 这一屏是夜景冷调，
## 纯红会跳成整屏最扎眼的东西；橙是全作导视的第二强调色（PALETTE_UNI.accent2）。
const C_WARN := Color(0.95, 0.55, 0.28)

## 卡片底 / 边框。半透明近黑：底下那张夜景照片还要透出来一点，
## 不然这一层像换了个场景。
const C_CARD := Color(0.035, 0.042, 0.050, 0.88)
const C_CARD_HOT := Color(0.070, 0.090, 0.105, 0.94)
const C_LINE := Color(0.30, 0.34, 0.38)

## 整层压暗多少 —— 面板开着的时候底图要退后一步，字才读得清。
## **0.82 不是 0.62。** 0.62 那版底下主菜单那三行字还清清楚楚地透着，
## 跟卡片上的字挤在一起，读起来像两层界面打架。账号页是模态的，
## 底下那层就该退到"看得出还在，但不抢眼"。
const C_DIM_BG := Color(0, 0, 0, 0.82)

## 卡片高。三行文字**不是按这个数排的**，是按各行实测高度堆的
## （见 `_layout_card`），这里只保证卡片装得下并留出上下呼吸。
##
## 手算过两版都串行了（190 / 240）—— 因为中文那档的行高是
## `I18n.ui_font_size()` 换算出来的，字号一改就变，写死的 y 必然对不上。
## 现在算术交给引擎：`reset_size()` 之后读 `size.y` 往下堆。
## 300 = 26 上边距 + 60 + 96 + 60 三行 + 两道 8 的行距 + 26 下边距，还富余。
##
## **2026-09-09 加到 360**：卡上多了第四行（达成的结局，用户令）。
## 行还是按实测高度堆的（`_layout_card`），这个数只保证装得下 ——
## 但装不下的时候不会报错，只会把最后一行顶到卡外面去，所以加了就得改。
##
## **2026-09-11 压到 216**：存档位从 3 个加到 5 个（用户令「存档现在最多可以有 5 个」）。
## 五张 360 的卡叠起来要 2200 多，屏幕只有 1600 —— 而这一屏的规矩是**一屏摊开、
## 不滚动不翻页**（PlayersData.SLOTS 那段）。所以四行并成两行：
##
##     玩家 1   名字                                   [继续游戏] [删除]
##     进度 3    资金 1234    经理      结局 无
##
## 216 = 名字那一行（中文档约 96）+ 10 行距 + 摘要那一行（约 60）+ 上下各 25 呼吸。
## 两行变宽了，外框也跟着放宽（CARD_W_MAX / SIDE_MARGIN）。
const CARD_H := 216.0
const CARD_GAP := 22.0
const CARD_W_MAX := 2200.0
## 外框离屏幕左右边至少留多少（两边合计）。五张卡变矮变宽，框子横着摆得开。
const SIDE_MARGIN := 160.0
## 外框的内边距，以及标题/返回跟卡片之间的间隔。
const FRAME_PAD := 56.0
const TITLE_GAP := 34.0
const BACK_GAP := 30.0
const NAME_MAX := 16                ## 跟 PlayersData.NAME_MAX 一致

## 结局的名字从这儿查（用户令 2026-09-09：「存档页码会显示这个档案
## 达成的结局」）。**不在这儿写死两个名字** —— 那张表加一个结局，
## 这一屏要跟着改，迟早漏。
const END := preload("res://code/endings.gd")

var _dim: ColorRect
var _root: Control
var _frame: Panel                   ## 把标题 + 所有卡片 + 返回包起来的那块底板
var _title: Label
var _cards: Array[Control] = []
var _back: Button
## 「旧版本存档」：说明 9 月 10 日之前版本的存档在哪（用户令 2026-09-11）。跟「返回」同一行、靠右
var _old: Button
## 「存档位置」：玩家自己挑存档放哪个文件夹（同一天的用户令）。在「旧版本存档」左边
var _location: Button
## 弹框（删除确认 / 新建取名）。同时只可能有一个。
var _modal: Control = null
var _name_edit: LineEdit = null
## 弹框里那行红字（撞名时才显形）。跟 `_name_edit` 同生共死。
var _modal_err: Label = null


func _ready() -> void:
	layer = 20                      # 盖在主菜单（10）和黑幕（5）上面
	_build()
	get_viewport().size_changed.connect(_layout)
	refresh()
	# 玩家挑的存档文件夹这一次用不了（U 盘拔了 / 被删了），这一局用的是默认位置 ——
	# **一打开账号页就说**：不说的话玩家看到的是一排空位或者旧进度，只会以为存档没了。
	if not PlayersData.save_dir_missing.is_empty():
		(func() -> void:
			_notice(tr("ACC_LOC_MISSING_TITLE"),
					tr("ACC_LOC_MISSING") % PlayersData.save_dir_missing)).call_deferred()
	# 从右边滑进来一点点 + 淡入。**不做大动作** —— 这是个二级面板，
	# 弹得太花会让人以为换了场景。
	_root.modulate.a = 0.0
	_dim.color.a = 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(_dim, "color:a", C_DIM_BG.a, 0.22)
	tw.tween_property(_root, "modulate:a", 1.0, 0.22)


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = C_DIM_BG
	# **必须 STOP**：这一层是模态的，底下主菜单那三颗按钮这会儿不该能点。
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# ---- 整块外框（用户令 2026-09-08「修复存档布局」）
	#
	# 第一版是三张卡直接浮在主菜单上：卡片左边缘落在屏幕中间，而主菜单的
	# 标题和三行字还在左边亮着，两边挤在一起，"选择玩家"那行标题正好
	# 跟「开始游戏」并排 —— 读起来是两个界面叠在一块，不是一个对话框。
	#
	# 现在把标题、卡片、返回整个包进一块底板里，居中摆。
	# 它自己就是一个完整的东西，跟底下那层的关系一眼就清楚。
	_frame = Panel.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP    # 框内的空白也别漏到 dim
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(0.020, 0.026, 0.032, 0.92)
	fsb.border_color = C_LINE
	fsb.set_border_width_all(2)
	fsb.set_corner_radius_all(14)
	_frame.add_theme_stylebox_override("panel", fsb)
	_root.add_child(_frame)

	_title = _mk_label(_root, "", SZ_TITLE, C_TEXT)

	for i in range(1, PlayersData.SLOTS + 1):
		var card := Control.new()
		card.name = "card%d" % i
		card.set_meta(&"slot", i)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(card)
		_cards.append(card)

	_back = _mk_button(_root, "ACC_BACK", C_DIM)
	_back.pressed.connect(_on_back)
	# **一直摆着**，不是「找到旧存档才出现」：玩家要是记得自己玩过老版本、却看不到这颗键，
	# 只会以为存档丢了。这台电脑上没有的时候点了会说清楚没有（_show_old_saves）。
	_old = _mk_button(_root, "ACC_OLD", C_DIM)
	_old.pressed.connect(_show_old_saves)
	_location = _mk_button(_root, "ACC_LOC", C_DIM)
	_location.pressed.connect(_ask_location)
	# 网页版没有「文件夹」这回事（存档在浏览器里），这颗键不给
	_location.visible = not OS.has_feature("web")


func _exit_tree() -> void:
	if get_viewport() != null and get_viewport().size_changed.is_connected(_layout):
		get_viewport().size_changed.disconnect(_layout)


# ================================================================ 小工具
func _mk_label(parent: Node, txt: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_meta(&"sz", sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.78))
	l.add_theme_constant_override("shadow_offset_x", 3)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.add_theme_constant_override("shadow_outline_size", 6)
	parent.add_child(l)
	return l


func _mk_button(parent: Node, key: String, col: Color) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.set_meta(&"key", key)
	b.set_meta(&"col", col)
	parent.add_child(b)
	return b


## 一块半透明底板（不吃鼠标）。弹框和账号页的外框用它。
func _panel(parent: Node, hot := false) -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _card_style(hot))
	parent.add_child(p)
	p.show_behind_parent = true
	return p


func _card_style(hot: bool, lift := 0.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = (C_CARD_HOT if hot else C_CARD).lightened(lift)
	sb.border_color = C_HOT if hot else C_LINE
	sb.set_border_width_all(3 if hot else 2)
	sb.set_corner_radius_all(10)
	return sb


## 卡片的底板。**是一颗按钮，不是一块 Panel**
## （用户令 2026-09-08：「只要点击对应存档就会切换选中效果」）。
##
## 整张卡都可点，所以命中区就是你看到的那个框 —— 不用去瞄「继续游戏」
## 那颗小按钮。它排在卡片子节点的**最前面**，而 Godot 同一个父节点下
## 后画的在上面，所以「继续游戏」「删除」照样能点，不会被底板抢走。
##
## 空位没有 `on_click`（`Callable()`）：它上面只有「新建玩家」一颗按钮，
## 整张卡可点的话，点空白处会读作"选中了一个不存在的号"。
func _card_bg(parent: Control, hot: bool, on_click: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta(&"fill", true)
	b.add_theme_stylebox_override("normal", _card_style(hot))
	# 悬停时底色提一档 —— 这是"这张卡可以点"的唯一提示
	var lift := 0.06 if on_click.is_valid() else 0.0
	b.add_theme_stylebox_override("hover", _card_style(hot, lift))
	b.add_theme_stylebox_override("pressed", _card_style(hot, lift))
	b.add_theme_stylebox_override("focus", _card_style(hot))
	b.add_theme_stylebox_override("disabled", _card_style(hot))
	if on_click.is_valid():
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(on_click)
	else:
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	return b


## 取名字那个输入框的皮 + **输入指针提示**
## （用户令 2026-09-08「输入玩家名字的时候应该有输入指针提示」）。
##
## 三样一起给，缺一样都不像"这儿能打字"：
##
##   1. **鼠标形状换成 I 形梁**。全作是自绘光标（`Global.CURSORS`），
##      为此专门补了第六个形状 `cur_text.png` —— 不补的话这里会跳回
##      系统那支白色 I 形，跟别处的青绿箭头并排像光标坏了。
##   2. **光标（caret）要闪**。Godot 的 `LineEdit` 默认 `caret_blink = false`：
##      竖线是画出来了，但**不闪**，在这张暗底 + 点阵字上很难认出那是光标
##      还是某个字的一竖。闪起来才是"在等你打字"。
##   3. **框要看得出是个框**：给一圈青蓝描边 + 更实的底。默认那套灰 StyleBox
##      跟这一屏的夜景冷调完全不搭，而且聚焦时几乎没有变化。
##
## 字体**钉死 CJK**，不跟 locale 走：玩家的名字可能是中文，而英文界面下
## `ui_font()` 给的是 term5x7 —— 那套字一个汉字都没有，打出来是一串豆腐。
## （同 `gate_settings` 里语言按钮那条。）
func _skin_edit(e: LineEdit) -> void:
	var fc := I18n.cjk_font()
	if fc != null:
		e.add_theme_font_override("font", fc)
		e.add_theme_font_size_override("font_size", I18n.cjk_font_size(SZ_META))
	else:
		_font_of(e, SZ_META)
	e.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	e.caret_blink = true
	e.caret_blink_interval = 0.6
	e.add_theme_color_override("caret_color", C_HOT)
	e.add_theme_color_override("font_color", C_TEXT)
	e.add_theme_color_override("font_placeholder_color",
			Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.55))
	e.add_theme_color_override("font_selected_color", Color(0.05, 0.07, 0.09))
	e.add_theme_color_override("selection_color", C_HOT)
	for st: String in ["normal", "focus", "read_only"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.015, 0.020, 0.026, 0.95)
		sb.border_color = C_HOT if st == "focus" else C_LINE
		sb.set_border_width_all(3 if st == "focus" else 2)
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 20.0
		sb.content_margin_right = 20.0
		sb.content_margin_top = 8.0
		sb.content_margin_bottom = 8.0
		e.add_theme_stylebox_override(st, sb)


## 设字体 + 字号。**全部走 `I18n.apply_font()`** —— 那一个函数同时管
## "当前语言用哪套字"和"塞不下就一档一档缩"（用户令 2026-09-08：
## 全项目 2D 字体自适应文本框大小）。
##
## `max_w <= 0` = 不限宽。`pin` = 文字里可能有汉字（玩家名字），
## 字体钉死 cjk，别跟着 locale 走。
func _font_of(c: Control, sz: int, max_w: float = 0.0, pin: bool = false) -> void:
	I18n.apply_font(c, sz, max_w, pin)


# ================================================================ 内容
## 整层重画。切语言、删号、建号之后都要调 —— 卡片内容是按存档现读的。
func refresh() -> void:
	_title.text = tr("ACC_TITLE")
	_font_of(_title, SZ_TITLE)
	_title.add_theme_font_size_override("font_size", I18n.ui_font_size(SZ_TITLE))
	for card: Control in _cards:
		_fill_card(card)
	_skin_btn(_back)
	_skin_btn(_old)
	_skin_btn(_location)
	_layout()


func _fill_card(card: Control) -> void:
	# ## 旧内容必须**当场**摘出树，不能只 `queue_free()`
	#
	# `queue_free()` 是**帧末**才真的删。只调它的话，这一帧里
	# `card.get_children()` 会同时返回**旧的和新的**两套标签 ——
	# 而 `_layout_card()` 正是按子节点去堆行高的，于是行数翻倍、
	# 累计高度翻倍，名字被推到卡片外面、摘要掉到下一张卡上。
	#
	# 症状很有欺骗性：**第一次打开永远是好的**（那时候没有旧内容），
	# 只有点了卡片 / 新建 / 删除之后 `refresh()` 再画一遍才崩。
	# 2026-09-08 用户截图报的「选中时崩坏」就是它。
	#
	# `remove_child()` 立刻把节点从树里摘掉，`get_children()` 当场就干净了；
	# `queue_free()` 仍然要调，否则节点只是脱离了树、内存没释放。
	for c in card.get_children():
		card.remove_child(c)
		c.queue_free()
	var n := int(card.get_meta(&"slot"))
	var info: Dictionary = PlayersData.slot_info(n)
	var broken := bool(info.get("broken", false))
	var cur := bool(info["current"]) and bool(info["exists"])
	# 有存档的卡整张可点（= 切换选中）；空位的不可点，见 `_card_bg`。
	# **坏档也不可点**：切过去 load_data 读不出来会退回默认值，紧接着
	# 任何一次写盘就把那份坏档盖成一个新号 —— 那是删除键的活，不该是手滑的活。
	_card_bg(card, cur,
			_on_card.bind(n) if bool(info["exists"]) and not broken else Callable())

	# 左边那条竖标：当前号是青蓝，其余是暗灰。**空位也画** ——
	# 几张卡左边缘对齐才像一列，少一条会看着像卡片没对齐。
	var bar := ColorRect.new()
	bar.color = C_HOT if cur else Color(0.22, 0.25, 0.28)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.set_meta(&"bar", true)
	card.add_child(bar)

	var slot_lb := _mk_label(card, "%s %d" % [tr("ACC_SLOT"), n], SZ_META, C_DIM)
	slot_lb.set_meta(&"role", "slot")

	if not bool(info["exists"]):
		var em := _mk_label(card, tr("ACC_EMPTY"), SZ_NAME, C_DIM)
		em.set_meta(&"role", "name")
		var nb := _mk_button(card, "ACC_NEW", C_HOT)
		nb.set_meta(&"role", "new")
		nb.pressed.connect(_ask_new.bind(n))
		_skin_btn(nb)
		_font_of(em, SZ_NAME)
		_font_of(slot_lb, SZ_META)
		return

	# 文件在、但读不出来（2026-09-11 存档体检）。原来这种位被画成了空位，
	# 「新建」又被 create_slot 拒掉（文件在）—— 点了没反应、删也删不掉。
	# 现在只给一颗「删除」，名字那一行写明坏了。**不给「继续游戏」**：
	# 进去就是一份默认存档，第一次写盘把坏档盖掉，玩家会以为进度被清零了。
	# （坏档本身在 load_data 那边会先原样拷一份 .broken 留底。）
	if broken:
		var bn := _mk_label(card, tr("ACC_BROKEN"), SZ_NAME, C_WARN)
		bn.set_meta(&"role", "name")
		var bd := _mk_button(card, "ACC_DEL", C_WARN)
		bd.set_meta(&"role", "del")
		bd.pressed.connect(_ask_del.bind(n))
		_skin_btn(bd)
		_font_of(bn, SZ_NAME)
		_font_of(slot_lb, SZ_META)
		return

	var nm := _mk_label(card, String(info["name"]), SZ_NAME, C_TEXT)
	nm.set_meta(&"role", "name")
	# 玩家名字长度**完全不可控**（最多 16 个字符，可能全是汉字）——
	# 这一行必须按可用宽度缩，不然长名字会撞上右边那两颗按钮。
	nm.set_meta(&"pin", true)
	# 一行摘要：第几夜 / 多少钱 / 什么职级。**职级走 PlayersData 的翻译表**，
	# 别在这儿写死四个名字（那张表加一档就要改两处）。
	var meta := "%s %d    %s %d    %s" % [
		tr("ACC_NIGHT"), int(info["night"]),
		tr("ACC_MONEY"), int(info["money"]),
		PlayersData.rank_text_of(int(info["rank"]))]
	var mb := _mk_label(card, meta, SZ_META, C_DIM)
	mb.set_meta(&"role", "meta")

	# ---- 第四行：这个号达成过哪些结局
	#
	# 一个都没有就印「结局 无」而**不是整行不印** —— 每张卡的内容
	# 一致，版面才不会一张满一张空（那一段本身也是信息：这个号还没通）。
	#
	# 蹲监狱的号多一句「服刑中」，用导视橙 —— 那不是一个结局，是这个号
	# **现在的状态**（点进去只有牢房那一屏）。2026-09-11 两行版面起它**跟在名字后面**、
	# 不再接在结局那一段末尾：结局多的时候那一段要缩字、最后切尾巴，最先被切掉的就是它
	# （_probe_acc5 三个结局 + 服刑中那张卡上真切没了）。
	var ids: Array = info["endings"] as Array
	var txt: String = END.names_of(ids) if not ids.is_empty() else tr("ACC_END_NONE")
	var jailed := bool(info["jailed"])
	var eb := _mk_label(card, "%s %s" % [tr("ACC_ENDING"), txt], SZ_META,
			C_WARN if jailed else C_HOT)
	eb.set_meta(&"role", "ending")
	# 结局名字里可能有汉字（中文档下），而英文档默认那套是 term5x7 ——
	# 钉死 CJK 才不会画成一排豆腐（memory/ui-text-label-i18n）。
	eb.set_meta(&"pin", true)
	if jailed:
		var jb := _mk_label(card, tr("ACC_JAILED"), SZ_META, C_WARN)
		jb.set_meta(&"role", "jail")
		jb.set_meta(&"pin", true)
		_font_of(jb, SZ_META)

	var pb := _mk_button(card, "ACC_CONTINUE", C_HOT)
	pb.set_meta(&"role", "play")
	pb.pressed.connect(_pick.bind(n))
	var db := _mk_button(card, "ACC_DEL", C_WARN)
	db.set_meta(&"role", "del")
	db.pressed.connect(_ask_del.bind(n))
	for b: Button in [pb, db]:
		_skin_btn(b)
	_font_of(nm, SZ_NAME)
	_font_of(mb, SZ_META)
	_font_of(eb, SZ_META)
	_font_of(slot_lb, SZ_META)


func _skin_btn(b: Button) -> void:
	b.text = tr(String(b.get_meta(&"key")))
	_font_of(b, SZ_BTN)
	var col: Color = b.get_meta(&"col", C_TEXT)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_focus_color", col)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col.r, col.g, col.b, 0.14)
	sb.border_color = col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 24.0
	sb.content_margin_right = 24.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	var hot := sb.duplicate() as StyleBoxFlat
	hot.bg_color = Color(col.r, col.g, col.b, 0.34)
	for st: String in ["normal", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, sb)
	for st2: String in ["hover", "pressed"]:
		b.add_theme_stylebox_override(st2, hot)


# ================================================================ 排版
func _layout() -> void:
	if _root == null:
		return
	var vp := Vector2(get_viewport().get_visible_rect().size)
	var w: float = minf(CARD_W_MAX, vp.x - FRAME_PAD * 2.0 - SIDE_MARGIN)
	_title.size = Vector2.ZERO
	_title.reset_size()
	_back.size = Vector2.ZERO
	_back.reset_size()
	_old.size = Vector2.ZERO
	_old.reset_size()
	_location.size = Vector2.ZERO
	_location.reset_size()
	var foot_h := maxf(_back.size.y, maxf(_old.size.y, _location.size.y))

	# 外框高 = 上边距 + 标题 + 间隔 + SLOTS 张卡 + 间隔 + 返回 + 下边距。
	# **全部按实测高度算**，不手写中文那一档的行高
	# （手算的那两版都串了行，见 CARD_H 那段）。
	var cards_h := PlayersData.SLOTS * CARD_H 			+ (PlayersData.SLOTS - 1) * CARD_GAP
	var fh := FRAME_PAD * 2.0 + _title.size.y + TITLE_GAP + cards_h 			+ BACK_GAP + foot_h
	var fw := w + FRAME_PAD * 2.0
	_frame.position = Vector2((vp.x - fw) * 0.5, (vp.y - fh) * 0.5)
	_frame.size = Vector2(fw, fh)

	var x := _frame.position.x + FRAME_PAD
	var y := _frame.position.y + FRAME_PAD
	_title.position = Vector2(x, y)
	y += _title.size.y + TITLE_GAP

	for card: Control in _cards:
		card.position = Vector2(x, y)
		card.size = Vector2(w, CARD_H)
		_layout_card(card, w)
		y += CARD_H + CARD_GAP
	y -= CARD_GAP

	_back.position = Vector2(x, y + BACK_GAP)
	_old.position = Vector2(x + w - _old.size.x, y + BACK_GAP)
	_location.position = Vector2(_old.position.x - 28.0 - _location.size.x, y + BACK_GAP)

	if _modal != null:
		_layout_modal(vp)


## 一张卡内部的排版。
##
## **顺序是硬的：先摆右边的按钮 -> 算出左边还剩多宽 -> 按那个宽度缩字号
## -> 再堆三行。** 反过来做的话，左边的字是按"整张卡的宽"缩的，
## 而它实际只能用到按钮左边那一段 —— 长名字照样撞上「继续游戏」。
func _layout_card(card: Control, w: float) -> void:
	for c in card.get_children():
		var ctl := c as Control
		if ctl == null:
			continue
		if ctl.has_meta(&"fill"):
			ctl.position = Vector2.ZERO
			ctl.size = Vector2(w, CARD_H)
		elif ctl.has_meta(&"bar"):
			ctl.position = Vector2(0.0, 18.0)
			ctl.size = Vector2(7.0, CARD_H - 36.0)
		else:
			ctl.size = Vector2.ZERO
			ctl.reset_size()
	var pad := 40.0
	var right := w - pad

	# ---- 右边的按钮（先摆，左边的可用宽度由它们定）
	#
	# 按钮是**按子节点顺序**从右往左摆的（`right` 每摆一颗就往左收），
	# 而子节点顺序是 `_fill_card()` 里建出来的：继续/新建在前、删除在后。
	# 所以屏幕上是「删除」在左、「继续游戏」在最右 —— 主操作靠右，
	# 破坏性的那颗离它远一点，不会手滑。
	for c in card.get_children():
		var ctl := c as Control
		if ctl == null or not ctl.has_meta(&"role"):
			continue
		match String(ctl.get_meta(&"role")):
			"del", "play", "new":
				ctl.position = Vector2(right - ctl.size.x,
						(CARD_H - ctl.size.y) * 0.5)
				right -= ctl.size.x + 18.0

	# ---- 左边两行（2026-09-11 五个位：原来的四行两两并排，见 CARD_H 那段）
	#
	#     第一行  玩家 1   名字
	#     第二行  进度 3    资金 1234    经理      结局 无
	#
	# **按实测高度堆、整块垂直居中**。别再手算 y：中文那档的行高由
	# `I18n.ui_font_size()` 换算，字号一改就变，写死的 y 两次都把名字和摘要叠在了一起。
	# 空位 / 坏档只有第一行，居中排它才不会顶在上面。
	const ROW_GAP := 10.0
	var avail: float = maxf(120.0, right - pad - 24.0)
	var rows: Array[Dictionary] = []
	# 每行 = [从左到右的几段, 这一行的主角, 段与段之间空多少]。
	# **第二行的空档要比摘要自己的空格宽**：摘要里「进度 3    资金 850    实习生」本身是
	# 四个空格隔开的（约 120），结局那一段要是只隔 34，截图上读出来就是「实习生 结局 无」连成一串。
	for spec: Array in [[["slot", "name", "jail"], "name", 34.0],
			[["meta", "ending"], "meta", 130.0]]:
		var r := _row(card, spec[0] as Array, String(spec[1]), avail, float(spec[2]))
		if not r.is_empty():
			rows.append(r)
	var total := 0.0
	for r1: Dictionary in rows:
		total += float(r1["h"])
	total += ROW_GAP * maxf(0.0, float(rows.size() - 1))
	var ty := (CARD_H - total) * 0.5
	for r2: Dictionary in rows:
		var x := pad
		for seg: Control in r2["segs"]:
			seg.position = Vector2(x, ty + (float(r2["h"]) - seg.size.y) * 0.5)
			x += seg.size.x + float(r2["gap"])
		ty += float(r2["h"]) + ROW_GAP
	# 按钮是**按子节点顺序**从右往左摆的（`right` 每摆一颗就往左收），
	# 而子节点顺序是 `_fill_card()` 里建出来的：继续/新建在前、删除在后。
	# 所以屏幕上是「删除」在左、「继续游戏」在最右 —— 主操作靠右，
	# 破坏性的那颗离它远一点，不会手滑。


## 一行里并排的几段（`roles` 从左到右），`main` 是这一行的主角（名字 / 摘要）。
## 返回 {"segs": [...], "h": 行高, "gap": 段间距}；一段都没有给空字典。
##
## **先让配角报出要多宽，主角拿剩下的**：配角都短（「玩家 1」「服刑中」「结局 无」），
## 主角就该用满自己的字号，不能先砍掉一截留给配角；排在主角**后面**的配角
## 每段最多预留 avail 的 40%。然后从左到右，每段按拿到的宽度缩字号（`_fit`），
## 缩到最小还放不下就切尾巴 —— 宁可少几个字，也不能压到右边的按钮上。
func _row(card: Control, roles: Array, main: String, avail: float, gap: float) -> Dictionary:
	var segs: Array[Control] = []
	for r in roles:
		var c := _role(card, String(r))
		if c != null:
			segs.append(c)
	if segs.is_empty():
		return {}
	var nat := {}                         # 配角按原字号要多宽
	for sg: Control in segs:
		if String(sg.get_meta(&"role")) != main:
			_fit(sg, 0.0)
			nat[sg] = sg.size.x
	var used := 0.0
	for i in segs.size():
		var sg: Control = segs[i]
		var budget := avail - used
		if String(sg.get_meta(&"role")) == main:
			for j in range(i + 1, segs.size()):
				budget -= minf(float(nat[segs[j]]), avail * 0.4) + gap
		_fit(sg, budget)
		used += sg.size.x + gap
	var h := 0.0
	for sg2: Control in segs:
		h = maxf(h, sg2.size.y)
	return {"segs": segs, "h": h, "gap": gap}


func _role(card: Control, role: String) -> Control:
	for c in card.get_children():
		var ctl := c as Control
		if ctl != null and String(ctl.get_meta(&"role", "")) == role:
			return ctl
	return null


## 按宽度缩字号 -> 重新量。`max_w <= 0` = 不限宽（只用来量它原本要多宽）。
## 缩到最小一档还超宽就切尾巴、打省略号：这是最后一道，正常的名字和摘要都走不到这儿。
func _fit(lb: Control, max_w: float) -> void:
	var l := lb as Label
	if l == null:
		return
	l.clip_text = false
	l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_font_of(l, int(l.get_meta(&"sz", SZ_META)), max_w, bool(l.get_meta(&"pin", false)))
	l.size = Vector2.ZERO
	l.reset_size()
	if max_w > 0.0 and l.size.x > max_w:
		var hh := l.size.y
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.size = Vector2(max_w, hh)


# ================================================================ 弹框
## 删号：**二次确认**，并且写清楚丢什么（见文件头）。
func _ask_del(n: int) -> void:
	var info: Dictionary = PlayersData.slot_info(n)
	# 坏档读不出名字，slot_info 给的是默认名 —— 印那个会让人以为删错了号。
	var who := tr("ACC_BROKEN") if bool(info.get("broken", false)) \
			else String(info["name"])
	_open_modal(tr("ACC_DEL_ASK"),
			"%s  -  %s" % [who, tr("ACC_DEL_NOTE")],
			"ACC_YES", C_WARN, func() -> void:
				PlayersData.delete_slot(n)
				refresh())


## 只是告诉一声的弹框：一颗「好的」。说明那一行钉 CJK（里面常有路径，路径里可能有汉字）
func _notice(title: String, note: String) -> void:
	_open_modal(title, note, "ACC_OK", C_HOT, func() -> void: pass, false, false, true)


## 存档放在哪儿（用户令 2026-09-11「玩家现在可以自定义存档储存位置」）。
## 先把现在的位置亮出来；「换个文件夹」-> 系统的选文件夹框 -> `_try_location`；
## 用的是自己挑的文件夹时多一颗「恢复默认位置」（同样走 `_try_location("")`）。
func _ask_location() -> void:
	var lines := PackedStringArray([PlayersData.current_dir(),
		tr("ACC_LOC_IS_DEFAULT") if PlayersData.uses_default_dir() else tr("ACC_LOC_IS_CUSTOM")])
	if not PlayersData.save_dir_missing.is_empty():
		lines.append(tr("ACC_LOC_MISSING") % PlayersData.save_dir_missing)
	_open_modal(tr("ACC_LOC_TITLE"), "\n".join(lines), "ACC_LOC_PICK", C_HOT,
			func() -> void: _pick_location.call_deferred(),
			false, true, true,
			"" if PlayersData.uses_default_dir() else "ACC_LOC_RESET", C_DIM,
			func() -> void: _try_location.call_deferred(""))


## 系统自己的选文件夹框（跟制作引擎「新建项目」那个一样走原生框）
func _pick_location() -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.use_native_dialog = true
	fd.title = tr("ACC_LOC_PICK_TITLE")
	fd.current_dir = PlayersData.current_dir()
	var drop := func() -> void:
		if is_instance_valid(fd):
			fd.queue_free()
	fd.dir_selected.connect(func(d: String) -> void:
		drop.call()
		_try_location(d))
	fd.canceled.connect(drop)
	add_child(fd)
	fd.popup_centered_ratio(0.6)


## 挑好了文件夹（"" = 默认位置）：先看一眼那里什么情况，再问对应的那一句。**问之前什么都不改。**
##
##   就是现在这儿 / 存不进去        -> 只说一声
##   那里已经有存档                 -> 问要不要**改用**那里的（不搬，现在的存档原地留着 —— 绝不盖掉那边的）
##   那里是空的                     -> 问要不要**搬过去**（搬回默认位置也是这一句的另一个说法）
func _try_location(dir: String) -> void:
	var info: Dictionary = PlayersData.inspect_save_dir(dir)
	var err := String(info["err"])
	var target := ProjectSettings.globalize_path(String(info["root"])).rstrip("/")
	if err == "ACC_LOC_SAME":
		_notice(tr("ACC_LOC_SAME"), target)
		return
	if err == "ACC_LOC_BAD":
		_notice(tr("ACC_LOC_BAD"), "%s\n%s" % [target, tr("ACC_LOC_BAD_NOTE")])
		return
	var saves: Array = info["saves"]
	if not saves.is_empty():
		var who := PackedStringArray()
		for e: Dictionary in saves:
			who.append("%s %d  %s  %s %d" % [tr("ACC_SLOT"), int(e["slot"]), String(e["name"]),
					tr("ACC_NIGHT"), int(e["night"])])
		_open_modal(tr("ACC_LOC_HAS"), "%s\n%s\n%s" % [target, "\n".join(who), tr("ACC_LOC_HAS_NOTE")],
				"ACC_LOC_USE_YES", C_HOT, func() -> void:
					_after_location(PlayersData.use_save_dir(dir)), false, true, true)
		return
	var home := String(info["root"]) == PlayersData.DEFAULT_ROOT
	_open_modal(tr("ACC_LOC_BACK_ASK") if home else tr("ACC_LOC_MOVE_ASK"),
			"%s\n%s" % [tr("ACC_LOC_MOVE_NOTE"), target], "ACC_LOC_MOVE_YES", C_WARN, func() -> void:
				_after_location(PlayersData.move_save_dir(dir)), false, true, true)


## 换完了：卡片按新位置重画，再告诉一声现在在哪（或者为什么没成）。
## **等确认框关掉再开提示框**：确认键按下去之后弹框代码还要关一次框，当场开的话会被一起关掉。
func _after_location(err: String) -> void:
	refresh()
	var t := tr("ACC_LOC_DONE") if err.is_empty() else tr(err)
	var n := PlayersData.current_dir() if err.is_empty() else ""
	(func() -> void: _notice(t, n)).call_deferred()


## 旧版本的存档在哪（用户令 2026-09-11：「取消旧存档恢复这个功能，换成直接说明旧版本存档路径」）。
##
## **只说、不搬**：亮出旧文件夹的完整路径、这台电脑上有没有、里面有几个存档；
## 想接着玩那边的，提示走「存档位置 -> 换个文件夹」选它（那条路只会问「改用那里的」，不会盖掉任何一边）。
## 文件夹在的话多一颗「打开这个文件夹」—— 游戏里的字选不中、抄不下来，
## 让玩家自己在资源管理器里一层层找到 AppData 太难了。
func _show_old_saves() -> void:
	var dir := PlayersData.old_data_dir()
	var lines := PackedStringArray([dir])
	var there := DirAccess.dir_exists_absolute(dir)
	var found: Array = PlayersData.old_saves() if there else []
	if not there:
		lines.append(tr("ACC_OLD_NONE"))
	elif found.is_empty():
		lines.append(tr("ACC_OLD_EMPTY"))
	else:
		lines.append(tr("ACC_OLD_HAS") % found.size())
		for e: Dictionary in found:
			lines.append("%s %d  %s  %s %d" % [tr("ACC_SLOT"), int(e["slot"]), String(e["name"]),
					tr("ACC_NIGHT"), int(e["night"])])
		lines.append(tr("ACC_OLD_HINT"))
	if not there:
		_notice(tr("ACC_OLD_TITLE"), "\n".join(lines))
		return
	_open_modal(tr("ACC_OLD_TITLE"), "\n".join(lines), "ACC_OK", C_HOT, func() -> void: pass,
			false, false, true, "ACC_OLD_OPEN", C_HOT, func() -> void: OS.shell_open(dir))


## 新建：先取名。
##
## 名字**可以留空** —— `create_slot` 会给一个不撞车的默认名（Anonymous 2…）。
##
## **撞名不关框**（用户令 2026-09-09「存档玩家不可以同名」）：
## 关掉再让玩家从头点一遍「新建玩家」是在惩罚他打字，而他要做的只是
## 改两个字母。所以 `on_ok` 返回 false 时框留在原地，原因写在输入框下面。
func _ask_new(n: int) -> void:
	_open_modal(tr("ACC_NAME_ASK"), "", "ACC_CREATE", C_HOT, func() -> bool:
		var nm := "" if _name_edit == null else _name_edit.text
		if PlayersData.name_taken(nm, n):
			_say_modal("ACC_NAME_TAKEN")
			return false
		PlayersData.create_slot(n, nm)
		refresh()
		return true, true)


## 弹框里那行红字。空 key = 收起来。
func _say_modal(key: String) -> void:
	if _modal_err == null:
		return
	_modal_err.visible = not key.is_empty()
	if not key.is_empty():
		_modal_err.text = tr(key)
	_layout()


func _open_modal(title: String, note: String, ok_key: String, ok_col: Color,
		on_ok: Callable, with_name := false, cancel := true, pin_note := false,
		extra_key := "", extra_col := C_DIM, on_extra := Callable()) -> void:
	_close_modal()
	_modal = Control.new()
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP     # 模态：底下点不动
	add_child(_modal)
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 0.55)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal.add_child(back)

	var box := Control.new()
	box.name = "box"
	box.mouse_filter = Control.MOUSE_FILTER_STOP    # 框内空白别漏到底下的卡片
	_modal.add_child(box)
	# **弹框的底必须不透明。** 借卡片那套 `_card_style` 的话底色只有 0.88，
	# 后面那三张卡（本身也有边框和亮字）会整块透上来，
	# 读作"弹框没画好"。同 `gate_settings` 那块抽屉的结论。
	var mp := Panel.new()
	mp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var msb := StyleBoxFlat.new()
	msb.bg_color = Color(0.035, 0.042, 0.050, 1.0)
	msb.border_color = C_HOT
	msb.set_border_width_all(2)
	msb.set_corner_radius_all(10)
	mp.add_theme_stylebox_override("panel", msb)
	box.add_child(mp)
	mp.show_behind_parent = true

	# ---- 标题 + 说明放进 VBoxContainer，**宽度定死、字号按宽度缩**
	#
	# 2026-09-08 用户截图：英文下「DELETE THIS PLAYER FOR GOOD?」和下面那行
	# 说明整个冲出了框。两个原因叠在一起：
	#   · 位置是手摆的（`reset_size()` 之后按 role 放），框根本没约束宽度；
	#   · 字号是写死的，而**英文比中文宽得多** —— 9 个汉字换成 28 个字符。
	# 现在容器给定宽、`autowrap` 开着、字号再走 `I18n.apply_font(max_w)`
	# 一档一档缩到塞得下（用户令：全项目 2D 字体自适应文本框大小）。
	var col := VBoxContainer.new()
	col.name = "col"
	col.set_meta(&"role", "col")
	col.add_theme_constant_override("separation", 18)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(col)
	var t := Label.new()
	t.text = title
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_theme_color_override("font_color", C_TEXT)
	t.set_meta(&"fit", SZ_NAME)
	col.add_child(t)
	if not note.is_empty():
		var nl := Label.new()
		nl.text = note
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nl.add_theme_color_override("font_color", C_DIM)
		nl.set_meta(&"fit", SZ_META)
		# 说明里有玩家名字（可能是汉字）时钉 CJK —— 英文档默认那套 term5x7 画不出汉字，是一排豆腐
		nl.set_meta(&"pin", pin_note)
		col.add_child(nl)
	_name_edit = null
	if with_name:
		_name_edit = LineEdit.new()
		_name_edit.max_length = NAME_MAX
		_name_edit.set_meta(&"role", "e")
		_name_edit.placeholder_text = String(PlayersData.DEFAULT["name"])
		_skin_edit(_name_edit)
		box.add_child(_name_edit)
		# **加进树之后才能抢焦点。** 建完就 grab_focus() 的话节点还不在树里，
		# 引擎直接忽略 —— 表现是框在那儿但打字没反应，得先点一下。
		_name_edit.grab_focus()
		# 撞名时用的那行红字。**先建好、藏起来** —— 现建的话要重排一次版面，
		# 而 `add_theme_font_override()` 当帧量不到新字体的高度（见下面
		# `_layout.call_deferred()` 那段），红字会跟按钮叠在一起。
		_modal_err = Label.new()
		_modal_err.visible = false
		_modal_err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_modal_err.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_modal_err.add_theme_color_override("font_color", C_WARN)
		_modal_err.set_meta(&"role", "err")
		box.add_child(_modal_err)

	var ok := _mk_button(box, ok_key, ok_col)
	ok.set_meta(&"role", "ok")
	ok.pressed.connect(func() -> void:
		# **返回 false = 别关框**（撞名那条路）。返回 null / true 都算成了 ——
		# 别的调用方还是写的 `func() -> void`，不用为这一条全改一遍。
		var r: Variant = on_ok.call()
		if r is bool and not bool(r):
			return
		_close_modal())
	_skin_btn(ok)
	# 第三颗键（「存档位置」那个框里的「恢复默认位置」），摆在确认键左边
	if not extra_key.is_empty():
		var ex := _mk_button(box, extra_key, extra_col)
		ex.set_meta(&"role", "extra")
		ex.pressed.connect(func() -> void:
			var r2: Variant = on_extra.call()
			if r2 is bool and not bool(r2):
				return
			_close_modal())
		_skin_btn(ex)
	if cancel:
		var no := _mk_button(box, "ACC_NO", C_DIM)
		no.set_meta(&"role", "no")
		no.pressed.connect(_close_modal)
		_skin_btn(no)
	_layout()
	# **下一帧再排一次**。`add_theme_font_override()` 那一下不会当场更新
	# 字体度量，同一帧里 `reset_size()` 量到的还是默认字体的高度 ——
	# 弹框里两行字会叠在一起（gate.gd 那个确认框就这么翻过一次，
	# 那边改成了 VBoxContainer；这边框内元素位置是按 role 摆的，
	# 补一次延后重排更省事）。
	_layout.call_deferred()


func _layout_modal(vp: Vector2) -> void:
	var box := _modal.get_node_or_null(^"box") as Control
	if box == null:
		return
	# 弹框比卡片窄一档就够了。**别贴着屏幕做满宽** —— 它是压在账号页
	# 上面的一层，四周要看得见底下那张卡才读得出层次。
	var w: float = minf(1420.0, vp.x - 300.0)
	# **440 不是 380**：中文那档标题 96 + 输入框 100 + 按钮 ~80，
	# 加上下 56 的边距一共 388，380 那版三样几乎贴在一起。
	# 文字现在会自动换行 + 缩字号，所以这个高度是够的；真要放三行说明
	# 的话不要调这个数，改成按容器实测高度算。
	# **有红字的时候要长高一档。** 440 那个数是按「标题 + 输入框 + 按钮」
	# 三样排的：输入框落在 150..250，按钮在 310（h - 50 - 按钮高 80）——
	# 中间只剩 60，而中文那档红字自己就是 60 高，正好顶死、多一行就压到
	# 按钮上。加 76 让红字有 y=262 起的一整行还富余。
	var h := 440.0
	if _modal_err != null and _modal_err.visible:
		h += 76.0
	var inner0 := w - 100.0
	# **没有输入框的弹框按字的实测高度长高**（数据迁移那个框：说明 + 找到的存档名单，
	# 名单长了是两三行）。有输入框的那种还是上面那套定死的位置，不动它。
	var col0 := box.get_node_or_null(^"col") as VBoxContainer
	if col0 != null and _name_edit == null:
		for r0 in col0.get_children():
			var lb0 := r0 as Label
			if lb0 != null and lb0.has_meta(&"fit"):
				I18n.apply_font(lb0, int(lb0.get_meta(&"fit")), inner0, bool(lb0.get_meta(&"pin", false)))
		col0.size = Vector2(inner0, 0.0)
		# 48 上边距 + 字 + 60 空档 + 按钮 ~80 + 50 下边距
		h = maxf(h, 48.0 + col0.get_combined_minimum_size().y + 60.0 + 80.0 + 50.0)
	box.position = Vector2((vp.x - w) * 0.5, (vp.y - h) * 0.5)
	box.size = Vector2(w, h)
	var inner := w - 100.0
	for c in box.get_children():
		var ctl := c as Control
		if ctl == null:
			continue
		if ctl is Panel:
			ctl.position = Vector2.ZERO
			ctl.size = Vector2(w, h)
			continue
		if ctl is VBoxContainer:
			# **先按内宽把每一行的字号缩到位，再摆容器** ——
			# 顺序反了的话容器是按旧字号算的高度，两行会叠在一起。
			for r in ctl.get_children():
				var lb := r as Label
				if lb != null and lb.has_meta(&"fit"):
					I18n.apply_font(lb, int(lb.get_meta(&"fit")), inner, bool(lb.get_meta(&"pin", false)))
			ctl.position = Vector2(50.0, 48.0)
			ctl.size = Vector2(inner, 0.0)
			continue
		var role := String(ctl.get_meta(&"role", ""))
		# LineEdit 和那行红字都是**按框宽给宽度**的，不能走 reset_size ——
		# 自动换行的 Label 一 reset 就变成一条不换行的长线冲出框外。
		if not (ctl is LineEdit) and role != "err":
			ctl.size = Vector2.ZERO
			ctl.reset_size()
		match role:
			"err":
				I18n.apply_font(ctl as Label, SZ_META, inner)
				ctl.position = Vector2(50.0, 262.0)
				ctl.size = Vector2(inner, 0.0)
			"e":
				# 高度按中文那档给：cjk@60 的字高 60 + 上下内边距 8 + 边框，
				# 78 那版下缘会把字的下半截切掉一点。
				ctl.position = Vector2(50.0, 150.0)
				ctl.size = Vector2(w - 100.0, 100.0)
			"ok": ctl.position = Vector2(w - 50.0 - ctl.size.x, h - 50.0 - ctl.size.y)
			"no": ctl.position = Vector2(50.0, h - 50.0 - ctl.size.y)
	# 第三颗键贴在确认键左边（确认键的位置上面那一圈才定下来）
	var okb: Control = null
	var exb: Control = null
	for c2 in box.get_children():
		match String((c2 as Node).get_meta(&"role", "")):
			"ok": okb = c2 as Control
			"extra": exb = c2 as Control
	if okb != null and exb != null:
		exb.position = Vector2(okb.position.x - 30.0 - exb.size.x, h - 50.0 - exb.size.y)


func _close_modal() -> void:
	if _modal != null:
		_modal.queue_free()
		_modal = null
	_name_edit = null
	_modal_err = null


## 点了某张卡 —— **只切选中，不进游戏**（用户令 2026-09-08）。
##
## 进游戏仍然要按那颗「继续游戏」。分成两步是故意的：
## 点一下就直接开局的话，想删 2 号却点歪了半厘米，人已经在游戏里了。
##
## 已经是当前号就什么都不做（`use_slot` 自己会返回 false）。
func _on_card(n: int) -> void:
	if PlayersData.use_slot(n):
		refresh()


# ================================================================ 出口
func _pick(n: int) -> void:
	# **切号交给 PlayersData**：它会先把当前号存下来再切（不然这一局
	# 赚的钱会在切号那一下丢掉），还会把"上次玩的是谁"写进 account.cfg。
	PlayersData.use_slot(n)
	picked.emit()


func _on_back() -> void:
	closed.emit()


## ESC = 返回。弹框开着时先关弹框 —— 一下退两层会让人以为按重了。
func _unhandled_input(e: InputEvent) -> void:
	if not e.is_action_pressed(&"ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if _modal != null:
		_close_modal()
	else:
		_on_back()
