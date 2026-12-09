extends Control

## 制作引擎每一页的**基类** —— 拿到 engine.gd（ctx）、几个钩子、几件排版零件。
##
##     build()         建界面（一次）
##     refresh()       项目变了 / 切到这一页时重读数据
##     refresh_lang()  切语言：默认把子树里带 i18n_key 的东西全刷一遍
##
## 页面**只改项目字典 + 喊 ctx.mark_dirty()**，存盘由 engine.gd 的自动保存管。
##
## ## 一页分散在三块面板里（2026-09-08 改成 Unity 那种停靠版面）
##
##     self        中间「视图」面板里的那块 —— 节点图 / 地图 / 预览
##     insp_root   右边「检查器」里属于这一页的那块（`insp_box()` 拿到可滚的 VBox）
##     bar_root    视图面板标题栏右边那条小工具（`toolbar()` 拿到，塞按钮进去）
##
## 三块的显隐都由 engine.gd 的 `_show_page()` 一起切，页面不用管。
## 想在中间放好几个视图（Unity 的「场景 / 游戏」）就覆盖 `views()` + `set_view()`。

const UI := preload("res://code/os/os_ui.gd")
const W := preload("res://code/engine/eng_widgets.gd")
const MODEL := preload("res://code/engine/eng_model.gd")
const STORE := preload("res://code/engine/eng_store.gd")

## 右侧检查器的宽（视口 2560）——现在由分隔条说了算，这个只当最小宽
const INSPECTOR_W := 760

var ctx: Node = null
## 右边检查器里属于这一页的那块
var insp_root: Control = null
## 视图标题栏右边那条小工具
var bar_root: HBoxContainer = null
## 中间是第几个视图
var view_i := 0

var _insp_box: VBoxContainer = null


func boot(c: Node) -> void:
	ctx = c
	# **必须是 and_offsets 那个**：页面这时已经挂在 content 底下了，
	# `set_anchors_preset()` 对树里的节点会把 offset 反算成负数、保持原来的
	# 0x0 尺寸 —— 2026-09-07 第一次截图六页全缩成一条。
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	insp_root = Control.new()
	insp_root.name = name + "_insp"
	insp_root.visible = false
	insp_root.mouse_filter = Control.MOUSE_FILTER_PASS
	ctx.inspector_host().add_child(insp_root)
	insp_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar_root = HBoxContainer.new()
	bar_root.name = name + "_bar"
	bar_root.visible = false
	bar_root.add_theme_constant_override("separation", 8)
	ctx.view_toolbar_host().add_child(bar_root)
	build()
	refresh_lang()


func p() -> Dictionary:
	return ctx.project()


func dirty() -> void:
	ctx.mark_dirty()


func build() -> void:
	pass


func refresh() -> void:
	pass


## 切到这一页。默认就是重读；页面要做别的（比如 fit 画布）就覆盖。
func shown() -> void:
	refresh()


## 中间视图面板上的标签（i18n key）。**页面自己保证 `set_view()` 认得下标。**
func views() -> PackedStringArray:
	return PackedStringArray(["FE_VIEW_MAIN"])


func set_view(i: int) -> void:
	view_i = i


## 层级树点了属于这一页的东西（房间 id / 玩偶 id / 第几夜 …）。
func select_object(_id: String) -> void:
	pass


## 这一页现在选中的是谁（层级树拿去高亮）。"" = 页面本身。
func selected_object() -> String:
	return ""


func refresh_lang() -> void:
	W.refresh_tree(self)
	if insp_root != null:
		W.refresh_tree(insp_root)
	if bar_root != null:
		W.refresh_tree(bar_root)


# ================================================================ 排版零件
## 视图标题栏右边那条小工具，按钮往里塞。
func toolbar() -> HBoxContainer:
	return bar_root


## 右边检查器里属于这一页的那块（可滚）。多叫几次拿到的是同一个。
func insp_box() -> VBoxContainer:
	if _insp_box != null:
		return _insp_box
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	insp_root.add_child(sc)
	_insp_box = VBoxContainer.new()
	_insp_box.add_theme_constant_override("separation", 12)
	_insp_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_insp_box)
	return _insp_box


## 老签名留着：中间一大块 + 右边检查器。返回 [中间(VBox), 检查器(VBox)]。
##
## 检查器现在是**另一块面板**（engine.gd 托管），不再是这一页里切出来的一条。
func split(parent: Control, _right_w := INSPECTOR_W) -> Array:
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(left)
	return [left, insp_box()]


## 整页一个能滚的表单（在**中间**那块里）。
func form(parent: Control) -> VBoxContainer:
	var pan := PanelContainer.new()
	pan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.well(pan, 20)
	parent.add_child(pan)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pan.add_child(sc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	return v


func clear(c: Control) -> void:
	for ch in c.get_children():
		c.remove_child(ch)
		ch.queue_free()


func gap(parent: Control, h := 12) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)


## 键盘删除等快捷键别打到正在打字的输入框上。
func typing() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit
