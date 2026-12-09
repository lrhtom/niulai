extends Control

## 五个 app 的共同底座 —— **只管三件事**：拿到桌面的引用、切语言重刷、
## 改完存档广播一声。
##
## 窗口长什么样、能不能拖、怎么关，全在 `os_window.gd`，app 一行都不管；
## 反过来 `os_window` 也不认识任何一个 app。两边只通过 `mount()` 那一下碰面。
##
## ## 为什么要广播「存档变了」
##
## 商店里买一件东西，钱变了 —— 而**档案那扇窗可能同时开着**，上面印着资金。
## 各窗自己缓存的话，商店这边扣了钱、档案那边还印着旧数，
## 玩家会以为买卖没成。所以：谁写存档谁喊一声 `changed()`，
## 所有窗重读一遍。窗少（最多五扇），重读一次不值几个字节。

const UI := preload("res://code/os/os_ui.gd")

## 桌面（`os_desktop.gd`）。弹提示、广播存档变更都从这儿走。
var bus: Node = null


## 桌面建完 app 之后调这一下。**别在 `_ready()` 里建界面** ——
## `_ready()` 跑的时候 `bus` 还没设上，弹提示会打空。
func boot(desk: Node) -> void:
	bus = desk
	if bus != null and bus.has_signal("save_changed"):
		bus.save_changed.connect(_on_save_changed)
	build()
	refresh_lang()


## **必须断开**：桌面活得比单扇窗久（关一扇窗只销毁这一个 app）。
## Godot 4 在对象释放时会自己收连接，但这一层是 `queue_free()` ——
## 从"标记要删"到"真的删"之间还有一整帧，那一帧里别处广播一次就打到
## 半死不活的实例上了（老几屏对 I18n 的处理是同一个理由）。
func _exit_tree() -> void:
	if bus != null and bus.has_signal("save_changed") \
			and bus.save_changed.is_connected(_on_save_changed):
		bus.save_changed.disconnect(_on_save_changed)


## 建界面。子类覆盖。
func build() -> void:
	pass


## 重刷文字 + 字体。**切语言和存档变更都走这一个入口** ——
## 分成两个函数的话迟早有一个漏刷（老商店页就是 `_refresh` 一个口子）。
func refresh_lang() -> void:
	pass


func _on_save_changed() -> void:
	refresh_lang()


## 我刚写了存档，别的窗重读一下。
func changed() -> void:
	if bus != null and bus.has_method("note_save_changed"):
		bus.call("note_save_changed")


## 买成功 / 领到赏金那一声（用户令 2026-09-09：「只买东西按钮使用 buy.mp3」
## 「收赏金也使用这个」）。**两处共用一条**：对玩家来说都是「钱到手了」。
const S_BUY := preload("res://audio/ui/buy.mp3")
## 原件峰值 0.0 dBFS，顶格。压到本作音效那条 -13 dBFS 的线上
## （那条线怎么定的见 art/script/quiet_sfx.py）。压在代码里不重编文件。
const BUY_DB := -13.0

## 删东西那一声（用户令 2026-09-09：「删除邮件 delete mail 使用」）。
##
## **2026-09-09 晚从 app_mail 搬到这儿** —— 文件夹那边也能删文件了
## （「文件夹文件可以删除」），两个 app 用同一声。各存一份的话
## 以后调音量只会调到一处，两边的删除听起来不一样响。
##
## **文件名带空格是用户起的，不改** —— Godot 读得了
## （`audio/sfx/system start.mp3` 同）。
const S_DEL := preload("res://audio/ui/delete mail.mp3")
## 原件峰值 -8.0 dBFS，压到本作音效那条 -13 dBFS 的线上。
const DEL_DB := -5.0


## 放一声。**交给桌面放，不在窗里放** —— 理由同下面的 `say()`。
func sfx(st: AudioStream, db := 0.0) -> void:
	if bus != null and bus.has_method("play_sfx"):
		bus.call("play_sfx", st, db)


## 弹一句提示（浮在桌面正下方，不是这扇窗里）。
##
## **提示归桌面管**，不归窗管：窗可能刚好被拖到屏幕外、或者正在关闭，
## 提示挂在窗里就跟着一起没了；而"买成功了没有"这句话是必须看见的。
func say(msg: String) -> void:
	if bus != null and bus.has_method("say"):
		bus.call("say", msg)


# ============================================================================
#  搭界面的小零件（各 app 共用，样式只有 os_ui 一个出处）
# ============================================================================
## **没有 `head()` 这种东西。**
##
## 第一版每个 app 顶上都印一行大字写自己叫什么 —— 结果截图上「员工档案」
## 出现两次：一次在标题栏，一次在内容里。真正的桌面软件不会这么干，
## 名字是**窗框**的事。要在窗口顶上放东西就放实际信息（商店那行资金），
## 不要放标题。


## 一条普通文字。`dim` = 次要（字段名、说明）。
func text(parent: Control, txt := "", base := UI.S_BODY, dim := false,
		pin_cjk := false) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.put(l, txt, base, pin_cjk)
	UI.tint(l, UI.C_DIM if dim else UI.C_INK)
	parent.add_child(l)
	return l


## 一颗按钮。`key` = 重点键（描琥珀边）。
func key_button(parent: Control, txt := "", key := false) -> Button:
	var b := Button.new()
	UI.put(b, txt, UI.S_BODY)
	UI.button(b, key)
	parent.add_child(b)
	return b


## 一条横向的分隔线。
func rule(parent: Control, col := UI.C_LO) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.custom_minimum_size = Vector2(0, 3)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


## 一块凹下去的区域（列表框 / 正文框）。返回里面那个 VBox。
func well(parent: Control, pad := 12) -> VBoxContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.well(p, pad)
	parent.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	return v


## 一块**能滚**的凹区域。返回里面那个 VBox。
func scroll_well(parent: Control, pad := 12) -> VBoxContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.well(p, pad)
	parent.add_child(p)
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(s)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(v)
	return v


## 撑开用的空白（把后面的东西顶到底 / 顶到右边）。
func spacer(parent: Control) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(c)
	return c


## 左右两栏。返回 [左, 右]。`lw` = 左栏宽（像素）。
func two_cols(parent: Control, lw: int, gap := 26) -> Array[VBoxContainer]:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(h)
	var a := VBoxContainer.new()
	a.custom_minimum_size = Vector2(lw, 0)
	a.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_child(a)
	var b := VBoxContainer.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_child(b)
	return [a, b]


## app 的最外层：一个带内边距的竖排。子类的 `build()` 从它开始往里放。
func page() -> VBoxContainer:
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for s: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + s, UI.PAD)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	m.add_child(v)
	return v
