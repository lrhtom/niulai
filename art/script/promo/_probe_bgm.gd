extends Node2D

## 探针：**每一屏的背景音对不对** + **跳杀声按角色分得对不对**
##
##     Godot --headless --path <项目> art/script/promo/_probe_bgm.tscn
##
## 用户令 2026-09-08（三句，最后一句把前两句的默认值翻过来了）：
##
##     「gate 场景使用背景音乐 gate.mp3 循环播放
##       floor2-6 楼相关场景背景音先取消」
##     「家里面的声音也暂时取消掉」
##     「只有值班室和 start 场景播放 room_tone」
##
## 规则本身写在 `Global._bgm_for_scene()`，是一张**白名单**：
## gate 放音乐、main 和 start 放底噪、**其余一律没有背景音**。
## 这个探针负责验收：真的切一遍场景，每切一次读一次 `Global._bgm`。
##
## ## 白名单要**两头都测**
##
## 只测"该静的静了"是不够的 —— 那样把整张表删掉也能全过。所以底下既测名单里
## 那三屏确实出声，也测名单外的各类屏确实不出声（楼层、家、结算屏、断电屏、
## 桌面），**尤其是结算屏和断电屏**：它们在第三句用户令之前是放底噪的，
## 是这次翻转真正改掉的那一批。漏掉它们的话，把白名单错写成"除了楼层都放底噪"
## 也能全绿。
##
## ## 三件容易悄悄坏的事
##
## 1. **底噪跨场景不能重来** —— 值班室 ↔ start 来回切，底噪必须连着
##    （跳杀→结算屏→RETRY 也是同一条性质）。路由比的是**流**不是场景路径，
##    所以这里直接比 `get_instance_id()`：变了就说明它重开了一条。
## 2. **换歌之后旧的要收干净** —— 淡出跑完得 `queue_free`，
##    不然切几趟菜单就在 Global 底下攒一串静音的播放器。
## 3. **循环标志**。两条流都得是 true，否则放完一遍就没声了。
##    读法有坑，见 `_run()` 里那段注释。
##
## ## 为什么等的是**秒**不是帧
##
## headless 不锁帧，跑得飞快，`await process_frame` 三十次可能连 0.05 秒都不到 ——
## 而淡入淡出（`Global.BGM_FADE` = 0.5 秒）走的是真实 delta。拿帧数当"等一会"
## 用，淡出根本没跑完就去数播放器，第 2 条永远是假阳性。所以全用
## `create_timer()`。
##
## ## 探针不能是 current_scene
##
## `change_scene_to_file()` 会把当前场景（= 探针自己）释放掉，释放之后所有
## `await` 都不再恢复 —— 表现是一声不吭地卡死。所以正事全在挂到
## `get_tree().root` 底下的那个 `runner` 里做（同 memory/godot-verify-loop）。
##
## **这个探针不碰 user://**：只切场景、只读 Global 的成员，不写任何存档。
## 走的那几屏（main / start / game_over / power_out / 楼层 / 家 / 桌面）
## 都只读存档不写。

const TIMEOUT := 240.0

## 切完场景等多久再看。要比 `Global.BGM_FADE` 长 —— 淡入淡出得跑完。
const SETTLE := 0.9

var _ok := 0
var _bad := 0


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
			print("[bgm] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _run() -> void:
	await _wait(SETTLE)

	# ---- 循环标志。
	#
	# **必须先接到局部变量再读 `.loop`。** 内联写 `Global.S_GATE_BGM.loop`
	# 读回来的是 **parse 时**那个值（GDScript 把"常量 . 属性"当常量表达式折叠了），
	# 而 `Global._loop_bgm_streams()` 是在 `_ready()` 里改的 —— 于是内联读永远
	# 看不到那次赋值，报出来是 false。2026-09-08 就这么误报过一次，
	# 查了三轮才发现是**探针的读法**错了，不是代码错了。
	# `get("loop")` 是运行时取属性，折不掉。
	var tone: AudioStream = Global.S_ROOM_TONE
	var bgm: AudioStream = Global.S_GATE_BGM
	var flow: AudioStream = Global.S_CODE_FLOW
	_check("room_tone 设成了循环", tone.get("loop"))
	_check("gate.mp3 设成了循环", bgm.get("loop"))
	_check("code_flow.ogg（boss 战那一屏）设成了循环", flow.get("loop"))

	# ---- 名单外：探针自己这一屏就该是静的
	_expect("探针自己（名单外）", null)

	# ---- 名单内那三屏
	await _go("res://gate.tscn")
	_expect("gate.tscn（主菜单）", Global.S_GATE_BGM)

	await _go("res://main.tscn")
	_expect("main.tscn（值班室）", Global.S_ROOM_TONE)
	var id1 := _bgm_id()

	# **底噪跨场景不能重来**：值班室 ↔ start 都在白名单里、都是 room_tone，
	# 中间那次切场景一个音符都不该断。
	await _go("res://start.tscn")
	_expect("start.tscn（进门那一屏）", Global.S_ROOM_TONE)
	await _go("res://main.tscn")
	_expect("再回 main.tscn", Global.S_ROOM_TONE)
	_check("底噪在值班室↔start 之间没有重来", id1 != 0 and id1 == _bgm_id())

	# ---- 2F 蛇的维修室、3F 狼的维修室：跟值班室同一条底噪（用户令 2026-09-10），
	# 而且从值班室切过去**不重来**（比的是流，同一条就接着放）
	var id2 := _bgm_id()
	await _go("res://floor_scene/fix_room.tscn")
	_expect("fix_room.tscn（2F 蛇的维修室）", Global.S_ROOM_TONE)
	await _go("res://floor_scene/f3/wolf_fix.tscn")
	_expect("wolf_fix.tscn（3F 狼的维修室）", Global.S_ROOM_TONE)
	_check("值班室 -> 两间维修室：底噪没有重来", id2 != 0 and id2 == _bgm_id())

	# ---- 名单外：2-6 楼的走廊 / 别的屋
	for p: String in [
			"res://floor_scene/floor2.tscn",
			"res://floor_scene/f3/floor3.tscn",
			"res://floor_scene/f4/floor4.tscn",
			"res://floor_scene/f5/floor5.tscn",
			"res://floor_scene/f5/dream_you_are_niulai_ma.tscn",
			"res://floor_scene/f6/floor6.tscn",
	]:
		await _go(p)
		_expect(p.get_file(), null)

	# ---- 换成静音之后，旧的那条淡出完要收掉
	_check("换到静音屏之后 Global 底下不剩播放器（当前 %d 个）" % _players(),
			_players() == 0)

	# ---- 家：跟主菜单同一首（用户令 2026-09-10）
	await _go("res://home-behind_the_screen.tscn")
	_expect("home-behind_the_screen.tscn（家）", Global.S_GATE_BGM)

	# ---- 名单外：**翻转之前放底噪的那几屏**
	for p: String in [
			"res://game_over.tscn",
			"res://power_out.tscn",
			"res://niulai_os.tscn",
	]:
		await _go(p)
		_expect(p.get_file(), null)

	# ---- 回主菜单：这一次应该换成 gate.mp3，而且只剩它一条
	await _go("res://gate.tscn")
	_expect("再回 gate.tscn", Global.S_GATE_BGM)
	_check("换歌之后只剩一条播放器（当前 %d 个）" % _players(), _players() == 1)

	_check_jumpscare()

	print("[bgm] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)


## 跳杀声现在是**按角色查表**（`Global.S_JUMPSCARE`，2026-09-08 用户换上真素材）。
##
## 这里查的不是"响没响"，是**key 有没有对上**：表里查不到会悄悄走兜底那条，
## 不报错、不崩 —— 调用方把 key 拼错，症状只是"狼的跳杀用了牛来的嗓子"，
## 光看日志一辈子发现不了。所以这一段**把调用方真正传的那些 key 写死在这儿**，
## 跟表对一遍。以后加了新角色的录音，这张清单也要跟着加。
func _check_jumpscare() -> void:
	var tbl: Dictionary = Global.S_JUMPSCARE
	_check("跳杀表里有兜底那条 '%s'" % Global.JUMPSCARE_FALLBACK,
			tbl.has(Global.JUMPSCARE_FALLBACK))
	# 调用方真正传的 key（`grep play_jumpscare_sfx(` + help_book.gd 的 sfx 列）。
	# **加了新角色要回来补这一行** —— 表里查不到只会悄悄走兜底，不报错。
	for k: String in ["niulai", "mama", "father", "cat", "wolf", "snake"]:
		_check("跳杀 key '%s' 在表里（不是悄悄走兜底）" % k, tbl.has(k))
	# 每条流都得真的能加载
	for k: String in tbl:
		var st: AudioStream = tbl[k]
		_check("跳杀 '%s' 的流加载成功（%s）"
				% [k, "" if st == null else st.resource_path.get_file()],
				st != null)
	# 真放一下：不传 key 要落到兜底那条，传了的要落到自己那条
	Global.play_jumpscare_sfx("mama")
	var p: AudioStreamPlayer = Global._js_sfx
	_check("play_jumpscare_sfx(\"mama\") 用的是牛来妈那条",
			is_instance_valid(p) and p.stream == tbl["mama"])
	if is_instance_valid(p):
		p.stop()
	Global.play_jumpscare_sfx("这个key不存在")
	_check("传了表里没有的 key -> 落到兜底那条",
			is_instance_valid(p) and p.stream == tbl[Global.JUMPSCARE_FALLBACK])
	if is_instance_valid(p):
		p.stop()


func _go(path: String) -> void:
	get_tree().change_scene_to_file(path)
	await _wait(SETTLE)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## 当前那条播放器的 id；没有就返回 0
func _bgm_id() -> int:
	var p: AudioStreamPlayer = Global._bgm
	return p.get_instance_id() if is_instance_valid(p) else 0


## Global 底下还挂着几条背景音播放器。**只数名字是 `bgm` 开头的** ——
## 正在放的那条叫 `bgm`、正在淡出的那条叫 `bgm_out`（见 `Global._route_bgm()`），
## 而界面悬停音 `sfx_ui_hover` 和跳杀那一声 `jumpscare_sfx` 也挂在 Global 上，
## 不能一起数进来。
func _players() -> int:
	var n := 0
	for c in Global.get_children():
		if c is AudioStreamPlayer and String(c.name).begins_with("bgm"):
			n += 1
	return n


func _expect(label: String, want: AudioStream) -> void:
	var p: AudioStreamPlayer = Global._bgm
	var got: AudioStream = p.stream if is_instance_valid(p) else null
	if got == want:
		_ok += 1
		var tail := ""
		if is_instance_valid(p):
			tail = "  %+.1f dB  playing=%s" % [p.volume_db, p.playing]
		print("[bgm] ok    %-44s %s%s" % [label, _nm(got), tail])
	else:
		_bad += 1
		print("[bgm] 错!   %-44s 该放 %s，实际 %s"
				% [label, _nm(want), _nm(got)])


func _check(label: String, cond: bool) -> void:
	if cond:
		_ok += 1
		print("[bgm] ok    %s" % label)
	else:
		_bad += 1
		print("[bgm] 错!   %s" % label)


func _nm(st: AudioStream) -> String:
	return "(没有背景音)" if st == null else st.resource_path.get_file()
