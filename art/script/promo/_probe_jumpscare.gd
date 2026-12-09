extends SceneTree

## 跳杀那一声的**回归探针**（无人值守，headless）
##
##     D:/destop/Godot_v4.7.1-stable_win64.exe --headless --path . -s res://art/script/promo/_probe_jumpscare.gd
##
## 查三件事：
##
##   1. `Global.S_JUMPSCARE` 那张表里每一条都**真的加载出了流**，
##      而且长度不是 0（文件在、格式 Godot 读得了）。
##      —— m4a 那种 Godot 读不了的格式会在这一步暴露。
##   2. **十处跳杀调用点全都传了 key**，而且传的 key 在表里。
##      源码里 grep，不进场景 —— 进场景要摆玩偶、要跑动画，几十秒起步。
##   3. 播一次真的能响（`playing == true`），而且**第二次调用不会把它掐掉**
##      （两只同一瞬间跳杀时的老毛病）。
##
## 退出码：0 = 全过，1 = 有不对的。

## 十处调用点 -> 该传哪个 key。**改了调用点就要改这张表**，
## 这正是这个探针的意义：不改就报错，而不是悄悄用兜底那条。
const SITES := {
	"res://code/toy1.gd": "niulai",
	"res://code/power_out.gd": "niulai",
	"res://code/mama_caw.gd": "mama",
	"res://code/dream/dream_floor.gd": "mama",
	"res://code/cow_father.gd": "father",
	"res://code/cats.gd": "cat",
	"res://code/wolf.gd": "wolf",
	"res://code/floor3/f3_wolf.gd": "wolf",
	"res://code/floor3/wolf_fix.gd": "wolf",
	"res://code/floor2/snack.gd": "snake",
}

var _bad := 0


func _init() -> void:
	await process_frame
	var g := root.get_node_or_null(^"Global")
	if g == null:
		_fail("拿不到 Global")
		quit(1)
		return
	_check_table(g)
	_check_sites()
	await _check_play(g)
	if _bad > 0:
		print("[js] %d 处不对" % _bad)
		quit(1)
	else:
		print("[js] 全过")
		quit(0)


func _fail(msg: String) -> void:
	printerr("[js] ", msg)
	_bad += 1


func _check_table(g: Node) -> void:
	var tbl: Dictionary = g.get("S_JUMPSCARE")
	if tbl == null or tbl.is_empty():
		_fail("S_JUMPSCARE 是空的")
		return
	for k: String in tbl:
		var st: AudioStream = tbl[k]
		if st == null:
			_fail("%s 那条没加载出来" % k)
			continue
		var sec := st.get_length()
		if sec <= 0.05:
			_fail("%s 长度只有 %.3f 秒（文件坏了 / 格式读不了）" % [k, sec])
			continue
		print("[js] %-7s %5.2f s  %s" % [k, sec, st.resource_path])
	var fb := String(g.get("JUMPSCARE_FALLBACK"))
	if not tbl.has(fb):
		_fail("兜底 key `%s` 不在表里" % fb)


func _check_sites() -> void:
	var g := root.get_node_or_null(^"Global")
	var tbl: Dictionary = g.get("S_JUMPSCARE") if g != null else {}
	for path: String in SITES:
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			_fail("打不开 %s" % path)
			continue
		var src := f.get_as_text()
		f.close()
		var want := 'Global.play_jumpscare_sfx("%s")' % SITES[path]
		if not src.contains(want):
			_fail("%s 里没找到 %s" % [path, want])
		# **不许有不带 key 的调用**：那种会悄悄走兜底，听起来"有声音"，
		# 但响的是别人的嗓子 —— 最难发现的那一类错。
		if src.contains("Global.play_jumpscare_sfx()"):
			_fail("%s 里还有不带 key 的调用" % path)
		if not tbl.has(SITES[path]):
			_fail("%s 要的 key `%s` 表里没有" % [path, SITES[path]])


func _check_play(g: Node) -> void:
	g.call("play_jumpscare_sfx", "cat")
	await process_frame
	var p := g.get_node_or_null(^"jumpscare_sfx") as AudioStreamPlayer
	if p == null:
		_fail("没建出播放器")
		return
	if p.stream == null or not String(p.stream.resource_path).contains("cat"):
		_fail("放的不是豹拉那条：%s" % (p.stream.resource_path if p.stream else "null"))
	# headless 用的是 Dummy 音频驱动，`playing` 照样会是 true
	if not p.playing:
		_fail("调了之后没在播")
	# 第二次调用**不能**把正响着的那声换掉
	var before := p.stream
	g.call("play_jumpscare_sfx", "wolf")
	await process_frame
	if p.stream != before:
		_fail("第二次调用把正响着的那声掐了")
	# ---- 演示那条路：`parallel = true` 每次都该真的响，允许叠着
	# （用户令 2026-09-09「跳杀展示的声音应该是并行的」）。
	# 正片那条路上面刚验过是**独占**的，两条路不能混。
	for k in ["niulai", "mama", "wolf"]:
		g.call("play_jumpscare_sfx", k, true)
	await process_frame
	var once: Array[Node] = []
	for c in g.get_children():
		if String(c.name).begins_with("js_once"):
			once.append(c)
	if once.size() != 3:
		_fail("并行放了 3 声，只建出 %d 个播放器" % once.size())
	for c in once:
		var pl := c as AudioStreamPlayer
		if pl == null or not pl.playing:
			_fail("并行那几个里有没在播的")
			break
	print("[js] 并行：3 声同时在放")
