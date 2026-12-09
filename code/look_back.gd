extends Sprite2D

## 挂在 player/touch 上 —— 回头看时盖住画面的那块黑布 + 手电筒
##
## 三条规矩：
##   1. **只在转过身的时候出现。** 朝前（Global.player_look == true）一律不画。
##   2. 默认**全黑**（torch_off）。**按住**左键才亮（torch_on），松手立刻灭 ——
##      不是开关式。转回朝前也一律归位成"关"，下次回头永远从漆黑开始。
##   3. **一直跟着鼠标。** 光斑落在光标下面，等于拿手电筒往哪照哪。
##
## 为什么是"挖洞"而不是"画一束光"：回头看那张底图本来就是按
## 「手电筒从玩家眼睛的位置打出去」渲的（见 build_look_back.flash()），
## 光照方向已经烤进图里了，运行时只需要决定**哪一块给看**。
## 挖洞比叠加光便宜，也不会把底图的暗部提亮成灰。
##
## ── SCALE 的下限是算出来的 ───────────────────────────────────────────
## 这个节点跟着鼠标跑，所以光标怼到屏幕角上时这张图还得盖满整个视口 ——
## 也就是半张图 >= 一个视口，2560x1600 下解出来 **下限 4.0**。
## 现在取 8：盖得更富裕，代价是光斑也跟着放大一倍
## （光斑屏幕半径 = 贴图里的半径 x SCALE）。想改光斑大小去
## art/script/gen_flashlight.py 改 BEAM_PX，那边的 SPRITE_SCALE 已经对到 8。
##
## ── 图层顺序 ────────────────────────────────────────────────────────
## touch 在 player 底下排 cam 之后、几条横条之前：
##   cam(平板) -> touch(黑布) -> tab_raise/lower/turn -> jumpscare
## 也就是黑布盖得住平板、盖不住底边那几条横条 —— **不能盖住**，
## 不然玩家看不见 TURN AROUND 就转不回来了。跳杀在最上面，也不该被盖。
##
## 手电筒**不耗电**（用户令），所以这个脚本一个字都不碰 Global.power_used。

const TORCH_OFF := preload("res://2d/fx/light/torch_off.png")
const TORCH_ON := preload("res://2d/fx/light/torch_on.png")

## 按下 / 松开各一个音效。挑源的依据见 art/script/install_audio.py 里那段注释
## （起始时刻 < 6ms、单瞬态、谱心低）。按下更响更实，松开是回弹那一下、更轻更闷。
const S_ON := preload("res://audio/sfx/torch_on.ogg")
const S_OFF := preload("res://audio/sfx/torch_off.ogg")


## 光斑的基准缩放（用户 2026-08-30 从 8 调到 10）。
##
## **`gen_flashlight.py` 的 SPRITE_SCALE 还是 8.0**，那边的注释是按名字指着
## 这个常量的。两边不同步的后果：贴图里的光斑半径 = BEAM_PX / SPRITE_SCALE
## 是按 8 折出来的，节点却按 10 放大 —— 屏幕上的光斑比标定的 584px 大 25%。
## 想要更大的光斑，这就是想要的结果；想让标定回到一致，
## 把 gen_flashlight 的 SPRITE_SCALE 和 BEAM_PX 一起按比例改成 10 / 730。
const SCALE := 10.0

## 手电等级 1..5 对应的光斑倍率。1 级 = 原样，5 级 = 两倍。
const TORCH_MUL := [1.0, 1.2, 1.4, 1.7, 2.0]

## 转身期间这块布淡入淡出的区间（对 `Global.turn_back_k`：0 = 正朝前、1 = 正朝后）。
## **要在转身盖板开始淡出之前就满**：盖板从 `_t = DUR - FADE` 开始淡，
## 换算过去是 back_k ≈ 0.83，所以这儿 0.90 满是留了余量的。见 `_process` 里的说明。
const FADE_K0 := 0.55
const FADE_K1 := 0.90

signal torch_toggled(on: bool)

var torch_on := false

var _sfx_on: AudioStreamPlayer
var _sfx_off: AudioStreamPlayer


func _ready() -> void:
	# **贴图和缩放以脚本为准**，场景里那两个值只是给编辑器看的 —— 跟门的雪碧图、
	# background_front 的闪灯序列一个路子。
	centered = true
	texture = TORCH_OFF
	visible = false

	# 播放器代码建、不进场景 —— 跟 cam.gd 的翻转音、走廊灯叠加层一个路子。
	# **两个播放器，不共用一个。** cam.gd 那边上翻/下翻在状态机上互斥、
	# 本来就不可能重叠，所以它共用一个是对的；手电筒不一样，玩家常常"啪"地
	# 点一下，按下那一声还没响完松开就来了 —— 共用一个的话 play() 会把前一声
	# 掐掉，听着就少了半下。
	_sfx_on = _mk_player(S_ON, "sfx_torch_on")
	_sfx_off = _mk_player(S_OFF, "sfx_torch_off")


func _mk_player(st: AudioStream, nm: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = nm
	p.stream = st
	add_child(p)
	return p


func _process(_delta: float) -> void:
	# 代打 AI 接管期间鼠标说了不算：位置和开关都是它摆的（ai_aim / set_torch），
	# 这一帧什么都别动，不然下一行就把光斑拖回鼠标底下、再按左键状态把灯灭了。
	if _ai:
		return
	# **放在最前面，不能放到下面那个 return 后面。** 朝前时 _process 会提前
	# return，设在后面的话 scale 只有第一次转身才被设上，开局到那之前一直是
	# main.tscn 里那个 Vector2(4, 4)（一半大小）。玩家的感受是"等蛇出来手电筒
	# 才变对"—— 因为蛇出现正是催你回头的时刻。
	scale = _torch_scale()
	# 正在转身（用户令 2026-09-12 那 0.36 秒）：这块黑布**跟着转身慢慢淡进来**
	# （用户令「回头到全黑的时候黑色的笼罩就应该显示」「也就是回头的时候就慢慢淡入」）。
	#
	# ## 为什么不能等转完再显示
	#
	# 转身盖板在最后 FADE(0.06) 秒是**淡出**去接实景的。黑布要是等
	# `Global.turn_busy` 落下才出现，那几十毫秒里露出来的就是**亮着的储物间实景**
	# —— 闪一下再啪地变黑。实测尾巴那几帧的整幅亮度 0.000 -> 0.071 -> 0.000。
	#
	# ## 为什么也不能一上来就显示
	#
	# 这块布排在转身盖板后面（画在上面）。上一版是"走到一半朝向翻过去、布当场
	# 整块露出来"，结果把整段转身的后半截糊成一块纯黑（截图里前半张有画面、
	# 后面四张全黑）。所以既不能全程藏、也不能半路硬切 —— 要**淡**。
	#
	# ## 淡的区间挑在哪
	#
	# `FADE_K0..FADE_K1` 是按「长条这时候还剩多少亮东西」定的：
	# 身后那半边在长条里已经压成全黑了（`post_office_turn.back_black()`），
	# 转到 55% 的时候画面里剩的是本来就很暗的侧墙，这时候开始淡看不出来；
	# 到 90% 时画面已经全黑，布也正好满不透明 —— 比盖板开始淡出（83%）**更早**，
	# 所以接力的时候始终是黑的。
	if Global.turn_busy:
		var a: float = smoothstep(FADE_K0, FADE_K1, Global.turn_back_k)
		modulate.a = a
		if visible != (a > 0.002):
			visible = a > 0.002
		set_torch(false)
		return
	var back := not Global.player_look
	# 不在转身：一律回到不透明（转身那一段改过它）
	if modulate.a != 1.0:
		modulate.a = 1.0
	if visible != back:
		visible = back
	if not back:
		set_torch(false)            # 朝前：手电筒归位，下次回头重新是黑的
		return
	# 代打那一夜鼠标说了不算（用户令 2026-09-10「鼠标无法交互任何物品」）：
	# 光斑停在正中、灯灭着，等 AI 闪灯时 ai_aim() 来接管。
	if bool(Global.cheat.get("auto_shift", false)):
		position = Vector2.ZERO
		set_torch(false)
		return
	# **用屏幕坐标直接算，不走 global_position。**
	# touch 是 Camera2D 的子节点，相机以自身为中心显示视口、缩放 1，
	# 所以鼠标的局部坐标就是"屏幕坐标减画幅中心"，一步到位。
	# 走 global_position / get_global_mouse_position() 要经过画布变换，而画布变换
	# 比相机的 position **慢一帧** —— 横着扫视角时实测光斑会拖后 ~11px。
	position = get_viewport().get_mouse_position() - get_viewport_rect().size * 0.5
	# **按住才亮。** 直接轮询按键状态，不去 _input / _unhandled_input 里配对
	# "按下"和"抬起" —— 配对那套有个躲不掉的洞：按下时鼠标在空处、抬起时滑到了
	# 某个 Control 上，抬起那一下会被 GUI 吃掉，手电筒就卡在"亮着"关不掉了。
	# 轮询没有状态，天然不会卡。
	set_torch(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))


## 光斑大小。**全场只有 _process 开头那一处在设**，别再往 _ready 或别处加 ——
## 之前就是"场景里一个 4、脚本里一个 8"两处打架才查了半天。
##
## **等级走 PlayersData.level()，不读 Global.equipment**：那个字典是缓存，
## 只有 `get_player_equipment()` 会刷新它，主场景里没人调，读出来永远是
## 初值 1（实测：存档 3 级、字典里还是 1）。level() 还会按 LV_RANGE 夹到
## 1..5 —— 不夹的话 0 减 1 得 -1，GDScript 数组的负索引取到的是**最后一个**，
## 0 级反而给出最大光斑。
func _torch_scale() -> Vector2:
	var lv := PlayersData.level("torch_lv")
	return Vector2(SCALE, SCALE) * float(TORCH_MUL[lv - 1])


func set_torch(on: bool) -> void:
	if torch_on == on:
		return                      # 只在**跳变**时出声。_process 每帧都调这个，
	torch_on = on                   # 不挡住的话按住期间会每帧响一次。
	texture = TORCH_ON if on else TORCH_OFF
	var p := _sfx_on if on else _sfx_off
	if p != null:
		p.play()
	torch_toggled.emit(on)


# ------------------------------------------------------------------ 代打接管
## 代打 AI（auto_shift.gd）闪灯那一段把手电筒从鼠标手里接过去：
## 光斑摆到视口坐标 view_pos，亮不亮由它随后 set_torch()。
## 接管期间 _process 整个跳过（见开头那道判断），闪完 ai_release() 还回去，
## 下一帧起又是鼠标说了算 —— 位置、可见性、开关全部照旧从鼠标重算。
var _ai := false


func ai_aim(view_pos: Vector2) -> void:
	_ai = true
	scale = _torch_scale()
	visible = true
	position = view_pos - get_viewport_rect().size * 0.5


func ai_release() -> void:
	_ai = false
