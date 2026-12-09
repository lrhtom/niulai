extends Node3D

## 标题屋前墙那张横幅上，**最长的那道条纹** —— 点它拿第六份证据
##
## 用户令 2026-09-09：
##
##     「start 背后的画布上面的最长的条纹点击后 会给 ceo 为了节省成本
##       无视劳工法解散计算机开发部门的证据 这些就是全部证据」
##
## ## 那道条纹到底在哪儿
##
## 「画布」是前墙那张投影幕（`art/script/build_beginning_floor.py` 里的
## `banner`，参考照上那张「计算机学会」横幅）。幕布上有个 logo，
## 是**四条竖杠**，在那个文件里是这么摆的：
##
##     for i, (dx, hh) in enumerate(((-0.195, 0.20), (-0.065, 0.26),
##                                   (0.065, 0.22), (0.195, 0.16))):
##         box("logo%d" % i, (0.042, 0.006, hh),
##             loc=(dx, Y_FRONT + WALL_T / 2 + 0.035, 2.06 - (0.26 - hh)), …)
##
## `hh` 是**半高**，所以最长的是第二条（`hh = 0.26`，总高 0.52 米），
## 它的 Blender 坐标是 `x = -0.065`、`y = -5.395`、`z = 2.06`。
##
## Blender 是 Z 朝上、Godot 是 Y 朝上，这个项目里的换算是
## **Godot(x, y, z) = Blender(x, z, -y)**（拿 start.tscn 里现成的
## `hs_quit` 对过：它在 Godot 的 (2.95, 1.62, 5.05)，正是 EXIT_X=2.95、
## 眼高 1.62、门前 Blender y=-5.05）。于是：
##
##     Godot = (-0.065, 2.06, 5.395)
##
## 命中盒往屋里挪 12 厘米（`Z_OUT`），免得跟幕布本身的面片抢射线。
##
## ## 为什么是**藏着**的
##
## 屋里那三块牌子（START / GO HOME / QUIT）常年亮着字，因为它们是菜单。
## 这一件是**藏起来的东西**：平时什么都没有，准星扫上去才浮出一行字。
## 用户是按坐标指认它的（"最长的条纹"），说明本来就该是要找的东西。
##
## ## 拿走之后整块就不在了
##
## 同楼里那五件（`code/evidence/pickups.gd`）：存档里的 flag 一置真，
## 命中层归零、字也不再出现。**一个存档只能拿一次。**

const DOCS := preload("res://code/os/os_docs.gd")

const FLAG := "evid_labor"
## 命中盒的中心（Godot 世界坐标），推导见文件头。
const POS := Vector3(-0.065, 2.06, 5.395)
## 往屋里挪多少，别跟幕布的面片重叠。
const Z_OUT := 0.12
## 命中盒的**全尺寸**（不是半尺寸）。条纹本身是 0.084 x 0.52，
## 给宽一倍才瞄得上 —— 但仍然明显小于旁边那三条，
## 不至于"随便对着横幅扫一下就中"。
const BOX := Vector3(0.17, 0.56, 0.10)

## 字浮在条纹上方多少米。
const LBL_UP := 0.42
const LBL_PX := 0.0016              ## Label3D 的 pixel_size，跟屋里那三块牌子同档
const C_INK := Color(1.20, 0.86, 0.42)

const TOAST_SECS := 2.6

var _area: Area3D
var _lbl: Label3D
var _player: Node = null


func _ready() -> void:
	_area = Area3D.new()
	_area.name = "hs_evid"
	_area.position = POS - Vector3(0, 0, Z_OUT)
	_area.collision_layer = 2       # 第 2 层 = 热点，roam.gd 的射线打这一层
	_area.collision_mask = 0
	_area.monitoring = false        # 它不需要知道谁进来了，只等射线打
	add_child(_area)
	var sh := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = BOX
	sh.shape = bx
	_area.add_child(sh)

	_lbl = Label3D.new()
	_lbl.name = "lbl"
	_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_lbl.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	_lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_lbl.pixel_size = LBL_PX
	_lbl.modulate = C_INK
	_lbl.position = Vector3(0, LBL_UP, 0)
	# **平时不显示**，准星扫上来才浮出来（见文件头）。
	_lbl.visible = false
	_area.add_child(_lbl)

	_face()
	I18n.locale_changed.connect(_on_locale)
	# 玩家在 `../player`（start.tscn 的结构）。**往兄弟里找**而不是写死路径 ——
	# 那张场景是用户手摆的。
	_player = _find_player()
	if _player != null:
		_player.connect("focus_changed", _on_focus)
		_player.connect("activated", _on_activated)
	else:
		push_error("start_evid: 找不到带 focus_changed 的玩家节点")
	_refresh()


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _find_player() -> Node:
	var root := get_parent()
	if root == null:
		return null
	for c in root.get_children():
		if c.has_signal("focus_changed") and c.has_signal("activated"):
			return c
	return null


func _on_locale(_code: String) -> void:
	_face()


func _face() -> void:
	_lbl.text = tr("EV_LABOR_BTN")
	var f := I18n.ui_font()
	if f != null:
		_lbl.font = f
	_lbl.font_size = I18n.ui_font_size(56)


func _taken() -> bool:
	return bool(PlayersData.get_v(FLAG, false))


## 拿走之后**命中层归零** —— 光把 Label 藏起来的话，准星照样会停在
## 一块看不见的东西上（屋里三块牌子会跟着熄灭一次），那才最莫名其妙。
func _refresh() -> void:
	var live := not _taken()
	_area.collision_layer = 2 if live else 0
	if not live:
		_lbl.visible = false


func _on_focus(hs: Node3D) -> void:
	_lbl.visible = (not _taken()) and hs == _area


func _on_activated(hs: Node3D) -> void:
	if hs != _area or _taken():
		return
	PlayersData.set_v(FLAG, true)
	var nm := ""
	for d: Dictionary in DOCS.EVID:
		if String(d.get("flag", "")) == FLAG:
			nm = DOCS.txt_name(String(d["id"]))
	_refresh()
	_toast("%s   %s" % [tr("EV_GOT"), nm])


## 飘一句话。**自己建一个飘完就删的 Label**，不借 `ui/hud/toast`。
##
## 那块 Label 看名字像是个提示条，其实是**常驻的一行字**
## （现在写着「敬请期待」，见 start.gd 的 `_put(hud_toast, "ROAM_SOON")`），
## 而且切一次语言就被刷回去。占用它等于把标题屏本来那行字弄没了。
func _toast(msg: String) -> void:
	var root := get_parent()
	var hud := root.get_node_or_null(^"ui/hud") as Control
	if hud == null:
		print("[start_evid] ", msg)      # 找不到就至少留个痕
		return
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text = msg
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", Color(0.91, 0.66, 0.36))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	I18n.apply_font(l, 35)
	hud.add_child(l)
	l.reset_size()
	var vp := Vector2(get_viewport().get_visible_rect().size)
	l.position = Vector2((vp.x - l.size.x) * 0.5, vp.y * 0.66)
	var tw := create_tween()
	tw.tween_interval(TOAST_SECS * 0.55)
	tw.tween_property(l, "modulate:a", 0.0, TOAST_SECS * 0.45)
	await tw.finished
	if is_instance_valid(l):
		l.queue_free()
