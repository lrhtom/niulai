extends CanvasLayer

## 狼的维修室 —— **点击提示**（用户令 2026-09-12：「3楼狼的维修室内添加点击进入」
## 「3 楼狼的维修室全部按钮都添加点击提示」）
##
## 鼠标扫到屋里任何一颗键，键边上浮一行「点击：…」。由 `wolf_fix.gd` 在 `_ready()` 里建一个挂上去，
## 建完自己扫一遍场景树把所有 `BaseButton` 接上。
##
## ## 为什么是自己扫树，不是一颗颗接
##
## 这屋里有三十来颗键：狼身上那颗透明的、监控上三个页签、屋里那台机子四个小游戏的
## 一堆按钮、机体里那颗断开连接……而且 `wolf_fix.tscn` 是 `gen_wolf_fix_scene.py` **生成**的，
## 往场景里手加连接下次重新生成就没了。扫树 + 一张「名字 -> 提示词」的小表，
## 加了新按钮**自动**就有提示（查不到名字就用键自己的字，见 `_text_for`）。
##
## ## 牌子跟着鼠标走
##
## 不贴按钮：狼身上那颗透明的键几乎占满屏幕，贴着它摆会把牌子顶到屏幕最上面去（见 `_place`）。
## 提示自己在 layer 12，压在监控（8）和机体（10）上面。
##
## ## 悬停条不算
##
## 底边那两条拉监控的横条（`mon/bars/bar_*`）是**扫过去**就翻的，不是点的
## （`wolf_mon.gd` 接的是 `mouse_entered`），而且它们自己已经写着字了 —— 给它们再挂一条
## 「点击：」是错的提示。名字在 `SKIP` 里。

## 哪几颗键有自己的说法（节点名 -> 翻译 key）。查不到的走 `_text_for` 的兜底
const BY_NAME := {
	"hit": "WF_TIP_WOLF",          ## 狼身上那块透明的
	"exit": "WF_TIP_EXIT",         ## 机体里：断开连接
	"t0": "WF_TIP_TAB",            ## 监控三个页签
	"t1": "WF_TIP_TAB",
	"t2": "WF_TIP_TAB",
}
## 这几颗不挂（扫过就生效的横条，见文件头）
const SKIP := ["bar_up", "bar_dn"]

const PAD := Vector2(18.0, 10.0)       ## 提示牌的内边距
const GAP := 14.0                      ## 牌子离按钮多远
const SZ := 26                         ## 字号档

var room: Node                          ## wolf_fix.gd，问它监控举着没有
var _lbl: Label
var _panel: PanelContainer
var _hot: BaseButton = null


func _ready() -> void:
	layer = 12
	_panel = PanelContainer.new()
	_panel.name = "tip"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.05, 0.06, 0.92)
	sb.border_color = Color(0.588, 0.804, 0.824, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = PAD.x
	sb.content_margin_right = PAD.x
	sb.content_margin_top = PAD.y
	sb.content_margin_bottom = PAD.y
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.visible = false
	add_child(_panel)
	_lbl = Label.new()
	_lbl.name = "text"
	_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_lbl.add_theme_color_override("font_color", Color(0.85, 0.95, 0.97))
	_panel.add_child(_lbl)
	I18n.locale_changed.connect(_on_locale)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


## 把 `root` 底下所有按钮接上。`wolf_fix.gd` 在 `_ready()` 里调一次
func scan(root: Node) -> void:
	for b in _buttons(root):
		if SKIP.has(String(b.name)):
			continue
		b.mouse_entered.connect(_on_enter.bind(b))
		b.mouse_exited.connect(_on_exit.bind(b))


func _buttons(n: Node) -> Array[BaseButton]:
	var out: Array[BaseButton] = []
	if n is BaseButton:
		out.append(n as BaseButton)
	for c in n.get_children():
		out.append_array(_buttons(c))
	return out


## 这颗键该写什么：先查表；查不到就用键自己的字（Button 的 text，或者子节点 `cap` 那个 Label）
func _text_for(b: BaseButton) -> String:
	var key := String(BY_NAME.get(String(b.name), ""))
	if key == "WF_TIP_WOLF" and room != null and room.has_method(&"mon_busy") and bool(room.call("mon_busy")):
		# 监控举着的时候进不去（wolf_fix._enter_wolf 那条规矩）—— 提示直接说清楚，别让人点了没反应
		return tr("WF_TIP_WOLF_BUSY")
	if not key.is_empty():
		return tr(key)
	var cap := ""
	if b is Button:
		cap = (b as Button).text
	if cap.is_empty():
		var l := b.get_node_or_null(^"cap") as Label
		if l != null:
			cap = l.text
	return tr("WF_TIP_FMT") % cap if not cap.is_empty() else tr("WF_TIP_CLICK")


func _on_enter(b: BaseButton) -> void:
	if b.disabled or not b.is_visible_in_tree():
		return
	_hot = b
	_show()


func _on_exit(b: BaseButton) -> void:
	if _hot == b:
		_hot = null
		_panel.visible = false


func _show() -> void:
	if _hot == null:
		return
	_lbl.text = _text_for(_hot)
	I18n.apply_font(_lbl, SZ)
	_panel.reset_size()
	_panel.visible = true
	_place()


## **跟着鼠标**，不贴按钮：狼身上那颗透明的键几乎占满屏幕，贴"按钮上边"会把牌子顶到屏幕最上面、
## 压在标题那两行字上（2026-09-12 第一版截图就是这样）。跟着指针走的话，不管键多大都落在你正看的地方。
## 牌子摆在指针**右上**；右边 / 上边放不下就翻到左边 / 下边；最后再整体夹进屏幕。
func _place() -> void:
	if _hot == null:
		return
	var vp := Vector2(get_viewport().get_visible_rect().size)
	var m := get_viewport().get_mouse_position()
	var p := m + Vector2(GAP, -_panel.size.y - GAP)
	if p.x + _panel.size.x > vp.x - 8.0:
		p.x = m.x - GAP - _panel.size.x
	if p.y < 8.0:
		p.y = m.y + GAP * 2.0
	p.x = clampf(p.x, 8.0, maxf(8.0, vp.x - _panel.size.x - 8.0))
	p.y = clampf(p.y, 8.0, maxf(8.0, vp.y - _panel.size.y - 8.0))
	_panel.position = p.round()


func _process(_dt: float) -> void:
	# 键会动（狼在呼吸、监控在翻），提示跟着走；顺便把"监控举着"那句刷新掉
	if _hot != null:
		if _hot.disabled or not _hot.is_visible_in_tree():
			_hot = null
			_panel.visible = false
			return
		_show()


func _on_locale(_c: String) -> void:
	if _hot != null:
		_show()
