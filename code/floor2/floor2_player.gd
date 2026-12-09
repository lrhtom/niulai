extends Camera2D

## 2F 的看图相机 —— 一张全景铺在兄弟节点 `bg` 上，相机在它上面平移。
##
## **上下左右都能转**（用户令 2026-08-31）。
##
## ## 贴图、缩放、位置全部**以场景为准**
##
## 之前这个脚本自己 preload 贴图、自己按 FOV 反算缩放。**改了**：
## `bg` 的 texture / scale / position 三样现在都是编辑器里手摆的，脚本一个不碰，
## 只**读**出来算限位。理由同 memory/dont-fix-user-placed-transforms ——
## 场景里的 transform 是作品内容，不是配置。哪一间屋、多大、摆哪儿，
## 是拿眼睛在编辑器里定的，脚本没资格覆盖。
##
## 连带好处：换一间屋只要在场景里换张图，脚本一个字不用改；别的楼层也能直接复用。
##
## ## 限位是算出来的，不是填的
##
## 相机能走到哪，由**图的实际范围**减去半个视口得出：图铺到哪儿就能看到哪儿，
## 一步都不许多走 —— 多走一像素就露出图外面的空白。图比视口还小的那个轴
## 直接锁死不给动。
##
## ## 背景可能是一张**雪碧图**（2026-09-01 修）
##
## 维修室的 `bg` 灯亮时挂的是 24 帧的动图（4096x11520，2 列 x 12 行），
## 靠 Sprite2D 的 `hframes/vframes` 分格，**画出来还是一格 2048x960**。
##
## 所以凡是拿贴图尺寸算东西的地方，一律要走 `_frame()` 除掉分格数。
## 第一版直接读 `texture.get_size()`，限位按整张 8192x23040 算，
## 相机能一路飘到画面外面去 —— 而且**静图那一版完全正常**，
## 只有换成动图才犯，最难往这上面想。
##
## ## 不循环
##
## 全景左右两条边其实是同一个地方（正后方），接起来能无限转圈。**但不接** ——
## 转到头就停，跟办公室（code/player.gd）一个手感。接起来就没有「转到头了」
## 这个反馈，玩家会一直往一个方向转、找不到北。
##
## ## 手感在 pan_feel.gd（2026-09-08）
##
## 推力曲线、起停平滑、到头缓冲、失焦守门四样跟值班室共用一份，见
## `code/pan_feel.gd` 的文件头。这个文件只剩"限位怎么算"和"待机 8 字"两件事。

## 元数据（art/script/export_f2_meta.py 生成）。这个脚本目前不依赖它 ——
## 限位是纯像素算的。留着是给以后「点门走位」用（每扇门的图上角度在里面）。
const META := "res://2d/f2/doors.json"

const PanFeel := preload("res://code/pan_feel.gd")

## 平移速度，**像素/秒**。
##
## 不写成「度/秒」是因为**缩放由场景定**，脚本不该假设一度等于多少像素 ——
## 缩放从 2 改到 4，同样的度/秒会让画面快一倍。按像素走，手感跟缩放无关。
##
## 上下比左右慢一档：纵向能走的范围本来就小得多（现在这张图在缩放 2 下
## 只有 ±10 度），同速的话一推就到顶。
##
## **三次「最大速度加倍」的用户令**：900/420 -> 1800/840（2026-08-31）
## -> 3600/1680（2026-09-01）-> 7200/3360（2026-09-08，「转头最大速度提升1倍」）。
## 最后这一次三处转头一起翻的（还有 `Global.speed`、`wolf_pov.LOOK_SPEED`）。
##
## `PanFeel.ramp()` 的输出是 -1..1，这两个数就是「鼠标顶到屏幕最边上」时的速度，
## 所以直接翻倍就是最大速度翻倍。曲线形状没变，慢速那一档
## （EDGE_FLOOR × SPEED）跟着一起翻倍 —— 整体等比例快一倍。
##
## 7200 px/s 在这间维修室里意味着**约 0.21 秒就从最左扫到最右**
## （可平移 ±752，全程 1504 px）；一间 360 度全景转满一圈约 0.8 秒。
## 再往上加就该考虑给 `ramp()` 换条更陡的曲线、只抬顶速不抬起步速了 ——
## 把 pan_feel.gd 的 EDGE_FLOOR 从 0.15 减半到 0.075 就是那个效果。
const SPEED_X := 7200.0
const SPEED_Y := 3360.0

## ## 待机时画面走一个「8」字（用户令 2026-08-31）
##
## 人站着不动的时候画面**完全静止**，读起来像截图不像"站在那儿"。给一点极慢的
## 飘移，脑子会自动把它读成呼吸和重心的微调。
##
## 8 字是这么来的：横向走一个周期的时候纵向走两个 —— `sin(t)` 配 `sin(2t)`，
## 这条李萨如曲线画出来就是躺着的 ∞。**比来回摆好**：单纯左右摆看得出是
## 一条线在推，而 8 字没有明显的往复端点，看着更像无意识的晃。
##
## 走路那套抖动（walk.gd）也是 1:2，但那是每步一次的颠簸，频率高十几倍；
## 这里一个 8 字要走七秒。
##
## ## 幅度和周期（2026-08-31 用户令「呼吸晃动明显一点」，第一版太轻）
##
## 第一版 7 / 3.5 px、七秒一圈 —— 画面 16 px/度，也就是**不到半度**，
## 慢到盯着看才看得出在动，等于白做。现在 16 / 8 px = 一度，五秒一圈。
##
## 横纵**保持 2:1**：8 字是 `sin(t)` 配 `sin(2t)`，纵向频率是横向的两倍，
## 幅度再等大的话画出来是个立着的窄 8，看着像在点头。2:1 才是躺着的 ∞。
##
## **上限在哪**：再往上会开始晕，而且纵向可转范围本来就只有 ±10 度
## （图高 1920、视口 1600），飘移占掉的余量是从那里扣的 —— 见 `_recalc()`。
const IDLE_X := 16.0
const IDLE_Y := 8.0
## 走完一个 8 字要多久（秒）。**5 秒接近真人一次呼吸**；
## 七秒那版慢得像画面在漂，不像有人站着。
const IDLE_PERIOD := 5.0
## 手一动就收掉、松手再涨回来，各用这么久（秒）。
## **不能硬切**：转头的时候还叠着飘移，会让人以为鼠标不听话。
const IDLE_FADE := 0.9

## **只能左右看**（用户令 2026-09-01，维修室要这个）。
##
## 关掉之后纵向直接锁死在图的正中：`_recalc()` 把 y 方向的行程收成 0，
## `_ready` 里 `position = _lim.get_center()` 自然就把相机钉在中间。
##
## 不是"把速度调成 0"而是"把行程收成 0"：前者相机还能被别的东西（读档、
## 上一帧的残留）推到偏的位置然后卡在那儿，后者从限位上就不可能。
##
## 待机那个 8 字**不受影响** —— 它写的是 `offset` 不是 `position`，
## 图比视口高 320 px，8 px 的飘移怎么都出不了边。
@export var pan_y := true

## `bg` 挂的是不是**等距柱状全景**。
##
## 2F 那 11 间屋是（每张 2880x960 铺满 360 度），维修室不是 ——
## 那张是 18 mm 普通镜头渲的，横向只有 90 度。
##
## 只影响 `_report()` 那行日志：按全景算的话，维修室会打出"屏幕看到 225 度"
## 这种数（2048 px 被当成 360 度了），查问题时能把人带沟里去。
##
## `px_per_deg()` / `screen_fov()` / `look_at_yaw()` 这三个**只对全景有意义**，
## 非全景的屋子别调它们（现在也没人调）。
@export var is_pano := true

var _bg: Sprite2D
var _lim := Rect2()             # 相机中心的合法范围（世界坐标）
var _center := Vector2.ZERO     # 图的中心，look_at_yaw 的原点
var _walk: Node = null          # 过场脚本（floor2.tscn 的根），可能没有
## 任何一个带 `blocks_look()` 的节点都能临时锁住转头（举着平板、弹框、过场）。
## **开局扫一次**：比每帧去 find_child 便宜，也比在这儿写死路径耐改
## —— 维修室的平板叫 cam_yunque，2F 的叫 phone，以后还会有别的。
var _blockers: Array[Node] = []
var _idle_t := 0.0              # 8 字的相位，一直在走
var _idle_env := 1.0            # 0..1，转头时收掉
## 平移手感（速度状态在它肚子里），见 pan_feel.gd
var _feel: RefCounted = PanFeel.new()


func _ready() -> void:
	_bg = get_parent().get_node_or_null(^"bg") as Sprite2D
	if _bg == null or _bg.texture == null:
		push_error("floor2: bg 不在、或者没挂全景贴图")
		set_process(false)
		return
	# 过场脚本挂在场景根上。**用 has_method 认，不认节点名** ——
	# 别的楼层复用这个场景结构时根节点不一定叫 Floor2。
	var root := get_parent()
	if root != null and root.has_method(&"is_walking"):
		_walk = root
	_collect_blockers(root)
	_recalc()
	position = _lim.get_center()
	_report()


## 应用焦点进出要告诉手感模块（alt-tab 出去了就别再听鼠标的）。
func _notification(what: int) -> void:
	if _feel != null:
		_feel.on_notification(what)


## 收集场景里所有"能锁住转头"的节点。根节点自己不算（它走 `_walk` 那条），
## 找不到也无所谓 —— 那就是这一层没有会挡视角的东西。
func _collect_blockers(root: Node) -> void:
	_blockers.clear()
	if root == null:
		return
	for n: Node in root.find_children("*", "", true, false):
		if n != self and n.has_method(&"blocks_look"):
			_blockers.append(n)
	if not _blockers.is_empty():
		print("[floor2] 会锁视角的节点：%s"
				% ", ".join(_blockers.map(func(n: Node) -> String: return n.name)))


## 现在该不该锁住转头。过场中、或者任何一个 blocker 说"我挡着"，就锁。
func _blocked() -> bool:
	if _walk != null and _walk.call("is_walking"):
		return true
	for n: Node in _blockers:
		if is_instance_valid(n) and bool(n.call("blocks_look")):
			return true
	return false


## `bg` **一格**有多大（像素）。见文件头那段关于雪碧图的说明 ——
## 分了格的话整张贴图是几十倍大，直接拿去算限位会把相机放飞。
func _frame() -> Vector2:
	if _bg == null or _bg.texture == null:
		return Vector2.ZERO
	return Vector2(_bg.texture.get_width() / float(maxi(1, _bg.hframes)),
			_bg.texture.get_height() / float(maxi(1, _bg.vframes)))


## 基准视口。**不能用 get_viewport_rect()** —— 那在 headless 下永远返回 64x64
## （见 memory/godot-verify-loop），限位会算成一个几乎无限大的范围。
## 走 ProjectSettings，跟 player.gd 一个路子。
func _base_viewport() -> Vector2:
	return Vector2(
			float(ProjectSettings.get_setting(
					"display/window/size/viewport_width", 2560)),
			float(ProjectSettings.get_setting(
					"display/window/size/viewport_height", 1600)))


## 算相机中心能走的范围。
##
## `bg` 勾了 centered 的话图占的世界矩形是「position ± 半幅×缩放」，没勾就是
## 从 position 往右下铺。相机中心再往里收半个视口 —— 视口边沿正好贴着图边
## 的时候就是极限。
func _recalc() -> void:
	var t: Vector2 = _frame() * _bg.scale.abs()
	var img := Rect2(_bg.position - t * 0.5 if _bg.centered else _bg.position, t)
	_center = img.get_center()
	var vp := _base_viewport()
	# 图比视口还小的轴：span 收成 0，相机锁死在图心不给动。
	# 不夹的话 clamp 的 min 会大于 max，相机会被弹到一个奇怪的位置。
	# **再往里收一个飘移的幅度**：待机那个 8 字是加在 `offset` 上的，
	# 不占 position 的限位。不收的话，玩家转到头停下来，8 字会把画面推出图外
	# 露一条黑边 —— 而且只在贴边停手时才露，平时怎么测都测不出来。
	var span := Vector2(maxf(0.0, img.size.x - vp.x - IDLE_X * 2.0),
			maxf(0.0, img.size.y - vp.y - IDLE_Y * 2.0))
	# 只许左右看：纵向行程直接收成 0，相机钉在图的正中（见 pan_y 的说明）
	if not pan_y:
		span.y = 0.0
	_lim = Rect2(_center - span * 0.5, span)
	# Camera2D 自带的限位一起设上：双保险，编辑器里也看得见那个框
	limit_left = int(floor(img.position.x))
	limit_top = int(floor(img.position.y))
	limit_right = int(ceil(img.end.x))
	limit_bottom = int(ceil(img.end.y))


## 把像素换算成度数打一行日志 —— 这些数是拿来判断「缩放定得合不合适」的，
## 光看 scale=2 看不出屏幕上到底是多少度。
func _report() -> void:
	var fr := _frame()
	var k: float = _bg.scale.x
	var vp := _base_viewport()
	var nm := "?" if _bg.texture == null else _bg.texture.resource_path.get_file()
	var head := "[floor2] %s  一格 %dx%d（%dx%d 格）  缩放 %.2f  " % [
			nm, fr.x, fr.y, _bg.hframes, _bg.vframes, k]
	var lock := "（上下锁死）" if not pan_y else ""
	if is_pano:
		# 缩放后每度多少屏幕像素 —— 只有全景才有"度"这回事
		var s: float = fr.x / 360.0 * k
		print(head + "屏幕看到 %.0f x %.0f 度   可转 ±%.0f / ±%.0f 度%s"
				% [vp.x / s, vp.y / s,
				   _lim.size.x * 0.5 / s, _lim.size.y * 0.5 / s, lock])
	else:
		print(head + "非全景，可平移 ±%.0f / ±%.0f 像素%s"
				% [_lim.size.x * 0.5, _lim.size.y * 0.5, lock])
	# 上下锁死是**故意的**，别当成图不够高来报
	if _lim.size.y <= 1.0 and pan_y:
		push_warning("floor2: 图高 %.0f 还不到视口 %.0f，上下看不动"
				% [fr.y * k, vp.y])
	if _lim.size.x <= 1.0:
		push_warning("floor2: 图宽 %.0f 还不到视口 %.0f，左右看不动"
				% [fr.x * k, vp.x])


func _process(delta: float) -> void:
	# 鼠标往哪边推（两轴各 -1..1；失焦 / 光标出窗时是零）
	var push: Vector2 = _feel.mouse_push(get_viewport())
	# **过场、弹框、举着平板的时候都不许转头**（2026-09-01）：
	#
	#   · 过场那 0.84 秒画面是黑的 —— 转了当场看不见，但淡入时构图已经偏了，
	#     读作"这间屋的默认朝向不对"，而 `look_at_yaw(ENTER_YAW)` 明明设过。
	#   · 弹框那会儿玩家在读字，鼠标随手挪到屏幕边上，背景就自己漂起来了。
	#   · 举着平板时平板是钉在屏幕上的，背景一动就成了"平板浮在会漂的画上"。
	#
	# 推力给 0 之后速度在 T_DEC 内滑停（不是当帧冻住）。过场第一帧就黑了、
	# 平板第一帧就盖上来了，这几十毫秒的滑停看不见。
	if _blocked():
		push = Vector2.ZERO
	_idle(delta, push != Vector2.ZERO)

	# **纵向不用取反**：鼠标往上（y 小）-> ramp 返回负 -> 相机 y 减小 ->
	# 相机往图的上半部分走 -> 看到的是上面。屏幕 y 和世界 y 都向下，
	# 符号天然是对的，再补一个负号反而会上下颠倒。
	#
	# 限位、平滑、到头缓冲都在 step() 里；`_lim` 某轴 size 为 0 就是锁死。
	position = _feel.step(position, push, Vector2(SPEED_X, SPEED_Y), _lim, delta)

	# **挪完立刻把画布变换刷进视口。** 4F/5F/6F/梦境的门按钮是 `hud/doors`
	# 每帧按 `get_canvas_transform()` 投影到屏幕上的，而那个变换在同一帧里
	# 本来要等到渲染前才更新 —— 于是转头时按钮拖在门框后面一帧
	# （3600 px/s 时 60 fps 差 60 px）。刷完这一下，后面的节点读到的就是这一帧。
	# 理由和实测见 pan_feel.gd 文件头第 5 条。
	force_update_scroll()


## 待机的 8 字飘移。写的是 `offset`，跟 `position`（转头）分开 ——
## 混在一起的话限位夹的就是"含飘移"的位置，转到头会一顿一顿的。
##
## **过场期间整个让开**：那时候 `offset` 归 walk.gd 用（走路的晃动）。
## 两边都写的话每帧互相覆盖，画面会抖成高频噪声 —— 而且看着像掉帧，
## 不像有人在抢同一个属性。
func _idle(delta: float, panning: bool) -> void:
	if _walk != null and _walk.call("is_walking"):
		return
	# 相位**一直走**，不管现在有没有在飘。停下来再动的时候接着上一次的位置走，
	# 不会跳；真要暂停相位，重新露面那一下会从任意角度弹出来。
	_idle_t += delta
	_idle_env = move_toward(_idle_env, 0.0 if panning else 1.0, delta / IDLE_FADE)
	var w := TAU / IDLE_PERIOD
	# 横一个周期、纵两个 = 躺着的 8 字
	offset = Vector2(sin(_idle_t * w) * IDLE_X,
			sin(_idle_t * w * 2.0) * IDLE_Y) * _idle_env


## ---- 给别人读的三个数（player_marker.gd 靠它们画小地图上的视锥）
##
## 都是**现算的**，不缓存 —— 缩放/贴图是场景数据，玩家随时可能在编辑器里改，
## 缓存下来就会跟画面对不上。这三个函数都很便宜（几次乘除）。

## 每度多少屏幕像素。缩放变了它就跟着变。
func px_per_deg() -> float:
	return _frame().x / 360.0 * _bg.scale.x


## 现在朝向哪儿，**图上角度**（0 = 图的正中，向右为正）。
## 要换成世界方位得减去这间屋的 heading，见 export_f2_meta.py。
func current_yaw() -> float:
	return (position.x - _center.x) / px_per_deg()


## 屏幕一次看到多少度（横向）。**不是常量** —— 它由场景里的缩放决定，
## 缩放 2 时是 160 度、缩放 4 时是 80 度。小地图上的视锥要照这个画才不骗人。
func screen_fov() -> float:
	return _base_viewport().x / px_per_deg()


## 直接看向某个方向。`yaw` 是**图上角度**（doors.json 里每扇门的 `yaw`），
## 不是世界方位 —— 两者差一个 heading，见 export_f2_meta.py 的说明。
## 以后做「点门走位」「进屋时朝向来路」用这个。
##
## **顺手把速度清零**：这是在全黑里直接摆位置，上一间屋残留的那点速度
## 不该带到新位置上再滑半步。
func look_at_yaw(yaw: float, pitch: float = 0.0) -> void:
	var s: float = _frame().x / 360.0 * _bg.scale.x
	position = Vector2(
			clampf(_center.x + yaw * s, _lim.position.x, _lim.end.x),
			clampf(_center.y - pitch * s, _lim.position.y, _lim.end.y))
	_feel.stop()
