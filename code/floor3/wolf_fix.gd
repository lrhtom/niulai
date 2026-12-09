extends Node2D

## 挂在 floor_scene/f3/wolf_fix.tscn 的根上 —— **狼的维修室**（用户令 2026-09-03）
##
## ## 分层
##
##   bg     wolf_fix_anim.png  房间，**16 帧循环**：后墙那排机器的灯在变色
##                             （用户令 2026-09-03）。静图 wolf_fix.png 还在，
##                             是同一个机位同一套光的第 0 档，留着当参考。
##   wolf   wolf_fix_wolf.png  只有狼，透明底 —— **抠图独立**（用户令）
##          wolf_twitch.png    同一只狼**抽搐那一帧**，同机位同画幅，只换姿势
##   pov    wolf_pov.png       钻进去之后从狼的位置回看，默认藏着
##
## 分层的理由：狼要能单独呼吸、抽搐、被点、被高亮。合成一张的话这些全做不了。
## 房间那张和狼那两张的画幅、机位、缩放**必须一模一样**（同一次渲染出来的），
## 所以场景生成器给它们同样的 position/scale —— 差一点点就会露馅。
##
## ## 这屋不用鼠标左右晃（用户令 2026-09-03）
##
## 换成**呼吸晃动**：相机按两个不同周期的正弦缓慢漂移，画出一条很慢的
## 李萨如曲线而不是来回直线 —— 直线一眼看出是程序在动，双周期才像人站着喘气。
##
## ## 病毒计时器为什么在这儿，不在机器人视角那个脚本里（2026-09-03）
##
## 用户令：「狼视角里面会随机出现病毒……每 5-10 秒一个病毒……如果病毒太多
## （5 个以上）就会使狼跳杀」。
##
## **计时器必须活在屋子这一层**，因为它得在你**没**看着的时候照样跑：
##
##   · 退出机体去看监控     -> 病毒继续长（这就是拉起监控的代价）
##   · 关掉机器人视角发呆   -> 病毒继续长
##
## 挂在 `wolf_pov.gd` 里的话，一退出去就等于按了暂停，「5 个就跳杀」永远不会
## 触发，整个玩法没有代价。所以：**这儿生成和计时，那边只负责画和收点击**。
##
## 病毒的坐标存的是**机器人视角那张大图上的偏移**（相对图心的像素），
## 不是屏幕坐标 —— 玩家转头时它们要跟着图走，存屏幕坐标就会钉在屏幕上。
##
## ## 抽动
##
## 用户令「渲染狼抽动 png，病毒越多抽动越快，狼视角也会跟着抽动」。
## 一次抽动 = 把 `wolf` 的贴图换成抽搐那张、按住 TWITCH_HOLD 秒、换回来，
## 同时给 `_jolt` 一个冲量。间隔按感染数收紧（见 `_twitch_period`）。
##
## 两帧硬切不做补间：这是台机器在抽，越硬越对。
##
## ## 出口
##
## HUD 上**没有**「离开」按钮（用户令 2026-09-03「取消离开按钮」）。
## 回 3F 的入口挪进了**监控**（wolf_mon.gd 那一页的按钮），
## 也就是说要下班得先拉起监控 —— 而拉起监控的时候进不了机体。

## 呼吸：两个轴各自的周期（秒）和幅度（像素）。
## **周期故意不是整数倍** —— 成倍数的话轨迹会闭合成一条线，看着像在滑轨上。
const BREATH_TX := 5.2
const BREATH_TY := 3.7
const BREATH_AX := 14.0
const BREATH_AY := 9.0
## 狼自己的待机浮动，比相机那份小得多、慢得多。
const IDLE_T := 6.4
const IDLE_A := 4.0

## 进屋时从黑里淡出来用多久（用户令 2026-09-04）。
##
## **0.55 跟 2F 的 `walk.gd::ENTER_FADE` 同一档**，不是按钮那边淡黑的 0.42：
## 那 0.42 是"眨个眼"级别的离场，而这儿是**到了一个新地方**，慢一点才站得住。
## 门声在按钮那边就放完了（f3_room_btn 的 ENTER_SFX），这儿只管画面。
const ENTER_FADE := 0.55

## 点击提示那一层（见 code/floor3/wf_tips.gd）
const TIPS := preload("res://code/floor3/wf_tips.gd")

const TEX_CALM := preload("res://2d/f3/wolf_fix_wolf.png")
const TEX_TWITCH := preload("res://2d/f3/wolf_twitch.png")

## 背景动画的索引。**帧数 / 帧率 / 列数从这儿读，不写死** ——
## 写死的话改了 post_wolf_fix_anim.py 的 COLS 或 build_wolf_fix_anim.py 的
## FPS，这边不跟着改就是"每帧都错位"或者"播快播慢"，而且不报错。
const P_ANIM_META := "res://2d/f3/wolf_fix_anim.json"
## 读不到 json 时的兜底，跟那两个脚本里的常量对应。
const DEF_ANIM := {"n": 16, "fps": 8.0, "cols": 2, "rows": 8}

# ---------------------------------------------------------------- 病毒
## 到几个就跳杀。用户令「5 个以上」—— 第 5 个一出现就完了，
## 也就是**同时最多容得下 4 个**。
const KILL_AT := 5
## 两个病毒之间隔多久（秒）。用户令 2026-09-03 二次调整：**5-10 秒**
## （第一版是 3-5，太密 —— 撑到 5 个只要二十秒出头，来不及去看监控）。
const SPAWN_MIN := 5.0
const SPAWN_MAX := 10.0
## 进屋之后的宽限：不给的话你还没读完提示就已经有两个了。
const FIRST_DELAY := 6.0
## 病毒能落在大图上的范围（相对图心的像素，半宽半高）。
## 大图铺出来是 5376x3360、半幅 (2688,1680)；转头最多滑半个视口 (1280,800)，
## 所以**够得着**的范围是 (2560,1600)。取小一圈留出图标自己的半径，
## 免得生在图外或者卡在边上点不全。
const SPAWN_HALF := Vector2(2400.0, 1440.0)
## 两个病毒至少隔这么远（像素），免得叠在一起变成「点一下杀两个」。
const SPAWN_GAP := 300.0

# ---------------------------------------------------------------- 抽动
## 没有感染时多久抽一下（秒）。它是台坏机器，零感染也该偶尔抽一下。
const TWITCH_BASE := 6.0
## 每多一个病毒，频率乘上 (1 + n * 这个数)。n=4 时约 0.8 秒一抽。
const TWITCH_RAMP := 1.6
## 一次抽搐持续多久（秒）。**很短** —— 长了就成了「换了个姿势」。
const TWITCH_HOLD := 0.075
## 抽一下给视角多大的冲量（像素），以及每个病毒再加多少。
const JOLT_BASE := 10.0
const JOLT_PER := 8.0
## 冲量每秒衰掉多少（越大收得越快）。
const JOLT_DECAY := 9.0

## 跳杀。**跟 f3_wolf.gd 那一段是同一套**（贴图、帧率、结算三件套）——
## 改一处要改两处。工程里 cam / phone / cam_yunque 三台设备也是各存一份的：
## 抄一份比抽公共基类更好读，代价就是记得同步。
const JS_SHEET := preload("res://2d/fx/jumpscare/wolf.png")
const JS_COLS := 4
const JS_ROWS := 4
const JS_FRAMES := 16
const JS_FPS := 24.0
const JS_HOLD := 0.55
const FAIL_SCENE := "res://shift_fail.tscn"
const BACK_SCENE := "res://start.tscn"
const BACK_FLOOR := "3F"

@onready var cam: Camera2D = $cam
## 背景。**是雪碧图**（16 帧，后墙那排机器的灯在变色），分格由 _load_anim 现设。
@onready var bg: Sprite2D = $bg
@onready var wolf: Sprite2D = $wolf
## 点击热区**挂在狼底下**，不在 HUD 上 —— 跟着它的待机浮动和相机呼吸一起走。
## 挂在 CanvasLayer 上的话会跟狼错开十几像素，读作「点不准」。
@onready var hit: BaseButton = $wolf/hit
var _tips: CanvasLayer
@onready var pov: CanvasLayer = $pov
@onready var mon: CanvasLayer = $mon

var _t := 0.0
var _wolf_y := 0.0
var _dead := false                    ## 已经跳杀过了，别再触发第二次

var _an := 16                         ## 背景动画：几帧
var _afps := 8.0                      ## 播多快
var _at := 0.0                        ## 播放游标（秒 x fps）

var _virus: Array[Vector2] = []       ## 每个病毒在大图上的偏移（相对图心）
var _spawn := FIRST_DELAY             ## 距离下一个病毒还有几秒
var _tw := TWITCH_BASE                ## 距离下一次抽搐还有几秒
var _tw_on := 0.0                     ## 抽搐还要保持几秒（>0 就用抽搐那张贴图）
var _jolt := Vector2.ZERO
## 开场那块黑幕。代码里建、场景里没有 —— wolf_fix.tscn 是
## art/script/gen_wolf_fix_scene.py 生成的，往生成器里加一个节点
## 等于让脚本和生成器两头都要记着它；而且编辑器里会永远盖着一整块黑。
var _fade: CanvasLayer
## 钻进机体 / 断开连接那一声 [假设]。2F 维修室里没有对应的动作，最接近的是**举起放下平板**
## （`cam_yunque` 的 `cam_up_down`）—— 都是"换到另一块画面上去"。这间屋的监控本来就用这一声，
## 进机体跟它是同一类动作，就不另找素材了（用户令 2026-09-12「参考蛇的那个房间」）。
const S_VIEW := preload("res://audio/sfx/cam_up_down.ogg")
var _view_sfx: AudioStreamPlayer
var _views := 0                        ## 响过几声（探针用）


func _ready() -> void:
	_fade_from_black()
	cam.make_current()
	_load_anim()
	_wolf_y = wolf.position.y
	hit.pressed.connect(_enter_wolf)
	# 点击提示：屋里每颗键扫过去都浮一行「点击：…」
	# （用户令 2026-09-12「3楼狼的维修室内添加点击进入」「3 楼狼的维修室全部按钮都添加点击提示」）
	_tips = TIPS.new()
	_tips.name = "tips"
	_tips.room = self
	add_child(_tips)
	_tips.scan(self)
	if pov.has_method(&"close"):
		pov.call("close")
	I18n.locale_changed.connect(_on_locale)
	_on_locale("")


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


## 盖一块全黑，淡掉，收摊。上一屏（3F）那块黑幕是挂在**它自己的**
## current_scene 上的，换场景时连同那一屏一起释放了 —— 所以这儿必须自己
## 从全黑起步，两段才接得上，不然是"黑 -> 啪一下全亮"。
##
## **CanvasLayer 不是 ColorRect 直接挂根上**：这屋的根是 Node2D，相机还带着
## 呼吸漂移（BREATH_*）和抽搐冲量，挂在主画布里的黑幕会跟着漂，边上露缝。
## CanvasLayer 不吃相机变换。层号压过 pov / mon / 跳杀那几层。
##
## **淡完就 queue_free**：留着一块 alpha=0 的全屏节点没有任何好处，
## 而它正好在跳杀要用的那一层上面，以后有人给它加个 mouse_filter 就出事了。
func _fade_from_black() -> void:
	_fade = CanvasLayer.new()
	_fade.name = "enter_fade"
	_fade.layer = 128
	var rect := ColorRect.new()
	rect.color = Color(0, 0, 0, 1)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.add_child(rect)
	add_child(_fade)
	var tw := create_tween()
	tw.tween_property(rect, "color:a", 0.0, ENTER_FADE).set_trans(Tween.TRANS_SINE)
	await tw.finished
	if is_instance_valid(_fade):
		_fade.queue_free()
		_fade = null


## 读背景动画的索引，把 bg 分成 cols x rows 格。
##
## 场景里也写了一份 hframes/vframes（编辑器里要能看出这是张雪碧图），
## **运行时以 json 为准**：那份是生成场景时按同一个 json 写的，
## 两者理应一致；真不一致时以 json 为准，因为图就是照它排的。
func _load_anim() -> void:
	# 索引不在 = 场景里挂的是**静图**（生成器会自动退回，见
	# gen_wolf_fix_scene.HAS_ANIM）。这时候**绝对不能分格** ——
	# 把一张 2048x960 的静图切成 2x8，画面上就只剩左上角那一小条被放大 16 倍。
	# 第一版把兜底参数也套上去了，正是这个后果。
	if not FileAccess.file_exists(P_ANIM_META):
		push_warning("wolf_fix: 没有 %s —— 背景按静图处理（不分格）" % P_ANIM_META)
		_an = 1
		_afps = 0.0
		bg.hframes = 1
		bg.vframes = 1
		bg.frame = 0
		return
	var d: Dictionary = DEF_ANIM
	var f := FileAccess.open(P_ANIM_META, FileAccess.READ)
	var got = JSON.parse_string(f.get_as_text())
	if got is Dictionary:
		d = got
	else:
		push_warning("wolf_fix: %s 解析不了，按兜底参数播" % P_ANIM_META)
	_an = maxi(1, int(d.get("n", 16)))
	_afps = maxf(0.1, float(d.get("fps", 8.0)))
	bg.hframes = maxi(1, int(d.get("cols", 2)))
	bg.vframes = maxi(1, int(d.get("rows", 8)))
	bg.frame = 0
	print("[wolf_fix] 背景动画 %d 帧 @ %.0f fps（%d 列 x %d 行）"
			% [_an, _afps, bg.hframes, bg.vframes])


func _on_locale(_code: String) -> void:
	_skin($hud/title as Label, tr("WF_TITLE"), 52, Color(0.910, 0.659, 0.361))
	_skin($hud/hint as Label, tr("WF_HINT"), 30, Color(0.588, 0.804, 0.824))


func _process(delta: float) -> void:
	if _dead:
		return
	_t += delta
	# 呼吸：相机自己漂。**不是背景在动** —— 背景一动，狼和背景就会错位，
	# 而它们是同一次渲染出来的、必须严丝合缝。
	cam.offset = Vector2(sin(_t * TAU / BREATH_TX) * BREATH_AX,
			sin(_t * TAU / BREATH_TY) * BREATH_AY)
	# 狼自己再叠一点点：待机的机器有动静，但比呼吸更慢更小
	wolf.position.y = _wolf_y + sin(_t * TAU / IDLE_T) * IDLE_A
	# 背景那 16 帧。**游标一直往前走再取模**，不要到头清零 ——
	# 帧率不是 _afps 整数倍时那样会丢一帧，循环处看得出一顿（同 2F 那屋）。
	# `_an == 1` 是退回静图的情况，什么都不用做。
	if _an > 1:
		_at += delta * _afps
		bg.frame = int(_at) % _an
	_tick_virus(delta)
	_tick_twitch(delta)


# ------------------------------------------------------------------ 病毒
func _tick_virus(delta: float) -> void:
	_spawn -= delta
	if _spawn > 0.0:
		return
	_spawn = randf_range(SPAWN_MIN, SPAWN_MAX)
	_virus.append(_spawn_at())
	if _virus.size() >= KILL_AT:
		# 第 KILL_AT 个一出现就完 —— 它是「来不及了」那一下，不是还能再杀掉的
		print("[wolf_fix] 感染 %d 个，超上限 -> 跳杀" % _virus.size())
		_catch()


## 挑一个落点：随机撒，撞上已有的就重挑，实在挑不出来就将就。
func _spawn_at() -> Vector2:
	var best := Vector2.ZERO
	for _try in 12:
		var p := Vector2(randf_range(-SPAWN_HALF.x, SPAWN_HALF.x),
				randf_range(-SPAWN_HALF.y, SPAWN_HALF.y))
		best = p
		var ok := true
		for q in _virus:
			if q.distance_to(p) < SPAWN_GAP:
				ok = false
				break
		if ok:
			return p
	return best


## 给 wolf_pov.gd 读。**返回的是引用**，那边只读不改。
func virus_list() -> Array[Vector2]:
	return _virus


func kill_at() -> int:
	return KILL_AT


## 杀掉第 i 个（机器人视角里点中的那个）。
func kill_virus(i: int) -> void:
	if i < 0 or i >= _virus.size():
		return
	_virus.remove_at(i)
	print("[wolf_fix] 杀掉一个，剩 %d 个" % _virus.size())


func infection() -> int:
	return _virus.size()


# ------------------------------------------------------------------ 抽动
## 现在多久抽一下。感染越多越密（用户令「病毒越多抽动越快」）。
func _twitch_period() -> float:
	return TWITCH_BASE / (1.0 + float(_virus.size()) * TWITCH_RAMP)


func _tick_twitch(delta: float) -> void:
	# 冲量先衰减 —— 往零 lerp 而不是线性减，抽完那一下收得快、尾巴长
	_jolt = _jolt.lerp(Vector2.ZERO, minf(1.0, JOLT_DECAY * delta))

	if _tw_on > 0.0:
		_tw_on -= delta
		if _tw_on <= 0.0:
			wolf.texture = TEX_CALM
		return
	_tw -= delta
	if _tw > 0.0:
		return
	_tw = _twitch_period()
	_tw_on = TWITCH_HOLD
	wolf.texture = TEX_TWITCH
	var a := randf() * TAU
	_jolt = Vector2(cos(a), sin(a)) * (JOLT_BASE + JOLT_PER * float(_virus.size()))


## 给 wolf_pov.gd 读：这一瞬视角要偏多少。
func jolt() -> Vector2:
	return _jolt


## 给监控那一页读的抽搐频率（次/秒）。**从 `_twitch_period()` 算，不另写一份公式**：
## 抄一份的话改了 TWITCH_BASE / TWITCH_RAMP，屏上的读数会悄悄跟实际对不上，
## 而这种偏差没人会去核。
func twitch_hz() -> float:
	var p := _twitch_period()
	return 1.0 / p if p > 0.0 else 0.0


# ------------------------------------------------------------------ 进出
func _enter_wolf() -> void:
	if _dead or pov.visible:
		return
	# **监控举着的时候进不去**（用户令 2026-09-03）。
	# 机身也确实挡在狼前面，但那只是看起来挡住 —— 判定还是要在这儿写死，
	# 不然换一张更窄的监控贴图就会变成「隔着屏幕点到了狼」。
	if mon and mon.has_method(&"is_busy") and mon.call("is_busy"):
		print("[wolf_fix] 监控举着，进不了机体")
		return
	if pov.has_method(&"open"):
		_view_beep()
		pov.call("open")


## 从狼的机体出来（wolf_pov.gd 断开连接时调）。
func exit_wolf() -> void:
	if pov.has_method(&"close"):
		if pov.visible:
			_view_beep()
		pov.call("close")


func _view_beep() -> void:
	if not is_instance_valid(_view_sfx):
		_view_sfx = AudioStreamPlayer.new()
		_view_sfx.name = "view_sfx"
		_view_sfx.stream = S_VIEW
		add_child(_view_sfx)
	_view_sfx.play()
	_views += 1


## 监控举着没有 —— 点击提示那层问它：举着的时候点狼没用，提示要直说（`wf_tips._text_for`）
func mon_busy() -> bool:
	return mon != null and mon.has_method(&"is_busy") and bool(mon.call("is_busy"))


## 机体里头是不是正占着屏幕。监控拿它决定要不要露出那两条悬停条 ——
## 人在机体里，够不着工位上的监控。
## **要判空**：子节点的 _ready 比父节点先跑（Godot 是自底向上的），
## 而 `mon` 排在 `pov` 前面 —— 也就是说 wolf_mon._ready 里第一次问到这儿时，
## 这个脚本的 @onready 还一个都没赋值，pov 还是 null。
func in_wolf() -> bool:
	return pov != null and pov.visible


## 回 3F。由**监控**那一页的按钮调（HUD 上没有离开按钮，用户令 2026-09-03）。
func leave() -> void:
	print("[wolf_fix] 回 3F")
	get_tree().change_scene_to_file("res://floor_scene/f3/floor3.tscn")


# ------------------------------------------------------------------ 跳杀
func _catch() -> void:
	if _dead:
		return
	_dead = true
	set_process(false)
	_play_jumpscare()


## **覆盖层要挂在 current_scene 上，不能挂 root。**
##
## `change_scene_to_file()` 只释放 `current_scene`，root 底下别的子节点它一概
## 不管 —— 挂在 root 上的话切完场景这一层还盖在最上面，玩家看到定格画面压着
## 新场景，读起来就是「跳杀完没跳转」（f3_wolf.gd 实测翻过这个车）。
func _play_jumpscare() -> void:
	var cs := get_tree().current_scene
	var lay := CanvasLayer.new()
	lay.layer = 200                   # 压在所有东西上面，包括监控和机器人视角
	(cs if cs != null else self).add_child(lay)

	var bg := ColorRect.new()         # 垫黑，不然透明处会露出屋子
	bg.color = Color(0, 0, 0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	lay.add_child(bg)

	var js := Sprite2D.new()
	js.texture = JS_SHEET
	js.hframes = JS_COLS
	js.vframes = JS_ROWS
	js.centered = true
	var vw: float = float(ProjectSettings.get_setting(
			"display/window/size/viewport_width", 2560))
	var vh: float = float(ProjectSettings.get_setting(
			"display/window/size/viewport_height", 1600))
	js.position = Vector2(vw, vh) * 0.5
	# **等比盖满，不拉伸**：帧是 1280x800（16:10），画面 2026-09-14 起是 16:9 ——
	# 宽高各除各的会把狼压扁一成。取大的那个，上下各裁掉一点
	var jk := maxf(vw / (JS_SHEET.get_width() / float(JS_COLS)),
			vh / (JS_SHEET.get_height() / float(JS_ROWS)))
	js.scale = Vector2(jk, jk)
	lay.add_child(js)
	# 狼还没有自己的录音，响的是兜底那条（Global.S_JUMPSCARE 加一行就换掉）。
	# 这一处跟梦境那处一样，2026-09-08 之前是哑的。
	Global.play_jumpscare_sfx("wolf")

	# **一帧一个 create_timer，不按游戏帧走** —— 跳杀必须是固定时长。
	for i in JS_FRAMES:
		js.frame = i
		await get_tree().create_timer(1.0 / JS_FPS).timeout
	await get_tree().create_timer(JS_HOLD).timeout
	if not is_inside_tree():
		return

	Global.shift_report = {
		"pay": 0,
		"back_scene": BACK_SCENE,
		"back_room": -1,
	}
	Global.board_from = BACK_FLOOR    # 回到 start.tscn 时直接站进轿厢
	print("[wolf_fix] 病毒吃穿了 -> %s -> %s（电梯停 %s）"
			% [FAIL_SCENE, BACK_SCENE, BACK_FLOOR])
	get_tree().change_scene_to_file(FAIL_SCENE)


## 一处设字体 + 字号 + 颜色。字体跟着语言换，字号也是 —— 两者是配对档
## （memory/ui-text-label-i18n）。
func _skin(l: Label, txt: String, base: int, col: Color) -> void:
	if l == null:
		return
	l.text = txt
	I18n.apply_font(l, base)
	l.add_theme_color_override("font_color", col)
