extends Node2D

## 挂在 floor_scene/f5/dream_you_are_niulai_ma.tscn 的根上 ——
## **梦境「你是牛来妈」**（用户令 2026-09-05）
##
##     点击式漫游      15 个机位各一张 2880x960 全景，点门洞走过去
##     值班室那张地图  常驻在右下角（**没有手机** —— 用户令）
##     通风管道能走    12..15 那四段是真的路，不是背景
##     玩具视角        眼高按牛来妈算（1.74 m），不是人眼的 1.62
##     滤镜            整块画面盖一层 dream_view.gdshader
##
## ## 这一层是 5F 的路子，几何是 B1 的
##
## 代码结构照抄 `code/floor5/f5_floor.gd`（同一套过场、同一套脚步声、
## 同一套"门按钮运行时生成"），但**房间不是新建的**：
## 15 张全景就是值班室平板上那 15 个机位本身，从"被监控"翻成"在里面走"
## （见 `art/script/build_b1_pano.py`）。
##
## ## 谁管什么
##
##   这个脚本        全景、点门走位、过场
##   dream_doors.gd  门按钮（运行时按 rooms.json 生成，投影到屏幕空间）
##   dream_map.gd    右下角那张常驻地图 + "你在这"
##   floor2_player   转头和限位（**原样复用**，跟 3F/5F 一样）
##
## ## 几何是唯一来源
##
## `2d/dream/rooms.json` 由 `art/script/export_dream_meta.py` 导出，
## 路网来自 `art/svg/gen_map.py` 那份平面图（也就是玩家看的那张地图），
## 风管接口抄 `code/mama_caw.gd` 的 toy_data。导出脚本自己会核对
## 对称性和连通性，不通就报出来。
##
## ## 还没定的事（用户令说了「我只是先告诉你思路」）
##
## **抓保安那一套还没有。** 值班室（`target`）在路网里是个真的节点，
## 走得到；走到就算这一梦结束（`reached_target` -> 醒来）。
## 保安是一个还是几个、怎么算抓到、玩家有什么能力、怎么算输 ——
## 全是玩法层的事，等用户定（见 memory/floor5-night5-mechanic-open）。
## 这个脚本把"能走到他门口"做完，剩下的留了信号。

signal room_changed(rid: String)
signal reached_target                       ## 摸到值班室门口
## 入场那四拍演完了（白幕烧干净）。**地图等这一下才登场** ——
## 见 `dream_map.gd` 的 `_intro()`。
signal entry_done
## 门关着，进不去。界面拿它闪一句提示（`dream_guard` 那块电力面板接的）。
signal denied

const ROOM_ANIM := preload("res://code/room_anim.gd")
const META := "res://2d/dream/rooms.json"

## ---- 摸到值班室那一下（用户令 2026-09-06）----
##
## 原话：「到值班室跳杀 那个时候点击值班室直接播放牛来妈跳杀
## 然后跳转值班成功 之后醒过来」。
##
## 所以点值班室不再是"直接醒"，而是三拍：
##     牛来妈的跳杀（借 B1 那张 `2d/fx/jumpscare/cow.png`，同一只玩偶）
##     -> `shift_win.tscn`（值班成功页，各楼层共用）
##     -> 页上点一下 -> 回 5F，站在 505，赏金信照发
##
## **借 B1 那张跳杀图不是偷懒**：梦里你就是牛来妈，她扑上来那一下本来就该
## 跟保安在 B1 见到的是同一幕 —— 只不过这次镜头在他那边。
##
## 跳杀参数抄 `code/mama_caw.gd`（4x4 十六帧、24fps、最后一帧定格 0.4 秒），
## **两处必须一致**：同一张图分格错一位就整屏乱码。
const JS_SHEET := preload("res://2d/fx/jumpscare/cow.png")
const JS_COLS := 4
const JS_ROWS := 4
const JS_FRAMES := 16
const JS_FPS := 24.0
const JS_HOLD := 0.40
const JS_SCALE := 2.0           ## 单帧 1280x800 x2 = 2560x1600，正好一屏
const WIN_SCENE := "res://shift_win.tscn"

## ---- 这一梦的钟：00:00 -> 06:00（用户令 2026-09-06）----
##
## 原话：「添加时间 00：00-06：00 如果到 6 点判输 时间显示在玩家视觉」。
##
## **一小时 60 秒，跟 B1 那一夜同一个数**（`Global.HOUR_SECONDS_DEFAULT`）——
## 所以这一梦整整六分钟，跟正式值班一样长。
##
## 这个数不是随便挑的：保安室**只看监控**的耗电正好也是 360 秒
## （`dream_guard.PWR_DIV`）。也就是说 —— 你**光等是等不到他断电的**，
## 天亮和他断电会同时发生。想赢就必须去门口骗他关门（关一扇掉到 120 秒）。
## 一句话：这口钟把「骗他关门」从一个选项变成了必修课。
##
## 格式抄 `Global.time_text()`（"%02d:%02d"）。**不复用 Global 那口钟** ——
## 那口是 B1 值班那一夜的，梦是在 5F 做的，两者同时跑会互相踩。
const HOUR_SEC := 60.0
const HOUR_MAX := 6
## 数字后面那两个字母（用户令 2026-09-06：「加 AM 两个字母」）。
##
## **写死不走 tr()**：AM 是 12 小时制的拉丁缩写，中英文界面下印的是同两个字母 ——
## 进翻译表只会多一行两边一模一样的条目。（同理它也不该是贴图：钟本来就是
## Label，这两个字母跟着走，`memory/ui-text-label-i18n` 那条不受影响。）
##
## 为什么是 AM 不是 PM：这一梦从 00:00 走到 06:00，**整段都在上午**。
const CLOCK_AM := " AM"
## 剩最后一小时开始报警（字变红）。
const CLOCK_WARN_H := 5

## 醒来回哪儿。**5F** —— 梦是在 505 测试房里做的，人躺在那儿。
const BACK_SCENE := "res://floor_scene/f5/floor5.tscn"
## 醒来站在 5F 的哪间屋。**从 5F 自己那份表里读**，不在这儿写死一个 "dream"：
## 房间 id 是 `art/script/export_f5_meta.py` 导的，抄一份过来改了名就会
## 悄悄退回大堂（`f5_floor` 找不到房间只会 push_warning）。
const F5_META := "res://2d/f5/rooms.json"
const F5_DREAM_FALLBACK := "dream"

## 过场三段的时长（秒）。跟 2F/4F/5F 同一档 —— 同一栋楼里走一步该是同一个节奏。
const FADE_OUT := 0.32
const HOLD := 0.14
const FADE_IN := 0.38
## ---- 入场：黑 -> 白涨起来 -> 撤黑 -> 白烧掉（用户令 2026-09-05）----
##
##     「玩家进入场景后先黑屏 然后淡入白幕之后 黑屏遮挡取消 然后白幕淡出」
##
## 顺序不能换，也不能只用一块幕布：
##
##   1. 开场是**全黑**（眼睛闭着）
##   2. 白幕从 0 涨到 1 —— 这一段看到的是"黑里慢慢泛起白"
##   3. 白涨满了才**撤掉黑幕**。此时白是不透明的，撤黑看不见任何跳变；
##      要是先撤黑，房间会在白还没盖满的时候露出来，那就成了普通的黑转场
##   4. 白从 1 烧回 0，房间从一片白里显出来
##
## 读起来是"闭着眼 -> 强光灌进来 -> 睁开眼"。跟这栋楼别处的黑转场刻意不同：
## 这一层是**进梦**，不是走进另一间屋。
const WHITE_IN := 1.30
## 白涨满之后停多久再开始烧（用户令 2026-09-05：「白幕显示 0.5」）。
## 没这一拍的话两段淡会连成一个"闪"，读不出"眼前一片白"这个状态。
const WHITE_HOLD := 0.50
## 白烧回 0 用多久（用户令：「淡出 2 秒」）。
## **比涨起来那一段长得多是有意的**：涨白是被强光糊住（快），
## 褪白是眼睛在适应（慢）。两段一样长就成了对称的转场特效，不像睁眼。
const WHITE_OUT := 2.00
## 醒来（走到值班室）时淡黑用多久。
const WAKE_FADE := 1.10

## 走路时的画面抖动 + 推镜。抄 5F。
const WALK_RATE := 11.2
const SHAKE_Y := 8.0
const ZOOM_IN := 1.10

## 脚步声。**跟 2F/4F/5F 用同一组** —— 同一栋楼、同样的地面。
## 梦里她是只两米高的玩偶，但脚下还是那层楼的混凝土。
const STEPS: Array[AudioStream] = [
	preload("res://audio/sfx/step_concrete_1.ogg"),
	preload("res://audio/sfx/step_concrete_2.ogg"),
	preload("res://audio/sfx/step_concrete_3.ogg"),
]
const STEP_DB := -7.0
const STEP_PITCH := 0.06

## ---- 进场那一下的开机音（用户令 2026-09-06：「进入场景播放 system start.mp3」）----
##
## ## 为什么它正好该配在这儿
##
## 这一梦的入场本来就是**一次开机**：黑 -> 白涨满 -> 撤黑 -> 白烧掉
## （3.80 秒，见 WHITE_IN 那段），紧接着地图摊开、暴露值 / 电力 / 预测
## 三块仪表挨个从铺满全屏收进各自的角落（到 4.70 秒全部落位）。
## 画面上演的是"她的机器视觉上线了"，只差一条声音把它坐实。
##
## **长度对得上，是巧的也是刚好的**：这段音 4.36 秒，从第 0 帧起放，
## 收在最后一块仪表落位（4.70 秒）之前一点点 —— 声音先停、设备再站定，
## 中间那零点三秒的静正好是"启动完成"的那口气。所以**别加延迟**、
## 也别等白幕烧完再放：那样它会一路盖到「怎么玩」淡入之后还在响。
##
## 音量比脚步高一档：脚步是底噪，这一声是**事件**，而且它响的时候
## 屏幕上还什么都没有（前 1.3 秒是纯黑）—— 那 1.3 秒里它是唯一的信息。
const S_BOOT := preload("res://audio/sfx/system start.mp3")
const BOOT_DB := -3.0

@onready var bg: Sprite2D = $bg
## 屋里会亮的东西（指示灯 / 屏幕 / 灯管）动起来 —— 用户令 2026-09-12「全加」。
## 通用件在 code/room_anim.gd，数据是 art/script/export_room_fx.py 扫出来的
var _anim: Node2D
@onready var cam: Camera2D = get_node_or_null(^"dream_player") as Camera2D
@onready var doors: Node = get_node_or_null(^"hud/doors")

var meta: Dictionary = {}
var room := ""
var _busy := false
var _over := false
var _fade: ColorRect
var _white: ColorRect
var _sfx: AudioStreamPlayer
var _tex_cache: Dictionary = {}
## 这一觉**不是自己做完的**时候，报给 5F 的那一句（空串 = 走到值班室，正常做完）。
##     ""        走到值班室 -> Global.dream_result = "done"，有钱
##     "wake"    玩家按了右上角那颗「强制唤醒」
##     "caught"  暴露值满了，被保安逮着（`dream_guard.gd`）
##     "lost"    在管子里信号掉光了，跟外面断了（同上）
##     "dawn"     天亮了 —— 这口钟走到 06:00（见 HOUR_SEC）
## 5F 那边只认 "done" 发赏金信，其余一律什么都不发生。见 Global.dream_result。
var _forced_as := ""
## 值班室的门现在关着没有。**由 `code/dream/dream_guard.gd` 设** ——
## 关不关门是保安的事，能不能走进去是这儿的事。
var target_locked := false
## 这一梦走了多少秒（0 -> HOUR_SEC * HOUR_MAX）。**白幕烧完才开始走** ——
## 入场那四拍里玩家还没拿到控制权。
var _clock := 0.0
var _clock_on := false
var _clock_lb: Label
var _boot_sfx: AudioStreamPlayer    ## 进场那一下的开机音（见 S_BOOT）


func _ready() -> void:
	# 动态图层：挂在 bg 底下（坐标 = 全景图上的像素减半幅，同 home_anim）
	_anim = ROOM_ANIM.new()
	if _anim.call(&"load_fx", "dream"):
		bg.add_child(_anim)
	else:
		_anim = null
	meta = _load_meta()
	if meta.is_empty():
		push_error("dream: 读不到 %s —— 先跑 python art/script/export_dream_meta.py"
				% META)
		return
	_build_fade()
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "step_sfx"
	_sfx.volume_db = STEP_DB
	add_child(_sfx)
	# **另起一个播放器**，不跟脚步共用：共用的话进场刚走两步，
	# 开机音就被第一声脚步掐掉了。
	_boot_sfx = AudioStreamPlayer.new()
	_boot_sfx.name = "boot_sfx"
	_boot_sfx.stream = S_BOOT
	_boot_sfx.volume_db = BOOT_DB
	add_child(_boot_sfx)
	_build_wake_btn()
	_build_clock()
	I18n.locale_changed.connect(_on_locale)
	enter(String(meta.get("entry", "cam05_kitchen")))
	_fade_in_on_enter()


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_skin_wake_btn()
	_skin_clock()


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


func order() -> Array:
	return (meta.get("order", []) as Array)


## 值班室 —— 这一梦的目标。**它不是那 15 个机位之一**，没有全景，
## 走到就算结束（见 `go`）。
func target_id() -> String:
	return String(meta.get("target", "office"))


func is_target(rid: String) -> bool:
	return rid == target_id()


## 这个机位是不是风管里。地图和门牌拿它换个颜色。
func is_vent(rid: String) -> bool:
	return String(info(rid).get("kind", "")) == "vent"


## 这间屋的全景。**用 load 不用 preload**：15 张 2880x960 全预载是 170 MB，
## 而玩家一次只站在一个机位。加载那一下藏在过场的全黑段里（HOLD），看不出来。
func room_texture(rid: String) -> Texture2D:
	if _tex_cache.has(rid):
		return _tex_cache[rid]
	var p := String(meta.get("room_dir", "res://2d/dream/room/")) + rid + ".png"
	var t: Texture2D = null
	if ResourceLoader.exists(p):
		t = load(p) as Texture2D
	else:
		push_warning("dream: 没有 %s（这个机位还没渲）" % p)
	# 只缓存最近几张：全缓存等于全预载，一张不缓存又会让来回走每次都重读盘。
	if _tex_cache.size() > 3:
		_tex_cache.clear()
	if t != null:
		_tex_cache[rid] = t
	return t


# ================================================================ 进屋
func enter(rid: String) -> void:
	if not rooms().has(rid):
		push_error("dream: 没有 %s 这个机位" % rid)
		return
	room = rid
	var t := room_texture(rid)
	if t != null:
		bg.texture = t
	if _anim != null:
		_anim.call(&"show_room", rid)
	if cam != null and cam.has_method("_recalc"):
		cam.call("_recalc")
	if doors != null and doors.has_method("rebuild"):
		doors.call("rebuild", rid)
	room_changed.emit(rid)


## 点了某扇门 —— 由 dream_doors.gd 调。
func go(dest: String) -> void:
	if _busy or _over or dest == room:
		return
	if not neighbours(room).has(dest):
		push_warning("dream: %s 通不到 %s" % [room, dest])
		return
	if is_target(dest):
		# **门关着就进不去**（用户令 2026-09-06）。锁由保安那边设
		# （`dream_guard` 看见你站在门口就关门），这儿只认这一个旗子。
		if target_locked:
			denied.emit()
			return
		# 摸到值班室了 —— 跳杀 -> 值班成功 -> 醒。见 JS_SHEET 那段。
		_over = true
		reached_target.emit()
		_finish()
		return
	_busy = true
	_walk_to(dest)


func is_walking() -> bool:
	return _busy


func _walk_to(dest: String) -> void:
	# 过场 = 淡出黑 -> 换图 -> 淡入。**黑那一下不是装饰**，
	# 它是"这段时间我在走路"的唯一表达（同 5F/2F 的那段注释）。
	var z0 := cam.zoom if cam != null else Vector2.ONE
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_fade, "color:a", 1.0, FADE_OUT).set_trans(Tween.TRANS_SINE)
	if cam != null:
		tw.tween_property(cam, "zoom", z0 * ZOOM_IN, FADE_OUT)\
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_step()
	await tw.finished
	if not is_inside_tree():
		return
	await get_tree().create_timer(HOLD).timeout
	if not is_inside_tree():
		return
	enter(dest)
	_step()
	var tw2 := create_tween()
	tw2.set_parallel(true)
	tw2.tween_property(_fade, "color:a", 0.0, FADE_IN).set_trans(Tween.TRANS_SINE)
	if cam != null:
		tw2.tween_property(cam, "zoom", z0, FADE_IN)\
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw2.finished
	_busy = false


## 一声脚步。**换房间只响两下**（迈出去一下、到了一下），不是走一整段 ——
## 过场只有 0.84 秒，铺满脚步声反而像在原地跑。
func _step() -> void:
	if _sfx == null or STEPS.is_empty():
		return
	_sfx.stream = STEPS.pick_random()
	_sfx.pitch_scale = 1.0 + randf_range(-STEP_PITCH, STEP_PITCH)
	_sfx.play()


func _wake() -> void:
	# 淡黑 -> 回 5F，**站在 505 梦境测试房**。人是躺在那儿做的梦，
	# 醒来当然在那儿；`f5_floor._ready()` 读完这个口信会立刻清掉。
	# 那边紧接着就是 `_fade_in_on_enter()`（ENTER_FADE 0.55 的黑幕淡出），
	# 所以「淡入黑 -> 换场 -> 淡出黑」是连着的一整段，中间不会闪。
	Global.f5_entry = _f5_dream_room()
	# 怎么醒的要如实报给 5F —— 走到值班室才有钱，强制唤醒什么都不发生
	# （用户令 2026-09-05）。判定在 5F 那边，这儿只报一句。
	Global.dream_result = _forced_as if not _forced_as.is_empty() else "done"
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, WAKE_FADE)\
			.set_trans(Tween.TRANS_SINE)
	await tw.finished
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file(BACK_SCENE)


func _build_fade() -> void:
	# 黑幕**代码建**：它盖满整屏、只在过场里活不到一秒，摆进场景只会碍事
	# （编辑器里永远挡着一整块）。同 5F / 4F 的做法。
	#
	# **层号要比滤镜那层高**：滤镜是 hint_screen_texture，它吃的是它**下面**
	# 已经画完的东西。黑幕要压在滤镜之上，否则淡黑也会被色散和暗角揉一遍，
	# 淡到全黑那一刻四角反而先黑、正中还留着一团亮。
	var lay := CanvasLayer.new()
	lay.name = "fade"
	lay.layer = 200
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(_fade)
	# 白幕**建在黑幕之后** = 画在它上面。入场那一段全靠这个顺序：
	# 白涨满时它盖住黑，撤黑才看不出来（见 WHITE_IN 那段）。
	_white = ColorRect.new()
	_white.name = "white"
	_white.color = Color(1, 1, 1, 0)
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_white.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(_white)
	add_child(lay)


## 入场四拍。顺序和理由见 WHITE_IN 那段常量注释。
##
## **不能写成一条并行 Tween。** 第 3 拍（撤黑）必须发生在白**已经涨满之后**，
## 那是一个依赖前一拍结果的时刻，不是一条独立的曲线 —— 并行写法里两条淡
## 各走各的，撤黑那一下迟早会撞在白还没盖满的时候，房间就先漏出来了。
func _fade_in_on_enter() -> void:
	# **第 0 帧就响**，跟第一拍（黑着、白开始涨）同时起 —— 理由见 S_BOOT 那段。
	if _boot_sfx != null:
		_boot_sfx.play()
	var tw := create_tween()
	# 1+2：黑着，白涨起来
	tw.tween_property(_white, "color:a", 1.0, WHITE_IN)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished
	if not is_inside_tree():
		return
	# 3：白已经不透明了，这时候撤黑**看不见**
	_fade.color.a = 0.0
	await get_tree().create_timer(WHITE_HOLD).timeout
	if not is_inside_tree():
		return
	# 4：白烧掉，房间从一片白里显出来
	var tw2 := create_tween()
	tw2.tween_property(_white, "color:a", 0.0, WHITE_OUT)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw2.finished
	if not is_inside_tree():
		return
	# 白烧干净了才轮到地图登场（`dream_map.gd::_intro`）。
	# **必须由这儿发信号，不能让地图自己数秒** —— 上面那三段时长
	# （WHITE_IN / WHITE_HOLD / WHITE_OUT）是这个脚本的常量，
	# 在地图那边再抄一份，改一处就会错位。
	# 白幕烧干净了，钟从这一刻开始走（见 HOUR_SEC 那段）。
	_clock_on = true
	entry_done.emit()


## 5F 的梦境测试房叫什么。读 5F 那份 meta 的 `dream.room`。
func _f5_dream_room() -> String:
	var f := FileAccess.open(F5_META, FileAccess.READ)
	if f == null:
		return F5_DREAM_FALLBACK
	var d: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if d is Dictionary:
		var dr: Variant = (d as Dictionary).get("dream")
		if dr is Dictionary:
			return String((dr as Dictionary).get("room", F5_DREAM_FALLBACK))
	return F5_DREAM_FALLBACK


# ================================================================ 强制唤醒
## 用户令 2026-09-05：「添加强制唤醒按钮 点击后会淡入黑幕 然后再 floor5 的
## 梦境测试室里面醒过来（并且黑屏淡出）」。
##
## **为什么需要它**：这一梦现在只有一个出口 —— 走到值班室。玩家在 15 个机位
## 里绕晕了、或者只是想停下来，没有别的办法回去。有一颗随时能按的
## 「醒过来」，做梦这件事才是他自己选的，而不是被关进去。
##
## 走的是**同一条** `_wake()`：一条淡黑、一次换场、一个口信 ——
## 另写一份迟早会跟走到值班室那条不一致。
const WAKE_BTN_PAD := Vector2(36.0, 30.0)   ## 离右上角多远
const WAKE_BTN_SIZE := Vector2(228.0, 62.0)
## **红的**（用户令 2026-09-06）。原来是青的 —— 跟满屏的机内仪表一个色，
## 读起来像"又一个读数"；这颗是这一屏上唯一**会结束这一局**的东西，
## 该跟别的都不一样。
##
## **故意过曝**（分量 > 1）：外面罩着 `dream_view.gdshader` 那层往青绿推的
## tint（(0.66, 1.0, 0.94)），红分量先被砍掉三分之一 —— 老实给一个正常的红，
## 到屏幕上是发绿的土褐。（同 `dream_hud.C_LOCK` 那条。）
const C_WAKE := Color(1.45, 0.42, 0.34, 1.0)
const C_WAKE_BG := Color(0.12, 0.035, 0.03, 0.66)

## ---- 按下去先问一句（用户令 2026-09-06：「会有提示框确定是否唤醒」）----
##
## 这颗按钮**不可撤销**：按下去这一局就结束了，而且拿不到钱。
## 右上角那种位置又正是鼠标往回甩的时候容易蹭到的地方 ——
## 误触一次等于白玩一整局，必须拦一道。
##
## 框里三行：问一句 + **明说没钱**（`DRM_WAKE_NOTE`）+ 两颗按钮。
## 中间那行不是废话：这是玩家做这个决定时唯一需要知道的事实。
const ASK_SIZE := Vector2(880.0, 380.0)
const ASK_BTN := Vector2(300.0, 84.0)
const C_ASK_BG := Color(0.05, 0.055, 0.065, 0.96)
const C_ASK_DIM := Color(0, 0, 0, 0.55)     ## 背后压一层黑，把注意力收进框里

var _wake_btn: Button
var _ask: CanvasLayer               ## 提示框整层（默认藏着）
var _ask_title: Label
var _ask_note: Label
var _ask_yes: Button
var _ask_no: Button


func _build_wake_btn() -> void:
	# **自己一层 CanvasLayer**：门按钮那层（110）是每帧被重排的，
	# 往里塞一颗不动的按钮只会被 `dream_doors._process` 的循环扫到。
	# 120 = 在地图（115）之上、黑幕（200）之下 —— 地图能拖到任何地方，
	# 这颗按钮不该被它盖住。
	var lay := CanvasLayer.new()
	lay.name = "hud_wake"
	lay.layer = 120
	var b := Button.new()
	b.name = "wake"
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	# 摆右上角：左上角是地图的地盘（而且它还会飞过去），左下角是 HUD 那一列，
	# 底部正中是航向带 —— 右上是这一屏唯一空着的角。
	b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	b.size = WAKE_BTN_SIZE
	b.position = Vector2(-WAKE_BTN_SIZE.x - WAKE_BTN_PAD.x, WAKE_BTN_PAD.y)
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_WAKE_BG
	sb.border_color = Color(C_WAKE.r, C_WAKE.g, C_WAKE.b, 0.75)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(10)
	var sb_on := sb.duplicate() as StyleBoxFlat
	sb_on.bg_color = Color(0.10, 0.20, 0.20, 0.85)
	sb_on.border_color = C_WAKE
	sb_on.set_border_width_all(3)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb_on)
	b.add_theme_stylebox_override("pressed", sb_on)
	b.add_theme_stylebox_override("focus", sb)
	b.add_theme_color_override("font_color", C_WAKE)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
	# **按下去先问一句**，不直接醒（用户令 2026-09-06）。见 ASK_SIZE 那段。
	b.pressed.connect(_ask_wake)
	lay.add_child(b)
	add_child(lay)
	_wake_btn = b
	_build_ask()
	_skin_wake_btn()


## 「确定要醒过来吗」那个框。**代码建**，跟黑幕、跟那颗按钮一个理由：
## 它整局大部分时间是藏着的，摆进场景只会在编辑器里挡着一整块。
func _build_ask() -> void:
	_ask = CanvasLayer.new()
	_ask.name = "hud_ask"
	# 130：比那颗按钮（120）高，比黑幕（200）低 —— 它要盖住整屏，
	# 但淡黑该盖住它。
	_ask.layer = 130
	_ask.visible = false

	# 背后那层黑：**必须吃鼠标**（STOP）。不吃的话框弹着的时候
	# 底下的门按钮照样点得到，玩家会一边确认一边走进隔壁屋。
	var dim := ColorRect.new()
	dim.name = "dim"
	dim.color = C_ASK_DIM
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ask.add_child(dim)

	var box := PanelContainer.new()
	box.name = "box"
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.size = ASK_SIZE
	box.position = -ASK_SIZE * 0.5
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_ASK_BG
	sb.border_color = Color(C_WAKE.r, C_WAKE.g, C_WAKE.b, 0.85)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(36)
	box.add_theme_stylebox_override("panel", sb)
	dim.add_child(box)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 26)
	box.add_child(col)

	_ask_title = Label.new()
	_ask_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ask_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_ask_title)

	_ask_note = Label.new()
	_ask_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ask_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_ask_note)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40)
	col.add_child(row)

	# **「再待会儿」摆左边、「醒过来」摆右边**：不可撤销的那一颗放在
	# 远离鼠标默认落点的一侧，误触的代价小一点。
	_ask_no = _mk_ask_btn("no", false)
	row.add_child(_ask_no)
	_ask_yes = _mk_ask_btn("yes", true)
	row.add_child(_ask_yes)
	_ask_no.pressed.connect(_close_ask)
	_ask_yes.pressed.connect(_confirm_wake)
	add_child(_ask)


func _mk_ask_btn(nm: String, danger: bool) -> Button:
	var b := Button.new()
	b.name = nm
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = ASK_BTN
	var c := C_WAKE if danger else Color(0.72, 1.0, 0.94, 1.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(c.r * 0.10, c.g * 0.10, c.b * 0.10, 0.80)
	sb.border_color = Color(c.r, c.g, c.b, 0.80)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(12)
	var on := sb.duplicate() as StyleBoxFlat
	on.bg_color = Color(c.r * 0.22, c.g * 0.22, c.b * 0.22, 0.92)
	on.border_color = c
	on.set_border_width_all(3)
	for k in ["normal", "focus"]:
		b.add_theme_stylebox_override(k, sb)
	for k2 in ["hover", "pressed"]:
		b.add_theme_stylebox_override(k2, on)
	b.add_theme_color_override("font_color", c)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
	return b


## 弹框。**不锁 `_over`** —— 玩家可能点了取消，这一局还得接着玩。
func _ask_wake() -> void:
	if _over or _ask == null:
		return
	_ask.visible = true


func _close_ask() -> void:
	if _ask != null:
		_ask.visible = false


## 按了「醒过来」。到这儿才是真的走。
func _confirm_wake() -> void:
	_close_ask()
	force_wake("wake")


## 按钮上那行字走 **tr()**（memory/ui-text-label-i18n）—— key `DRM_WAKE`，
## 中英各一条，绝不烤进贴图。字体也得跟着 locale 换（中文那档字号不一样）。
func _skin_wake_btn() -> void:
	if _wake_btn == null:
		return
	_wake_btn.text = tr("DRM_WAKE")
	I18n.apply_font(_wake_btn, 24)
	_skin_ask()


## 提示框里那三块字。同样走 Label + tr()。
func _skin_ask() -> void:
	if _ask_title == null:
		return
	var f := I18n.ui_font()
	_ask_title.text = tr("DRM_WAKE_ASK")
	_ask_note.text = tr("DRM_WAKE_NOTE")
	_ask_yes.text = tr("DRM_WAKE_YES")
	_ask_no.text = tr("DRM_WAKE_NO")
	for n in [_ask_title, _ask_note, _ask_yes, _ask_no]:
		if f == null:
			n.remove_theme_font_override("font")
		else:
			n.add_theme_font_override("font", f)
	_ask_title.add_theme_font_size_override("font_size", I18n.ui_font_size(34))
	_ask_title.add_theme_color_override("font_color", C_WAKE)
	_ask_note.add_theme_font_size_override("font_size", I18n.ui_font_size(24))
	_ask_note.add_theme_color_override("font_color", Color(0.62, 0.78, 0.80, 1.0))
	for b in [_ask_yes, _ask_no]:
		b.add_theme_font_size_override("font_size", I18n.ui_font_size(26))


## 提前把人叫醒。走跟「摸到值班室」完全同一条 `_wake()` —— 一条淡黑、
## 一次换场、一个口信；另写一份迟早会跟走到值班室那条不一致。
##
## `reason` 会原样报给 5F（见 `_forced_as`）：右上角那颗按钮传 "wake"，
## 被保安逮着传 "caught"（`dream_guard.gd`）。两者对 5F 是一样的结果
## （什么都不发生），分开报只是为了日志和以后好加分支。
func force_wake(reason: String = "wake") -> void:
	if _over:
		return
	_over = true
	_forced_as = reason
	if _wake_btn != null:
		_wake_btn.disabled = true       # 淡黑那 1.1 秒里别让人再按第二下
	print("[dream] 强制唤醒 -> %s（醒在 %s）" % [BACK_SCENE, _f5_dream_room()])
	_wake()


# ================================================================ 结局
## 摸到值班室：跳杀 -> 值班成功页 -> 回 5F。理由和参数见 JS_SHEET 那段。
##
## 三个 Global 口信要在**换场之前**都写好（`change_scene_to_file` 带不了参数）：
##     f5_entry      醒来站回 505
##     dream_result  "done" —— 5F 那边照这个发赏金信
##     dream_pay     这一趟给多少。**梦里摇、5F 照着发** ——
##                   两边各摇一次的话，胜利页上写的数和邮箱里的数会不一样。
func _finish() -> void:
	Global.f5_entry = _f5_dream_room()
	Global.dream_result = "done"
	Global.dream_pay = _roll_pay()
	await _play_jumpscare()
	if not is_inside_tree():
		return
	Global.shift_report = {
		"pay": Global.dream_pay,
		"back_scene": BACK_SCENE,
		"back_room": -1,
	}
	print("[dream] 摸到值班室 -> 跳杀 -> %s（%d 元）"
			% [WIN_SCENE, Global.dream_pay])
	get_tree().change_scene_to_file(WIN_SCENE)


## 这一趟给多少。范围读 5F 那份 meta 的 `dream.pay_min/pay_max`，
## **跟 `f5_floor._roll_pay()` 读的是同一份表**，不在这儿另写一套数。
func _roll_pay() -> int:
	var lo := 0
	var hi := 0
	var f := FileAccess.open(F5_META, FileAccess.READ)
	if f != null:
		var d: Variant = JSON.parse_string(f.get_as_text())
		f.close()
		if d is Dictionary:
			var dr: Variant = (d as Dictionary).get("dream")
			if dr is Dictionary:
				lo = int((dr as Dictionary).get("pay_min", 0))
				hi = int((dr as Dictionary).get("pay_max", 0))
	if hi <= lo:
		return lo
	return randi_range(lo, hi)


## 播牛来妈那一下。节点**代码建**：这个场景里本来没有 jumpscare 节点，
## 而它一局只出现一次、还盖满整屏，摆进场景只会在编辑器里挡着。
##
## 层号 210：比黑幕（200）还高 —— 扑上来那一下不该被任何东西盖住。
func _play_jumpscare() -> void:
	var lay := CanvasLayer.new()
	lay.name = "js"
	lay.layer = 210
	# 吸走鼠标：跳杀正演着，门按钮、地图抓手都不该还能点
	# （同 mama_caw.gd 的 `_js_input_block`）。
	var block := Control.new()
	block.mouse_filter = Control.MOUSE_FILTER_STOP
	block.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(block)
	# **把所有仪表收起来**：这一下是她的视角整个接管过去，
	# 地图、电力、信号、准星都不该还浮在她脸上。
	# 收的是这棵树下**所有** CanvasLayer（滤镜、HUD、保安那几块都在里面），
	# 只留黑幕和这一层本身 —— 按名字排除，别按层号，层号以后会加。
	# **递归找**：保安那几块挂在 `guard` 节点底下，不是这棵树的直接子节点。
	for c: Node in find_children("*", "CanvasLayer", true, false):
		var cl := c as CanvasLayer
		if cl != null and cl != lay and cl.name != "fade" and cl.visible:
			cl.visible = false
	var js := Sprite2D.new()
	js.name = "cow"
	js.texture = JS_SHEET
	js.hframes = JS_COLS
	js.vframes = JS_ROWS
	js.centered = true
	js.scale = Vector2(JS_SCALE, JS_SCALE)
	js.frame = 0
	# **梦里扑上来的也是牛来妈**（借的就是 B1 那张 cow.png），所以是同一声。
	# 这一处 2026-09-08 之前是**没有声音的** —— 接跳杀音那轮只数了值班室
	# 那几只，漏了梦境这一处。
	Global.play_jumpscare_sfx("mama")
	block.add_child(js)
	add_child(lay)
	# **每帧一个 create_timer，不按游戏帧走**：1/24 = 41.7 ms 比任何正常刷新率
	# 的一帧都长，所以掉帧只会整段变慢、不会跳格（同 mama_caw.gd 那条）。
	var vp := get_viewport()
	js.position = (vp.get_visible_rect().size * 0.5) if vp != null 			else Vector2(1280, 800)
	for i in JS_FRAMES:
		js.frame = i
		await get_tree().create_timer(1.0 / JS_FPS).timeout
		if not is_inside_tree():
			return
	await get_tree().create_timer(JS_HOLD).timeout


# ================================================================ 钟
## 正上方那口钟。理由和速率见 HOUR_SEC 那段。
##
## **代码建**：跟那颗强制唤醒、跟黑幕一个理由 —— 它按视口尺寸摆，
## 摆进场景只是在编辑器里多一块要对齐的东西。
func _build_clock() -> void:
	var lay := CanvasLayer.new()
	lay.name = "hud_clock"
	lay.layer = 121                 # 跟强制唤醒同一档，谁都别盖它
	_clock_lb = Label.new()
	_clock_lb.name = "clock"
	_clock_lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# **摆暴露值那条上面**：正上方这一列从上到下是「几点了 -> 被看到多少」，
	# 两件都是"我还剩多少"，挨着放才好一眼扫完。
	_clock_lb.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_clock_lb.offset_top = 14.0
	_clock_lb.offset_bottom = 78.0
	lay.add_child(_clock_lb)
	add_child(lay)
	_skin_clock()
	_sync_clock()


func _skin_clock() -> void:
	if _clock_lb == null:
		return
	I18n.apply_font(_clock_lb, 40)
	_clock_lb.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_clock_lb.add_theme_constant_override("outline_size", 6)


## 现在几点。0 => 00:00，走满 => 06:00。
func clock_text() -> String:
	var h := int(_clock / HOUR_SEC)
	if h >= HOUR_MAX:
		return "%02d:00%s" % [HOUR_MAX, CLOCK_AM]
	var m := int(fmod(_clock, HOUR_SEC) / HOUR_SEC * 60.0)
	return "%02d:%02d%s" % [h, m, CLOCK_AM]


func _sync_clock() -> void:
	if _clock_lb == null:
		return
	_clock_lb.text = clock_text()
	# 最后一小时字变红 —— 六分钟里前五分钟这口钟只是背景，
	# 05:00 之后它才是这一梦最要紧的那个数。
	var hot: bool = int(_clock / HOUR_SEC) >= CLOCK_WARN_H
	_clock_lb.add_theme_color_override("font_color",
			C_WAKE if hot else Color(0.72, 1.0, 0.94, 0.92))


## 钟每帧往前走，走到 06:00 判输（用户令 2026-09-06）。
func _process(delta: float) -> void:
	if not _clock_on or _over:
		return
	_clock += delta
	_sync_clock()
	if _clock >= HOUR_SEC * float(HOUR_MAX):
		_clock = HOUR_SEC * float(HOUR_MAX)
		_sync_clock()
		print("[dream] 天亮了 —— 06:00，这一趟没成")
		force_wake("dawn")
