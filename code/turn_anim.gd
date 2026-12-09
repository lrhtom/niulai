extends ColorRect

## 值班室**转身那一下**（用户令 2026-09-12「值班室玩家回头我想添加动画」+「要有动态模糊特效」）
##
## 原来转身是**硬切**：player.gd 把 `Global.player_look` 一翻，相机的 y 当帧
## 从 0 跳到 2064（前半间的全景图和回头看那张是上下摞着的两张图）。
## 现在中间插进 0.36 秒：一张 **360° 长条**上开个窗口横着滑过去，滑多快就糊多少。
##
## ## 料是真渲的
##
## `art/script/build_office_turn.py` 把 `build_office`（前半间）和 `build_look_back`
## （身后那间堆物间）建进**同一个 scene**，中间那面墙改成 `visible_camera = False`
## （相机看得穿、照样挡光），然后拿一台 360° 的全景相机拍一张 4915x960 的长条。
## 所以扫过去看到的侧墙、门洞、走廊漏进来的光，全是这间屋子本来的样子，不是糊出来的。
##
## ## 为什么是「滑窗口」而不是一串帧
##
## 全景（等距柱状）相机绕竖轴转的时候，画面里每个像素**只是横向平移**，没有形变。
## 所以整段转身 = 同一张图上滑窗口，而且：
##
##   · 玩家转身前左右看到哪儿都成立 —— 起始角度就是他现在这个角度（预渲帧序列
##     只有"正对前方"那一个角度是对的）；
##   · 动态模糊 = 沿横轴平均一段，长度按**这一帧真的转过多少度**现算，
##     比 Cycles 的运动模糊干净（不带噪点）也便宜，而且随时能调；
##   · 一张图，不是十几张全尺寸帧。
##
## ## 排在 perspective_fx **前面**
##
## 值班室的背景过一道柱面重投影（`2d/fx/perspective_pan.gdshader`，挂在 player 的
## 第一个子节点上，读屏）。这块盖板插在它前面 = 画出来的东西跟背景走同一道投影，
## 所以转身**开头和结尾跟实景接得上**，不用自己再算一次透视。
## （`player.gd._ready()` 里 `move_child(_turn_fx, 0)` 就是干这个的。）
##
## ## 头尾各淡一下
##
## 长条是「门开着、走廊灯关着、身后亮着」的那一种状态，实景里门可能关着、
## 玩偶可能正站在门口。所以头尾各 0.06 秒淡入淡出：那两头画面已经在糊了，
## 对不上的地方藏在里面。转到身后时还会压一层黑（veil）—— 游戏里回头本来就是
## 一整块黑 + 亮着的窗户（`code/look_back.gd`），压到位才接得上。

const SHADER := preload("res://2d/fx/turn_pan.gdshader")
const STRIP := preload("res://2d/office/turn_strip.png")
const S_WHOOSH := preload("res://audio/sfx/turn_whoosh.wav")

## 背景图在场景里的缩放（main.tscn 的 background_front / background_look_back）
const BG_SCALE := 2.405
## 全景底图的宽和水平视角（art/script/_lib.py 的 SIZES["office"] + build_office.HFOV）
const PANO_W := 2048.0
const PANO_FOV := 150.0
const PX_PER_DEG := PANO_W / PANO_FOV      # 13.6533 像素 / 度
## 长条尺寸（build_office_turn.py 的 STRIP_W / STRIP_H）。**改那边要改这边**
const STRIP_W := 4915.0
const STRIP_H := 960.0

## 转多久。0.36 秒 = 峰值大约 750°/秒，跟真的甩头一个量级
const DUR := 0.36
## 快门：一帧里画面扫过的那一段取多长来平均。0.5 = 电影常用的 180° 快门
const SHUTTER := 0.5
## 头尾淡入淡出各多久
const FADE := 0.06
## 转到身后压多黑。**现在是 0，压黑那件事搬进长条本身了**
## （用户令 2026-09-12「回头应该是整个全黑」，做法见 `art/script/post_office_turn.py`
## 的 `back_black()`：身后那半边按**列**乘 0，接缝羽化在 |90..105| 度那道隔墙上）。
##
## 为什么不在这儿压：这一层是**整幅一起暗**的。转到一半时画面里还有半间亮着的
## 办公室，整幅压黑会把那半边也一起压灰 —— 看着像"转身的时候屏幕自己在变暗"，
## 而不是"转向一间黑屋子"。按列压之后，黑的只有身后那一块，它随着转身滑进画面，
## 办公室该亮的一直亮到滑出画面为止。
##
## 留着这条路（shader 的 veil uniform 还在）是为了以后好调 —— 给个非 0 值就又能
## 整幅压暗了。原来的值是 0.82，而 0.82 恰恰是当初穿帮的原因之一：
## 转完停在 82% 黑，接着切到 look_back 的全黑，中间有一道 18% 的亮度台阶。
const VEIL_MAX := 0.0
## 每几像素取一次样。取太密没意义（图本身就那么细），太疏会出现"重影梳子"
const TAP_PX := 3.0
const MAX_TAPS := 33
## 糊多长封顶（度）。快门本来该按"这一帧真的转过多少"算，但掉帧时那个数会飙到
## 七八十度 —— 取样次数封在 MAX_TAPS，摊开就是一格好几度，糊不成一条、糊成一把梳子。
## 封在 20° 上：60 帧时根本碰不到（峰值 12.5°），掉到 20 帧才会开始截断，
## 而那时候"短一点的糊"比"梳子"好看得多。
const MAX_BLUR_DEG := 20.0
const WHOOSH_DB := -4.0

signal finished

var playing := false

var _t := 0.0
var _dir := 1.0                ## +1 = 转去身后，-1 = 转回朝前
var _to_back := true
var _head0 := 0.0              ## 起始朝向（度，0 = 正前）
var _prev_head := 0.0
var _flipped := false
var _mat: ShaderMaterial
var _sfx: AudioStreamPlayer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color(1, 1, 1, 1)
	visible = false
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("strip", STRIP)
	material = _mat
	# **每个 uniform 都先写一遍**：没被赋过值的 uniform，get_shader_parameter()
	# 读回来是 null 不是 shader 里那个默认值（验收脚本读它，读到 null 当场报错）
	_apply(0.0, 0.0, 0.0, 0.0)
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx_turn"
	_sfx.stream = S_WHOOSH
	_sfx.volume_db = WHOOSH_DB
	add_child(_sfx)
	get_viewport().size_changed.connect(_fit)
	_fit()
	set_process(false)


## 铺满视口。**不能写死 2560x1600** —— 项目用 expand，宽屏的逻辑视口更宽
## （同 code/perspective_pan_fx.gd）。
func _fit() -> void:
	var vs := get_viewport().get_visible_rect().size
	position = -vs * 0.5
	size = vs
	if _mat != null:
		_mat.set_shader_parameter("span_u", (vs.x / BG_SCALE) / STRIP_W)
		_mat.set_shader_parameter("span_v", (vs.y / BG_SCALE) / STRIP_H)


## 相机现在横着看到哪个角度（度）。全景图横向像素 ∝ 角度，所以除一下就是。
func _head_of_x(x: float) -> float:
	return (x / BG_SCALE) / PX_PER_DEG


## 转起来。`to_back` = 转向身后。转身期间 Global.turn_busy 立着，
## 平移 / 平板 / 手电筒 / 转身条全都按"被挡住"算（见 Global.cam_blocking）。
func play(to_back: bool) -> void:
	if playing:
		return
	playing = true
	_to_back = to_back
	_flipped = false
	_t = 0.0
	_dir = 1.0 if to_back else -1.0
	var cam: Node2D = get_parent() as Node2D
	var x: float = cam.position.x if cam != null else 0.0
	# 转回来的时候人现在是朝后的，所以起始角度要加 180 —— 转完正好落回 x 对应的朝向
	_head0 = _head_of_x(x) + (0.0 if to_back else 180.0)
	_prev_head = _head0
	Global.turn_busy = true
	Global.turn_back_k = 0.0 if to_back else 1.0
	visible = true
	set_process(true)
	_apply(_head0, 0.0, 0.0, 0.0)
	if _sfx != null:
		_sfx.play()


## 快慢曲线：两头慢、中间快（三次的 in-out）。甩头就是这个形状。
static func _ease(k: float) -> float:
	if k < 0.5:
		return 4.0 * k * k * k
	var f := -2.0 * k + 2.0
	return 1.0 - f * f * f * 0.5


func _process(delta: float) -> void:
	_t += delta
	var k: float = clampf(_t / DUR, 0.0, 1.0)
	var e := _ease(k)
	var head := _head0 + _dir * 180.0 * e
	# **糊多长按这一帧真的转过多少度算**，不是按曲线现推 —— 掉帧时糊得更长，
	# 正好是快门该有的行为
	var d := absf(head - _prev_head)
	_prev_head = head
	# 走过一半 = 盖板不透明的那一段，在这儿把朝向翻过去，玩家看不见这一下硬切
	if not _flipped and e >= 0.5:
		_flipped = true
		Global.player_look = not _to_back
	var fade: float = minf(smoothstep(0.0, FADE, _t), smoothstep(0.0, FADE, DUR - _t))
	# 转到身后要压黑（看 look_back：回头本来就是一整块黑 + 窗户）
	var back_k: float = e if _to_back else 1.0 - e
	# 报给那块黑布（`look_back.gd` 靠它淡入淡出，见 Global.turn_back_k 的说明）
	Global.turn_back_k = back_k
	var veil: float = smoothstep(0.45, 1.0, back_k) * VEIL_MAX
	_apply(head, d * SHUTTER, veil, fade)
	if k >= 1.0:
		_stop()


func _apply(head: float, blur_deg: float, veil: float, fade: float) -> void:
	_mat.set_shader_parameter("center", 0.5 + head / 360.0)
	var bu: float = minf(blur_deg, MAX_BLUR_DEG) / 360.0
	_mat.set_shader_parameter("blur_u", bu)
	_mat.set_shader_parameter("taps", clampi(int(bu * STRIP_W / TAP_PX), 1, MAX_TAPS))
	_mat.set_shader_parameter("veil", veil)
	_mat.set_shader_parameter("fade", fade)


func _stop() -> void:
	set_process(false)
	visible = false
	playing = false
	# **停在终点上**，不要归零：转完朝后就是 1（黑布该一直不透明地盖着），
	# 归零的话 turn_busy 落下那一帧黑布会先透明一下
	Global.turn_back_k = 1.0 if _to_back else 0.0
	Global.turn_busy = false
	finished.emit()


## 代打 AI 那一夜不演这段（它没有眼睛，0.36 秒纯亏时间）——
## 直接把朝向翻过去，跟以前一样。
static func skip_flip(to_back: bool) -> void:
	Global.player_look = not to_back
	# 不演这段也要把进度摆到终点，不然黑布会按"还朝前"算、整夜不显示
	Global.turn_back_k = 1.0 if to_back else 0.0
