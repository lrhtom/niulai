extends Control

## **规划沙盒 / 制作引擎** —— `fnaf_engine.tscn` 的根（用户令 2026-09-07：
## 「沙盒上面会有一个按钮点击后进入引擎」「引擎需要新建场景」「直接做玩具熊五夜后宫的引擎」）
##
## 从 6F CEO 办公室那张沙盒台上的按钮进来（`code/floor6/f6_sandbox.gd`），
## 「返回办公室」回 `floor6.tscn` 并落在 CEO 房（`Global.f6_entry`）。
##
## ## 版面（2026-09-08 第二版：用户令「面对未成年人设计，要通俗易懂 + 简洁，
## 保留功能的情况下开始重置」「地图是要一直在某个窗口显示的」）
##
##     顶条    我的作品 · 游戏名        保存 · 检查一下 · 导出为网页 · 打开做好的
##                                     素材管理与默认素材 · 中/EN · 回办公室
##     ├ 步骤  六颗大按钮：1 开场 / 2 主菜单 / 3 电话 / 4 房间 / 5 玩偶 / 6 规则
##     │       底下是**文档树**（eng_files.gd，用户令 2026-09-11）：作品文件夹里的图 / 声音 / 视频
##     ├ 工作区 上面一行大字「第几步 · 干什么」+ 一句白话说明，下面是这一步的内容
##     └ 右列   **上半截是地图，六步都在**（eng_map.gd）；下半截是选中那个东西的设置
##              （点了文档树里的一个文件，这块就换成那个文件的预览，`show_file`）
##     底条    做好了没有：一句话 + 没弄好的地方一条一行，点一条跳过去
##
## ## 上一版（Unity 那套四块面板）为什么推翻
##
## 四块可拖面板 + 菜单栏四个下拉 + 页内还有标签，一件事要"先在层级里选、
## 再在中间看、再去右边改"跳三块地方；**地图藏在房间页的第二个标签里**，
## 切走就没了。对着说明书能用，对着小孩不能用。
##
## 这一版的三条规矩：
##
##   1. **同时最多两层**：选东西和改东西在同一屏上，不再有"树 -> 视图 -> 检查器"。
##   2. **能不给名字就不给**：没有"层级 / 检查器 / 控制台 / 校验"这些词，
##      只有"步骤 / 在这里改 / 还差什么 / 检查一下"。
##   3. **常用在外，高级折叠**：每一步先摆最常改的几项，其余进「更多设置」。
##
## 左右两条分隔条能拖，**拖到底那一列就没了**（用户令 2026-09-11）：分隔条留在窗口边上，
## 抓住往回拖就出来；列里的东西窄到原来的最小宽就不再跟着挤，多出去的那截被切掉（`Drawer`）。
##
## 改错了按 Ctrl+Z 撤回、Ctrl+Y 恢复（`eng_undo.gd`，同一天的用户令）。
##
## ## 数据流
##
## 项目是一个 Dictionary（eng_model.gd），页面直接改它然后 `mark_dirty()`；
## 这里每 AUTOSAVE 秒把脏的项目写盘（eng_store.gd），退出时再写一次。
## 导出走 eng_export.gd：先图遍历校验，有 error 不让导（用户令）。
##
## ## 页面怎么摆进这套面板
##
## 每一页有三块：`self`（中间视图）、`insp_root`（检查器里那块）、
## `bar_root`（视图标题栏右边那条工具）。三块的显隐由 `_show_page()` 一起切，
## 页面自己不用管，详见 `eng_page.gd`。

const UI := preload("res://code/os/os_ui.gd")
const W := preload("res://code/engine/eng_widgets.gd")
const MODEL := preload("res://code/engine/eng_model.gd")
const STORE := preload("res://code/engine/eng_store.gd")
const EXPORT := preload("res://code/engine/eng_export.gd")
const DEMO := preload("res://code/engine/eng_demo.gd")
const AI := preload("res://code/engine/eng_ai.gd")
const MAP := preload("res://code/engine/eng_map.gd")
const UNDO := preload("res://code/engine/eng_undo.gd")
const FILES := preload("res://code/engine/eng_files.gd")
const STARTER := preload("res://code/engine/eng_starter.gd")

const PAGES := [
	["logo", "FE_TAB_LOGO", preload("res://code/engine/page_logo.gd")],
	["menu", "FE_TAB_MENU", preload("res://code/engine/page_menu.gd")],
	["phone", "FE_TAB_PHONE", preload("res://code/engine/page_phone.gd")],
	["rooms", "FE_TAB_ROOMS", preload("res://code/engine/page_rooms.gd")],
	["toys", "FE_TAB_TOYS", preload("res://code/engine/page_toys.gd")],
	["settings", "FE_TAB_SETTINGS", preload("res://code/engine/page_settings.gd")],
]

## 层级树里的 id 前缀 -> 哪一页。`sec:` 是分组标题本身。
const GO_PAGE := {
	"page:logo": "logo", "page:menu": "menu", "page:settings": "settings",
	"sec:phone": "phone", "sec:rooms": "rooms", "sec:toys": "toys",
	"night:": "phone", "room:": "rooms", "toy:": "toys",
}
## 反过来：一页选中的东西，在层级树里叫什么
const PAGE_PREFIX := {"phone": "night:", "rooms": "room:", "toys": "toy:"}
const PAGE_SELF := {"logo": "page:logo", "menu": "page:menu", "settings": "page:settings",
	"phone": "sec:phone", "rooms": "sec:rooms", "toys": "sec:toys"}

## ## 这一屏的字号比别处小一档（用户令 2026-09-08「不要显得太拥挤」）
##
## `os_ui.gd` 那套字号（S_TINY 28 / S_BODY 35 / S_HEAD 42 / S_BIG 49）是给
## **牛来 OS 那些窗口**定的：一屏就一个窗、一列表格。引擎这一屏同时要装
## 六颗步骤 + 一大块画布 + 地图 + 一整条设置 + 底下的清单，照那套字号来
## 满屏都是字，密不透风。
##
## 所以这儿单列一张表，整体降一档：标题用 HEAD 不用 BIG，步骤用 BODY 不用
## HEAD，其余一律 TINY。**只在这个文件里降** —— 不去改 os_ui 的常量，
## 那会把整个牛来 OS 一起弄小。
const F_TITLE := UI.S_HEAD          ## 工作区顶上「第 4 步 · 房间」
const F_STEP := UI.S_BODY           ## 左边六颗步骤按钮
const F_TEXT := UI.S_TINY           ## 其余全部：顶条按钮 / 说明 / 卡片标题 / 底条

## 每一步顶上那句白话。**一步一句，一句话说清"这一步在干嘛"** ——
## 不是帮助文档，是给一个第一次打开它的小孩看的。
const STEP_HINT := {
	"logo": "FE_HINT_LOGO", "menu": "FE_HINT_MENU", "phone": "FE_HINT_PHONE",
	"rooms": "FE_HINT_ROOMS", "toys": "FE_HINT_TOYS", "settings": "FE_HINT_SETTINGS",
}

const BACK_SCENE := "res://floor_scene/f6/floor6.tscn"
const BACK_ROOM := "ceo"
const AUTOSAVE := 1.5
## 顶条高。**比上一版的菜单栏 + 工具栏（60 + 88）还矮** —— 少了一整条菜单栏。
const TOP_H := 92
## 左边步骤列的宽。六颗按钮一列，字要能横着放下「4  房间」这么长。
const STEP_W := 330
## 三列各自的最小宽 —— 也就是**拖到底的位置**。右列的最小宽就是 RIGHT_W。
const STEP_MIN_W := 210
const WORK_MIN_W := 620
## 一颗步骤按钮多高。够大好点中，但**不铺满**：六颗加起来只占左边一半高
## （用户令 2026-09-08「不要显得太拥挤」）。下半截 2026-09-11 起是文档树（照 Godot 左下的文件系统）。
const STEP_H := 108
## 右边那一列的宽（地图 + 设置共用）。
##
## **这个数是量出来的，不是拍的**：`engine_walk` 会逐行量检查器里每个控件的
## 固有宽，最宽的一行（第 6 步那几个「几秒」输入框）要 838。窄一个像素，
## 那一行就被卡片边缘切掉一半 —— 而且 ScrollContainer 横向是关掉的，
## 连滚过去看的机会都没有。留 60 给两边的边框和留白。
const RIGHT_W := 900
## 右列上下怎么分：地图占 42%，设置占 58%。
## 地图再小就看不清机位编号了，再大设置就只剩一条缝。
const MAP_RATIO := 0.42
## 底条高。一句话 + 两三行「还差什么」，多的滚。
const BOTTOM_H := 168
const TOAST_HOLD := 2.6
const ENTER_FADE := 0.5

var _p: Dictionary = {}
var _dirty := false
var _save_t := 0.0
var _pages: Dictionary = {}
var _cur := ""
var _title: Label
var _content: Control
var _status: Label
var _status_r: Label
var _toast: Label
var _toast_tw: Tween
var _chooser: Control
var _chooser_list: VBoxContainer
var _chooser_sel := ""
var _modal: Control
var _dlg: FileDialog
var _menu: PopupMenu
var _ai: Node
var _fade: ColorRect
var _validate_t := 0.0
var _tool_btns: Array[Button] = []

# ---- 三块地方
## 左边六颗步骤按钮，下标 = PAGES 的下标
var _step_btns: Array[Button] = []
## 工作区顶上那两行：大字「第 4 步 · 房间」+ 小字一句白话
var _work_title: Label
var _work_hint: Label
## 这一步自己的几颗按钮（页面往里塞，`view_toolbar_host()`）
var _bar_host: HBoxContainer
## 右列上半截：**一直在的地图**
var _map: Control
var _inspector_host: Control
## 底条：一句话 + 没弄好的地方
var _console: VBoxContainer
## 右列两张卡的标题（地图 / 在这里改）—— 换语言时要重新填字
var _caps: Array[Label] = []
## 两条可拖的分隔条：外层切左边那列，内层切右边那列
var _split_l: HSplitContainer
var _split_r: HSplitContainer
## 撤回 / 恢复（Ctrl+Z / Ctrl+Y）。一个项目一份历史，换项目就清
var _undo := UNDO.new()
## 文档树（左边步骤列下半截）+ 文件预览（右边「在这里改」里，点了树里一个文件时顶掉这一页的设置）
var _files: Control
var _file_view: Control
var _file_scroll: ScrollContainer
## 左右两列是不是**玩家亲手拖窄的**（窄过了里面要的宽、被切掉一截）。
## 只有亲手拖窄的才让它切着；存盘的宽是按另一种语言量的、换了语言字变宽了，都不算 ——
## 那种情况自动撑回里面要的宽（`_unclip`），不然英文档一打开「1 OPENING」就被切成「OPENIN」。
var _cut := {"l": false, "r": false}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UI.C_LO
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var root := VBoxContainer.new()
	root.name = "frame"
	root.add_theme_constant_override("separation", 0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_build_topbar(root)
	_build_body(root)
	_build_bottombar(root)
	for spec in PAGES:
		var page: Control = (spec[2] as GDScript).new()
		page.name = String(spec[0])
		page.visible = false
		_content.add_child(page)
		page.boot(self)
		_pages[spec[0]] = page
	_build_toast()
	_build_chooser()
	_ai = AI.new()
	_ai.name = "ai"
	add_child(_ai)
	_menu = PopupMenu.new()
	_menu.name = "menu"
	_skin_popup(_menu)
	add_child(_menu)
	I18n.locale_changed.connect(_on_locale)
	_refresh_chrome()
	_open_chooser()
	_build_fade()


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)
	_save_now()


func _process(delta: float) -> void:
	if _dirty:
		_save_t += delta
		if _save_t >= AUTOSAVE:
			_save_now()
	if _validate_t > 0.0:
		_validate_t -= delta
		if _validate_t <= 0.0:
			_refresh_status()
			_refresh_console()
	if not _p.is_empty():
		_undo.tick(_p, delta, _mouse_held())


func _unhandled_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not k.pressed:
		return
	if k.keycode == KEY_S and k.ctrl_pressed:
		_save_now()
		say(tr("FE_SAVED"))
		accept_event()
	elif k.ctrl_pressed and (k.keycode == KEY_Z or k.keycode == KEY_Y):
		# **按住不连发**：一下一步。小孩按住不放的话，连发会一口气把半个作品撤没
		if not k.echo:
			_history(k.keycode == KEY_Y or k.shift_pressed)
		accept_event()
	elif k.keycode == KEY_ESCAPE:
		if _modal != null and _modal.visible:
			_close_modal()
			accept_event()
		elif _file_scroll != null and _file_scroll.visible:
			hide_file()
			accept_event()


# ============================================================================
#  顶条
# ============================================================================
## 一条到底，三组：左边「我的作品」+ 游戏名，中间四颗主动作，右边四颗。
##
## **上一版那条菜单栏（文件 / 编辑 / 视图 / 帮助）整条删了。** 下拉菜单是
## "藏起来的功能"，小孩不会去翻；里面的东西要么摆到了这一条上（打开作品 /
## 保存 / 检查 / 导出 / 语言 / 帮助），要么就摆回它该在的那一步里
## （「新建房间」在第 4 步的按钮上，「新建玩偶」在第 5 步）。
func _build_topbar(root: VBoxContainer) -> void:
	var bar := PanelContainer.new()
	bar.name = "topbar"
	bar.custom_minimum_size = Vector2(0, TOP_H)
	bar.add_theme_stylebox_override("panel", UI.box(UI.C_BAR, UI.C_LO, 3, 0, 0))
	root.add_child(bar)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 20)
	m.add_theme_constant_override("margin_right", 20)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 14)
	bar.add_child(m)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	m.add_child(h)
	_tool(h, "FE_PROJECTS", _open_chooser, false)
	_title = Label.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# **标题吃剩下的地方，按钮不让**：给标题设最小宽的话，一屏放不下时
	# 被挤出画面的是最右边那颗「返回办公室」—— 那是唯一的出口，不能丢。
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_title)
	_tool(h, "FE_SAVE", func(): _save_now(); say(tr("FE_SAVED")), false)
	_tool(h, "FE_VALIDATE", _on_validate, false)
	# **「导出为网页」是这一屏的主动作**，只有它是高亮键（keyed=true）——
	# 一屏上超过一颗高亮键，就等于一颗都没高亮。
	_tool(h, "FE_EXPORT", _on_export, true)
	_tool(h, "FE_OPEN_LAST", _open_last_export, false)
	# **只有一个弹簧，而且在标题身上**（标题 EXPAND_FILL）。这儿再加一个
	# 就是两个 EXPAND 平分空档 —— 标题只拿到一半，作品名当场被省略号吃掉。
	_tool(h, "FE_DOCK_ASSETS", _open_assets, false)
	_tool(h, "FE_SHORTCUTS", _open_help, false)
	_tool(h, "FE_LANG_SWITCH", _toggle_locale, false)
	_tool(h, "FE_BACK_OFFICE", _leave, false)


func _spacer() -> Control:
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sp


func _tool(parent: Control, key: String, cb: Callable, keyed: bool) -> Button:
	var b := Button.new()
	b.set_meta(&"i18n_key", key)
	b.custom_minimum_size = Vector2(0, TOP_H - 34)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(cb)
	parent.add_child(b)
	# pad 12 而不是 20：八颗按钮排一条，每颗省 16 px 就是一屏省 128 px，
	# 省出来的全变成按钮之间的空隙。
	UI.button(b, keyed, 12)
	_tool_btns.append(b)
	return b


func _toggle_locale() -> void:
	I18n.set_locale("en" if I18n.current_locale().begins_with("zh") else "zh_CN")


## 「打开做好的」—— 上次导出的文件夹还在就直接开，不用再导一遍。
func _open_last_export() -> void:
	if _p.is_empty():
		return
	var dir := STORE.globalize(EXPORT.target_dir(_p))
	if not DirAccess.dir_exists_absolute(dir):
		say(tr("FE_NO_EXPORT_YET"))
		return
	OS.shell_open(dir)


## 「怎么用」—— 上一版藏在帮助菜单里那五条，2026-09-11 加了第六条（文档树：点了看、拖了用）。
func _open_help() -> void:
	_modal_show(tr("FE_SHORTCUTS"),
		PackedStringArray([tr("FE_HELP_1"), tr("FE_HELP_2"), tr("FE_HELP_3"),
			tr("FE_HELP_4"), tr("FE_HELP_5"), tr("FE_HELP_6")]), [["FE_OK", _close_modal, true]])


# ============================================================================
#  主体：步骤列 + 工作区 + 右列（地图 / 设置）
# ============================================================================
func _build_body(root: VBoxContainer) -> void:
	var wrap := MarginContainer.new()
	wrap.name = "workspace"
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		wrap.add_theme_constant_override("margin_" + side, 18)
	root.add_child(wrap)
	# **左右两条边可以拖**（用户令 2026-09-08）。嵌套两层：
	#
	#     [步骤] | [ [工作区] | [地图+设置] ]
	#
	# 2026-09-11 用户令：「左右边的部分玩家可以移到底，直到消失；但是窄到一定程度，
	# 里面的元素宽度直接固定」。所以左右两列各套一层 `Drawer`：壳子的最小宽是 0
	# （拖到底 = 这一列没了），里面那一列窄到它原来的最小宽就钉住不再挤，多出去的那截切掉。
	# **中间工作区还是有最小宽**，挤不没 —— 那是干活的地方。
	# 位置照旧存盘，下次进来还在；拖没了的那一列，分隔条上的抓手常亮（`_grip`）。
	var inner := _hsplit()
	var outer := _hsplit()
	wrap.add_child(outer)
	_build_steps(outer)
	outer.add_child(inner)
	_build_work(inner)
	_build_right(inner)
	_split_l = outer
	_split_r = inner
	for sp: SplitContainer in [outer, inner]:
		sp.dragged.connect(func(_o: int): _on_dragged())
	for pair: Array in [[outer, outer.get_child(0)], [inner, inner.get_child(1)]]:
		var sp: SplitContainer = pair[0]
		var dr: Control = pair[1]
		dr.resized.connect(func(): _grip(sp, dr))
	_apply_layout()


## 一列拖没了：分隔条上的抓手一直亮着。平时它只在鼠标放上去时才出来 ——
## 那一列没了之后窗口边上只剩一条空缝，不亮着的话小孩不知道还能从那儿拖回来。
func _grip(sp: SplitContainer, dr: Control) -> void:
	sp.add_theme_constant_override("autohide", 0 if dr.size.x < 1.0 else 1)


## 左边六颗大按钮。**编号写在字里**（"1  开场"）—— 编号是给顺序的：
## 小孩不需要先懂"该做哪个"，照着 1 到 6 走一遍就有一个能玩的游戏。
## 一条可拖的竖分隔条，皮肤跟别处一致。
func _hsplit() -> HSplitContainer:
	var sp := HSplitContainer.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# 18 = 拖的时候手指头抓得住，又不至于在两块之间豁一条大缝。
	sp.add_theme_constant_override("separation", 18)
	sp.add_theme_constant_override("minimum_grab_thickness", 18)
	sp.mouse_default_cursor_shape = Control.CURSOR_HSPLIT
	return sp


func _build_steps(host: Control) -> void:
	var col := VBoxContainer.new()
	col.name = "steps"
	# 最小宽比默认窄一截：拖窄了还看得见「1 开场」这几个字就行。
	# 再往窄里拖，这一列就钉在这个宽、被壳子切掉（Drawer），直到整列没了。
	col.custom_minimum_size = Vector2(STEP_MIN_W, 0)
	col.add_theme_constant_override("separation", 12)
	var dr := Drawer.new(col, STEP_MIN_W)
	dr.name = "steps_drawer"
	host.add_child(dr)
	for i in PAGES.size():
		var pid := String(PAGES[i][0])
		var b := Button.new()
		b.name = "step_" + pid
		b.custom_minimum_size = Vector2(0, STEP_H)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(func(): _show_page(pid))
		col.add_child(b)
		_step_btns.append(b)
	# **文档树**（用户令 2026-09-11「fnaf引擎那里 添加一个文档树可以显示图片和媒体文件」）：
	# 步骤列的下半截本来空着 —— 照 Godot，左上是场景、左下是文件系统（eng_files.gd 文件头）
	var tree_body := _card(col, "FE_FILES", 1.0)
	_files = FILES.FileTree.new(self)
	_files.name = "files"
	_files.connect(&"picked", show_file)
	tree_body.add_child(_files)
	_files.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## 中间：顶上两行说明 + 这一步自己的按钮，下面是页面。
func _build_work(host: Control) -> void:
	var col := VBoxContainer.new()
	col.name = "work"
	col.custom_minimum_size = Vector2(WORK_MIN_W, 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	host.add_child(col)
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", UI.box(UI.C_FACE, UI.C_LO, 3, 0, 18))
	col.add_child(head)
	# **两行，不是两列。** 第一版是「左边(标题+说明) | 右边(按钮)」两列：
	# 英文档下按钮那组叫「COPY MAP LINKS」，一组三颗就把左边挤没了 ——
	# 标题被切成 "STEP 5   T"，说明挤成六行。
	# 现在标题跟按钮同一行（标题短，挤不着），说明单独占一整行（想多宽有多宽）。
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 6)
	head.add_child(hv)
	var hh := HBoxContainer.new()
	hh.add_theme_constant_override("separation", 24)
	hv.add_child(hh)
	_work_title = Label.new()
	_work_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_work_title.clip_text = true
	_work_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# **EXPAND 要设在 Label 自己身上。** 套一层 HBox 再给那层设 EXPAND 是没用的：
	# 外层拿到了空档，里层的 Label 只按自己的最小宽要地方 —— 而 clip_text 的
	# Label 最小宽是 0，于是标题被压成一条缝（英文档第一版就是这么没的）。
	_work_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hh.add_child(_work_title)
	# **一句白话，永远在**。上一版只有房间那一页有这么一句（FE_ROOMS_BAR_HINT），
	# 别的步骤进去就是一屏控件，没有一句话说这是在干嘛。
	_bar_host = HBoxContainer.new()
	_bar_host.name = "stepbar"
	_bar_host.add_theme_constant_override("separation", 8)
	_bar_host.alignment = BoxContainer.ALIGNMENT_END
	hh.add_child(_bar_host)
	_work_hint = Label.new()
	_work_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_work_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_work_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(_work_hint)
	var body := PanelContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.well(body, 14)
	col.add_child(body)
	_content = Control.new()
	_content.name = "content"
	_content.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_child(_content)


## 右边一列：**上半截地图（六步都在），下半截是选中那个东西的设置**。
func _build_right(host: Control) -> void:
	var col := VBoxContainer.new()
	col.name = "right"
	# **右列的最小宽是量出来的**（见 RIGHT_W 那段）：再窄，第 6 步那几行
	# 输入框就被卡片边缘切掉。所以往窄里拖时这一列**钉在 RIGHT_W 不再挤**，
	# 是外面那层壳子（Drawer）在变窄、把右边那截切掉 —— 直到整列没了。
	col.custom_minimum_size = Vector2(RIGHT_W, 0)
	col.add_theme_constant_override("separation", 12)
	var dr := Drawer.new(col, RIGHT_W)
	dr.name = "right_drawer"
	host.add_child(dr)
	var map_body := _card(col, "FE_VIEW_MAP", MAP_RATIO)
	_map = MAP.new()
	_map.ctx = self
	_map.connect(&"picked", _on_map_pick)
	map_body.add_child(_map)
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var insp_body := _card(col, "FE_DOCK_INSPECTOR", 1.0 - MAP_RATIO)
	_inspector_host = Control.new()
	_inspector_host.name = "inspector"
	_inspector_host.mouse_filter = Control.MOUSE_FILTER_PASS
	insp_body.add_child(_inspector_host)
	_inspector_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 文档树里点了一个文件：这块换成它的预览（跟页面自己那块互斥，`show_file` / `hide_file` 切）
	_file_scroll = ScrollContainer.new()
	_file_scroll.name = "file_view"
	_file_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_file_scroll.visible = false
	_inspector_host.add_child(_file_scroll)
	_file_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_file_view = FILES.FilePreview.new(self)
	_file_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_file_view.connect(&"back", hide_file)
	_file_scroll.add_child(_file_view)


## 一张卡：细标题 + 内容区。返回内容区（一个空的 Control，随便往里挂）。
##
## **不是可拖的面板**（上一版是 Dock + 分隔条）：位置写死，小孩拖不坏，
## 也就不需要「重置版面」那颗按钮和那份存盘。
func _card(col: VBoxContainer, key: String, ratio: float) -> Control:
	var pan := PanelContainer.new()
	pan.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pan.size_flags_stretch_ratio = ratio
	pan.add_theme_stylebox_override("panel", UI.box(UI.C_FACE, UI.C_LO, 3, 0, 0))
	col.add_child(pan)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	pan.add_child(v)
	var capm := MarginContainer.new()
	capm.add_theme_constant_override("margin_left", 14)
	capm.add_theme_constant_override("margin_right", 14)
	v.add_child(capm)
	var cap := Label.new()
	cap.set_meta(&"i18n_key", key)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.custom_minimum_size = Vector2(0, 42)
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	capm.add_child(cap)
	# **卡片标题的字得有人来填**：这两张卡挂在 engine 根上，不在页面的
	# refresh_lang() 走的那棵树里 —— 不记下来的话它们一辈子是空白条。
	_caps.append(cap)
	var wrap := PanelContainer.new()
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.well(wrap, 6)
	v.add_child(wrap)
	var body := Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	wrap.add_child(body)
	return body


## 点了地图上的一间房 —— 直接跳到第 4 步并选中它。
##
## 这是这一版最主要的"选东西"的路子：看着图上那一块，点它，右边就出来它的设置。
func _on_map_pick(id: String) -> void:
	_go("room:" + id)


func inspector_host() -> Control:
	return _inspector_host


# ============================================================================
#  文档树 -> 预览 / 拖到槽上
# ============================================================================
## 文档树点了一个文件：右边「在这里改」换成它的预览，这一页的设置先藏起来
## （跟 Godot 在文件系统里选中一个文件、检查器里看它一样）。
func show_file(path: String) -> void:
	if _p.is_empty() or path.is_empty():
		return
	_file_view.call("show_path", path)
	_file_scroll.visible = true
	_file_scroll.scroll_vertical = 0
	var ir := _page_insp(_cur)
	if ir != null:
		ir.visible = false


## 收起预览，右边回到这一页自己的设置。
##
## 什么时候收：点工作区 / 点地图（`_input`）、换一步（`_show_page`）、Esc、撤回、
## 预览底下「返回这一页的设置」，还有**从树里一开始拖文件**（`_notification`）——
## 拖就是要往槽上放，槽都在这一页的设置里，预览挡着就一个都看不见。
func hide_file() -> void:
	if _file_scroll == null or not _file_scroll.visible:
		return
	_file_view.call("stop")
	_file_scroll.visible = false
	_files.call("set_selected", "")
	var ir := _page_insp(_cur)
	if ir != null:
		ir.visible = true


func _page_insp(id: String) -> Control:
	if not _pages.has(id):
		return null
	return (_pages[id] as Node).get("insp_root") as Control


## 预览里「用在第 4 步 · 走廊」那一条点了：收起预览，跳过去
func go_to(id: String) -> void:
	hide_file()
	_go(id)


## 文档树拖过来的文件 -> 这个作品里的资源 id（eng_widgets 的槽收到拖放时调）。
## 登记过的直接用，不再拷一份；作品文件夹里别处的文件（玩家自己丢进来的）先拷进 assets/ 登记，
## 跟「添加图片」一样 —— 作品从来不引用 assets/ 外面的路径。"" = 导不进来。
func aid_for_file(path: String) -> String:
	if _p.is_empty() or path.is_empty():
		return ""
	var aid := STORE.aid_for_path(_p, path)
	if aid.is_empty():
		aid = STORE.import_asset(_p, path)
	return aid


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		var d: Variant = get_viewport().gui_get_drag_data()
		if d is Dictionary and (d as Dictionary).has("fe_file"):
			hide_file()


## 预览开着的时候点工作区 / 地图 = 回到这一页的设置。**不吃掉这一下**：点的那个东西照常响应
## （点了一间房，右边就是那间房的设置 —— 这正是想要的）。
func _input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if _file_scroll == null or not _file_scroll.visible:
		return
	if _chooser.visible or (_modal != null and is_instance_valid(_modal)):
		return
	for c: Control in [_content, _map]:
		if c != null and c.is_visible_in_tree() and c.get_global_rect().has_point(mb.position):
			hide_file()
			return


## 页面自己想换中间那个视图。**这一版没有视图标签了**（地图独立常驻，
## 别的页面本来就只有一个视图），留着这个函数是因为页面还在调它。
func set_view_tab(i: int) -> void:
	if _pages.has(_cur):
		(_pages[_cur] as Node).call("set_view", i)


func view_toolbar_host() -> HBoxContainer:
	return _bar_host


## 页面（底条、地图）拿得到某一页
func page(id: String) -> Node:
	return _pages.get(id)


## 拖过就照存的来；没拖过就把两列摆到默认宽。
##
## **不要拿 `split_offset` 当像素宽算**：SplitContainer 里它是相对量，
## 加在"哪个孩子会伸展"推出来的基准上，换个最小宽结果就不一样。
## 所以这儿走**量了再补**：看一眼那一列实际多宽，差多少就往 offset 上补多少。
func _apply_layout() -> void:
	await get_tree().process_frame
	if not is_instance_valid(_split_l):
		return
	var st := STORE.layout_load()
	if st.has("steps_w") and st.has("right_w"):
		_split_l.split_offset = int(st["steps_w"])
		_split_r.split_offset = int(st["right_w"])
		# 老版本存的没有这两个键 = 那时候根本拖不窄过内容，当然不是「亲手拖窄的」
		_cut["l"] = bool(st.get("steps_cut", false))
		_cut["r"] = bool(st.get("right_cut", false))
	else:
		await _fit_split(_split_l, _split_l.get_child(0) as Control, STEP_W, false)
		await _fit_split(_split_r, _split_r.get_child(1) as Control, RIGHT_W, true)
	await _unclip()


## `second` = 要量的是第二个孩子（那时 offset 变大它反而变小）。
func _fit_split(sp: SplitContainer, who: Control, want: int, second: bool) -> void:
	for i in 4:
		await get_tree().process_frame
		if not is_instance_valid(sp) or not is_instance_valid(who):
			return
		var d := want - int(who.size.x)
		if absi(d) <= 2:
			return
		sp.split_offset += -d if second else d


func _save_layout() -> void:
	if not is_instance_valid(_split_l):
		return
	STORE.layout_save({"steps_w": _split_l.split_offset, "right_w": _split_r.split_offset,
		"steps_cut": _cut["l"], "right_cut": _cut["r"]})


## 玩家拖了分隔条：记下两列是不是被拖得比里面要的还窄（见 `_cut`），再存盘。
## **等一帧再量**：拖的这一下 SplitContainer 还没重新摆孩子，这会儿量到的是拖之前的宽。
func _on_dragged() -> void:
	await get_tree().process_frame
	if not is_instance_valid(_split_l):
		return
	var l: Drawer = _split_l.get_child(0)
	var r: Drawer = _split_r.get_child(1)
	_cut["l"] = l.size.x < l.need() - 0.5
	_cut["r"] = r.size.x < r.need() - 0.5
	_save_layout()


## 不是玩家亲手拖窄的那一列，比里面要的宽还窄就撑回去（打开时、换语言后各来一次）。
## **不存盘**：这是自动撑的，玩家存的那个宽留着 —— 换回原来的语言它照样合适。
func _unclip() -> void:
	await get_tree().process_frame
	if not is_instance_valid(_split_l):
		return
	var l: Drawer = _split_l.get_child(0)
	var r: Drawer = _split_r.get_child(1)
	# +2：_fit_split 差 2 像素以内就收手，不多给这 2 像素的话最右边一列像素还是会被切
	if not _cut["l"] and l.size.x < l.need() - 0.5:
		await _fit_split(_split_l, l, ceili(l.need()) + 2, false)
	if not _cut["r"] and r.size.x < r.need() - 0.5:
		await _fit_split(_split_r, r, ceili(r.need()) + 2, true)


# ============================================================================
#  选中同步 / 跳转
# ============================================================================
## 页面自己换了选中（点了卡片 / 点了一只玩偶）时喊一声。
##
## 名字沿用上一版的 `sync_outline`（页面里有四处在调），但**层级树已经没有了** ——
## 现在它做的是：步骤按钮重新上色 + 地图跟着高亮。
func sync_outline() -> void:
	_refresh_steps()
	if _map != null:
		_map.call("set_selected", _map_sel_id())
		_map.call("set_selected_many", _map_sel_many())
		_map.call("refresh")


## 现在选中的东西里，**哪一个是地图上画得出来的**（房间 / 保安室）。
## 第 5 步选中的点也是房间 id，所以那一步也跟着高亮；选到 door_L 这种
## 地图上没有的东西时给空串，地图就什么都不高亮（而不是高亮错一间）。
func _map_sel_id() -> String:
	if not _pages.has(_cur) or _p.is_empty():
		return ""
	if _cur != "rooms" and _cur != "toys":
		return ""
	var sel := String((_pages[_cur] as Node).call("selected_object"))
	if sel == "office" or (_p["rooms"] as Dictionary).has(sel):
		return sel
	return ""


## 第 4 步框选了好几间：地图上一起垫底色（用户令 2026-09-11「框选多个房间」）。
func _map_sel_many() -> Array:
	if _cur != "rooms" or _p.is_empty() or not _pages.has(_cur):
		return []
	var out: Array = []
	for id in (_pages[_cur] as Node).call("selected_many"):
		if String(id) == "office" or (_p["rooms"] as Dictionary).has(id):
			out.append(String(id))
	return out


## 跳到某个东西（底条点一条、地图上点一间房，都走这儿）。
func _go(id: String) -> void:
	if _p.is_empty() or id.is_empty():
		return
	var pid := ""
	var obj := ""
	if GO_PAGE.has(id):
		pid = String(GO_PAGE[id])
	else:
		for k: String in GO_PAGE.keys():
			if k.ends_with(":") and id.begins_with(k):
				pid = String(GO_PAGE[k])
				obj = id.substr(k.length())
				break
	if pid.is_empty():
		return
	if pid != _cur:
		_show_page(pid)
	if not obj.is_empty():
		(_pages[pid] as Node).call("select_object", obj)
	sync_outline()


# ============================================================================
#  底条：做好了没有
# ============================================================================
## 上一版这块叫「控制台」，是四块面板里的一个标签，还得先切过去才看得见。
## 现在是**一条常驻的底边**：左边一句话（好了 / 还差几个），右边一条一行，
## 点一条就跳去那个东西。名字里没有"校验""控制台"这些词。
func _build_bottombar(root: VBoxContainer) -> void:
	var bar := PanelContainer.new()
	bar.name = "bottom"
	bar.custom_minimum_size = Vector2(0, BOTTOM_H)
	bar.add_theme_stylebox_override("panel", UI.box(UI.C_FACE, UI.C_LO, 3, 0, 0))
	root.add_child(bar)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 20)
	m.add_theme_constant_override("margin_right", 20)
	m.add_theme_constant_override("margin_top", 10)
	m.add_theme_constant_override("margin_bottom", 10)
	bar.add_child(m)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 24)
	m.add_child(h)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 4)
	# **定宽 + 省略号**：这两行是"还差几个 / 存没存"，长短随文案变；
	# 不定宽的话中文那档会把右边那张清单整个推出画面。
	lv.custom_minimum_size = Vector2(860, 0)
	lv.size_flags_horizontal = Control.SIZE_FILL
	h.add_child(lv)
	_status = Label.new()
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lv.add_child(_status)
	_status_r = Label.new()
	_status_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_r.clip_text = true
	_status_r.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lv.add_child(_status_r)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_child(sc)
	_console = VBoxContainer.new()
	_console.add_theme_constant_override("separation", 4)
	_console.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_console)


func _refresh_console() -> void:
	if _console == null:
		return
	# **当场摘出树再 free**：queue_free 是帧末才真删，同一帧里
	# get_children() 会同时返回新旧两套（memory/main-menu-and-accounts 那条）。
	for c in _console.get_children():
		_console.remove_child(c)
		c.queue_free()
	if _p.is_empty():
		return
	var v := MODEL.validate(_p)
	var errs: Array = v["errors"]
	var warns: Array = v["warnings"]
	# **好了就一个字都不写。** 左边那句已经是"全都弄好了"，右边再写一遍
	# "全部通过，可以导出" 是同一件事说两遍 —— 两句话挤在一条底边上，
	# 读起来像有两条消息。
	if errs.is_empty() and warns.is_empty():
		return
	_console_rows(errs, tr("FE_ERR_PREFIX"), UI.C_BAD)
	_console_rows(warns, tr("FE_WARN_PREFIX"), UI.C_KEY)


func _console_rows(items: Array, prefix: String, col: Color) -> void:
	var lines := MODEL.describe(items)
	for i in items.size():
		var b := Button.new()
		UI.row(b, false)
		UI.put_fit(b, "%s  %s" % [prefix, lines[i]], UI.S_TINY)
		UI.tint(b, col)
		b.add_theme_color_override("font_hover_color", UI.C_KEY)
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, W.ROW_H - 14)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var go := String((items[i] as Dictionary).get("go", ""))
		if not go.is_empty():
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			b.tooltip_text = tr("FE_CONSOLE_GO")
			b.pressed.connect(func(): _go(go))
		_console.add_child(b)


func _refresh_status() -> void:
	if _p.is_empty():
		UI.put(_status, "", F_TEXT)
		UI.put(_status_r, "", UI.S_TINY)
		return
	var v := MODEL.validate(_p)
	var n := (v["errors"] as Array).size() + (v["warnings"] as Array).size()
	# **一句话，不报两个数。** 上一版写的是"3 个错误 1 个警告" ——
	# 小孩分不出错误和警告的区别，只需要知道"还有没有事要做"。
	UI.put_fit(_status, tr("FE_ALL_DONE") if n == 0 else tr("FE_TODO_N") % n, F_TEXT)
	UI.tint(_status, UI.C_INK if n == 0 else UI.C_KEY)
	UI.put_fit(_status_r, (tr("FE_UNSAVED") if _dirty else tr("FE_SAVED_OK")) + "   "
			+ _short_path(String(_p["id"])), UI.S_TINY)
	UI.tint(_status_r, UI.C_KEY if _dirty else UI.C_DIM)


# ============================================================================
#  素材管理与默认素材（上一版是底下那块面板的第二个标签；2026-09-11 用户令从「图和声音」改名）
# ============================================================================
## 做成弹窗而不是常驻面板：它是**偶尔来看一眼**的东西（哪些图没人用、
## 清一清），常驻的话六步里每一步都被它占掉一块地方。
func _open_assets() -> void:
	if _p.is_empty():
		return
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.custom_minimum_size = Vector2(1100, 0)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(1100, 620)
	box.add_child(sc)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	_assets_rows(list)
	var btns: Array = [["FE_GC_ASSETS", _gc_assets, false], ["FE_OK", _close_modal, true]]
	# 老作品没有默认素材（或者玩家删过几个）：给一颗补的按钮，全都在就不出现
	if STARTER.missing_in(_p) > 0:
		btns.push_front(["FE_STARTER_ADD", _add_starter, false])
	_modal_show(tr("FE_DOCK_ASSETS"), PackedStringArray(), btns, box)


func _gc_assets() -> void:
	if _p.is_empty():
		return
	var n := STORE.gc_assets(_p)
	mark_dirty()
	if n > 0:
		# **文件已经从磁盘上删掉了**：更早的快照里还指着它们，撤回过去就是一堆找不到的图
		_undo.reset(_p)
	hide_file()
	_files.call("refresh", true)
	_close_modal()
	say(tr("FE_GC_DONE") % n)


## 「放入默认素材」—— 老作品（2026-09-11 之前建的）没有那一份，或者玩家删过；
## 缺哪个补哪个，已经有的不重复装（eng_starter.install 按文件认）。
func _add_starter() -> void:
	if _p.is_empty():
		return
	var n := STARTER.install(_p)
	mark_dirty()
	_save_now()
	_files.call("refresh", true)
	_close_modal()
	say(tr("FE_STARTER_ADDED") % n)


func _assets_rows(host: VBoxContainer) -> void:
	var used := MODEL.referenced_assets(_p)
	var all: Dictionary = _p["assets"]
	if all.is_empty():
		W.note(host, "FE_NO_ASSETS")
		return
	var keys := all.keys()
	keys.sort()
	# 「没人用」只数会被「清理」删掉的：默认素材本来就是等着用的，清理也不删它们（eng_store.gc_assets）
	var idle := 0
	for aid: String in keys:
		if not used.has(aid) and not STORE.is_starter(_p, aid):
			idle += 1
	var head := Label.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.put(head, tr("FE_ASSETS_N") % [keys.size(), idle], UI.S_TINY)
	UI.tint(head, UI.C_DIM)
	host.add_child(head)
	for aid: String in keys:
		var a: Dictionary = all[aid]
		var starter := STORE.is_starter(_p, aid)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		var pic := TextureRect.new()
		pic.custom_minimum_size = Vector2(96, 64)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if String(a["kind"]) == "image":
			pic.texture = STORE.thumb(_p, aid)
		h.add_child(pic)
		var nm := Label.new()
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nm.clip_text = true
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tail := ""
		if String(a["kind"]) == "image" and int(a["w"]) > 0:
			tail = "   %d x %d" % [int(a["w"]), int(a["h"])]
		UI.put_fit(nm, String(a["name"]) + tail, UI.S_TINY)
		UI.tint(nm, UI.C_INK if used.has(aid) else UI.C_DIM)
		h.add_child(nm)
		if not used.has(aid):
			var un := Label.new()
			un.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var k := "FE_STARTER" if starter else "FE_UNUSED"
			un.set_meta(&"i18n_key", k)
			UI.put(un, tr(k), UI.S_TINY)
			UI.tint(un, UI.C_DIM if starter else UI.C_BAD)
			h.add_child(un)
		host.add_child(h)


# ============================================================================
#  标题 / 步骤 / 换页
# ============================================================================
func _refresh_chrome() -> void:
	refresh_title()
	# **put_fit 不是 put**：语言那颗在英文档下写的是「中文」，
	# term5x7 没有汉字，用 put 就是一个豆腐块（2026-09-08 英文截图）
	for b in _tool_btns:
		UI.put_fit(b, tr(String(b.get_meta(&"i18n_key"))), F_TEXT)
	for c in _caps:
		UI.put_fit(c, tr(String(c.get_meta(&"i18n_key"))), F_TEXT)
		UI.tint(c, UI.C_DIM)
	_refresh_steps()
	_refresh_work_head()


func refresh_title() -> void:
	var nm: String = String(_p.get("name", "")) if not _p.is_empty() else ""
	var s := tr("FE_TITLE")
	if not nm.is_empty():
		s += "  ·  " + nm
	UI.put_fit(_title, s, F_TEXT)
	UI.tint(_title, UI.C_KEY)


## 六颗步骤按钮的字和选中态。
func _refresh_steps() -> void:
	for i in _step_btns.size():
		var b: Button = _step_btns[i]
		var on: bool = String(PAGES[i][0]) == _cur
		UI.row(b, on)
		UI.put_fit(b, "%d   %s" % [i + 1, tr(String(PAGES[i][1]))], F_STEP)
		UI.tint(b, UI.C_KEY if on else UI.C_INK)


func _show_page(id: String) -> void:
	if not _pages.has(id) or _p.is_empty():
		return
	hide_file()
	# 切页之前先把手上这一步收起来（它记着是在哪一页做的，撤回时跳回那一页）；
	# 切过去之后页面重读时顺手补的字段**不算一步**（eng_undo.gd 文件头那段）
	if _undo.hush == 0:
		_undo.close(_p)
	_undo.hush += 1
	_cur = id
	for k in _pages.keys():
		var pg: Control = _pages[k]
		var on: bool = k == id
		pg.visible = on
		if pg.insp_root != null:
			pg.insp_root.visible = on
		if pg.bar_root != null:
			pg.bar_root.visible = on
	var cur: Node = _pages[id]
	cur.call("shown")
	_refresh_work_head()
	sync_outline()
	_undo.hush -= 1
	if _undo.hush == 0:
		_undo.rebase(_p)


## 工作区顶上那两行：「第 4 步 · 房间」+ 一句白话。
func _refresh_work_head() -> void:
	if _work_title == null:
		return
	var i := 0
	for k in PAGES.size():
		if String(PAGES[k][0]) == _cur:
			i = k
			break
	UI.put_fit(_work_title, "%s   %s" % [tr("FE_STEP_N") % (i + 1), tr(String(PAGES[i][1]))],
			F_TITLE)
	UI.tint(_work_title, UI.C_KEY)
	UI.put_fit(_work_hint, tr(String(STEP_HINT[String(PAGES[i][0])])), F_TEXT)
	UI.tint(_work_hint, UI.C_DIM)


# ============================================================================
#  提示条
# ============================================================================
func _build_toast() -> void:
	_toast = Label.new()
	_toast.name = "toast"
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_toast.offset_top = -BOTTOM_H - 130
	_toast.offset_bottom = -BOTTOM_H - 30
	_toast.modulate.a = 0.0
	_toast.z_index = 50
	add_child(_toast)


func say(msg: String) -> void:
	UI.put_fit(_toast, msg, F_TEXT)
	UI.tint(_toast, UI.C_KEY)
	_toast.add_theme_stylebox_override("normal", UI.box(Color(0.02, 0.03, 0.035, 0.94), UI.C_KEY, 3, 0, 24))
	if _toast_tw != null and _toast_tw.is_valid():
		_toast_tw.kill()
	_toast.modulate.a = 1.0
	_toast_tw = create_tween()
	_toast_tw.tween_interval(TOAST_HOLD)
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.5)


# ============================================================================
#  给页面用的接口
# ============================================================================
func project() -> Dictionary:
	return _p


func mark_dirty() -> void:
	_dirty = true
	_save_t = 0.0
	_validate_t = 0.6
	MODEL.touch(_p)
	# **撤回就记在这一个口子上**：页面改完数据都会喊这一声（eng_undo.gd 文件头）
	_undo.changed(_cur)
	_refresh_steps()


func _mouse_held() -> bool:
	return (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
			or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
			or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE))


## Ctrl+Z（撤回）/ Ctrl+Y、Ctrl+Shift+Z（恢复）。
## 对话框、项目列表开着，或者手上还按着鼠标（拖到一半）的时候不动。
func _history(redo: bool) -> void:
	var blocked := (_p.is_empty() or _chooser.visible or _mouse_held()
			or (_modal != null and is_instance_valid(_modal)))
	if blocked:
		return
	var e: Dictionary = _undo.redo(_p) if redo else _undo.undo(_p)
	if e.is_empty():
		say(tr("FE_REDO_NONE" if redo else "FE_UNDO_NONE"))
		return
	_restore(e["state"], String(e["page"]))
	say(tr("FE_REDONE" if redo else "FE_UNDONE"))


## 把项目整个换成一份快照，然后让看得见的地方全部重读。
##
## **换内容不换字典**：`_p` 还是同一个对象（页面、地图都是现取 `project()` 的），
## 里面每一层却都是新的 —— 页面手上攥着的旧子字典（检查器里那些输入框）全部作废，
## 所以当前页一定要整个 refresh，不能只重画。别的页面切过去时 shown() 会重读。
## 改的那一步要是在别的页面做的，先跳过去：不然撤掉的东西根本看不见，像没反应。
func _restore(state: Dictionary, page_id: String) -> void:
	# 撤回要让人看见撤掉的是什么 —— 那在这一页的设置里，不在文件预览里
	hide_file()
	var counters: Dictionary = (_p.get("counters", {}) as Dictionary).duplicate()
	var stamp: Variant = _p.get("modified")
	_p.clear()
	_p.merge(state.duplicate(true))
	# **编号只往上走**：资源的文件名就是编号（a5.png）。撤回「导进一张图」之后再导一张，
	# 编号要是跟着退回去，新图就会把磁盘上的旧文件盖掉 —— 而「恢复」那一格里还指着它。
	var c: Dictionary = _p.get("counters", {})
	for k in counters.keys():
		c[k] = maxi(int(c.get(k, 0)), int(counters[k]))
	_p["counters"] = c
	if stamp != null:
		_p["modified"] = stamp
	_undo.hush += 1
	if _pages.has(page_id) and page_id != _cur:
		_show_page(page_id)
	elif _pages.has(_cur):
		(_pages[_cur] as Node).call("refresh")
	refresh_title()
	sync_outline()
	_undo.hush -= 1
	_undo.rebase(_p)
	_dirty = true
	_save_t = 0.0
	_validate_t = 0.05
	MODEL.touch(_p)
	_refresh_steps()


func _save_now() -> void:
	if _dirty and not _p.is_empty():
		STORE.save_project(_p)
	_dirty = false
	_save_t = 0.0
	if _status_r != null:
		_refresh_status()


## 原生文件框。`kind` = "image" / "audio"；`cb(paths: PackedStringArray)`。
func pick_files(multi: bool, kind: String, cb: Callable) -> void:
	_drop_dialog()
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILES if multi else FileDialog.FILE_MODE_OPEN_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.use_native_dialog = true
	fd.title = tr("FE_PICK_IMAGES" if kind == "image" else
			("FE_PICK_FONT" if kind == "font" else "FE_PICK_AUDIO"))
	if kind == "image":
		fd.filters = PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp,*.bmp,*.tga ; " + tr("FE_KIND_IMAGES")])
	elif kind == "font":
		fd.filters = PackedStringArray(["*.ttf,*.otf,*.woff,*.woff2 ; " + tr("FE_KIND_FONT")])
	else:
		fd.filters = PackedStringArray(["*.ogg,*.mp3,*.wav ; " + tr("FE_KIND_AUDIO")])
	fd.files_selected.connect(func(paths: PackedStringArray): _drop_dialog(); cb.call(paths))
	fd.file_selected.connect(func(path: String): _drop_dialog(); cb.call(PackedStringArray([path])))
	fd.canceled.connect(_drop_dialog)
	fd.close_requested.connect(_drop_dialog)
	_dlg = fd
	add_child(fd)
	fd.popup_centered_ratio(0.7)


## 选一个**文件夹**（新建项目绑目录、打开已有项目文件夹）。`cb(dir: String)`。
func pick_folder(title_key: String, cb: Callable, start := "") -> void:
	_drop_dialog()
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.use_native_dialog = true
	fd.title = tr(title_key)
	if not start.is_empty():
		# 定位到那一层，**不是**定位到还不存在的目标文件夹本身
		var base := start if DirAccess.dir_exists_absolute(start) else start.get_base_dir()
		if DirAccess.dir_exists_absolute(base):
			fd.current_dir = base
	fd.dir_selected.connect(func(d: String): _drop_dialog(); cb.call(d))
	fd.canceled.connect(_drop_dialog)
	fd.close_requested.connect(_drop_dialog)
	_dlg = fd
	add_child(fd)
	fd.popup_centered_ratio(0.7)


func _drop_dialog() -> void:
	if _dlg != null and is_instance_valid(_dlg):
		_dlg.queue_free()
	_dlg = null


## 右键菜单 / 菜单栏下拉：items = [[i18n key, Callable], ...]，at = 画布坐标。
func menu(items: Array, at: Vector2) -> void:
	_menu.clear()
	var cbs: Array = []
	for i in items.size():
		_menu.add_item(tr(String(items[i][0])), i)
		cbs.append(items[i][1])
	for c in _menu.id_pressed.get_connections():
		_menu.id_pressed.disconnect(c["callable"])
	_menu.id_pressed.connect(func(id: int): (cbs[id] as Callable).call())
	_menu.reset_size()
	_menu.popup(Rect2i(Vector2i(at), Vector2i.ZERO))


func _skin_popup(pm: PopupMenu) -> void:
	var f := I18n.cjk_font()
	if f != null:
		pm.add_theme_font_override("font", f)
	pm.add_theme_font_size_override("font_size", I18n.cjk_font_size(UI.S_TINY))
	pm.add_theme_color_override("font_color", UI.C_INK)
	pm.add_theme_color_override("font_hover_color", UI.C_KEY)
	pm.add_theme_stylebox_override("panel", UI.box(UI.C_FACE, UI.C_KEY, 3, 0, 16))
	pm.add_theme_stylebox_override("hover", UI.box(UI.C_RAISE, UI.C_RAISE, 0, 0, 8))
	pm.add_theme_constant_override("v_separation", 10)


## 确认框：`cb` 只在点了「确定」时调。
func confirm(msg: String, cb: Callable) -> void:
	_modal_show(tr("FE_CONFIRM"), PackedStringArray([msg]),
		[["FE_OK", func(): _close_modal(); cb.call(), true], ["FE_CANCEL", _close_modal, false]])


## AI 写字。`cb(text)`；失败只 say，不调 cb。
func ai_text(prompt: String, cb: Callable) -> void:
	say(tr("FE_AI_WORKING"))
	_ai.gen_text(prompt, func(txt: String, err: String):
		if not err.is_empty():
			say(tr("FE_AI_FAIL") + "  " + err)
			return
		say(tr("FE_AI_DONE"))
		cb.call(txt))


## AI 出图：先弹一个框让人改提示词和张数，生成完导进项目，`cb(aids: Array)`。
func ai_images(hint: String, cb: Callable) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	var prompt := W.MultiText.new(hint)
	prompt.custom_minimum_size = Vector2(0, 220)
	box.add_child(prompt)
	var n := W.Stepper.new(1, 1, 4, 1, 0)
	W.row(box, "FE_AI_COUNT", n)
	W.note(box, "FE_AI_IMG_NOTE")
	_modal_show(tr("FE_AI_GEN"), PackedStringArray(), [
		["FE_GENERATE", func():
			var txt := prompt.text.strip_edges()
			_close_modal()
			if txt.is_empty():
				return
			say(tr("FE_AI_WORKING"))
			_ai.gen_images(txt, int(n.value), func(pngs: Array, err: String):
				if not err.is_empty():
					say(tr("FE_AI_FAIL") + "  " + err)
					return
				var aids: Array = []
				for i in pngs.size():
					var aid: String = STORE.import_bytes(_p, pngs[i], "png", "ai_%d.png" % (i + 1))
					if not aid.is_empty():
						aids.append(aid)
				if aids.is_empty():
					say(tr("FE_AI_EMPTY"))
					return
				say(tr("FE_AI_DONE"))
				mark_dirty()
				cb.call(aids)), true],
		["FE_CANCEL", _close_modal, false]], box)


# ============================================================================
#  通用对话框
# ============================================================================
func _modal_show(title: String, lines: PackedStringArray, buttons: Array, extra: Control = null) -> void:
	_close_modal()
	_modal = Control.new()
	_modal.name = "modal"
	_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal.z_index = 40
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal.add_child(dim)
	var pan := PanelContainer.new()
	pan.add_theme_stylebox_override("panel", UI.box(UI.C_FACE, UI.C_KEY, 4, 0, 32))
	pan.set_anchors_preset(Control.PRESET_CENTER)
	pan.custom_minimum_size = Vector2(1200, 0)
	_modal.add_child(pan)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	pan.add_child(v)
	var t := Label.new()
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.put_fit(t, title, UI.S_HEAD)
	UI.tint(t, UI.C_KEY)
	v.add_child(t)
	if lines.size() > 0:
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.custom_minimum_size = Vector2(0, minf(700, 60 * lines.size() + 20))
		v.add_child(sc)
		var lv := VBoxContainer.new()
		lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(lv)
		for line in lines:
			var l := Label.new()
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			UI.put_fit(l, line, UI.S_TINY)
			UI.tint(l, UI.C_INK)
			lv.add_child(l)
	if extra != null:
		v.add_child(extra)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	h.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(h)
	for spec in buttons:
		var b := Button.new()
		UI.put(b, tr(String(spec[0])), UI.S_BODY)
		UI.button(b, bool(spec[2]), 24)
		b.pressed.connect(spec[1])
		h.add_child(b)
	add_child(_modal)
	# 面板居中要等它量完尺寸
	await get_tree().process_frame
	if is_instance_valid(pan):
		pan.position = (size - pan.size) * 0.5


func _close_modal() -> void:
	if _modal != null and is_instance_valid(_modal):
		_modal.queue_free()
	_modal = null


# ============================================================================
#  校验 / 导出
# ============================================================================
func _on_validate() -> void:
	if _p.is_empty():
		return
	_refresh_console()
	var v := MODEL.validate(_p)
	var lines := PackedStringArray()
	for s in MODEL.describe(v["errors"]):
		lines.append(tr("FE_ERR_PREFIX") + " " + s)
	for s in MODEL.describe(v["warnings"]):
		lines.append(tr("FE_WARN_PREFIX") + " " + s)
	if lines.is_empty():
		lines.append(tr("FE_ALL_GOOD"))
	_modal_show(tr("FE_VALIDATE"), lines, [["FE_OK", _close_modal, true]])


func _on_export() -> void:
	if _p.is_empty():
		return
	_save_now()
	var r := EXPORT.export_project(_p)
	if not r["ok"]:
		_refresh_console()
		var lines := PackedStringArray()
		lines.append(tr("FE_EXPORT_BLOCKED"))
		for s in MODEL.describe(r["errors"]):
			lines.append(tr("FE_ERR_PREFIX") + " " + s)
		_modal_show(tr("FE_EXPORT"), lines, [["FE_OK", _close_modal, true]])
		return
	var lines := PackedStringArray()
	lines.append(tr("FE_EXPORT_DONE") % int(r["assets"]))
	lines.append(tr("FE_EXPORT_ENTRY"))
	lines.append(String(r["entry"]))
	lines.append(tr("FE_EXPORT_HOWTO"))
	for s in MODEL.describe(r["warnings"]):
		lines.append(tr("FE_WARN_PREFIX") + " " + s)
	var entry := String(r["entry"])
	var dir := String(r["dir"])
	_modal_show(tr("FE_EXPORT"), lines, [
		["FE_OPEN_BROWSER", func(): OS.shell_open(entry), true],
		["FE_OPEN_FOLDER", func(): OS.shell_open(dir), false],
		["FE_OK", _close_modal, false]])


# ============================================================================
#  项目列表
# ============================================================================
func _build_chooser() -> void:
	_chooser = Control.new()
	_chooser.name = "chooser"
	_chooser.set_anchors_preset(Control.PRESET_FULL_RECT)
	_chooser.z_index = 30
	_chooser.visible = false
	var dim := ColorRect.new()
	dim.color = Color(UI.C_WELL, 0.97)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_chooser.add_child(dim)
	var pan := PanelContainer.new()
	pan.name = "pan"
	pan.add_theme_stylebox_override("panel", UI.box(UI.C_FACE, UI.C_KEY, 4, 0, 32))
	pan.set_anchors_preset(Control.PRESET_CENTER)
	pan.custom_minimum_size = Vector2(1500, 1100)
	pan.offset_left = -750
	pan.offset_right = 750
	pan.offset_top = -550
	pan.offset_bottom = 550
	_chooser.add_child(pan)
	var v := VBoxContainer.new()
	v.name = "v"
	v.add_theme_constant_override("separation", 16)
	pan.add_child(v)
	var t := Label.new()
	t.name = "title"
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.set_meta(&"i18n_key", "FE_PROJECTS_TITLE")
	t.set_meta(&"head", true)
	UI.put(t, tr("FE_PROJECTS_TITLE"), UI.S_HEAD)
	UI.tint(t, UI.C_KEY)
	v.add_child(t)
	W.note(v, "FE_PROJECTS_NOTE")
	var wellp := PanelContainer.new()
	wellp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.well(wellp, 12)
	v.add_child(wellp)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	wellp.add_child(sc)
	_chooser_list = VBoxContainer.new()
	_chooser_list.add_theme_constant_override("separation", 6)
	_chooser_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_chooser_list)
	var h := HBoxContainer.new()
	h.name = "buttons"
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	var b_new := W.button(h, "FE_NEW_PROJECT", true, 22)
	b_new.pressed.connect(_ask_new_project)
	var b_open := W.button(h, "FE_OPEN_PROJECT", true, 22)
	b_open.pressed.connect(func(): if not _chooser_sel.is_empty(): _load(_chooser_sel))
	var b_add := W.button(h, "FE_ADD_FOLDER", false, 22)
	b_add.pressed.connect(_ask_add_folder)
	var b_dup := W.button(h, "FE_DUP_PROJECT", false, 22)
	b_dup.pressed.connect(func():
		if _chooser_sel.is_empty():
			return
		var np := STORE.duplicate_project(_chooser_sel)
		if np.is_empty():
			say(tr("FE_DUP_FAIL"))
			return
		_chooser_sel = String(np["id"])
		_refresh_chooser())
	var b_del := W.button(h, "FE_DEL_PROJECT", false, 22)
	b_del.pressed.connect(_ask_del_project)
	var b_demo := W.button(h, "FE_DEMO_PROJECT", false, 22)
	b_demo.pressed.connect(func():
		say(tr("FE_DEMO_BUILDING"))
		await get_tree().process_frame
		var lang := "en" if I18n.current_locale().begins_with("en") else "zh"
		var dp := DEMO.build("", lang)
		if dp.is_empty():
			say(tr("FE_ERR_DIR_FAIL"))
			return
		_chooser_sel = String(dp["id"])
		_refresh_chooser()
		_load(_chooser_sel))
	h.add_child(_spacer())
	var b_back := W.button(h, "FE_BACK_OFFICE", false, 22)
	b_back.pressed.connect(_leave)
	var b_close := W.button(h, "FE_CLOSE", false, 22)
	b_close.name = "close"
	b_close.pressed.connect(func(): if not _p.is_empty(): _chooser.visible = false)
	add_child(_chooser)


func _open_chooser() -> void:
	_save_now()
	_refresh_chooser()
	_chooser.visible = true
	var close := _chooser.get_node_or_null(^"pan/v/buttons/close") as Button
	if close != null:
		close.visible = not _p.is_empty()


func _refresh_chooser() -> void:
	for c in _chooser_list.get_children():
		c.queue_free()
	var items := STORE.list_projects()
	if items.is_empty():
		W.note(_chooser_list, "FE_NO_PROJECTS")
	for it in items:
		# **一行两层**：上面名字 + 有几间房几只玩偶，下面那个文件夹的路径。
		# 路径必须看得见 —— 项目现在住在玩家自己挑的文件夹里，不写出来就没人知道在哪。
		var b := Button.new()
		var id := String(it["id"])
		UI.row(b, id == _chooser_sel)
		b.custom_minimum_size = Vector2(0, W.ROW_H + 46)
		b.tooltip_text = "%s\n%s" % [id, String(it["modified"])]
		var m := MarginContainer.new()
		m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		m.add_theme_constant_override("margin_left", 18)
		m.add_theme_constant_override("margin_right", 18)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(m)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_child(col)
		var l1 := Label.new()
		l1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l1.clip_text = true
		UI.put_fit(l1, "%s      %s" % [String(it["name"]),
				tr("FE_ROOMS_TOYS") % [int(it["rooms"]), int(it["toys"])]], UI.S_TINY)
		UI.tint(l1, UI.C_KEY if id == _chooser_sel else UI.C_INK)
		col.add_child(l1)
		var l2 := Label.new()
		l2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l2.clip_text = true
		l2.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		UI.put_fit(l2, _short_path(id), UI.S_TINY)
		UI.tint(l2, UI.C_DIM)
		col.add_child(l2)
		b.pressed.connect(func(): _chooser_sel = id; _refresh_chooser())
		b.gui_input.connect(func(e: InputEvent):
			var mb := e as InputEventMouseButton
			if mb != null and mb.pressed and mb.double_click and mb.button_index == MOUSE_BUTTON_LEFT:
				_load(id))
		_chooser_list.add_child(b)


## 新建项目 —— **要绑一个磁盘文件夹**（用户令 2026-09-08）。
##
## 版面照 Godot 自己的项目管理器：名字 / 位置 / 浏览。位置跟着名字自动填
## `<文档>/FNAF Engine/<名字>`，**玩家一动过位置就不再自动跟**（否则他改完路径
## 再回去补一个字，路径就被冲掉了）。
## 长路径掐成 `C:/…/上一层/项目文件夹`。
##
## **掐中间不掐结尾**：区分两个项目靠的是最后那一两截，
## Label 的 TRIM_ELLIPSIS 砍的正好是那一头（2026-09-08 截图里两个同名示例
## 就是这么变得一模一样的）。完整路径在 tooltip 里。
func _short_path(s: String) -> String:
	var parts := s.replace("\\", "/").split("/", false)
	if parts.size() <= 3 or s.length() <= 46:
		return s
	return "%s/…/%s/%s" % [parts[0], parts[parts.size() - 2], parts[parts.size() - 1]]


func _ask_new_project() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	var name := W.TextBox.new("", tr("FE_NEW_PROJECT_PLACEHOLDER"))
	W.row(box, "FE_S_NAME", name)
	var path := W.TextBox.new(STORE.unique_dir(STORE.default_root(), tr("FE_UNTITLED")))
	# 路径比名字长得多，**得给够宽**，否则框里只看得见 `C:/Users/...` 那一小截
	path.custom_minimum_size = Vector2(1000, W.ROW_H - 8)
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 10)
	prow.add_child(path)
	var browse := W.button(prow, "FE_BROWSE", false)
	W.row(box, "FE_NEW_LOCATION", prow, "FE_NEW_LOCATION_HELP")
	W.note(box, "FE_NEW_LOCATION_HELP")
	var lang := W.Cycler.new(MODEL.LANGS, "en" if I18n.current_locale().begins_with("en") else "zh", MODEL.FX_KEY)
	W.row(box, "FE_S_LANG", lang, "FE_S_LANG_HELP")
	# lambda 抓的是值不是引用，标志位得放进一个容器里
	var st := {"typed": false}
	path.changed.connect(func(_t: String): st["typed"] = true)
	browse.pressed.connect(func():
		pick_folder("FE_PICK_FOLDER", func(d: String):
			st["typed"] = true
			path.text = d, path.text))
	name.changed.connect(func(t: String):
		if st["typed"]:
			return
		var nm := t.strip_edges()
		if nm.is_empty():
			nm = tr("FE_UNTITLED")
		path.text = STORE.unique_dir(STORE.default_root(), STORE.slug(nm)))
	_modal_show(tr("FE_NEW_PROJECT"), PackedStringArray(), [
		["FE_OK", func():
			var nm := name.text.strip_edges()
			if nm.is_empty():
				nm = tr("FE_UNTITLED")
			var dir := path.text.strip_edges().replace("\\", "/").rstrip("/")
			if dir.is_empty():
				say(tr("FE_ERR_DIR_EMPTY"))
				return
			if STORE.is_project_dir(dir):
				# 那儿已经有项目了 —— 不许盖掉，直接打开它更合玩家的意
				_close_modal()
				say(tr("FE_ERR_DIR_TAKEN"))
				_chooser_sel = dir
				_refresh_chooser()
				_load(dir)
				return
			var np := STORE.create_project(nm, lang.value, dir)
			if np.is_empty():
				say(tr("FE_ERR_DIR_FAIL"))
				return
			_close_modal()
			_chooser_sel = String(np["id"])
			_refresh_chooser()
			_load(_chooser_sel), true],
		["FE_CANCEL", _close_modal, false]], box)
	await get_tree().process_frame
	name.grab_focus()


## 「添加文件夹」—— 把一个**已经存在**的项目文件夹加回列表
## （换了机器、索引丢了、或者项目是别人拷给你的）。
func _ask_add_folder() -> void:
	pick_folder("FE_PICK_PROJECT_FOLDER", func(d: String):
		if not STORE.is_project_dir(d):
			say(tr("FE_ERR_NOT_PROJECT"))
			return
		STORE.register(d)
		_chooser_sel = d
		_refresh_chooser()
		say(tr("FE_ADDED")))


## 删除 —— **两个不一样的动作**，所以给两颗按钮不给一个「确定」。
##
## 文件夹是玩家自己挑的，里头很可能还堆着他自己的源图和笔记；
## 默认那颗只把它从列表里摘掉，文件一个不动。
func _ask_del_project() -> void:
	if _chooser_sel.is_empty():
		return
	var dir := _chooser_sel
	var nm := dir.get_file()
	for it in STORE.list_projects():
		if it["id"] == dir:
			nm = String(it["name"])
	var done := func(wipe: bool):
		STORE.delete_project(dir, wipe)
		if String(_p.get("id", "")) == dir:
			hide_file()
			_p = {}
			_dirty = false
			_undo.reset(_p)
			_files.call("refresh", true)
			refresh_title()
			_refresh_steps()
		_chooser_sel = ""
		_refresh_chooser()
		_open_chooser()
	_modal_show(tr("FE_DEL_PROJECT"),
		PackedStringArray([tr("FE_DEL_PROJECT_ASK") % nm, dir, tr("FE_DEL_ASK_2")]), [
		["FE_REMOVE_FROM_LIST", func(): _close_modal(); done.call(false), true],
		["FE_DELETE_FILES", func(): _close_modal(); done.call(true), false],
		["FE_CANCEL", _close_modal, false]])


func _load(dir: String) -> void:
	_save_now()
	var np := STORE.load_project(dir)
	if np.is_empty():
		say(tr("FE_LOAD_FAIL"))
		return
	hide_file()
	_p = np
	_dirty = false
	STORE.forget_textures()
	_chooser.visible = false
	_files.call("refresh", true)
	refresh_title()
	# **打开一个作品先落在第 1 步**（上一版落在房间那页）——
	# 六步是有顺序的，从第 1 步开始走一遍才叫"跟着做"。
	_show_page(_cur if not _cur.is_empty() else String(PAGES[0][0]))
	# 换了一个项目：撤回历史从这儿重新记（上一个项目的快照撤回来就串了）
	_undo.reset(_p)
	_refresh_status()
	_refresh_console()


# ============================================================================
#  进出场
# ============================================================================
func _build_fade() -> void:
	var lay := CanvasLayer.new()
	lay.name = "fade"
	lay.layer = 120
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(_fade)
	add_child(lay)
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, ENTER_FADE).set_trans(Tween.TRANS_SINE)


func _leave() -> void:
	_save_now()
	Global.f6_entry = BACK_ROOM
	if _fade != null:
		_fade.mouse_filter = Control.MOUSE_FILTER_STOP
		var tw := create_tween()
		tw.tween_property(_fade, "color:a", 1.0, 0.35).set_trans(Tween.TRANS_SINE)
		await tw.finished
	get_tree().change_scene_to_file(BACK_SCENE)


func _on_locale(_code: String) -> void:
	# 换语言时页面整个重读 —— 顺手补的字段不算一步（同 _show_page）
	_undo.close(_p)
	_undo.hush += 1
	_refresh_chrome()
	_refresh_status()
	_refresh_console()
	sync_outline()
	W.refresh_tree(_chooser)
	for k in _pages.keys():
		(_pages[k] as Node).call("refresh_lang")
		if k == _cur:
			(_pages[k] as Node).call("refresh")
	# 文档树里「素材 / 默认素材 / 主菜单」这几个文件夹名、预览里那几行都是界面字
	_files.call("refresh_lang")
	if _file_scroll.visible:
		_file_view.call("refresh_lang")
	_undo.hush -= 1
	if not _p.is_empty():
		_undo.rebase(_p)
	# 换了语言，步骤按钮上的字宽变了（中文「开场」和英文 OPENING 差一大截）
	_unclip()


# ============================================================================
#  左右两列的壳子
# ============================================================================
## **拖得到没有的一列**（用户令 2026-09-11「左右边的部分玩家可以移到底，直到消失；
## 但是窄到一定程度，里面的元素宽度直接固定」）。
##
## SplitContainer 拖不过孩子的最小宽，所以壳子自己报的最小宽是 0。里面那一列（body）
## 照原样排版：壳子比 `keep` 宽就跟着撑满；比 `keep` 窄就**钉在 keep 那么宽**，
## 多出去的那截被壳子切掉（clip_contents，**点击也一起切**：Godot 找鼠标下的控件时
## 不进切掉的那截）—— 字不会被挤成一条竖缝，检查器里的行也不会被压得乱折行。
## 左边对齐：窄了先切掉的是右边那截，每一行开头的字（「1 开场」、字段名）留得最久。
class Drawer extends Control:
	var body: Control
	var keep := 0.0

	func _init(b: Control, keep_w: float) -> void:
		body = b
		keep = keep_w
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(b)
		resized.connect(_lay)
		b.minimum_size_changed.connect(func():
			update_minimum_size()
			_lay())

	func _get_minimum_size() -> Vector2:
		return Vector2(0.0, body.get_combined_minimum_size().y)

	## 里面那一列要多宽才不被切：原来的最小宽和它自己排出来的最小宽取大的
	func need() -> float:
		return maxf(keep, body.get_combined_minimum_size().x)

	func _lay() -> void:
		var w := maxf(size.x, need())
		body.position = Vector2.ZERO
		body.size = Vector2(w, size.y)
		# 整列拖没了：里面的东西别再接键盘焦点（看不见的输入框还能被打字）
		body.visible = size.x >= 1.0
