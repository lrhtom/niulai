extends Node

## 探针：**动态背景**（用户令 2026-09-12「全加」）—— headless
##
##     python art/script/gdlock.py -- D:/destop/Godot_v4.7.1-stable_win64.exe \
##         --path D:/godot/project/exp --headless res://art/script/promo/_probe_bg_anim.tscn
##
## 管两件东西：
##
##   `code/room_anim.gd`      2F / 5F / 6F / 梦境 / B2 五层的屋子（坐标扫出来的，不重渲）
##   `code/ending/prison_anim.gd`  牢房（差分渲的贡献图 + 走廊过人的逐帧）
##
## 查什么：
##   清单     五层的 fx.json 都在、房间数对得上、每一样都有位置 / 大小 / 颜色 / 类别
##   护栏     没有骑在接缝上的框（宽度 < 半幅）、没有超出画面的坐标、每间不超过上限
##   真在动   跑若干帧，各类的净亮度**真的变了**（停掉效果这一条会红）
##   换屋     `show_room` 换过去，清单跟着换
##   接上了   五个场景里 `_anim` 真的建出来了，而且挂在 bg 底下
##   逐帧     B2 那只牛来转一下：帧都在、框只盖住它自己、force_seq 叫得动
##   牢房     两张贡献图（灯管 / 出口牌）+ 逐帧都在；灯管 k 会变；`force_pass` 之后人真的在走
##   牢门     贿赂出狱那 18 帧都在、标着不循环、`play_door` 放完**停在门开着**
##            月光那一层**故意没有** —— 高窗在相机背后，那盏光照不到画面
##
## **停掉效果这一条会红**：把 `room_anim._wave()` 直接 `return 0.0`，
## 「真在动」那几条立刻失败（2026-09-12 这么验过）。
##
## ## 这儿**不查画出来什么样**（headless 取不到像素）
##
## 逐帧那几段「混得对不对」在 `_probe_cell_door.gd` 里查 —— 那个要带窗口。
## 用户 2026-09-12 报的「牢房的打开门有异常 一闪一闪的」这儿一条都查不出来：
## 帧都在、清单都对、`play_door` 也放得起来，错的是**两个精灵叠着画**这件事本身。

const ROOM_ANIM := preload("res://code/room_anim.gd")
const PRISON_ANIM := preload("res://code/ending/prison_anim.gd")

## 层 -> (fx.json, 该有几间, 拿哪间来测)
const FLOORS := {
	"f2": ["res://2d/f2/anim/fx.json", 11, "lobby"],
	"f5": ["res://2d/f5/anim/fx.json", 21, "lobby"],
	"f6": ["res://2d/f6/anim/fx.json", 13, "lobby"],
	"dream": ["res://2d/dream/anim/fx.json", 17, ""],
	"b2": ["res://2d/b2/anim/fx.json", 1, "room"],
}
const KINDS := ["led", "screen", "tube", "lamp"]
const PRISON_PARTS := "res://2d/ending/anim/parts.json"
const B2_SEQ := "res://2d/b2/anim/seq.json"

const TIMEOUT := 240.0
var _ok := 0
var _bad := 0
var _ms0 := 0


func _ready() -> void:
	_ms0 = Time.get_ticks_msec()
	_run()


func _process(_dt: float) -> void:
	if Time.get_ticks_msec() - _ms0 > TIMEOUT * 1000.0:
		printerr("[bganim] 超时")
		get_tree().quit(2)


func _check(what: String, ok: bool, note := "") -> void:
	if ok:
		_ok += 1
		print("  ok   %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])
	else:
		_bad += 1
		print("  BAD  %s%s" % [what, ("  (" + note + ")") if not note.is_empty() else ""])


func _json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var j: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return j if typeof(j) == TYPE_DICTIONARY else {}


func _run() -> void:
	_clipboard()
	await _seq()
	await _moves()
	await _wired()
	await _prison()
	print("")
	if _bad == 0:
		print("通过 %d 项" % _ok)
		print("全部通过")
		get_tree().quit(0)
	else:
		printerr("通过 %d 项，**%d 项没过**" % [_ok, _bad])
		get_tree().quit(1)


# ================================================================ 清单本身
func _clipboard() -> void:
	print("[bganim] ---- 五层的清单")
	for tag: String in FLOORS:
		var spec: Array = FLOORS[tag]
		var d := _json(String(spec[0]))
		_check("%s 有 fx.json" % tag, not d.is_empty(), String(spec[0]))
		if d.is_empty():
			continue
		var rooms: Dictionary = d.get("rooms", {})
		_check("%s 扫到 %d 间" % [tag, int(spec[1])], rooms.size() == int(spec[1]),
				"实际 %d" % rooms.size())
		var size := Vector2(float(d["size"][0]), float(d["size"][1]))
		var bad_k := ""
		var bad_seam := ""
		var bad_pos := ""
		var over := ""
		var total := 0
		for rid: String in rooms:
			var arr: Array = rooms[rid]
			total += arr.size()
			if arr.size() > 22:
				over = "%s 有 %d 个" % [rid, arr.size()]
			for e: Dictionary in arr:
				if not KINDS.has(String(e.get("k", ""))):
					bad_k = "%s: %s" % [rid, e.get("k", "<空>")]
				if not (e.has("at") and e.has("c") and e.has("rpx")):
					bad_k = "%s: 少字段" % rid
				var at := Vector2(float(e["at"][0]), float(e["at"][1]))
				if at.x < -2.0 or at.x > size.x + 2.0:
					bad_pos = "%s: x=%.0f 超出 0..%.0f" % [rid, at.x, size.x]
				var r: Array = e.get("rect", [])
				if r.size() == 4 and float(r[2]) >= size.x * 0.5:
					bad_seam = "%s: 宽 %.0f >= 半幅" % [rid, float(r[2])]
		_check("%s 每一样都归了类、字段齐" % tag, bad_k.is_empty(), bad_k)
		_check("%s 没有骑在接缝上的框" % tag, bad_seam.is_empty(), bad_seam)
		_check("%s 坐标都在画面里" % tag, bad_pos.is_empty(), bad_pos)
		_check("%s 每间不超过 22 个" % tag, over.is_empty(), over)
		_check("%s 一共扫到 %d 样东西（不能是 0）" % [tag, total], total > 0)


# ================================================================ 逐帧（只有 B2 有）
## B2 那只成年牛来轻轻转一下（`build_b2.build_turn` -> `post_b2_turn.py`）。
## 它**没有骨架**，抬不了头，所以是整个身子转 4 度再转回来 —— [假设]，
## 用户令原话是「偶尔抬一下头」。
func _seq() -> void:
	print("[bganim] ---- B2 那只牛来转一下")
	var d := _json(B2_SEQ)
	_check("有 %s" % B2_SEQ, not d.is_empty())
	if d.is_empty():
		return
	var arr: Array = (d["rooms"] as Dictionary).get("room", [])
	_check("B2 那间屋有一段逐帧", arr.size() == 1, "%d 段" % arr.size())
	if arr.is_empty():
		return
	var e: Dictionary = arr[0]
	_check("帧数够多（10 fps 以上才不一跳一跳）",
			int(e["frames"]) >= 10 and float(e["dur"]) > 0.0,
			"%d 帧 / %.1f 秒" % [int(e["frames"]), float(e["dur"])])
	var miss := ""
	for i in int(e["frames"]):
		if not ResourceLoader.exists("res://2d/b2/anim/" + String(e["files"]) % i):
			miss = String(e["files"]) % i
			break
	_check("每一帧都在", miss.is_empty(), miss)
	# **框不能是整幅**：它只该盖住那只牛来，盖满整幅说明差分没裁对
	var r: Array = e["rect"]
	_check("框只盖住它自己，不是整幅",
			float(r[2]) < float(d["size"][0]) * 0.6
			and float(r[3]) < float(d["size"][1]) * 0.9,
			"%dx%d / %sx%s" % [int(r[2]), int(r[3]), d["size"][0], d["size"][1]])

	var a: Node2D = ROOM_ANIM.new()
	add_child(a)
	a.call(&"load_fx", "b2")
	_check("load_seq 读得进", bool(a.call(&"load_seq", "b2")))
	a.call(&"show_room", "room")
	_check("装出了一段", int(a.call(&"seq_count")) == 1)
	_check("平时不在播", not bool(a.call(&"seq_playing")))
	a.call(&"force_seq")
	await get_tree().process_frame
	await get_tree().process_frame
	_check("叫得动（force_seq 之后真的在播）", bool(a.call(&"seq_playing")))
	a.queue_free()
	await get_tree().process_frame


# ================================================================ 真的在动吗
func _moves() -> void:
	print("[bganim] ---- 真的在动吗")
	for tag: String in FLOORS:
		var spec: Array = FLOORS[tag]
		var d := _json(String(spec[0]))
		if d.is_empty():
			continue
		var rid := String(spec[2])
		if rid.is_empty():
			rid = String((d["rooms"] as Dictionary).keys()[0])
		var a: Node2D = ROOM_ANIM.new()
		add_child(a)
		_check("%s load_fx 读得进" % tag, bool(a.call(&"load_fx", tag)))
		a.call(&"show_room", rid)
		var n := int(a.call(&"fx_count"))
		_check("%s/%s 这间有 %d 样东西" % [tag, rid, n], n > 0)
		# **两个画布节点**（加色 / 减色）是这一套的骨架，缺一个就只能变亮不能变暗
		_check("%s 有加色和减色两层" % tag,
				a.get_node_or_null("add") != null and a.get_node_or_null("sub") != null)
		# 跑一段时间，记下净亮度的最大最小 —— 只要它在变，就说明真的在动
		var lo := 99.0
		var hi := -99.0
		for i in 90:
			a.set(&"_t", float(i) * 0.05)      # 直接推时间，不用真等 4.5 秒
			var v := float(a.call(&"energy"))
			lo = minf(lo, v)
			hi = maxf(hi, v)
		_check("%s 的净亮度在变" % tag, hi - lo > 0.01,
				"幅度 %.3f（%.3f .. %.3f）" % [hi - lo, lo, hi])
		# 幅度**不能太大** —— 这是"屋里有东西在运转"，不是闪电
		_check("%s 的幅度没有大到晃眼" % tag, hi - lo < 6.0, "幅度 %.3f" % (hi - lo))
		# 换屋：清单跟着换
		var keys: Array = (d["rooms"] as Dictionary).keys()
		if keys.size() > 1:
			var other := String(keys[0]) if String(keys[0]) != rid else String(keys[1])
			a.call(&"show_room", other)
			_check("%s 换屋之后清单跟着换" % tag,
					int(a.call(&"fx_count")) == int(a.call(&"fx_count", other)))
		a.queue_free()
		await get_tree().process_frame


# ================================================================ 五个场景里真的接上了
func _wired() -> void:
	print("[bganim] ---- 五个场景接上了没有")
	for spec: Array in [
			["res://floor_scene/f5/floor5.tscn", "bg"],
			["res://floor_scene/f6/floor6.tscn", "bg"],
			["res://floor_scene/floor2.tscn", "bg"],
			["res://floor_scene/f5/dream_you_are_niulai_ma.tscn", "bg"],
			["res://floor_scene/b2.tscn", ""]]:
		var path := String(spec[0])
		var ps := load(path) as PackedScene
		if ps == null:
			_check("%s 加载得了" % path.get_file(), false)
			continue
		var sc := ps.instantiate()
		add_child(sc)
		await get_tree().process_frame
		await get_tree().process_frame
		var a := sc.find_child("room_anim", true, false)
		_check("%s 里建出了 room_anim" % path.get_file(), a != null)
		if a != null and not String(spec[1]).is_empty():
			# **必须挂在 bg 底下**：相机平移和 bg 的 2 倍缩放靠父子关系天然继承，
			# 挂在根上的话图层会在底图上滑动
			_check("%s 的 room_anim 挂在 bg 底下" % path.get_file(),
					a.get_parent() != null and String(a.get_parent().name) == String(spec[1]),
					String(a.get_parent().name) if a.get_parent() else "<没有父节点>")
			_check("%s 进屋就有东西在动" % path.get_file(), int(a.call(&"fx_count")) > 0)
		sc.queue_free()
		await get_tree().process_frame


# ================================================================ 牢房
func _prison() -> void:
	print("[bganim] ---- 牢房")
	var d := _json(PRISON_PARTS)
	_check("有 %s" % PRISON_PARTS, not d.is_empty())
	if d.is_empty():
		return
	for k: String in ["tube", "exit"]:
		_check("有 %s 那一层的贡献图" % k, d.has(k) and ResourceLoader.exists(
				"res://2d/ending/anim/" + String((d[k] as Dictionary)["file"])))
	# **月光那一层是故意没有的**：高窗在相机背后，那盏光落在镜头看不见的地方
	# （实测整幅最大只差 1 个色阶）。哪天换了机位真做出来了，这条会提醒一声
	_check("月光那一层不该有（高窗在相机背后）", not d.has("moon"))
	_check("有走廊过人的逐帧", d.has("pass") and int((d["pass"] as Dictionary)["frames"]) >= 12,
			"%d 帧" % (int((d["pass"] as Dictionary)["frames"]) if d.has("pass") else 0))
	_check("有撒灰尘的那一片（shaft）", (d.get("at", {}) as Dictionary).has("shaft"))
	# ---- 牢门打开（贿赂出狱那一下，用户令 2026-09-12）
	_check("有牢门打开的逐帧", d.has("door") and int((d["door"] as Dictionary)["frames"]) >= 12,
			"%d 帧" % (int((d["door"] as Dictionary)["frames"]) if d.has("door") else 0))
	if d.has("door"):
		var dd: Dictionary = d["door"]
		# **一次性的**：末帧停在门开着，所以后期那边 loop 是假
		_check("牢门那一段标着不循环", not bool(dd.get("loop", true)))
		var dr: Array = dd["rect"]
		var drect := Rect2(float(dr[0]), float(dr[1]), float(dr[2]), float(dr[3]))
		var plate := Rect2(0, 0, float(d["size"][0]), float(d["size"][1]))
		_check("牢门的框在画面里、不是空框",
				drect.size.x > 1.0 and drect.size.y > 1.0
				and plate.encloses(drect), str(drect))
		# **框必须罩住门洞**。这是这一段有意义的判据 ——
		# 一开始我写的是"框不能超过 85% 宽"，结果实测 2414/2560（94%）当场红了：
		# 门一开，**地上那排栅栏条影散开 + 走廊的光灌进来**，改的本来就是大半个画面
		# （那排条影正是这张图的主语，见 build_ending._lights）。按宽度卡是错的。
		var bars: Array = (d.get("at", {}) as Dictionary).get("bars", [])
		if bars.size() == 4:
			_check("牢门的框罩住门洞", drect.encloses(
					Rect2(float(bars[0]), float(bars[1]), float(bars[2]), float(bars[3]))),
					"门洞 %s" % str(bars))
		var miss_d := ""
		for i in int(dd["frames"]):
			if not ResourceLoader.exists("res://2d/ending/anim/" + String(dd["files"]) % i):
				miss_d = String(dd["files"]) % i
				break
		_check("牢门每一帧都在", miss_d.is_empty(), miss_d)

	var ps := load("res://ending/prison.tscn") as PackedScene
	var sc := ps.instantiate()
	add_child(sc)
	await get_tree().process_frame
	await get_tree().process_frame
	var a := sc.find_child("anim", true, false)
	_check("prison.tscn 里建出了 anim", a != null)
	if a != null:
		_check("图层都加载上了", bool(a.call(&"ready_ok")))
		# **必须画在照片上、压暗的黑底下面** —— 顺序错了字会被光糊住
		var sib := a.get_parent().get_children()
		_check("动的图层排在底图后面、scrim 前面",
				sib.find(a) == 1 and String(sib[0].name) == "cell"
				and String(sib[2].name) == "scrim",
				"顺序：" + ", ".join(sib.map(func(n: Node) -> String: return String(n.name))))
		# 平时那点市电微颤：只推时间，不碰闪的那一串
		var lo := 9.0
		var hi := -9.0
		for i in 200:
			a.set(&"_t", float(i) * 0.05)
			a.call(&"_tube_tick", 0.05)
			var v := float(a.call(&"tube_k"))
			lo = minf(lo, v)
			hi = maxf(hi, v)
		_check("走廊灯管在颤", hi - lo > 0.01, "k 在 %.3f .. %.3f 之间" % [lo, hi])
		# 闪那一串是**随机隔 7~17 秒**来一次，跑 10 秒的模拟时间赶不赶得上全看运气
		# （2026-09-12 这条这么红过一次）。所以直接把它排出来，别等。
		a.call(&"_roll_flicker")
		var flo := 9.0
		for i in 120:
			a.set(&"_t", float(a.get(&"_t")) + 0.02)
			a.call(&"_tube_tick", 0.02)
			flo = minf(flo, float(a.call(&"tube_k")))
		_check("灯管闪的时候是真的变暗了", flo < 0.92, "最暗 %.3f" % flo)
		# 同理：上面推了几秒模拟时间，中间可能正好有人在走。先归位再叫
		a.set(&"_pass_t", -1.0)
		a.call(&"force_pass")
		a.call(&"_pass_tick", 0.1)
		_check("叫得动「走廊过人」那一段", bool(a.call(&"passing")))
		# ---- 开门那一段：叫得动、放完**停在门开着**（不回位）
		_check("平时门没在开", not bool(a.call(&"door_playing")))
		_check("play_door 放得起来", bool(a.call(&"play_door")))
		var dsec := float(a.call(&"door_sec"))
		_check("那一段有个像样的时长", dsec > 0.5 and dsec < 5.0, "%.2f 秒" % dsec)
		a.call(&"_door_tick", dsec * 0.5)
		_check("放到一半：在开", bool(a.call(&"door_playing")) and not bool(a.call(&"door_open")))
		a.call(&"_door_tick", dsec)
		# **一次性**：放完不隐藏、不回位，门就一直开着
		_check("放完停在门开着（不回位）", bool(a.call(&"door_open")))
		_check("走廊过人那 36 帧都加载上了", int((a.get(&"_pass_tex") as Array).size()) == 36,
				"%d 张" % int((a.get(&"_pass_tex") as Array).size()))
	sc.queue_free()
	await get_tree().process_frame
