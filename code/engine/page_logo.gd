extends "res://code/engine/eng_page.gd"

## 页 1 —— 标志（用户令：「载入 logo 选择 + 特效选择」）
##
## 标志是一个图集（多张就自动轮播），没图就用标题文字；出场特效从
## eng_model.EFFECTS_ENTRANCE 里选，实现都在 engine_web/engine.js 的 FX.entrance。
##
## ## 中间那块是**摆放台**（用户令 2026-09-10「显示位置 旋转 大小自定义」）
##
## 原来是一张示意图（eng_dock.ScreenPreview，摆法跟游戏里其实不一样；2026-09-10 连文件一起删了）。
## 现在是 eng_stage 的摆放台：照 engine.js 的画法一比一画，标志图 / 标题 / 副标题
## 直接拖着换位置，点中了在下面改大小。**看到的就是导出以后的样子。**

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
	# 属性进右边检查器，中间那块留给**这一屏长什么样**（多张图会轮播）
	_form = insp_box()
	_ed = ST.StageEditor.new()
	_ed.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ed.edited.connect(dirty)
	_ed.stage.selected.connect(func(_id: String): _inspect())
	_ed.stage.moving.connect(func(_id: String): _sync_props())
	_ed.edited.connect(_sync_props)
	add_child(_ed)


## 摆放台跟着数据重建：有没有标志图 / 副标题空不空，能拖的东西就不一样
func _sync_stage() -> void:
	var P := p()
	if P.is_empty():
		return
	var L: Dictionary = P["logo"]
	_ed.stage.bg = ST.first_tex(P, L["bg"])
	_ed.stage.bg_mode = "cover"
	_ed.stage.decor = func(st): ST.logo_decor(st, P)
	_ed.stage.animate = (L["images"] as Array).size() > 1
	_ed.set_items(ST.logo_items(P))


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
	var L: Dictionary = p()["logo"]
	W.head(_form, "FE_P_LOGO")
	W.note(_form, "FE_P_LOGO_NOTE")
	gap(_form)
	W.head(_form, "FE_LOGO_IMAGES")
	var box := W.ImageSetBox.new(ctx, L, true, "game logo")
	box.changed.connect(func(): dirty(); _sync_stage())
	_form.add_child(box)
	gap(_form)
	var fx := W.Cycler.new(MODEL.EFFECTS_ENTRANCE, String(L["effect"]), MODEL.FX_KEY)
	fx.changed.connect(func(v: String): L["effect"] = v; dirty())
	W.row(_form, "FE_LOGO_EFFECT", fx, "FE_LOGO_EFFECT_HELP")
	var title := W.TextBox.new(String(L["title"]), String(p()["name"]))
	title.changed.connect(func(t: String): L["title"] = t; dirty(); _ed.stage.queue_redraw())
	W.row(_form, "FE_LOGO_TITLE", title, "FE_LOGO_TITLE_HELP")
	var sub := W.TextBox.new(String(L["subtitle"]))
	sub.changed.connect(func(t: String): L["subtitle"] = t; dirty(); _sync_stage())
	W.row(_form, "FE_LOGO_SUBTITLE", sub)
	var dur := W.Stepper.new(float(L["duration"]), 0.5, 30.0, 0.5, 1)
	dur.changed.connect(func(v: float): L["duration"] = v; dirty())
	W.row(_form, "FE_LOGO_DURATION", dur)
	var skip := W.Toggle.new(bool(L["skip"]))
	skip.changed.connect(func(v: bool): L["skip"] = v; dirty())
	W.row(_form, "FE_LOGO_SKIP", skip)
	gap(_form)
	W.head(_form, "FE_LOGO_BG")
	W.note(_form, "FE_LOGO_BG_NOTE")
	var bg := W.ImageSetBox.new(ctx, L["bg"], true, "dark background for a title screen")
	bg.changed.connect(func(): dirty(); _sync_stage())
	_form.add_child(bg)
