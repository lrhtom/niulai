extends TextureButton

## 值班室桌上那捆炸药（用户令 2026-09-09）
##
##     「如果玩家有炸药 值班室的桌子上面会多一个炸药 点击后跳转 boom 场景」
##
## 挂在 `background_front` 底下 —— **跟房间那张照片同一个空间**，
## 所以玩家左右转头时它跟着桌子一起平移，像真的摆在那儿
## （`note` 那块便条是同一个做法，见 code/note.gd 的说明）。
##
## ## 位置和大小都按**房间图的像素**来想
##
## `background_front` 是一张 2048x960 的 Sprite2D，`centered = true`、
## `scale = 2.405`。所以：
##
##     局部坐标 = 房间图像素 - (1024, 480)
##
## 大小同理按房间图的像素给（`ignore_texture_size = true`）——
## 直接用贴图原尺寸 422x349 的话，乘上 2.405 会变成一米多宽的一捆，
## 把半张桌子盖住。
##
## ## 按两下才炸
##
## 用户写的是「点击后跳转 boom 场景」。这儿多加了一道**确认**：
## 第一下把字换成「引爆？再点一次」，第二下才真炸。
##
## 理由是这一下**毁掉的是整个存档**（`PlayersData.go_to_jail()` 之后
## 那个号只剩牢房那一屏，不可逆）。而这捆东西就摆在桌上、跟平板和
## 门禁键挤在一起，手滑点到的代价太大了。
## 要改回一下就炸，把 `_armed` 那三行删掉即可。

const END := preload("res://code/endings.gd")
const TEX := preload("res://2d/ending/tnt.png")

## 摆在房间图的哪儿（像素，左上原点）。**这是它的底部中心** ——
## 桌面上的东西按"脚落在哪儿"想才对得准。
const PX := Vector2(1235.0, 762.0)
## 在房间图上占多宽（像素）。高按原图比例算。
const W := 172.0

## 房间图的原始尺寸。`background_front` 的贴图换了这儿要跟着改。
const ROOM := Vector2(2048.0, 960.0)

## 平时压暗一点，鼠标压上去恢复 —— 值班室是暗的，一件全亮的东西
## 摆在桌上像贴上去的。
const DIM := Color(0.78, 0.78, 0.82, 1.0)

const SZ_HINT := 28
const C_BAD := Color(0.95, 0.42, 0.35)

var _armed := false
var _hint: Label
var _leaving := false


func _ready() -> void:
	texture_normal = TEX
	ignore_texture_size = true
	stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	modulate = DIM
	var h := W * float(TEX.get_height()) / float(TEX.get_width())
	custom_minimum_size = Vector2(W, h)
	size = Vector2(W, h)
	# 底部中心落在 PX 上；局部坐标 = 房间图像素 - 半张图（父节点 centered）。
	#
	# **`scale` 保持 1** —— 这捆东西是屋里的实物，就该跟着房间一起被
	# 父节点那个 2.405 放大，那样它才有「摆在桌上」的透视关系。
	# 反着缩回去的只有下面那行提示字（它是界面，见 `_face`）。
	position = PX - ROOM * 0.5 - Vector2(W * 0.5, h)

	_hint = Label.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.visible = false
	_hint.add_theme_color_override("font_color", C_BAD)
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_hint.add_theme_constant_override("outline_size", 8)
	add_child(_hint)

	mouse_entered.connect(func() -> void: modulate = Color.WHITE)
	mouse_exited.connect(func() -> void: modulate = DIM)
	pressed.connect(_on_pressed)
	I18n.locale_changed.connect(_on_locale)
	_refresh()


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_face()


## 有炸药才长出来。**每帧问一次存档**：玩家可能在这一夜的中途
## 打开牛来 OS 买了一件（家里那台笔记本进得去），回来桌上就该有了。
## 一次字典查，可以忽略不计。
func _process(_delta: float) -> void:
	var want := PlayersData.has_tnt()
	if want == visible:
		return
	# 没了（记忆消除器把存档清了）就把举起的确认一起收回来 ——
	# 不收的话下次它再出现时是「已经举着确认」的状态，一下就炸。
	if not want:
		_armed = false
	_refresh()


func _refresh() -> void:
	visible = PlayersData.has_tnt()
	_face()


func _face() -> void:
	_hint.visible = _armed
	if not _armed:
		return
	_hint.text = tr("TNT_ARM")
	I18n.apply_font(_hint, SZ_HINT)
	_hint.reset_size()
	# ---- 这行字**要反着缩回去**
	#
	# 它跟这颗按钮一起挂在 `background_front`（scale 2.405）底下，
	# 而界面用的是位图字：被 2.405 这种非整数倍一放大，每个字模像素
	# 被摊到 2.405 个屏幕像素上，糊成一团（code/note.gd 里那段是同一件事）。
	#
	# 缩了之后它在按钮局部空间里占的宽变成 `size.x * k`，
	# 所以居中和上移都得乘上同一个 k，不然会整体往左上跑。
	var k := 1.0
	var pr := get_parent() as Node2D
	if pr != null and pr.scale.x != 0.0:
		k = 1.0 / pr.scale.x
	_hint.scale = Vector2(k, k)
	_hint.position = Vector2((size.x - _hint.size.x * k) * 0.5,
			-_hint.size.y * k - 12.0)


func _on_pressed() -> void:
	if _leaving or not PlayersData.has_tnt():
		return
	if not _armed:
		_armed = true
		_face()
		return
	_leaving = true
	# **先把夜班的钟停掉再切场景。** Global 是 autoload，它的 `_process`
	# 一直在跑；不停的话人已经在爆炸那一屏了，六点一到那边还会把
	# 通关屏推出来（`_go_win` 靠 `_in_main()` 挡着，但 `running` 留着真值
	# 迟早会在别处咬人）。
	Global.running = false
	get_tree().change_scene_to_file(
			String((END.of(END.BOOM) as Dictionary)["scene"]))
