extends "res://code/engine/eng_page.gd"

## 页 2 —— 主菜单（用户令：「主页写死只有 4 颗按钮：开始游戏 / 自定义夜 / 幕后 / 退出，
## 每颗点击后可以自定义特效（预设）」）
##
## 按钮**不能增删**，只能改字和特效；字留空导出时按项目语言给默认字
## （eng_export._fill_labels）。
##
## 中间那块是**摆放台**（用户令 2026-09-10「显示位置 旋转 大小自定义」）：
## 标题和四颗按钮直接拖着换位置、点中了改大小，照 engine.js 的 Menu 一比一画。
##
## 标题和四颗按钮都能**用一张图代替字**（用户令 2026-09-11）：这一页的表里一颗一个图片槽，
## 点中画面上那一件时属性面板的「外观」里也有同一个槽（改的是同一个键）。
## 新作品自带的默认素材里就有中英两套按钮字图和标题牌（eng_starter.gd），从文档树拖过来就行。

const BTN_KEYS := ["start", "custom", "extras", "quit"]
const BTN_LABEL := {"start": "FE_BTN_START", "custom": "FE_BTN_CUSTOM", "extras": "FE_BTN_EXTRAS",
	"quit": "FE_BTN_QUIT"}
const BTN_DEFAULT_ZH := {"start": "开始游戏", "custom": "自定义夜", "extras": "幕后", "quit": "退出"}
const BTN_DEFAULT_EN := {"start": "START", "custom": "CUSTOM NIGHT", "extras": "EXTRAS", "quit": "QUIT"}

const ST := preload("res://code/engine/eng_stage.gd")

## ## 选中一件 = 右边换成它的属性（用户令 2026-09-10「会有地方显示这些 ui 的属性，
## 并且布局参考 godot」）
##
## 跟 Godot 一样：点画面上的一件，检查器就是它（eng_stage.Props：位置 / 大小 ……）；
## 点画面空白处或者属性面板底下「返回这一页的设置」，右边回到这一页自己的那张表。

var _form: VBoxContainer
var _ed: ST.StageEditor
var _props: Control = null


func build() -> void:
	_form = insp_box()
	_ed = ST.StageEditor.new()
	_ed.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ed.edited.connect(dirty)
	_ed.stage.selected.connect(func(_id: String): _inspect())
	_ed.stage.moving.connect(func(_id: String): _sync_props())
	_ed.edited.connect(_sync_props)
	add_child(_ed)


func _sync_stage() -> void:
	var P := p()
	if P.is_empty():
		return
	var M: Dictionary = P["menu"]
	var defs: Dictionary = BTN_DEFAULT_EN if String(P["lang"]) == "en" else BTN_DEFAULT_ZH
	_ed.stage.bg = ST.first_tex(P, M["bg"])
	_ed.stage.bg_mode = "cover"
	_ed.stage.decor = func(st): ST.menu_decor(st, P)
	_ed.set_items(ST.menu_items(P, BTN_LABEL, defs))


func views() -> PackedStringArray:
	return PackedStringArray(["FE_VIEW_PREVIEW"])


func refresh() -> void:
	_sync_stage()
	_inspect()


func _inspect() -> void:
	clear(_form)
	_props = null
	var it: Dictionary = _ed.stage.item(_ed.stage.sel)
	if not it.is_empty():
		var pp := ST.Props.new(_ed, it, p(), ctx)
		pp.back.connect(func(): _ed.stage.select(""))
		_form.add_child(pp)
		_props = pp
		return
	_page_form()


func _sync_props() -> void:
	if _props != null and is_instance_valid(_props):
		_props.call("sync")


func _page_form() -> void:
	var M: Dictionary = p()["menu"]
	W.head(_form, "FE_P_MENU")
	W.note(_form, "FE_P_MENU_NOTE")
	gap(_form)
	W.head(_form, "FE_MENU_BG")
	var bg := W.ImageSetBox.new(ctx, M["bg"], true, "dark empty security office at night")
	bg.changed.connect(func(): dirty(); _sync_stage())
	_form.add_child(bg)
	var music := W.AudioSlot.new(ctx, M, "music", "FE_MENU_MUSIC")
	music.changed.connect(dirty)
	_form.add_child(music)
	var amb := W.Cycler.new(MODEL.AMBIENTS, String(M["ambient"]), MODEL.FX_KEY)
	amb.changed.connect(func(v: String): M["ambient"] = v; dirty())
	W.row(_form, "FE_MENU_AMBIENT", amb, "FE_MENU_AMBIENT_HELP")
	# ---- 标题：不放图就是作品名那行字；放了图就只画图（用户令 2026-09-11「主菜单的文字
	# 比如未命名这些的可以替换图片」—— 「未命名」就是没改过名字的作品名）
	gap(_form)
	W.head(_form, "FE_MENU_TITLE_HEAD")
	var ti := W.ImageSlot.new(ctx, M, "title_image", "FE_MENU_TITLE_IMG")
	ti.changed.connect(func(): dirty(); _ed.stage.queue_redraw())
	_form.add_child(ti)
	W.note(_form, "FE_MENU_TITLE_NOTE")
	gap(_form)
	W.head(_form, "FE_MENU_BUTTONS")
	W.note(_form, "FE_MENU_BUTTONS_NOTE")
	var defaults: Dictionary = BTN_DEFAULT_EN if String(p()["lang"]) == "en" else BTN_DEFAULT_ZH
	# **一颗按钮两行**：字段名 420 + 文本框 300 + 轮换器 380 挤在一行是 1120 宽，
	# 检查器只有 900 出头，横着就被切掉了（2026-09-08 截图）。
	# 2026-09-11 起多一行「按钮图片」：放了图就只画图，字那一行留着（清掉图就回到字）。
	for k in BTN_KEYS:
		var b: Dictionary = M["buttons"][k]
		W.head(_form, String(BTN_LABEL[k]))
		var label := W.TextBox.new(String(b["label"]), String(defaults[k]))
		label.changed.connect(func(t: String): b["label"] = t; dirty(); _ed.stage.queue_redraw())
		W.row(_form, "FE_MENU_BTN_TEXT", label)
		var pic := W.ImageSlot.new(ctx, b, "icon", "FE_MENU_BTN_PIC")
		pic.changed.connect(func(): dirty(); _ed.stage.queue_redraw())
		_form.add_child(pic)
		var fx := W.Cycler.new(MODEL.EFFECTS_CLICK, String(b["effect"]), MODEL.FX_KEY)
		fx.changed.connect(func(v: String): b["effect"] = v; dirty())
		W.row(_form, "FE_MENU_BTN_FX", fx)
	gap(_form)
	W.note(_form, "FE_MENU_QUIT_NOTE")
