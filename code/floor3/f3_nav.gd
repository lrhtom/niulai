extends Sprite2D

## 挂在 floor3.tscn 的 `hud/center/nav` 上 —— 玩家身边那个**导航箭头**
## （用户令 2026-09-03：「在玩家身边有一个导航箭头默认一直指电梯，可以在手机里面改」）
##
## ## 它绕着那颗蓝点转
##
## 父节点 `hud/center` 是个锚在 (0.5, 0.5) 的 Control，原点就是**视口正中**，
## 而玩家那颗点（`players_location`）也钉在那儿 —— 相机永远跟着人，
## 所以"屏幕正中"和"人在楼层的位置"本来就是同一个点（见 f3_player.gd 的说明）。
##
## 于是这里只要：
##
##     position = 方向 * RADIUS      箭头摆在点旁边
##     rotation = 方向.angle()       箭头指过去
##
## 不用做任何世界坐标 -> 屏幕坐标的换算。`f3_room_btn` 那边要换算，是因为
## 它标的是**楼层上某个固定位置**；这个箭头标的是**方向**，只跟玩家有关。
##
## ## 贴图是朝右画的
##
## `Vector2.angle()` 和 Sprite2D 的 `rotation` 都从 +x 轴起算，
## 而 `art/svg/gen_f3_bits.py` 的 `nav_arrow()` 就是朝右画的 ——
## 所以上面那句 `rotation = 方向.angle()` 不用补任何偏移。
## 换一张朝上的贴图就得到处补 `- PI/2`，补漏了的表现是"永远差 90 度"。
##
## ## 为什么挂在 CanvasLayer 上
##
## 3F 整层被 `dark`（CanvasModulate）压黑了。挂在主画布里的箭头会被一起压黑，
## 那就成了"看不见的指路牌"。CanvasLayer 是另一个画布，不吃那层黑 ——
## 跟蓝点、电梯标记同一个道理。
##
## ## 目标存在 Global，不是存在这儿
##
## `Global.f3_nav_target`（房间 id）。存这儿的话，玩家进一趟狼维修室再回来
## 场景重建，选的目标就没了，得重新选一遍。见 global.gd 里那段说明。

## 箭头离屏幕正中多远（像素）。**要绕开蓝点**：点的贴图 64px、半径 32，
## 90 让箭头尾巴离点边缘还有一截，读起来是"点旁边的指示"而不是"点长了个角"。
const RADIUS := 90.0

## 名字那行字摆在蓝点**正下方固定位置**，不跟着箭头绕。
##
## 第一版是让它跟箭头同方向、再外一圈（半径 148）—— 实测不行：
## 「电梯 · 5 米」这行字本身就有 220 px 宽，半宽 110 已经盖到半径 90 上的箭头了，
## 而字宽还随房间名变（“制作部前厅 · 25 米”更长），再往外推多少都不保险。
##
## 钉在正下方就跟字长彻底无关：箭头绕半径 90（算上尖端 126），
## 字在 y=170 上，永远差着 44 px，指哪个方向都不会撞。
const CAP_OFFSET := Vector2(0.0, 170.0)
const CAP_SIZE := 20
const C_CAP := Color(0.910, 0.659, 0.361)      ## 琥珀，跟箭头同色

## 到了目标房间里就不再指路了（指自己脚下没有意义），改成一行「已到达」。
## 判据是"人所在的房间 == 目标房间"，不是距离 —— 房间有大有小，
## 用距离的话大房间（建模间 310x220 px）站在门口就被判成到了。
const C_HERE := Color(0.541, 0.855, 0.588)     ## 绿：到了

## 转向的平滑（秒）。**不能是瞬时的**：人贴着墙走时方向会来回小幅抖，
## 硬跟的话箭头看着在颤。0.12 足够跟手，又把抖动抹平了。
const TURN_LERP := 0.12

## 名字那行字。**是兄弟节点，不是箭头的子节点**（踩过）：挂成子节点的话
## 它会跟着箭头一起 rotate，箭头指下方时字就是倒着的。
## 摆成兄弟之后两者同在 `hud/center` 的坐标系里，位置公式还是同一个。
@onready var cap: Label = get_parent().get_node_or_null(^"nav_cap") as Label

var _floor: Node = null                ## 带 room_at / rooms 的那个祖先
var _player: Node2D = null
var _phone: Node = null
var _shown_id := ""                    ## 上一帧填的是哪间屋，用来省掉重复设字
## 下一次算方向时**不插值、直接吸附**。开局要用（见 _ready 里的说明），
## 免得第一帧从错误方向慢慢转过来。
var _snap := true


func _ready() -> void:
	texture = texture if texture else load("res://2d/f3/nav_arrow.png")
	# **往上找**，不用 get_tree().current_scene —— 这个场景被别人 instantiate
	# 进去时 current_scene 就不是 Floor3 了（同 f3_phone._fill_rooms 的理由）。
	var n: Node = get_parent()
	while n != null and not n.has_method(&"room_at"):
		n = n.get_parent()
	_floor = n
	if _floor == null:
		push_warning("f3_nav: 没找到带 room_at 的祖先，箭头不会动")
		return
	_player = _floor.get_node_or_null(^"player") as Node2D
	_phone = _floor.get_node_or_null(^"hud/phone")
	I18n.locale_changed.connect(_on_locale)
	_shown_id = ""                     # 逼下一帧重填一次字
	# **不能在这儿就 _tick 定角**（踩过）：Godot 的 _ready 是自底向上跑的，
	# `hud/center/nav` 比场景根 `Floor3` 早 —— 那会儿 f3_floor._ready 还没把
	# 玩家摆到出生点，人还在原点，照那个位置算出来的方向是错的。
	# 表现是进这一层的头 0.3 秒箭头从一个莫名其妙的方向转过来。
	# 改成打个标记，第一次 _process 的时候直接吸附到位。
	_snap = true


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_shown_id = ""                     # 房间名要换一种语言重填


func _process(delta: float) -> void:
	_tick(delta)


func _tick(delta: float) -> void:
	if _floor == null or _player == null:
		return
	# 举着手机时收起来：手机盖住半个屏幕，箭头压在上面很乱
	# （左下角那块操作提示也是这么处理的，见 f3_floor._process）
	var busy := _phone != null and _phone.has_method(&"blocks_look") \
			and bool(_phone.call("blocks_look"))
	if busy:
		_hide()
		return

	var r := _room(Global.f3_nav_target)
	if r.is_empty():
		# 目标 id 在表里找不到（json 改了、存档里是老 id）—— 退回电梯，
		# 别让箭头无声无息地消失
		if Global.f3_nav_target != Global.F3_NAV_DEFAULT:
			push_warning("f3_nav: 找不到房间 %s，退回电梯" % Global.f3_nav_target)
			Global.f3_nav_target = Global.F3_NAV_DEFAULT
		_hide()
		return

	# 人已经在目标屋里了 -> 不指路，只报一句「到了」
	var here: Dictionary = _floor.call("room_at", _player.position)
	var arrived: bool = not here.is_empty() \
			and String(here.get("id", "")) == String(r.get("id", ""))

	visible = true
	if cap != null:
		cap.visible = true
	var to: Vector2 = _center(r) - _player.position
	if arrived or to.length() < 1.0:
		_arrived(r)
		return

	var dir := to.normalized()
	# 角度插值走 `angle_difference`：直接 lerp 两个角度会在 ±180 那道缝上
	# 绕一整圈（从 179° 转到 -179° 会扫过整个圆），表现是箭头偶尔猛甩一下
	var want := dir.angle()
	# 开局那一次直接吸附；之后才走插值（见 _snap 的说明）
	var k := 1.0 if _snap else minf(delta / TURN_LERP, 1.0)
	_snap = false
	rotation += angle_difference(rotation, want) * k
	position = Vector2.RIGHT.rotated(rotation) * RADIUS
	self_modulate = Color.WHITE
	_caption(r, to.length(), false)


## 收摊：箭头和那行字一起收。
##
## **字必须单独收**（踩过）：它是兄弟节点不是子节点（见 `cap` 那段），
## 所以 `visible = false` 只关掉箭头自己 —— 举起手机时会看到一行字
## 孤零零飘在那儿，旁边没有箭头。
func _hide() -> void:
	visible = false
	if cap != null:
		cap.visible = false


## 到了目标屋：箭头藏起来（指自己脚下没意义），只留一行绿字。
func _arrived(r: Dictionary) -> void:
	self_modulate = Color(1, 1, 1, 0)
	position = Vector2.ZERO
	_caption(r, 0.0, true)


## 蓝点下面那行字：房间名 + 还有多远。位置固定（见 CAP_OFFSET），
## 所以它跟那颗点读起来是一组："我在这儿，要去的是这个，还有这么远"。
func _caption(r: Dictionary, dist_px: float, arrived: bool) -> void:
	if cap == null:
		return
	var id := String(r.get("id", ""))
	# 米数每帧都在变，字每帧都要重设；房间名只在换屋/换语言时重设
	var m := dist_px / _ppm()
	var txt := tr(String(r.get("name_key", "")))
	if arrived:
		txt = "%s · %s" % [txt, tr("F3_NAV_HERE")]
	else:
		# **`%d m` 这种带 % 的模板要先 tr 再取模**，顺序反了就是把已经翻好的
		# 中文再查一次表（同 mail.gd / shift_result.gd 踩过的那处）
		txt = "%s · %s" % [txt, tr("F3_NAV_DIST") % int(round(m))]
	cap.text = txt
	cap.add_theme_color_override("font_color", C_HERE if arrived else C_CAP)
	if _shown_id != id or arrived:
		_shown_id = id
		I18n.apply_font(cap, CAP_SIZE)
	# 字块是居中对齐的，所以摆的时候要减掉半个框
	cap.position = CAP_OFFSET - cap.size * 0.5


## 楼层的比例尺（像素/米）。json 里有就用 json 的 —— 写死 23 的话
## 以后改了几何导出，屏幕上的米数会静静地不对。
func _ppm() -> float:
	var v := 23.0
	if _floor != null:
		var meta = _floor.get("meta")
		if meta is Dictionary:
			v = float((meta as Dictionary).get("ppm", v))
	return maxf(v, 0.001)


func _room(id: String) -> Dictionary:
	if _floor == null:
		return {}
	var rs = _floor.get("rooms")
	if not (rs is Array):
		return {}
	for r: Dictionary in rs:
		if String(r.get("id", "")) == id:
			return r
	return {}


## 房间形心。json 里的 `rect` 是 [x, y, w, h]（左上角 + 尺寸）。
func _center(r: Dictionary) -> Vector2:
	var q: Array = r.get("rect", [0, 0, 0, 0])
	return Vector2(float(q[0]) + float(q[2]) * 0.5,
			float(q[1]) + float(q[3]) * 0.5)
