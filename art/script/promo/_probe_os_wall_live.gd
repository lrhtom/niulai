extends Node

## 探针：牛来 OS 的**动态壁纸**（`code/os/os_wall_live.gd` +
## `2d/fx/os_wall_live.gdshader`，用户令 2026-09-12「全加」那一轮）
##
##     python art/script/gdlock.py -- python art/script/run_isolated.py \
##         res://art/script/promo/_probe_os_wall_live.tscn \
##         --windowed --resolution 1600x1000 --position 0,0 \
##         --audio-driver Dummy --fixed-fps 60
##
## 外面那层 `gdlock.py` 是**同时有几路在干活时**才必须的（`.godot/` 那套
## 导入缓存整个工程一份，两个 Godot 一起跑会把它写坏）。单跑可以省掉。
## 图落在 user 目录（沙箱那个）底下的 `wall_live_*.png`，最后一行打印出来。
##
## ## 必须带窗口跑 + 必须在沙箱里跑
##
## **带窗口**：这个探针的核心断言是"画面真的在变"，靠逐帧截图比像素。
## headless 是 dummy 渲染器，截出来一片空白，六条断言里有三条会假过。
##
## **沙箱**：换壁纸是**存盘**的（`PlayersData.set_v("os_wall", ...)`），
## 直接跑就是把玩家当前那个号的桌面背景改掉。这个工程的探针删过用户的真存档
## （memory/probe-deleted-user-save），所以 user 目录里没有 `/niulai_probe/`
## 这一段就**拒绝跑**。另外再往 9 号位躲一层（同 os_walk.gd）——
## 9 号是游戏里不存在的位（`PlayersData.SLOTS = 5`），玩家永远看不到它。
##
## ## 它盯着什么
##
##   1. 第六个选项真的出现在壁纸表里，**而且那五张海报一张没少、没换位置**
##      （用户令：那五张是电影官方海报，一个像素都不许动）
##   2. 选中之后桌面上真的建了那一层，底下那块 TextureRect 被置空了
##      （不置空的话 shader 每帧白白画在一张全屏海报上面）
##   3. **画面真的在动** —— 隔一段时间拍两张比像素
##   4. 视差接上了：`aim()` 之后位移真的挪过去，而且真的喂进了 shader 的 uniform
##   5. **挪到位之后就不再写 uniform** —— 这一层是一直铺在屏幕最底下的，
##      鼠标停着还每帧写 uniform 说不过去
##   6. 存得下来：写盘 -> 从盘上重读 -> 重新进一次 OS，还是它
##   7. 切回海报：那一层没了、海报回来了、**画面不再变**
##      （这一条同时证明第 3 条的阈值不是随便填的）
##   8. 设置页那一格：海报那五格照旧，多出来的 `w_live` 那格里装的是
##      一块**真的在跑的**小号壁纸
##
## ## 视差为什么不靠真鼠标测
##
## `Input.warp_mouse()` 动的是玩家真实的光标。所以那一层把"看哪儿"（`aim`）
## 和"跟过去"（`step`）拆成了两句：探针关掉它的 `_process`，自己喂瞄点、
## 自己走步子，一次都不碰真光标，而且结果是确定的（不受跑的时候人手抖影响）。

const GUARD := "niulai_probe"
const SCENE := "res://niulai_os.tscn"
## 截图专用的存档位。9 号是游戏里不存在的位，跟玩家那五个号毫无关系。
const SCRATCH := 9
## 进场黑幕 0.8 秒（`os_desktop.ENTER_FADE`）。不等它淡完，"画面在变"量到的
## 是黑幕在淡 —— 那是最容易假过的一条。60 fps x 0.8 = 48 帧，留到 80 有富余。
const SETTLE := 80
## 开一扇窗之后等几帧再看。控件树是这一帧建的，下一帧才排版。
const AFTER_OPEN := 14
## 比"在动 / 不在动"时两次取样隔多久（秒）。数据列最慢的一列 0.35 行/秒，
## 0.5 秒挪过去约等于一个短横杠自己的高度 —— 够比出来了。
const GAP := 0.5
## 采样到的像素里，变了这么多个就算"在动"。
## 静止那一边实测是 0（见汇报），所以这条线只要不为 0 就分得开；
## 取 200 是给"万一托盘时钟正好跳了一分钟"留的余量。
const MOVE_MIN := 200
const TIMEOUT_MS := 180000

var _ok := 0
var _bad := 0
var _t0 := 0
var _desk: Node
var _shot_dir := "user://"


func _ready() -> void:
	if name != "runner":
		var dir := OS.get_user_data_dir().replace("\\", "/")
		if not dir.contains("/" + GUARD + "/"):
			printerr("[wall] 拒绝跑：user 目录是 %s，不在 %s 里面。走 art/script/run_isolated.py"
					% [dir, GUARD])
			get_tree().quit(2)
			return
		# 正事挂到 root 底下的 `runner` 里做：下面要反复实例化 / 释放整个
		# niulai_os.tscn，探针自己是 current_scene 的话会把自己也搭进去
		# （同 _probe_enter_sfx）。
		var r := Node.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		return
	_t0 = Time.get_ticks_msec()
	_run()


## 超时用**真实时间**盯：`--fixed-fps` 下 `create_timer` 走的是游戏时间。
func _process(_d: float) -> void:
	if name == "runner" and Time.get_ticks_msec() - _t0 > TIMEOUT_MS:
		print("[wall] TIMEOUT")
		get_tree().quit(3)


func _check(label: String, cond: bool) -> void:
	if cond:
		_ok += 1
		print("[wall] 对    ", label)
	else:
		_bad += 1
		print("[wall] 错!   ", label)


# ============================================================================
#  沙箱里那个存档位
# ============================================================================
func _use_scratch() -> void:
	_wipe_scratch()
	PlayersData.slot = SCRATCH
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	PlayersData.data["night"] = 6            # 摆点进度出来，图标不至于全是灰的
	PlayersData.data["money"] = 3000
	PlayersData.save_data()
	print("[wall] 用 %d 号位跑：%s" % [SCRATCH, PlayersData.slot_path(SCRATCH)])


## 幂等；删的是玩家永远看不到的文件（正本 + .tmp/.bak/.broken 一起）。
func _wipe_scratch() -> void:
	for p: String in PlayersData.slot_files(SCRATCH):
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _exit_tree() -> void:
	if name == "runner":
		_wipe_scratch()


# ============================================================================
#  正事
# ============================================================================
func _run() -> void:
	_use_scratch()
	_shot_dir = "user://"
	_desk = await _spawn()

	# ---------------------------------------------------------------- 1. 清单
	var ids: Array = _desk.call("wall_ids")
	print("[wall] 壁纸清单 %s" % [ids])
	_check("清单里有动态壁纸 live", ids.has("live"))
	# **那五张海报一张不能少、顺序不能变**（用户令：官方海报素材，只准加第六个）
	var posters: Array = _desk.get("WALLS")
	var keep := true
	for i in posters.size():
		if i >= ids.size() or String(ids[i]) != String(posters[i]):
			keep = false
	_check("五张海报原样排在最前面（%s）" % [posters], keep and posters.size() == 5)
	_check("live 排在海报后面，没抢第一格（老存档的默认壁纸不会被换掉）",
			ids.find("live") == posters.size())
	_check("live 没有贴图文件，wall_tex 返回 null",
			_desk.call("wall_tex", "live") == null
			and _desk.call("wall_tex", "live", true) == null)
	_check("wall_is_live 只认 live 这一个",
			bool(_desk.call("wall_is_live", "live"))
			and not bool(_desk.call("wall_is_live", "shanhe")))

	# ---------------------------------------------------------------- 2. 选中
	_desk.call("set_wall", "live")
	await _frames(4)
	_check("选中之后 wall_id() 是 live", String(_desk.call("wall_id")) == "live")
	var live: Control = _live_node()
	_check("桌面上真的建出了那一层", live != null)
	if live == null:
		_done()
		return
	var mat := live.material as ShaderMaterial
	_check("那一层挂的是 os_wall_live.gdshader",
			mat != null and mat.shader != null
			and mat.shader.resource_path == "res://2d/fx/os_wall_live.gdshader")
	var wall := _desk.get_node_or_null(^"wall") as TextureRect
	_check("底下那块 TextureRect 被置空了（不白画一张全屏海报）",
			wall != null and wall.texture == null)
	_check("那一层铺满整块桌面（%s vs %s）"
			% [live.size, wall.size if wall != null else Vector2.ZERO],
			wall != null and live.size.is_equal_approx(wall.size))
	_check("那一层不吃鼠标（图标和窗口点得着）",
			live.mouse_filter == Control.MOUSE_FILTER_IGNORE)

	# ---------------------------------------------------------------- 3. 在动
	await _frames(SETTLE)             # 等进场黑幕淡完
	# **先把视差冻在正中再量。**
	#
	# 不冻的话量到的可能根本不是壁纸自己在动，而是**整幅图还在平移** ——
	# 鼠标在窗外时 `_follow_mouse()` 算出来的瞄点会越界（实测 n = 6.6），
	# 那一层要好几秒才挪到位。第一版就栽在这儿：故意把 shader 的 speed
	# 改成 0（壁纸彻底不动了），探针**照样是绿的**。
	# 那一下顺带抓出了 `aim()` 没夹 -1..1 这个真 bug，见 os_wall_live.aim()。
	live.set_process(false)
	live.call("aim", Vector2.ZERO)
	for _i in 600:
		live.call("step", 1.0 / 60.0)
	# **冻完必须再放几帧过去才能拍第一张。**
	# `_grab()` 拿的是**最近画完的那一帧** —— 冻视差是这一帧里同步做完的，
	# 屏幕上还是冻之前那一帧。于是 a 是"视差还在外面"的画面、b 是"已经归零"的，
	# 两张差的是一次十几像素的平移，不是壁纸在动。
	# 第二次"故意弄坏"就卡在这儿：speed 改成 0 了，探针还是绿的。
	await _frames(3)
	var a := _grab()
	var par_a: Vector2 = live.call("par")
	await _wait(GAP)
	var b := _grab()
	var moved := _differs(a, b)
	# 视差那两个数一起打出来：这两张之间**视差要是还在挪**，量到的"变了"
	# 就有一部分是整幅图在平移，不是壁纸自己在动（查起来会很久）。
	print("[wall] 动态壁纸 %.2f 秒里变了 %d 个采样点（视差 %s -> %s）"
			% [GAP, moved, par_a, live.call("par")])
	_check("画面真的在动（%d >= %d）" % [moved, MOVE_MIN], moved >= MOVE_MIN)
	await _shot("00_live")

	# ---------------------------------------------------------------- 4. 视差
	# `_process` 上一节就关掉了（自己喂瞄点、自己走步子，一次都不碰真光标），
	# 而且已经停在正中 —— 从这儿直接往右下角瞄。
	var p0: Vector2 = live.call("par")
	_check("冻在正中的时候位移就是 0（%s）" % [p0], p0.length() < 0.0005)
	live.call("aim", Vector2(1.0, 1.0))       # 瞄到右下角
	for _i in 200:
		live.call("step", 1.0 / 60.0)
	var p1: Vector2 = live.call("par")
	print("[wall] 视差 %s -> %s" % [p0, p1])
	_check("aim 之后位移真的挪了", p0.distance_to(p1) > 0.005)
	_check("挪的是反方向（鼠标去右下、背景往左上）", p1.x < 0.0 and p1.y < 0.0)
	# **不能断言"uniform 跟 par() 一模一样"。** 那一层挪不动了就不写 uniform
	# （PAR_EPS，见 os_wall_live.gd 文件头「每帧的开销」），所以最后那几步
	# 越来越小的位移是故意没喂的 —— uniform 天然落后 par() 不到 PAR_EPS 开方，
	# 折算到屏幕上是 0.3 个像素。第一版按 is_equal_approx 断言，当场红了一条，
	# 红得对：**该改的是断言，不是那条省开销的规矩**。
	var uni: Variant = mat.get_shader_parameter("par")
	var lag := 0.0015                # sqrt(PAR_EPS) 往上取整
	_check("位移真的喂进了 shader 的 uniform（%s，落后 par() %.5f）"
			% [uni, (uni as Vector2).distance_to(p1) if uni is Vector2 else -1.0],
			uni is Vector2 and (uni as Vector2).distance_to(p1) <= lag
			and (uni as Vector2).length() > 0.005)
	# **鼠标跑到窗外那一下**：`get_mouse_position()` 会返回越界坐标，
	# 位移必须被夹在 PAR_MAX 里面（这是上面那次"故意弄坏却没红"抓出来的真 bug）。
	live.call("aim", Vector2(8.0, -6.0))
	for _i in 400:
		live.call("step", 1.0 / 60.0)
	var p2: Vector2 = live.call("par")
	var cap: float = float(live.get("PAR_MAX")) * 1.4143
	_check("鼠标跑到窗外也不会把背景推飞（%s，上限 %.4f）" % [p2, cap],
			p2.length() <= cap + 0.0001)
	live.call("aim", Vector2(1.0, 1.0))
	for _i in 400:
		live.call("step", 1.0 / 60.0)

	# 挪到位之后**不许再写 uniform**（见文件头第 5 条）
	var sent0: Vector2 = live.get("_par_sent")
	for _i in 60:
		live.call("step", 1.0 / 60.0)
	var sent1: Vector2 = live.get("_par_sent")
	_check("停下来之后一句 uniform 都不写（%s）" % [sent1], sent0.is_equal_approx(sent1))
	live.set_process(true)

	# ------------------------------------------------- 5. 压两扇窗上去拍一张
	_desk.call("open_app", "file")
	await _frames(AFTER_OPEN)
	_desk.call("open_app", "set")
	await _frames(AFTER_OPEN * 2)
	await _shot("01_live_two_windows")
	# 设置页那一格
	var st: Node = _find_method(_open_win("set"), "_build_tiles")
	_check("设置页开出来了", st != null)
	if st != null:
		var tiles: Dictionary = st.get("_tiles")
		var miss := ""
		for id: String in posters:
			if not tiles.has(id):
				miss += " " + id
		_check("设置页里海报那五格照旧还在（缺：%s）" % [miss if miss != "" else "无"],
				miss == "")
		_check("设置页多了 live 那一格", tiles.has("live"))
		if tiles.has("live"):
			var prev := _shader_child((tiles["live"] as Array)[0] as Node)
			_check("live 那一格里装的是一块真的在跑的小号壁纸", prev != null)
			# 那一格默认在窗口下沿外面（整页是个滚动区，头像排在壁纸前面）——
			# **滚到底再拍一张**，不然人眼永远验收不到这一格长什么样。
			var sc := _find_class(_open_win("set"), "ScrollContainer") as ScrollContainer
			if sc != null:
				sc.scroll_vertical = 100000       # 夹到底，不用自己算内容多高
				await _frames(AFTER_OPEN)
				await _shot("03_settings_walls")

	# ---------------------------------------------------------------- 6. 存盘
	_check("存档里记的是 live", String(PlayersData.get_v("os_wall", "")) == "live")
	PlayersData.load_data()           # **从盘上重读**，不是只看内存
	_check("从盘上重读回来还是 live", String(PlayersData.get_v("os_wall", "")) == "live")

	# ---------------------------------------- 7. 重新进一次 OS，还得是它
	_desk.queue_free()
	await _frames(6)
	_desk = await _spawn()
	_check("重新进 OS 之后还是 live", String(_desk.call("wall_id")) == "live")
	_check("重新进 OS 之后那一层也重新建出来了", _live_node() != null)
	await _frames(SETTLE)
	# 视差照样先冻住，理由同上一节 —— 量的必须是壁纸自己在动。
	var live2: Control = _live_node()
	if live2 != null:
		live2.set_process(false)
		live2.call("aim", Vector2.ZERO)
		for _i in 600:
			live2.call("step", 1.0 / 60.0)
	await _frames(3)                  # 同上：冻完要放几帧过去，第一张才是冻之后的
	var c0 := _grab()
	await _wait(GAP)
	_check("重新进来之后画面照样在动", _differs(c0, _grab()) >= MOVE_MIN)

	# ------------------------------------------------- 8. 切回海报，一切照旧
	_desk.call("set_wall", "shanhe")
	await _frames(10)
	var wall2 := _desk.get_node_or_null(^"wall") as TextureRect
	_check("切回海报之后贴图回来了", wall2 != null and wall2.texture != null)
	_check("那一层被 free 掉了（不是留着空转 _process）",
			_live_node() == null and _desk.get("_live") == null)
	# **同一帧里切走再切回来**：`queue_free()` 到帧末才真释放，中间那个节点
	# 还占着 "live" 这个名字，新建的会被引擎改名成 `live2` ——
	# 于是 `get_node("wall/live")` 当场找不到，而且不报错。
	_desk.call("set_wall", "live")
	_desk.call("set_wall", "shanhe")
	_desk.call("set_wall", "live")
	await _frames(4)
	_check("同一帧里连切三次，那一层还是叫 live（名字没被挤成 live2）",
			_live_node() != null)
	_desk.call("set_wall", "shanhe")
	await _frames(4)
	var d0 := _grab()
	await _wait(GAP)
	var still := _differs(d0, _grab())
	print("[wall] 海报 %.2f 秒里变了 %d 个采样点" % [GAP, still])
	_check("海报照常，是一张静止的图（%d < %d）" % [still, MOVE_MIN], still < MOVE_MIN)
	await _shot("02_poster")
	_done()


func _done() -> void:
	print("[wall] 通过 %d 条，失败 %d 条" % [_ok, _bad])
	print("[wall] 图 -> ", ProjectSettings.globalize_path(_shot_dir))
	get_tree().quit(1 if _bad > 0 else 0)


# ============================================================================
#  小工具
# ============================================================================
## 开一份 niulai_os.tscn 挂在自己底下，等它排完版。
func _spawn() -> Node:
	var ps := load(SCENE) as PackedScene
	if ps == null:
		printerr("[wall] 载不进 ", SCENE)
		get_tree().quit(2)
		return null
	var d := ps.instantiate()
	add_child(d)
	await _frames(8)
	return d


## 桌面上那一层动态壁纸（没选它的时候是 null）。
## **按节点找，不是读 `_live` 那个变量** —— 两边都对才算真的在树上。
func _live_node() -> Control:
	if _desk == null or not is_instance_valid(_desk):
		return null
	return _desk.get_node_or_null(^"wall/live") as Control


func _open_win(id: String) -> Node:
	var op: Dictionary = _desk.get("_open")
	return op.get(id) as Node


## 在一棵子树里找出**带某个方法**的那个节点。app 的窗体是运行时 `new()` 出来的，
## 节点名是引擎给的（`@Control@42`），写死路径找不到（同 os_walk.gd）。
func _find_method(n: Node, m: String) -> Node:
	if n == null:
		return null
	if n.has_method(m):
		return n
	for c in n.get_children():
		var r := _find_method(c, m)
		if r != null:
			return r
	return null


## 子树里第一个属于某个类的节点（同 `_find_method`，只是按类找）。
func _find_class(n: Node, cls: String) -> Node:
	if n == null:
		return null
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find_class(c, cls)
		if r != null:
			return r
	return null


## 子树里第一个挂着 ShaderMaterial 的 CanvasItem。
func _shader_child(n: Node) -> CanvasItem:
	var ci := n as CanvasItem
	if ci != null and ci.material is ShaderMaterial:
		return ci
	for c in n.get_children():
		var r := _shader_child(c)
		if r != null:
			return r
	return null


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _grab() -> Image:
	return get_viewport().get_texture().get_image()


## 两张图有多少个采样点变得看得出来。阈值 0.02 是"人眼在暗背景上分得开"那一档；
## 隔 3 个像素采一次 —— 要的是"有没有变"，不是精确面积。
func _differs(a: Image, b: Image) -> int:
	if a == null or b == null or a.get_size() != b.get_size():
		return 0
	var n := 0
	for y in range(0, a.get_height(), 3):
		for x in range(0, a.get_width(), 3):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.02:
				n += 1
	return n


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	_grab().save_png(_shot_dir.path_join("wall_live_%s.png" % nm))
	print("[wall] shot %s" % nm)
