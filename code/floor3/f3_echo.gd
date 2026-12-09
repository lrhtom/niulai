extends Node2D

## 挂在 floor3.tscn 的 `echo` 上 —— **回声探测**：按空格放一圈音波，
## 波扫到的地方透出来，扫不到的地方还是黑的（用户令 2026-09-03）
##
## ## 为什么用 Light2D 而不是给黑幕写 shader
##
## 「音波所到之处为透明」听起来像是要在黑幕上挖洞，但真正难的不是挖洞，
## 是**挖出来的洞要被墙挡住** —— 音波不该穿墙。屏幕空间的 shader 想做遮挡
## 得自己传一份墙的 SDF 进去，改一次几何就要重烤一次。
##
## Godot 的 2D 光照本来就干这件事：`PointLight2D` + `LightOccluder2D`
## 自带阴影投射。所以这里：
##
##   f3_floor.gd 给每段墙生成一个 LightOccluder2D（跟碰撞体同一个矩形）
##   这里放一盏会长大的灯，墙自动把它挡住
##
## 结果是"看得见的范围"和"走得过去的范围"由同一份几何决定，不可能对不上。
##
## ## 两盏灯，各管一件事
##
##   `ring`  波前。贴图是个**环**，所以看着是一圈往外推的线，不是一团涨大的雾。
##           亮、快、扫过就没。
##   `glow`  余晖。实心衰减贴图，半径跟着波前走，波停下之后慢慢暗掉。
##           **没有它这个机制没法玩**：波过去就全黑的话，人根本来不及看清布局。
##
## ## 哪盏灯跟人走、哪盏不跟
##
##   ring / glow  **不跟**。挂在这个节点（Floor3 的直接子节点，世界坐标）底下，
##                按下空格那一刻才挪到人的位置。声音离开嘴之后就不跟着人跑了 ——
##                跟着走的话读起来像手电筒，不像回声。
##   idle         **跟**。挂在 `player` 底下（用户令 2026-09-03）。
##                它是"脚下那点看得见"，人走到哪就该亮到哪。
##
## 第一版三盏全挂在这儿，于是微光留在上一次探测的位置，人一走就把自己丢在黑里。

## 放一发的声音（用户令 2026-09-04，素材是用户给的）。
##
## **三个场景的回声探测共用这一个**：值班室的风管探测（yunque_detect.gd）、
## 2F 维修室那颗音波探测键（floor2/snack.gd）、这儿。
## 这一层的回声绑的是空格不是按钮，机制上仍是同一件事，所以跟着用同一个声。
##
## 只在**真的放出去**那一下响：冷却中、举着手机被 `f3_block` 挡下 —— 那两条
## 早退路径一声不出。它们本来就没放出波，给声音等于说"放了"。
const S_ECHO := preload("res://audio/sfx/echo_ping.mp3")

const P_RING := "res://2d/f3/echo_ring.png"
const P_GLOW := "res://2d/f3/echo_glow.png"

## 环贴图里那圈亮环在半径的哪一档 —— **必须跟 art/svg/gen_f3_bits.py 的
## RING_AT 一致**。对不上的表现是波前的位置跟墙对不齐（早一点或晚一点被挡住）。
const RING_AT := 0.80

## 波能推多远（像素）。**跟相机 zoom 是一对**，两个数绑在一起：
##
##     zoom 3 -> 一屏 853 x 533 世界像素 -> 半高 267 px
##     max_r 235 ≈ 10.2 m，比半高略小一点点
##
## 太大就溢出屏幕（玩家只看得见波的一小段弧，读不出是一圈），
## 太小就只照亮脚下。**改 zoom 一定要回来改这个。**
##
## 历史：第一版 700（zoom 1 时代）-> 175（zoom 4）-> 235（zoom 3，现在）。
@export var max_r := 235.0
## 波前速度（像素/秒）。跟 max_r 同比例 —— 推到头约 0.78 秒，
## 慢到看得清是"一圈波推出去"，又不至于等。
@export var wave_speed := 300.0
## 余晖从波停下开始，暗到全黑要多久（秒）。
@export var fade := 3.0
## 两次探测之间至少隔多久（秒）。不设的话可以按住空格当手电筒使。
@export var cooldown := 0.35
## 波前 / 余晖的亮度。
## 波前 / 余晖的亮度。**关阴影之后光不再被墙吃掉**，所以比开阴影那版低一档。
## 余晖是主要照明 —— 波前那个环内部是空的，照不亮房间，它只负责节奏。
@export var ring_energy := 2.4
@export var glow_energy := 1.15
## 脚下那点**常驻微光**（用户令 2026-09-03「常驻一小点光」）。
##
## 一开始是 0（全黑，纯靠探测）。实测那样连"我是不是贴着墙了"都判断不了，
## 两次探测之间就是在瞎挪 —— 紧张感没增加，只是烦躁。
## 现在给一小圈：只够看清脚边一两米，看路还是得靠回声。
##
## 半径 115 px ≈ 5 m，能量 0.9 —— 照得出脚边一两间屋的墙角，但比波前（2.4）
## 暗一档半，远处还是全黑。**这一档是照用户 2026-09-03 给的参考图定的**：
## 按图上墙的间距量出来，亮区直径约等于三个走廊宽。
@export var idle_energy := 0.9
@export var idle_r := 115.0

## 光的颜色。**白光**（用户令 2026-09-03「探测到的墙壁发白光」）——
## 墙在楼层图上本来就是近白的，白光一照就是白的；地面是暗灰，照亮也压得住。
## 之前那版是蓝光，结果整片地都是蓝的，墙反而看不出来。
@export var color := Color(0.97, 0.99, 1.0)

## 要不要投影。**默认关**（用户令 2026-09-03「不要有影子」）。
##
## 关掉之后音波会穿墙 —— 这是明确要的效果：一下探测把周围一整圈都点亮，
## 而不是只点亮当前这间屋。开阴影那版实测是"只看得见脚下这间屋 + 门口漏出去
## 的两道锥形光"，信息量太小，在 3588 m² 里没法用。
##
## 场景里那 79 个 LightOccluder2D **留着没删**：关阴影时它们完全不参与渲染，
## 不花性能；哪天想改回"音波不穿墙"，把这个开关打开就行，不用重新生成场景。
@export var shadows := false

## 探测键 = **空格**（用户令 2026-09-03 定案）。
##
## 中间短暂跟手机抢过这个键：手机原本照 2F 移植成空格开关，两件事撞在一起。
## 定案是**空格归探测、手机改成鼠标悬停条**（f3_phone.gd）—— 这样分工也更合理：
## 探测是一秒好几次的高频动作，该给键盘；举手机是偶尔看一眼，鼠标扫过去就行。
@export var key := KEY_SPACE

@onready var ring: PointLight2D = $ring
@onready var glow: PointLight2D = $glow
## **微光不在这个节点底下** —— 它挂在 `player` 上，所以永远跟着人；
## 波前和余晖挂在这儿，按下空格那一刻定位一次，之后不跟人走。
## 参数还是归这个脚本管（都是"回声系统"的设置），只是节点在别处。
@onready var idle: PointLight2D = get_parent().get_node_or_null(^"player/idle")

var _t := -1.0                   ## 本次探测已经走了多少秒；<0 = 没在放
var _cool := 0.0
var _ring_unit := 1.0            ## 贴图 1 倍缩放时波前在多少像素处
var _glow_unit := 1.0


## 回声声的播放器。见 `_beep()`。
var _sfx: AudioStreamPlayer


func _ready() -> void:
	_setup(ring, P_RING, ring_energy)
	_setup(glow, P_GLOW, glow_energy)
	_setup(idle, P_GLOW, idle_energy)
	# 单位半径**从贴图现算，不写死 512** —— 以后把贴图渲大一档，
	# 写死的数字会让波前悄悄偏掉，而这种偏差要贴着墙看才发现
	if ring and ring.texture:
		_ring_unit = ring.texture.get_width() * 0.5 * RING_AT
	if glow and glow.texture:
		_glow_unit = glow.texture.get_width() * 0.5
	if idle:
		idle.texture_scale = idle_r / maxf(1.0, _glow_unit)
		idle.visible = idle_energy > 0.0
	_show(false)


func _setup(l: PointLight2D, path: String, e: float) -> void:
	if l == null:
		return
	if ResourceLoader.exists(path):
		l.texture = load(path)
	else:
		push_error("f3_echo: 没有 %s —— 跑 python art/svg/gen_f3_bits.py" % path)
	l.color = color
	l.energy = e
	l.shadow_enabled = shadows
	l.blend_mode = Light2D.BLEND_MODE_ADD


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode == key:
		ping()
		get_viewport().set_input_as_handled()


## 放一发。**冷却中按下不排队也不报错** —— 排队会让连按之后波一发接一发
## 自己往外冒，看着像坏了。
func ping() -> bool:
	if _cool > 0.0:
		return false
	# 举着手机时不许探测 —— 手机盖着大半个屏，探了也看不见，
	# 但冷却已经走掉了，读起来像"这一下没响应"
	for n: Node in get_tree().get_nodes_in_group(&"f3_block"):
		if not is_instance_valid(n) or not n.has_method(&"blocks_look"):
			continue
		if bool(n.call("blocks_look")):
			return false
	var pl := get_parent().get_node_or_null(^"player") as Node2D
	if pl != null:
		global_position = pl.global_position   # 声音从人这儿出去，之后不跟着人
	_t = 0.0
	_cool = cooldown
	_beep()
	_show(true)
	return true


## 响一声。懒建 + 每次 `is_instance_valid`（同 left_screen_display.gd 的
## `_warn_beep`）。play() 掐掉上一声：冷却挡着连发，实际上重叠不了。
func _beep() -> void:
	if not is_instance_valid(_sfx):
		_sfx = AudioStreamPlayer.new()
		_sfx.name = "sfx"
		_sfx.stream = S_ECHO
		add_child(_sfx)
	_sfx.play()


func is_pinging() -> bool:
	return _t >= 0.0


func _process(delta: float) -> void:
	if _cool > 0.0:
		_cool = maxf(0.0, _cool - delta)
	if idle:
		idle.energy = idle_energy
		idle.visible = idle_energy > 0.0
	if _t < 0.0:
		return

	_t += delta
	var r: float = minf(max_r, wave_speed * _t)
	var travel: float = max_r / wave_speed          # 波推到头要多久

	# 波前：一直长到 max_r，到头之后那一小段路里淡出
	ring.texture_scale = maxf(0.001, r / _ring_unit)
	var tail: float = clampf((_t - travel) / 0.35, 0.0, 1.0)
	ring.energy = ring_energy * (1.0 - tail)

	# 余晖：半径跟着波前（所以照亮的正好是"波扫过的范围"），
	# 波停下之后才开始暗
	glow.texture_scale = maxf(0.001, r / _glow_unit)
	var af: float = clampf((_t - travel) / maxf(0.01, fade), 0.0, 1.0)
	glow.energy = glow_energy * (1.0 - af) * (1.0 - af)

	if _t >= travel + fade:
		_t = -1.0
		_show(false)


func _show(on: bool) -> void:
	if ring:
		ring.visible = on
	if glow:
		glow.visible = on
