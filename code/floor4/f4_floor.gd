extends Node2D

## 挂在 floor_scene/f4/floor4.tscn 的根 `Floor4` 上 ——
## **第 4 夜 · 4F 玩偶总装车间**（用户令 2026-09-04）
##
##     氧气计时      氧气没了就窒息失败；只有氧气室能补
##     电击玩具豹子   电 10 次电倒，再到平板上**交付**才算带回
##     点击式移动
##     闪光灯        整个场景是黑的
##     手机地图      横着的手机，上面还能放云雀回声
##
## ## 这一层跟 2F / 3F 各借了一半
##
##   跟 2F 一样  每间屋一张 2880x960 的等距柱状全景，站在屋里左右上下转头，
##               房间之间**点门走过去**。看图相机直接复用
##               `code/floor2/floor2_player.gd`。
##   跟 3F 一样  整层被 `dark`（CanvasModulate）压黑，靠一盏 Light2D 割出
##               看得见的区域。3F 那盏是回声波，这一层是**手电筒**。
##
## 新的那一半是：光**钉在屏幕正中**（`f4_torch.gd`）。相机一转，光斑扫过全景，
## 读起来就是"我拿着手电筒在扫"。物理上房间是 360 度都被渲亮的
## （等距柱状没法只照一个方向，见 art/script/build_f4.py），
## 但玩家永远看不到光斑以外的地方，所以分不出来。
##
## ## 谁管什么
##
##   这个脚本        房间图、点门走位、过场、氧气
##   f4_torch.gd     手电筒（跟着相机走）
##   f4_doors.gd     门按钮（运行时按 rooms.json 生成，投影到屏幕空间）
##   f4_baozi.gd     豹拉：在哪儿、什么姿势、被电了几次
##   f4_phone.gd     横着的手机：地图 + 云雀回声
##   floor2_player   转头和限位（**原样复用，一个字没改**）
##
## ## 几何是唯一来源
##
## `2d/f4/rooms.json` 由 `art/script/export_f4_meta.py` 从 `floor4f_geom.py`
## 导出，跟出全景的 `build_f4.py`、出手机地图的 `gen_map_4f.py` 是**同一份几何**。
## 所以"地图上看着通"和"真的走得过去"不可能对不上 —— 导出脚本自己会核对，
## 对不上就不出文件。

signal room_changed(rid: String)
signal o2_changed(v: float)
signal power_changed(v: float)
signal failed(reason: String)

const META := "res://2d/f4/rooms.json"
## 氧气室 / 充电室里那颗补给按钮（用户令 2026-09-10，原来在平板的「补给」tab）。
## 代码建、挂在 `hud` 底下，跟门牌同一层（整层的黑压不到它）。
const FILL := preload("res://code/floor4/f4_fill.gd")
const ROOM_DIR := "res://2d/f4/room/"

## 过场三段的时长（秒）。跟 2F 的 walk.gd 同一档 —— 同一栋楼里
## 走一步该是同一个节奏。
const FADE_OUT := 0.32
const HOLD := 0.14
const FADE_IN := 0.38
## 进这一层时从黑里淡出来用多久。比换房间慢，给玩家一点"到了"的时间。
const ENTER_FADE := 0.55

## 走路的相位速度（弧度/秒）+ 脚步落在 sin 的哪两个极点。抄 walk.gd。
const WALK_RATE := 11.2
const STEP_PHASES := [PI * 0.5, PI * 1.5]
const SHAKE_Y := 8.0
const SHAKE_X := 5.0
const ZOOM_IN := 1.10

## 脚步声。**跟 2F 的 walk.gd 用同一组文件** —— 同一栋楼、同一双鞋、
## 同样的混凝土地面，换一组就成了两个人在走。
const STEPS: Array[AudioStream] = [
	preload("res://audio/sfx/step_concrete_1.ogg"),
	preload("res://audio/sfx/step_concrete_2.ogg"),
	preload("res://audio/sfx/step_concrete_3.ogg"),
]
const STEP_DB := -7.0
const STEP_PITCH := 0.06

## ---------------------------------------------------------------- 氧气
## 一瓶气能撑多久（秒）。**这是这一夜的长度**，别当成一个手感参数改。
##
## 235 秒 ≈ 4 分钟。按一次点击式移动 0.84 秒过场 + 玩家看一眼算 3 秒，
## 一瓶气大概够走 60~70 步 —— 从电梯口摸到烘道东口再回来是 12 步左右，
## 也就是说**一瓶气够你完整地兑现四五次**，不够你把整层逛完。
## 逛不完是故意的：这一夜要的是"选一条路"，不是"扫全图"。
const O2_FULL := 235.0
## 站着不动也在消耗（这一层的氧含量只有 15%）。走路时额外加成见 `_drain`。
const O2_WALK_MUL := 2.6
## 低于这个比例开始报警（手机上的条变红 + 视野开始蒙黑，见 f4_eyes）。
const O2_WARN := 0.22

## ---------------------------------------------------------------- 喘气
## 用户令 2026-09-12：「喘气音效引入」
##                   「并且是氧气低的时候声音慢慢放大（**实际上是一直在放只是音量是 0**）」
##
## 所以这条声音的做法跟这一层别的声音都不一样：**它没有触发点**。
## 进场就 `play()`、整夜不停、离场才跟着场景走；变的只有音量一样东西。
## 不做成"掉到某个线以下才开始放"是**用户明确要求**的 —— 那样起播那一下
## 会是一个突然出现的声音（一个事件），而这条要的是"它一直都在，
## 只是你刚才听不见"（一个状态）。
##
## 素材是合成的（`art/script/gen_breath_sfx.py`，10 秒无缝循环，面罩里的气流），
## 不是下的素材 —— 这一层的设定本来就是**背着气瓶**在 15% 氧里走
## （FLOOR4.md 第一节），所以该响的是调节器不是嗓子。
const S_BREATH := preload("res://audio/sfx/breath.ogg")

## 氧气**掉到这个比例以下**才开始听得见；以上是真的 0（-80 dB，不是"很小声"）。
## **用户令 2026-09-12 第二版：「喘气声只由 25% 以下会发出 并且 5% 最大声」。**
##
## （第一版我按"半瓶"定的 0.5，用户改成了 0.25 —— 于是它不再是一个提前量很大的
## 预警，而是**跟黑幕几乎同时到**：`O2_WARN` 是 0.22，只早 3 个点。
## 读感因此变了：喘气不再说"该回去补气了"，而是说"**你已经不行了**"。）
const BREATH_FROM := 0.25

## 氧气掉到这个比例**就已经最大声了**，再往下不会更响。
## 用户令 2026-09-12：「并且 5% 最大声」。
##
## 所以爬升区间是 25% -> 5% 这 20 个点 = 47 秒（`O2_FULL` 的 20%）；
## 最后那 5%（约 12 秒）是**一路满音量**的 —— 那段没有任何余地可给，
## 音量到顶了就该到顶。
const BREATH_FULL := 0.05

## 最大声那一刻多响（dB）。文件本身已经压到 -13 dBFS（见 art/script/quiet_sfx.py
## 那条线），所以实际最响在 -19 上下。这一层没有任何背景音
## （不在 `Global` 那两张白名单里），-6 衬着一片安静已经很压人了。**[假设]**
const BREATH_DB := -6.0

## 听不见的时候给多少 dB。**不是 0 是 -80** —— 0 dB 是原样大小。
const BREATH_MUTE_DB := -80.0

## ---------------------------------------------------------------- 电力
## 用户令 2026-09-04（两版）：
##   ① 「电击会消耗 10% 的电力，闪光灯会消耗 1%，云雀会消耗 5% 的电力」
##   ② 「**云雀探测和闪光灯不需要耗电**」
##
## 所以现在电池**只喂电击棒**一样东西，账变得极简单：
##
##     电击 10%  ->  一块电池正好 **10 下**
##
## 而带回豹拉正好要电 10 次 —— 也就是说**一块电池刚好够一整夜，
## 前提是一下都不空放**。而豹拉不在这间屋也照样能电（也照样扣电），
## 所以真打完这一夜必然要回充电室一趟：空放几次，就得补几次。
## 这条紧绷的关系是这一层唯一的资源压力，别再往电池上挂第四个消费者。
##
## **闪光灯和云雀免费之后，拦它们的只剩冷却**（1 秒 / 3 秒）——
## 尤其闪光灯：淡出 0.9 + 冷却 1.0，中间只有 0.1 秒是全黑的，
## 也就是说按住空格基本等于常亮。摸黑这件事现在几乎不要钱了。
## 想把黑还回来，动 `f4_flash.fade`（能看见多久），不是 `recharge`。
const COST_SHOCK := 0.10

## ---------------------------------------------------------------- 补给
## 用户令 2026-09-04：「充电吸氧都是鼠标移动到按钮即可」「**0.05 秒回一格**」。
##
## 一格 = 1%。这个单位不是随手定的：三样消耗（10% / 5% / 1%）**全都落在
## 整格上**，所以"还能电几下"永远是个整数，表上也就画得出格子来。
##
## 0.05 秒一格 -> 空到满 5.0 秒。听着很快，但代价不在秒数上：
## 充电和吸氧的按钮都在**平板里**，而举着平板的时候你看不见前面
## （`blocks_look()`）。所以补给的真实代价是「在补给点站着、瞎五秒」——
## 而豹拉一直在走。
const NOTCH := 0.01
const TICK := 0.05

## ---------------------------------------------------------------- 电击棒
## 两下之间至少隔多久（秒）。
##
## **这个冷却归电击棒，不归豹拉**（用户令 2026-09-04：「豹子不在玩家位置
## 也可以电击，只不过是浪费电」）。上一版它挂在 `f4_baozi` 身上 ——
## 那时候"电一下"只有电到才算数，冷却自然跟着豹拉走。
##
## 现在电击棒是**空放也会响的**：白幕闪、声音响、10% 电照扣，只是没打着。
## 所以冷却必须在这一层 —— 挂在豹拉身上的话，它不在屋里时你可以一秒钟
## 按二十下，一块电池瞬间见底，而画面上是二十道白光。
const SHOCK_CD := 0.9

## ---------------------------------------------------------------- 两头
## 这一班的工钱（用户令 2026-09-04：「说明成功了给 100-200 块钱」）。
## 跟 2F 同一档 —— 上一版我自己抬到 200-320，用户给了准数就按准数来。
const PAY_MIN := 100
const PAY_MAX := 200
## 干成了 / 没干成各去哪一页。三页共用 `code/shift_result.gd`，
## 调用方只要填 `Global.shift_report` 再切场景（见那个文件的说明）。
const WIN_SCENE := "res://shift_win.tscn"
const FAIL_SCENE := "res://shift_fail.tscn"
## 结算完回哪儿：回电梯，轿厢停 4F。
const BACK_SCENE := "res://start.tscn"
const BACK_FLOOR := "4F"

## **点这扇门 = 直接下班**（用户令 2026-09-04：「电梯房这个地方不再需要，
## 点击直接回 start 4 楼」）。
##
## 电梯间还留在几何里 —— 地图上要有那口井（`gen_map_4f.py` 给它画了红框），
## 而且塔楼的 X 网格和电梯井矩形是**跨层硬约束**（2F/3F/4F 必须一致）。
## 变的只是：它不再是一间"走进去"的屋，而是**一个出口**。
##
## 于是这一层的门按钮里，通往 `ele` 那一颗跟别的不是一回事 ——
## 别的门是"走过去"，这一颗是"离开这一夜"。见 `go()` 和 `f4_doors.gd`。
const EXIT_ROOM := "ele"

## 按下「交付」之后停多久再切场景（秒）。
## 白幕淡完是 0.42 秒（`f4_eyes.SHOCK_FADE`），这儿留得比它长一点点 ——
## 光散干净了再换屏。
const DELIVER_HOLD := 0.55

@onready var bg: Sprite2D = $bg
@onready var cam: Camera2D = get_node_or_null(^"f4_player") as Camera2D
@onready var dark: CanvasModulate = get_node_or_null(^"dark") as CanvasModulate
## **节点名是 `flash_light` 不是 `torch`** —— 那是用户在场景骨架里起的名字
## （用户令 2026-09-04 的 floor4.tscn 草稿），沿用它。
@onready var torch: Node = get_node_or_null(^"flash_light")
@onready var doors: Node = get_node_or_null(^"hud/doors")
@onready var baozi: Node = get_node_or_null(^"bg/baozi")

var meta: Dictionary = {}
var room := ""
var o2 := 1.0
var power := 1.0                  ## 电力 0..1 —— 闪光灯 / 云雀 / 电击共用这一块
var _t_o2 := 0.0                  ## 吸氧的计时器（攒够 TICK 回一格）
var _t_pw := 0.0                  ## 充电的计时器
var _shock_cd := 0.0              ## 电击棒还要多久能再放一下
var _busy := false
var _fade: ColorRect
var _phase := 0.0
var _last_phase := 0.0
var _sfx: AudioStreamPlayer
## 喘气那条循环。**从 `_ready` 一直放到离场**，只有音量在动（见 `_breath_step`）
var _breath: AudioStreamPlayer
var _tex_cache: Dictionary = {}


func _ready() -> void:
	meta = _load_meta()
	if meta.is_empty():
		push_error("f4_floor: 读不到 %s —— 先跑 python art/script/export_f4_meta.py" % META)
		return
	_build_fade()
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "step_sfx"
	_sfx.volume_db = STEP_DB
	add_child(_sfx)
	o2 = 1.0
	power = 1.0
	_build_breath()
	# **在 enter() 之前建**：它接的是 room_changed，晚一步就漏掉进场那一间
	var hud := get_node_or_null(^"hud")
	if hud != null:
		var fb := Control.new()
		fb.name = "fill"
		fb.set_script(FILL)
		hud.add_child(fb)
		# 它有 blocks_look()（压着按钮时锁转头）。相机开局那一遍扫描比它早，重扫一次
		if cam != null and cam.has_method(&"_collect_blockers"):
			cam.call("_collect_blockers", self)
	enter(String(meta.get("entry", "lobby")))
	# 氧气见底 -> 失败页。**接在这一层不接在豹拉身上**：切场景是整层的事。
	failed.connect(_on_failed)
	# **胜利那头不在这儿自动触发了**（用户令 2026-09-04）：电满 10 次只是
	# 把它电倒，还得在平板的「交付」页点一下才算交上去。见 `deliver()`。
	# `caught` 信号留着 —— `f4_hunt` 靠它知道该停下来。
	_fade_in_on_enter()


# ================================================================ 数据
func _load_meta() -> Dictionary:
	if not ResourceLoader.exists(META) and not FileAccess.file_exists(META):
		return {}
	var f := FileAccess.open(META, FileAccess.READ)
	if f == null:
		return {}
	var j: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return j if j is Dictionary else {}


func rooms() -> Dictionary:
	return meta.get("rooms", {}) as Dictionary


func info(rid: String) -> Dictionary:
	var r: Variant = rooms().get(rid)
	return r as Dictionary if r is Dictionary else {}


func neighbours(rid: String) -> Array:
	return (info(rid).get("neighbours", []) as Array)


## 这间屋的全景。**用 load 不用 preload**：21 张 2880x960 全预载是 240 MB，
## 而玩家一次只站在一间屋里。加载那一下藏在过场的全黑段里（HOLD），
## 看不出来 —— 这也是 walk.gd 里 HOLD 存在的原因。
func room_texture(rid: String) -> Texture2D:
	if _tex_cache.has(rid):
		return _tex_cache[rid]
	var p := ROOM_DIR + rid + ".png"
	var t: Texture2D = null
	if ResourceLoader.exists(p):
		t = load(p) as Texture2D
	else:
		push_warning("f4_floor: 没有 %s（这间屋还没渲）" % p)
	# 只缓存**上一间和这一间**：全缓存等于全预载，一间不缓存又会让来回走
	# 每次都重读盘。这里用最省事的办法 —— 超过 3 张就整个丢掉重来。
	if _tex_cache.size() > 3:
		_tex_cache.clear()
	if t != null:
		_tex_cache[rid] = t
	return t


# ================================================================ 进屋
func enter(rid: String) -> void:
	if not rooms().has(rid):
		push_error("f4_floor: 没有 %s 这间屋" % rid)
		return
	room = rid
	var t := room_texture(rid)
	if t != null:
		bg.texture = t
	if cam != null and cam.has_method("_recalc"):
		cam.call("_recalc")
	if doors != null and doors.has_method("rebuild"):
		doors.call("rebuild", rid)
	room_changed.emit(rid)


## 点了某扇门 —— 由 f4_doors.gd 调。
##
## **电梯那一扇是出口不是门**：点它直接下班，不走过场也不进那间屋
## （用户令 2026-09-04）。拦在这儿而不是拦在按钮里，是因为"点电梯 = 下班"
## 是这一层的规则，不是那颗按钮的私事 —— 以后多一条路径调 `go()`
## （比如键盘选门），规则照样成立。
func go(dest: String) -> void:
	if _busy or dest == room:
		return
	if not neighbours(room).has(dest):
		push_warning("f4_floor: %s 通不到 %s" % [room, dest])
		return
	if is_exit(dest):
		leave()
		return
	_busy = true
	_walk_to(dest)


## 这扇门是不是出口。`f4_doors.gd` 拿它决定那颗按钮长什么样。
func is_exit(rid: String) -> bool:
	return rid == EXIT_ROOM


func is_walking() -> bool:
	return _busy


func _walk_to(dest: String) -> void:
	# 过场 = 淡出黑 -> 换图 -> 淡入。**黑那一下不是装饰**，
	# 它是"这段时间我在走路"的唯一表达（同 walk.gd 的那段注释）。
	_phase = 0.0
	_last_phase = 0.0
	var z0 := cam.zoom if cam != null else Vector2.ONE
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_fade, "color:a", 1.0, FADE_OUT).set_trans(Tween.TRANS_SINE)
	if cam != null:
		tw.tween_property(cam, "zoom", z0 * ZOOM_IN, FADE_OUT)\
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished
	if not is_inside_tree():
		return
	await get_tree().create_timer(HOLD).timeout
	if not is_inside_tree():
		return
	enter(dest)
	var tw2 := create_tween()
	tw2.set_parallel(true)
	tw2.tween_property(_fade, "color:a", 0.0, FADE_IN).set_trans(Tween.TRANS_SINE)
	if cam != null:
		tw2.tween_property(cam, "zoom", z0, FADE_IN)\
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw2.finished
	_busy = false


func _build_fade() -> void:
	# 黑幕**代码建**：它盖满整屏、只在过场里活 0.84 秒，摆进场景只会碍事
	# （编辑器里永远挡着一整块）。同 walk.gd / f3_room_btn.gd 的做法。
	var lay := CanvasLayer.new()
	lay.name = "fade"
	lay.layer = 120
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(_fade)
	add_child(lay)


func _fade_in_on_enter() -> void:
	_fade.color.a = 1.0
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, ENTER_FADE).set_trans(Tween.TRANS_SINE)
	await tw.finished
	if is_instance_valid(_fade):
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE


# ================================================================ 这一班怎么结束
var _over := false


## 豹拉倒下了没有（HP = 0）。平板上那颗「交付」键拿它决定灰不灰。
func can_deliver() -> bool:
	var b := get_node_or_null(^"bg/baozi")
	return b != null and int(b.get("hp")) <= 0


## **交付**（用户令 2026-09-04：「添加一个 tab 交付按钮……点击后如果豹子
## hp = 0 那么就直接切换场景到胜利打钱画面」）。
##
## 返回真表示真的交上去了（还没电倒就返回假，什么都不发生）。
##
## ## 这一下把"通关"从被动变成了主动
##
## 上一版是电满 10 次**当场**跳胜利页 —— 最后一下电击和结算之间没有间隙，
## 玩家甚至看不清自己是怎么赢的。现在电到 0 只是"它躺下了"，
## 你还得举起平板、翻到交付页、按一下。这多出来的两秒是**你自己按下的句号**。
##
## 位置不限：用户说的是"点击后如果 hp = 0 就切场景"，没要求押回哪儿。
##
## ## 按下去会先电一下（用户令 2026-09-04：「交付电击功能和音效」）
##
## 交付那一下走的是**跟 S 键一模一样的那套**：白幕瞬间满 + `shock_zap.mp3`
## （`f4_eyes.shock()`）。同一个动作就该是同一个反馈 —— 你整夜按了 10 次的
## 那一下，最后一次是按在平板上的。
##
## 然后停 `DELIVER_HOLD` 秒再切场景：白幕 0.42 秒淡完，不留这个间隙的话
## 屏幕会在光还没散的时候整个换掉，那一下读起来像卡了一帧。
##
## **返回值是同步的**：`_finish()` 是协程但这儿不 await 它 ——
## `deliver()` 声明返回 bool，里面直接写 await 的话调用方拿到的
## 就不是 bool 了（GDScript 的老坑）。
func deliver() -> bool:
	if _over or not can_deliver():
		return false
	_over = true                      # 先封住：这几百毫秒里氧气还在掉
	_finish_deliver()
	return true


## 交付那一下的画面和声音，然后才切场景。
func _finish_deliver() -> void:
	var e := get_node_or_null(^"eyes")
	if e != null and e.has_method(&"shock"):
		e.call("shock")               # 白幕 + 电击声，跟 S 键同一套
	await get_tree().create_timer(DELIVER_HOLD).timeout
	if is_inside_tree():
		_win()


## 真的结算 + 切胜利页。只有 `_finish_deliver()` 走得到这儿。
func _win() -> void:
	_over = true
	var pay := randi_range(PAY_MIN, PAY_MAX)
	# **钱走邮箱，不直接加进 money** —— 跟 2F/3F 那两班同一条路：
	# 结算页只是把数念出来，玩家在结算页关掉游戏，工钱也不该丢。
	PlayersData.post_mail("job", Global.night, pay)
	Global.shift_report = {"pay": pay, "back_scene": BACK_SCENE,
			"back_room": -1}
	Global.board_from = BACK_FLOOR
	print("[f4] 豹拉交付了：奖金 %d -> 邮箱，去 %s" % [pay, WIN_SCENE])
	get_tree().change_scene_to_file(WIN_SCENE)


## 回电梯（用户令 2026-09-04：「电梯房这个地方不再需要，点击直接回 start 4 楼」）。
##
## 由 `go()` 在你点到电梯那扇门时调 —— **不再有"走进电梯间再点下班"那一步**，
## 第一版那颗屏内的「下班」键跟着删掉了。跟 2F 的 `walk.gd` 点电梯、
## 3F 的 `ele_home` 那颗标记是**同一条路**：
##
##   1. `change_scene_to_file()` 带不了参数，所以"人是从 4F 回来的"
##      走 `Global.board_from`（autoload，活得比场景久）——
##      `start.gd` 的 `_board()` 读到非空就把人放进轿厢，读完立刻置空。
##   2. 先淡黑再切，跟换房间用同一档时长：这栋楼里"走出去"永远是这个节奏。
##
## **不结算、不给钱**：这是中途离场，不是干完了。工钱只在 `deliver()`
## 那条路上发 —— 想拿钱就得先把豹拉电够 10 次、再交付。
##
## `_over` 先立起来再淡黑：淡黑那 0.32 秒里氧气还在掉，不先封住的话
## 一口气正好在这时候见底会**同时**触发失败页，两个 change_scene 打架。
func leave() -> void:
	if _over:
		return
	# **先弹提示框，别直接走**（用户令 2026-09-09：
	# 「4 楼如果要回电梯 给提示要在面版里面提交成果 才有钱拿」）。
	#
	# 中途离场一分钱没有 —— 这件事原来只写在这个函数的注释里，屏幕上
	# 一个字都没有。玩家点一下电梯，画面就黑了，等他在结算页看见 0
	# 已经回不去了。
	#
	# ## 为什么拦一下，而不是边走边飘一句
	#
	# 飘一句然后照走 = 提示等于没有：那 0.32 秒的淡黑里他做不了任何事。
	# 提示要能被**执行**，就必须留在原地。
	#
	# ## 但也不能真的拦死
	#
	# 「退路给出去不亏」是这一层原本的设计（见 f4_doors.gd 那段注释）——
	# 氧气快见底、豹拉还满血的时候，空手下班是一个正当的选择。
	# 所以框上有两颗键，「直接下班」照走。
	var hud := get_node_or_null(^"hud_top/panel")
	if hud != null and hud.has_method(&"ask_leave"):
		hud.call("ask_leave", _leave_now)
		return
	_leave_now()


## 真的走。**只有提示框上那颗「直接下班」走得到这儿**
## （场景里没有 HUD 的极端情况下 `leave()` 也会直接调它兜底）。
func _leave_now() -> void:
	if _over:
		return
	_over = true
	Global.board_from = BACK_FLOOR
	print("[f4] 中途回电梯 -> %s（轿厢停 %s）" % [BACK_SCENE, BACK_FLOOR])
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, FADE_OUT).set_trans(Tween.TRANS_SINE)
	await tw.finished
	if is_inside_tree():
		get_tree().change_scene_to_file(BACK_SCENE)


## 氧气见底 —— 用户令：「氧气没了就窒息失败」。
func _on_failed(reason: String) -> void:
	if _over:
		return
	_over = true
	Global.shift_report = {"pay": 0, "back_scene": BACK_SCENE, "back_room": -1}
	Global.board_from = BACK_FLOOR
	print("[f4] 这一班没了（%s）-> %s" % [reason, FAIL_SCENE])
	get_tree().change_scene_to_file(FAIL_SCENE)


# ================================================================ 每帧
func _process(delta: float) -> void:
	_drain(delta)
	if _busy:
		_walk_shake(delta)


func _walk_shake(delta: float) -> void:
	# 脚步和晃动是**同一个相位**：脚落地那一下必须跟画面沉下去对上，
	# 差几十毫秒就读成音画不同步（抄 roam.gd / walk.gd 的规矩）。
	_last_phase = _phase
	_phase += WALK_RATE * delta
	if cam != null:
		var s: float = sin(_phase)
		cam.offset = Vector2(cos(_phase * 0.5) * SHAKE_X, s * SHAKE_Y)
	for target in STEP_PHASES:
		if _crossed(float(target)):
			_step()


func _crossed(target: float) -> bool:
	var a: float = fmod(_last_phase, TAU)
	var b: float = fmod(_phase, TAU)
	if b < a:
		b += TAU
	var t: float = target
	if t < a:
		t += TAU
	return a < t and t <= b


func _step() -> void:
	if STEPS.is_empty():
		return
	_sfx.stream = STEPS[randi() % STEPS.size()]
	_sfx.pitch_scale = 1.0 + randf_range(-STEP_PITCH, STEP_PITCH)
	_sfx.play()


# ================================================================ 氧气 / 电力
func _drain(delta: float) -> void:
	# **喘气在早退之前更新**：下面那道 `o2 <= 0.0 or _over` 挡的是"还要不要继续掉气"，
	# 而喘气是"现在这口气有多难受"。放到早退后面的话，氧气见底那一刻音量会停在
	# 前一帧的值 —— 偏偏那一刻正是它该最响的时候。
	_breath_step()
	_shock_cd = maxf(0.0, _shock_cd - delta)
	# **电力不在这儿回**（上一版是 38 秒自己回满）。用户令给了充电房之后，
	# 自动回血等于把那间屋作废掉 —— 电只在 `charge()` 里、只在 cell4 里回。
	if o2 <= 0.0 or _over:
		return
	# **走路更费气**：这一条让"多走一步"真的有代价，点击式移动才不是免费的。
	var mul: float = O2_WALK_MUL if _busy else 1.0
	o2 = maxf(0.0, o2 - delta * mul / O2_FULL)
	o2_changed.emit(o2)
	if o2 <= 0.0:
		failed.emit("O2")


## 一格是多少 / 一格要多久。**给平板上那两条分段表和补给条用** ——
## GDScript 的 `Object.get()` 拿不到 const，所以必须开方法出去；
## 不开的话平板那边只能再抄一遍这几个数，一改一漏就是"表画了 10 格、
## 实际能电 9 下"。
## ---------------------------------------------------------------- 喘气
## 建那个播放器并**当场开始放**。之后它再也不停 —— 见 BREATH_FROM 上面那段。
func _build_breath() -> void:
	var st: AudioStream = S_BREATH
	# 循环要**导入面板和代码各设一遍**：ogg 的 `.import` 默认 `loop=false`，
	# 而这条声音停了就再也不响了（没有任何地方会重新 `play()`）。
	#
	# **走局部变量，不写 `S_BREATH.loop = true`**：GDScript 把「常量 . 属性」
	# 当常量表达式折叠，读出来是 parse 时的值（memory/godot-verify-loop 里
	# 那条查了三轮的误报就是它）。赋值这边用局部变量最稳，探针也读得到真值。
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	_breath = AudioStreamPlayer.new()
	_breath.name = "breath"
	_breath.stream = st
	_breath.volume_db = BREATH_MUTE_DB
	add_child(_breath)
	_breath.play()


## 每帧把音量跟着氧气挪一下。**这是这条声音唯一会变的东西**。
func _breath_step() -> void:
	if not is_instance_valid(_breath):
		return
	var k := breath_at(o2)
	_breath.volume_db = BREATH_MUTE_DB if k <= 0.0 else BREATH_DB + linear_to_db(k)


## 这个氧气值下喘气有多响（0..1；0 = 完全听不见，1 = 最大声）。
##
##     >= 25%            0      听不见
##     25% -> 5%         0 -> 1 慢慢放大（用户令）
##     <= 5%             1      到顶，再低也不会更响
##
## **线性在振幅上，不是在 dB 上**：再过一道 `linear_to_db()`，k = 0.5 就是 -6 dB，
## 也就是"听着一半响"。直接在 dB 之间插值的话前半程几乎没动静、最后几秒突然冲上来，
## 那不是"慢慢放大"是"突然出现"。
##
## 写成 static 是照 `f4_eyes.visibility_at()` 的样子：这条规则能被探针、
## 也能被平板单独问出来，不用先造一整个楼层。
static func breath_at(o2v: float) -> float:
	return clampf(inverse_lerp(BREATH_FROM, BREATH_FULL, o2v), 0.0, 1.0)


## 现在喘气播放器上挂着多少 dB —— 给探针看（`check_f4.gd`）。
func breath_db() -> float:
	return _breath.volume_db if is_instance_valid(_breath) else BREATH_MUTE_DB


func notch() -> float:
	return NOTCH


func tick() -> float:
	return TICK


## 电击一下要多少电。开出去给平板画那条分段表。
## 一下要多少电。**只有电击要电了**（用户令 2026-09-04：
## 「云雀探测和闪光灯不需要耗电」）—— 另外两样传进来会拿到 0，
## 而 `spend_power(0)` 恒真，所以就算哪天有人漏了一处调用也不会卡住玩家。
func cost(what: StringName) -> float:
	return COST_SHOCK if what == &"shock" else 0.0


## 够不够放一下。**只问不扣** —— 按钮要用它决定自己灰不灰。
func has_power(amount: float) -> bool:
	return power >= amount - 0.0001


## 电击棒充好了没有。
func can_fire_shock() -> bool:
	return _shock_cd <= 0.0 and not _over


## 放完一下之后开始充。
func start_shock_cd() -> void:
	_shock_cd = SHOCK_CD


func shock_cd() -> float:
	return _shock_cd


## 扣电。够就扣掉返回真，不够返回假（这一下放不出去）。
##
## 三个调用方（闪光灯 / 云雀 / 电击）**都必须先扣再放**，
## 而且都得先确认那一下真能放出去（不在冷却、豹拉真在这间屋）——
## 反过来的话，冷却期间乱按会把电池刷光，而画面上什么都没发生。
func spend_power(amount: float) -> bool:
	if not has_power(amount):
		return false
	power = maxf(0.0, power - amount)
	power_changed.emit(power)
	return true


# ================================================================ 补给
## 这间屋能把氧气 / 电力充到多少（0 = 这间屋不是补给点）。
##
## **补到那间屋的额度为止，不是加上去**：满瓶站（air）永远补到 100%，
## 楼梯间那两个只补到 45%。所以"就近拿半瓶"和"跑回北带拿满瓶"
## 是两个真的不一样的选择 —— 半瓶点连着刷也刷不满。
func o2_cap() -> float:
	return float(info(room).get("o2", 0.0))


func power_cap() -> float:
	return float(info(room).get("power", 0.0))


## 站在氧气室里、鼠标压在吸氧按钮上 —— **每帧调一次**。
## 返回真表示这一帧真的在回气（不在氧气室 / 已经到顶都返回假）。
##
## 用户令 2026-09-04：「充电吸氧都是鼠标移动到按钮即可」「0.05 秒回一格」。
## 所以这儿是**按时间攒格**不是按帧加数：帧率高低不能改变补给速度，
## 不然 30 fps 和 144 fps 玩的是两个难度。
func breathe(delta: float) -> bool:
	return _fill(delta, true)


## 站在充电房里、鼠标压在充电按钮上 —— 每帧调一次。
func charge(delta: float) -> bool:
	return _fill(delta, false)


func _fill(delta: float, is_o2: bool) -> bool:
	var cap: float = o2_cap() if is_o2 else power_cap()
	var cur: float = o2 if is_o2 else power
	if _over or cap <= 0.0 or cur >= cap - 0.0001:
		# 到顶了就把计时器归零：不归零的话下次一站上来会白送一格
		if is_o2:
			_t_o2 = 0.0
		else:
			_t_pw = 0.0
		return false
	var t: float = (_t_o2 if is_o2 else _t_pw) + delta
	while t >= TICK and cur < cap - 0.0001:
		t -= TICK
		cur = minf(cap, cur + NOTCH)
	# **补到顶了，剩下的时间作废**（2026-09-10 补）。不清的话那段余量留在计时器里，
	# 下一次一站上来就白送 —— 平时一帧的余量不到一格看不出来，但一次给一大段
	# delta（掉帧卡顿、探针直接喂 60 秒）会攒下几十格，下回一碰按钮当场补满。
	if cur >= cap - 0.0001:
		t = 0.0
	if is_o2:
		_t_o2 = t
		o2 = cur
		o2_changed.emit(o2)
	else:
		_t_pw = t
		power = cur
		power_changed.emit(power)
	return true


## 这间屋是不是补给点（任意一种）。屏外那行提示用它。
func is_supply() -> bool:
	return o2_cap() > 0.0 or power_cap() > 0.0
