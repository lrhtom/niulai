extends Sprite2D

## 挂在 floor4.tscn 的 `bg/baozi` 上 —— **豹拉**（用户令 2026-09-04：
## 「豹子在每个场景的动画，**是的豹子是动态的**」）
##
## ## 它是一张贴在全景上的抠图，不是 3D
##
## 三段动画由 `art/script/build_f4_char.py` 渲成透明抠图、
## `post_f4_char.py` 拼成雪碧图（`2d/f4/baozi_<clip>.png` + `baozi.json`）：
##
##     idle   6 帧   站着喘气：你照到它、它还没动的那一刻
##     walk   6 帧   它在走
##     shock  4 帧   被电到那一下的抽搐
##
## 每张雪碧图**行 = 朝向、列 = 帧**。朝向只渲了 0/45/90/180 四档，
## 另外两档（-45/-90）靠 `flip_h` —— 豹拉左右基本对称，翻转看不出来，
## 而这一下省掉一半贴图内存。
##
## ## 为什么可以只渲一套、21 间屋共用
##
## 这一层整层是黑的，它身上唯一的光是玩家的**闪光灯** —— 而闪光灯
## **永远在相机上**（相机闪光灯本来就架在镜头上）。所以它的受光跟它站在
## 哪间屋一点关系都没有。变的只有方位，而方位就是那四档。
##
## ## 尺度不是试出来的，是算出来的
##
## 抠图按 40 度竖直视角渲，全景是 120 度铺 960 px。所以：
##
##     scale = (全景每度像素 / 抠图每度像素) x (渲染距离 / 实际距离)
##
## 两个"每度像素"都在 `baozi.json` 里，实际距离由这个脚本按它站在屋里
## 哪个位置算。**摆位对的是脚底**（`anchor`）不是图片中心 ——
## 图片中心会随姿势（抬手/迈腿）飘，脚底不会。
##
## ## 它只在被照到时才看得见
##
## 这个节点挂在 `bg` 底下，也就是在被 `dark`（CanvasModulate）压黑的那个画布里。
## 所以**闪光灯闪那一下**它才亮起来 —— 跟房间本身是同一套规则，不用另外写。
## **这一条是这一夜最要紧的一句代码**：如果把它挂到 CanvasLayer 上（像门按钮
## 那样），它就永远亮着，整个"摸黑找它"的玩法当场消失。

signal shocked(times: int)
signal hp_changed(hp: int)
signal caught()

const META := "res://2d/f4/baozi.json"

## ## 瘫痪之后它就不在了
##
## HP 归零 = 瘫痪。这时候它**从画面上消失**、**云雀也探不到**
## （用户令 2026-09-04）—— 剩下的事只有一件：举起平板按「交付」。
## 见 `_sync()` / `_after_shock()`，探测那半边在 `f4_tablet.ping()`。
##
## 电几次算带回（用户令：「电 10 次就成功带回」）。
##
## 2026-09-04 用户令又加了一句：手机上要显示「**豹子的 hp**」。
## 所以同一件事换个说法记账 —— `hp` 从 10 掉到 0，掉到 0 就是带回来了。
## 次数和 HP 是同一个数的两种读法，**只存一份**（`hp`），
## 电了几次由 `SHOCK_TARGET - hp` 反推，免得两个计数器各走各的。
const SHOCK_TARGET := 10
## 两次电击之间的冷却（秒）。没有的话按住键就刷满了。
const SHOCK_CD := 0.9
## 电到之后它逃走前愣住多久（秒）—— 抽搐那 4 帧的长度。
const SHOCK_HOLD := 0.65

## 动画速度（帧/秒）。idle 慢（喘气），walk 快（在跑）。
const FPS := {"idle": 7.0, "walk": 12.0, "shock": 14.0}

@onready var floor4: Node = _find_floor()

var meta: Dictionary = {}
var clip := "idle"
var yaw_deg := 0.0                 ## 它面朝哪儿（度，0 = 正对你）
var room := ""                     ## 它在哪间屋
var spot := Vector2.ZERO           ## 它在那间屋里的位置（房间局部米）
var hp := SHOCK_TARGET

var _sheets: Dictionary = {}
var _t := 0.0
var _cd := 0.0
var _hold := 0.0


func _find_floor() -> Node:
	var n: Node = self
	while n != null:
		if n.has_method(&"go") and n.has_method(&"neighbours"):
			return n
		n = n.get_parent()
	return null


func _ready() -> void:
	centered = true
	meta = _load()
	if meta.is_empty():
		push_warning("f4_baozi: 读不到 %s —— 先跑 f4char + post_f4_char" % META)
		visible = false
		return
	set_clip("idle")
	if floor4 != null and floor4.has_signal(&"room_changed"):
		floor4.connect(&"room_changed", func(_r: String) -> void: _sync())
	_sync()


func _load() -> Dictionary:
	if not FileAccess.file_exists(META):
		return {}
	var f := FileAccess.open(META, FileAccess.READ)
	if f == null:
		return {}
	var j: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return j as Dictionary if j is Dictionary else {}


func _clip_meta(c: String) -> Dictionary:
	var cs: Variant = meta.get("clips", {})
	if cs is Dictionary and (cs as Dictionary).has(c):
		return (cs as Dictionary)[c] as Dictionary
	return {}


func set_clip(c: String) -> void:
	var cm := _clip_meta(c)
	if cm.is_empty():
		return
	clip = c
	_t = 0.0
	if not _sheets.has(c):
		var p := String(cm.get("png", ""))
		if ResourceLoader.exists(p):
			_sheets[c] = load(p) as Texture2D
	texture = _sheets.get(c)
	hframes = int(cm.get("hframes", 1))
	vframes = int(cm.get("vframes", 1))
	_apply_frame()


# ================================================================ 每帧
func _process(delta: float) -> void:
	if texture == null:
		return
	_cd = maxf(0.0, _cd - delta)
	if _hold > 0.0:
		_hold -= delta
		if _hold <= 0.0:
			_after_shock()
	_t += delta * float(FPS.get(clip, 8.0))
	_apply_frame()


func _apply_frame() -> void:
	if hframes <= 0 or vframes <= 0:
		return
	var col: int = int(_t) % hframes
	# 行 = 朝向。**先折到 0..180 再挑档**：-45 和 +45 用同一行，
	# 靠 flip_h 分左右（雪碧图只渲了右半边，见文件头）。
	var a: float = wrapf(yaw_deg, -180.0, 180.0)
	flip_h = a < 0.0
	var yaws: Array = _clip_meta(clip).get("yaws", [0])
	var want: float = absf(a)
	var row := 0
	var best := 1e9
	for i in yaws.size():
		var d: float = absf(float(yaws[i]) - want)
		if d < best:
			best = d
			row = i
	frame = row * hframes + col


# ================================================================ 摆位
## 把它摆到"它所在的那间屋"里去。不在同一间就藏起来。
##
## **HP 归零之后永远藏着**（用户令 2026-09-04：「豹子 hp 为 0 后会消失」）——
## 那时候它已经瘫痪了，不再是画面上的一个威胁。这一条写在 `_sync()` 里
## 而不是只写在"倒下那一下"：写在这儿的话，玩家再怎么走来走去、
## 再进哪间屋，它都不会又冒出来。
func _sync() -> void:
	if floor4 == null or meta.is_empty():
		return
	var here := String(floor4.get("room"))
	visible = (room == here) and hp > 0
	if not visible:
		return
	_place()


## 按它在房间里的位置算出**全景上的像素**和缩放。
##
## 全景是等距柱状：经度 = 图上的横向，纬度 = 纵向。
## 相机站在房间正中、眼高 EYE，所以：
##
##     经度 = atan2(x, y) + heading      （heading 见 build_f4.HEADING_LOCK）
##     纬度 = atan2(z - EYE, 水平距离)
func _place() -> void:
	var r: Dictionary = floor4.call("info", room)
	if r.is_empty():
		return
	var pano: Dictionary = (floor4.get("meta") as Dictionary).get("pano", {})
	var pw := float(pano.get("w", 2880))
	var ph := float(pano.get("h", 960))
	var hfov := float(pano.get("hfov", 360.0))
	var vfov := float(pano.get("vfov", 120.0))
	var head := float(r.get("heading", 0.0))

	var dist: float = maxf(spot.length(), 0.6)
	var lon: float = rad_to_deg(atan2(spot.x, spot.y)) + head
	lon = wrapf(lon, -180.0, 180.0)
	# 脚底那一点的纬度（脚在地上，相机眼高 1.62）
	var lat: float = rad_to_deg(atan2(-1.62, dist))

	var cm := _clip_meta(clip)
	var cell: Array = cm.get("cell", [380, 470])
	var anchor: Array = cm.get("anchor", [190, 430])
	var ppd_pano := float(meta.get("pano_ppd", ph / vfov))
	var ppd_cut := float(cell[1]) / float(cm.get("vfov", 40.0))
	var sc: float = (ppd_pano / ppd_cut) * (float(cm.get("dist", 3.0)) / dist)
	scale = Vector2(sc, sc)

	# 全景像素 -> bg 局部（bg 是居中的 Sprite2D）
	var px := (0.5 + lon / hfov) * pw - pw * 0.5
	var py := (0.5 - lat / vfov) * ph - ph * 0.5
	# **对齐脚底不对齐图心**：把锚点在格子里的偏移换算成缩放后的像素，
	# 从脚底那一点反推图心该在哪儿。
	var off := Vector2(float(anchor[0]) - float(cell[0]) * 0.5,
			float(anchor[1]) - float(cell[1]) * 0.5) * sc
	position = Vector2(px, py) - off


# ================================================================ 电它
## 现在电得到它吗（在同一间屋、不在冷却、不在抽搐里）。
##
## **单独开一个方法**是因为电击棒的电要先扣：不先问一句的话，
## 冷却期间按一下也会扣掉一格电，玩家会觉得"电力莫名其妙在掉"。
func can_shock() -> bool:
	return visible and _cd <= 0.0 and _hold <= 0.0


## 玩家按了电击键。返回真表示这一下真的电到了。
func shock() -> bool:
	if not can_shock():
		return false
	hp = maxi(0, hp - 1)
	_cd = SHOCK_CD
	_hold = SHOCK_HOLD
	set_clip("shock")
	shocked.emit(shocks())
	hp_changed.emit(hp)
	if hp <= 0:
		caught.emit()
	return true


func _after_shock() -> void:
	# **电到 0 就是瘫痪了：抽搐放完直接消失**（用户令 2026-09-04）。
	# 放在抽搐结束而不是掉到 0 的那一瞬 —— 那 0.65 秒里你看得见它抽完、
	# 然后不见了，读起来是"它倒下了"；当场消失读起来是"它跑了"。
	if hp <= 0:
		visible = false
		return
	# 抽搐完就跑。**往哪儿跑由外面决定**（f4_floor 那边有整张房间图），
	# 这儿只负责换回走路那段动画 —— 位置一变 `_sync()` 会重新摆。
	set_clip("walk")


## 还差几次（= 它还剩多少 HP）。
func remaining() -> int:
	return maxi(0, hp)


## 已经电了几次。**从 hp 反推**，不另存一份计数器。
func shocks() -> int:
	return SHOCK_TARGET - hp


## HP 上限，给手机上那条 HP 用。
func hp_max() -> int:
	return SHOCK_TARGET


## 把它挪到另一间屋 / 另一个位置。`at` 是房间局部坐标（米），
## `face` 是朝向（度，0 = 正对相机）。
func move_to(rid: String, at: Vector2, face: float) -> void:
	room = rid
	spot = at
	yaw_deg = face
	_sync()
