extends SceneTree

## 制作引擎「显示位置 旋转 大小自定义」的**回归探针**（无人值守，headless）
##
##     D:/destop/Godot_v4.7.1-stable_win64.exe --headless --path . -s res://art/script/promo/_probe_engine_layout.gd -- <导出到哪个文件夹>
##
## 先跑过 `engine_probe.tscn -- demo`（要用它建的 `_probe_sample` 那份示例）。
## **不碰玩家的项目、也不往项目列表里登记东西**：示例工程读进内存改，
## 导出到参数给的那个文件夹（不给就只验数据、不导出）。
##
## 查的：
##
##   1. 默认值 = engine.js 原来写死的那些数（旧项目导出一个像素都不变的前提）
##   2. ensure() 给「没有这些字段的老项目」补齐，**不动已有的值**
##   3. icon / icon_on 算进被引用的资源（不然导出不带那两张图）
##   4. 摆放台：每一页能拖的东西都建得出来、都有面积；拖一件会吸到画面中线；
##      属性面板（照 Godot 的检查器）改大小、放回原处都写回项目；
##      看办公室时门 / 灯按钮也能选：数存的是办公室图片像素、转过的按转过的形状点中
##   5. 转角折回 (-180, 180]
##   6. 导出：改过的摆放 / 旋转 / 图标原样进 game.js
##   7. 地图上那颗机位按钮（用户令 2026-09-12）：新房间自带、老房间补得上、自定义图算资源、
##      **按钮尺寸两处（eng_map.gd / engine.js）对得上**
##   8. 监控怎么翻（用户令 2026-09-12）：默认 = 原来写死的那套、老项目补得上、
##      **FLIP_BYS 里每一种 engine.js 都认得**、每一种都有中英文字
##   9. 时间 / 电量那几块画字还是画图（用户令 2026-09-12）：默认还是画字、图槽数跟着
##      「一晚几小时」走、图和字体都算进被引用的资源、**engine.js 认得 hud_style**、
##      耗电格子的档数两处对得上
##
## 退出码：0 = 全过，1 = 有不对的。

const MODEL := preload("res://code/engine/eng_model.gd")
const STORE := preload("res://code/engine/eng_store.gd")
const EXPORT := preload("res://code/engine/eng_export.gd")

## **界面那几个脚本不能 preload**：`-s` 跑的时候，这个文件在自动加载（I18n / Global）
## 注册成全局名字之前就编译了，而 os_ui.gd / eng_map.gd 里直接写着 `I18n.xxx` ——
## preload 的话它们编译失败、后面每一次 UI.put() 都是「Nonexistent function」。
## 等一帧（自动加载都进树了）再 load() 就没事。
var ST: GDScript
var W: GDScript
var INSP: GDScript

var _bad := 0
## 摆放台那一段有没有跑到最后一行。GDScript 的运行时错误**不会抛出来**，只会让那个函数
## 半路停下 —— 不查这个的话，脚本报错了探针照样打「全过」（2026-09-10 真出过一次）。
var _stage_done := false


func _init() -> void:
	await process_frame
	ST = load("res://code/engine/eng_stage.gd")
	W = load("res://code/engine/eng_widgets.gd")
	INSP = load("res://code/engine/eng_insp.gd")
	for pair in [[ST, "eng_stage"], [W, "eng_widgets"], [INSP, "eng_insp"]]:
		if pair[0] == null or not (pair[0] as GDScript).can_instantiate():
			_fail("%s.gd 载不进来（有解析错误）" % pair[1])
	var a := OS.get_cmdline_user_args()
	var out_dir: String = a[0] if a.size() > 0 else ""
	_check_defaults()
	_check_ensure()
	_check_assets()
	_check_rot()
	_check_map_btn()
	_check_flip()
	_check_hud_style()
	_check_sounds()
	var dir := STORE.globalize(STORE.ROOT + "/_probe_sample")
	var p := STORE.load_project(dir)
	if p.is_empty():
		_fail("没有 _probe_sample，先跑 engine_probe.tscn -- demo")
	else:
		await _check_stage(p)
		if not _stage_done:
			_fail("摆放台那一段没跑完（中途脚本报错了，往上翻错误）")
		if not out_dir.is_empty():
			_check_export(p, out_dir)
	if _bad > 0:
		print("[lay] %d 处不对" % _bad)
		quit(1)
	else:
		print("[lay] 全过")
		quit(0)


func _fail(msg: String) -> void:
	printerr("[lay] ", msg)
	_bad += 1


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.001


func _lay_is(d: Dictionary, x: float, y: float, what: String) -> void:
	if not (_near(float(d["x"]), x) and _near(float(d["y"]), y) and _near(float(d["s"]), 1.0)):
		_fail("%s 默认 (%s, %s, %s)，应该是 (%s, %s, 1)" % [what, d["x"], d["y"], d["s"], x, y])


# ---------------------------------------------------------------- 1. 默认值
func _check_defaults() -> void:
	var D := MODEL.defaults()
	# 主菜单：engine.js 原来是 标题 (80, 110)，按钮 x=80、中线 H*0.42 + i*62
	var ML: Dictionary = D["menu"]["layout"]
	_lay_is(ML["title"], 80, 110, "主菜单标题")
	var ids := ["start", "custom", "extras", "quit"]
	for i in ids.size():
		_lay_is(ML[ids[i]], 80, 720 * 0.42 + i * 62, "主菜单按钮 " + ids[i])
	# 标志页：图框中心 (W/2, H*0.4)，标题 (W/2, H*0.42)，副标题 (W/2, H*0.74)
	var LL: Dictionary = D["logo"]["layout"]
	_lay_is(LL["image"], 640, 288, "标志图")
	_lay_is(LL["title"], 640, 302.4, "标志标题")
	_lay_is(LL["subtitle"], 640, 532.8, "副标题")
	# 夜班画面：见 engine.js 改之前的 drawHUD / drawCamera / Phone.box / mapBox
	var H: Dictionary = D["hud"]
	_lay_is(H["clock"], 1250, 70, "时间")
	_lay_is(H["power"], 30, 624, "电量")
	_lay_is(H["monitor"], 640, 695, "监控条")
	_lay_is(H["phone"], 640, 603, "电话框")
	_lay_is(H["map"], 1068, 535, "地图框")
	_lay_is(H["cam_label"], 30, 38, "机位名")
	_lay_is(H["rec"], 1240, 38, "REC")
	for side in ["L", "R"]:
		var Dd: Dictionary = D["office"]["doors"][side]
		if Dd.get("area", 1) != null:
			_fail("关门暗板默认应该是 null（= 自动算）")
		# 没有灯（用户令 2026-09-11「删除灯按钮 不需要灯」）
		if Dd.has("light") or Dd.has("light_button"):
			_fail("%s 门默认还带着灯（light / light_button）" % side)
		for k in ["button"]:
			var B: Dictionary = Dd[k]
			if not (B.has("rot") and B.has("icon") and B.has("icon_on")):
				_fail("%s %s 缺 rot / icon / icon_on" % [side, k])
			elif float(B["rot"]) != 0.0 or B["icon"] != null or B["icon_on"] != null:
				_fail("%s %s 默认不是 0 / null / null" % [side, k])
	if (D["power"]["drain"] as Dictionary).has("light") or (D["audio"] as Dictionary).has("light") or MODEL.AUDIO_SLOTS.has("light"):
		_fail("电量 / 声音槽里还有灯")
	var nd := MODEL.new_toy_node(1, 2)
	if float(nd.get("rot", 99)) != 0.0 or bool(nd.get("flip", true)):
		_fail("玩偶站位默认 rot/flip 不对：%s" % nd)
	var js: Dictionary = MODEL.new_toy_data("x")["jumpscare"]
	if String(js.get("fit", "")) != "cover":
		_fail("跳杀图默认不是铺满：%s" % js.get("fit"))
	print("[lay] 默认值查完")


# ---------------------------------------------------------------- 2. 老项目补齐
func _check_ensure() -> void:
	var p := MODEL.new_project("old")
	# 做一个「改之前」的项目：新字段全删掉，再改几个老字段看会不会被覆盖
	p["logo"].erase("layout")
	p["menu"].erase("layout")
	p.erase("hud")
	for side in ["L", "R"]:
		var Dd: Dictionary = p["office"]["doors"][side]
		Dd.erase("area")
		for k in ["button"]:
			for f in ["rot", "icon", "icon_on"]:
				(Dd[k] as Dictionary).erase(f)
		Dd["button"]["x"] = 123.0
		# 改之前的项目还带着灯：开灯叠图 + 灯按钮（带图标）
		Dd["light"] = {"images": ["a770"], "interval": 0.2}
		Dd["light_button"] = {"x": 360.0, "y": 420.0, "w": 110.0, "h": 90.0, "icon": "a771"}
	p["power"]["drain"]["light"] = 0.13
	p["audio"]["light"] = "a772"
	var tid := String(p["toy_order"][0])
	var t: Dictionary = p["toys"][tid]
	for f in ["fit", "x", "y", "s"]:
		(t["jumpscare"] as Dictionary).erase(f)
	for nid in t["nodes"].keys():
		(t["nodes"][nid] as Dictionary).erase("rot")
		(t["nodes"][nid] as Dictionary).erase("flip")
	MODEL.ensure(p)
	if not (p["logo"].has("layout") and p["menu"].has("layout") and p.has("hud")):
		_fail("ensure 没补上 layout / hud")
	var B: Dictionary = p["office"]["doors"]["L"]["button"]
	if not (B.has("rot") and B.has("icon_on")):
		_fail("ensure 没补上按钮的 rot / icon_on")
	if not _near(float(B["x"]), 123.0):
		_fail("ensure 把已有的按钮 x 覆盖了")
	if not p["office"]["doors"]["L"].has("area"):
		_fail("ensure 没补上 area 键")
	for side in ["L", "R"]:
		if p["office"]["doors"][side].has("light") or p["office"]["doors"][side].has("light_button"):
			_fail("ensure 没把老项目 %s 门的灯摘掉" % side)
	if p["power"]["drain"].has("light") or p["audio"].has("light"):
		_fail("ensure 没把老项目的灯耗电 / 灯声音摘掉")
	var refs_old := MODEL.referenced_assets(p)
	if refs_old.has("a770") or refs_old.has("a771") or refs_old.has("a772"):
		_fail("摘掉灯之后，灯的图 / 图标 / 声音还算被引用：%s" % refs_old.keys())
	if String(t["jumpscare"].get("fit", "")) != "cover":
		_fail("ensure 没给跳杀图补 fit")
	for nid in t["nodes"].keys():
		if not (t["nodes"][nid] as Dictionary).has("rot"):
			_fail("ensure 没给站位补 rot")
	print("[lay] 老项目补齐查完")


# ---------------------------------------------------------------- 3. 资源引用
func _check_assets() -> void:
	var p := MODEL.new_project("assets")
	p["office"]["doors"]["R"]["button"]["icon"] = "a900"
	p["office"]["doors"]["R"]["button"]["icon_on"] = "a901"
	var refs := MODEL.referenced_assets(p)
	if not (refs.has("a900") and refs.has("a901")):
		_fail("按钮图标没算进被引用的资源：%s" % refs.keys())


# ---------------------------------------------------------------- 5. 转角
func _check_rot() -> void:
	var cases := [[0.0, 0.0], [195.0, -165.0], [-180.0, 180.0], [180.0, 180.0], [360.0, 0.0], [-195.0, 165.0]]
	var sp = INSP.Spin.new(0.0, -1e9, 1e9, 1.0, 0, "°")
	sp.wrap_deg = true
	for c in cases:
		sp.set_value(float(c[0]))
		var got: float = sp.value
		if not _near(got, float(c[1])):
			_fail("转角 %s 折回成了 %s，应该是 %s" % [c[0], got, c[1]])
	sp.free()


# ---------------------------------------------------------------- 4. 摆放台
func _check_stage(p0: Dictionary) -> void:
	var p: Dictionary = p0.duplicate(true)
	var ed = ST.StageEditor.new()
	ed.size = Vector2(1280, 900)
	root.add_child(ed)
	await process_frame
	var st = ed.stage
	st.size = Vector2(1280, 720)
	var defs := {"start": "开始游戏", "custom": "自定义夜", "extras": "幕后", "quit": "退出"}
	var names := {"start": "FE_BTN_START", "custom": "FE_BTN_CUSTOM", "extras": "FE_BTN_EXTRAS",
		"quit": "FE_BTN_QUIT"}
	var sets := {
		"logo": ST.logo_items(p),
		"menu": ST.menu_items(p, names, defs),
		"hud_office": ST.hud_items(p, false),
		"hud_cam": ST.hud_items(p, true),
	}
	# 看办公室时 = 4 块夜班画面 + 2 颗门按钮（用户令 2026-09-10「灯和门按钮是可选中元素」；
	# 2026-09-11「删除灯按钮 不需要灯」之后没有灯按钮了）
	var want := {"menu": 5, "hud_office": 6, "hud_cam": 7}
	for k: String in sets:
		var list: Array = sets[k]
		if want.has(k) and list.size() != int(want[k]):
			_fail("%s 能拖的有 %d 件，应该是 %d" % [k, list.size(), int(want[k])])
		ed.set_items(list)
		for it: Dictionary in list:
			var r: Rect2 = st.rect_of(it)
			if r.size.x < 4.0 or r.size.y < 4.0:
				_fail("%s / %s 没有面积：%s" % [k, it["id"], r])
		print("[lay] %-10s %d 件" % [k, list.size()])
	# 主菜单那几件的**框**要跟 engine.js 的命中框对得上：按钮 y - 26、高 52
	ed.set_items(sets["menu"])
	var start: Dictionary = st.item("start")
	var rs: Rect2 = st.rect_of(start)
	if not (_near(rs.position.x, 80.0) and _near(rs.position.y, 720 * 0.42 - 26.0) and _near(rs.size.y, 52.0)):
		_fail("开始按钮的框 %s 跟 engine.js 的 {x:80, y:H*0.42-26, h:52} 对不上" % rs)
	# ---- 拖：把标题拖到画面正中附近，应该吸到竖中线
	var title: Dictionary = st.item("title")
	var td: Dictionary = title["data"]
	var r0: Rect2 = st.rect_of(title)
	st.select("title")
	st._grab = Vector2.ZERO
	st._drag = "title"
	var target_x: float = 640.0 - r0.size.x * 0.5 + 4.0      # 中心差 4 像素 -> 该吸过去
	st._drag_to(Vector2(target_x, 300.0))
	st._drag = ""
	var r1: Rect2 = st.rect_of(title)
	if absf(r1.get_center().x - 640.0) > 0.51:
		_fail("拖到中线旁边没吸上：中心 x = %s" % r1.get_center().x)
	# ---- 属性面板：改大小 / 拖了之后数跟着变 / 放回原处
	var props = ST.Props.new(ed, title, p, null)
	root.add_child(props)
	await process_frame
	var pos_x: float = props.get("_pos").get("sx").get("value")
	if not _near(pos_x, float(td["x"])):
		_fail("属性面板的 x (%s) 跟数据 (%s) 对不上" % [pos_x, td["x"]])
	props.get("_size").call("_commit_value", 150.0)
	if not _near(float(td["s"]), 1.5):
		_fail("属性面板改大小没写回：s = %s" % td["s"])
	props.get("_pos").get("sx").call("_commit_value", 300.0)
	if not _near(float(td["x"]), 300.0):
		_fail("属性面板改 x 没写回：x = %s" % td["x"])
	# 按属性面板自己那颗「放回原处」（走的是页面上真的那条路）
	var rst: Button = null
	for n in props.find_children("*", "Button", true, false):
		if n.has_meta(&"i18n_key") and String(n.get_meta(&"i18n_key")) == "FE_RESET_ONE":
			rst = n
	if rst == null:
		_fail("属性面板里没有「放回原处」")
	else:
		rst.pressed.emit()
	if not (_near(float(td["x"]), 80.0) and _near(float(td["y"]), 110.0) and _near(float(td["s"]), 1.0)):
		_fail("放回原处没回到 (80, 110, 1)：%s" % td)
	if not _near(float(props.get("_size").get("value")), 100.0):
		_fail("放回原处之后属性面板没跟着回到 100% 大小")
	props.queue_free()
	# ---- 门按钮：办公室图片像素 <-> 画布，转过的按转过的形状点中
	if not st.item("light_L").is_empty() or not st.item("light_R").is_empty():
		_fail("看办公室时还选得到灯按钮")
	ed.set_items(sets["hud_office"])
	var btn: Dictionary = st.item("door_L")
	if btn.is_empty():
		_fail("看办公室时没有左门按钮")
	else:
		var B: Dictionary = btn["data"]
		var xf: Dictionary = btn["xf"]
		var a: Vector2 = st.anchor_of(btn)
		var want_a := Vector2(float(xf["ox"]) + float(B["x"]) * float(xf["k"]), float(B["y"]) * float(xf["k"]))
		if a.distance_to(want_a) > 0.01:
			_fail("按钮锚点换算不对：%s vs %s" % [a, want_a])
		# 拖到画布上的 (600, 300)：数据应该写回成办公室像素
		st.select("door_L")
		st._grab = Vector2.ZERO
		st._drag = "door_L"
		st.snap = false
		st._drag_to(Vector2(600, 300))
		st._drag = ""
		st.snap = true
		var bx := (600.0 - float(xf["ox"])) / float(xf["k"])
		if absf(float(B["x"]) - roundf(bx)) > 0.01:
			_fail("拖按钮之后 x 应该是办公室像素 %s，实际 %s" % [roundf(bx), B["x"]])
		# 转 45 度：外接框的角上点不中，中心点得中
		B["rot"] = 45.0
		var sh: Dictionary = (btn["shape"] as Callable).call(st, B)
		var c: Vector2 = sh["c"]
		var half: Vector2 = (sh["size"] as Vector2) * 0.5
		if not st.hits(btn, c):
			_fail("转过的按钮中心点不中")
		if st.hits(btn, c + half * 0.98):
			_fail("转 45 度之后，原来的角上还点得中（应该按转过的形状算）")
		B["rot"] = 0.0
	# ---- 跳杀图：只有「自己摆」能拖
	var tid := String(p["toy_order"][0])
	var JS: Dictionary = p["toys"][tid]["jumpscare"]
	JS["fit"] = "cover"
	if not ST.js_items(p, JS).is_empty():
		_fail("铺满的时候跳杀图不该能拖")
	JS["fit"] = "custom"
	if not (JS["images"] as Array).is_empty() and ST.js_items(p, JS).size() != 1:
		_fail("自己摆的时候跳杀图应该能拖")
	ed.queue_free()
	await process_frame
	_stage_done = true
	print("[lay] 摆放台查完")


# ---------------------------------------------------------------- 6. 导出
func _check_export(p0: Dictionary, out_dir: String) -> void:
	var p: Dictionary = p0.duplicate(true)
	p["menu"]["layout"]["title"] = {"x": 640.0, "y": 120.0, "s": 1.5}
	p["hud"]["clock"] = {"x": 300.0, "y": 60.0, "s": 0.8}
	var B: Dictionary = p["office"]["doors"]["L"]["button"]
	B["rot"] = 30.0
	var tid := String(p["toy_order"][0])
	var t: Dictionary = p["toys"][tid]
	for nid in t["nodes"].keys():
		t["nodes"][nid]["rot"] = -15.0
		t["nodes"][nid]["flip"] = true
	t["jumpscare"]["fit"] = "custom"
	t["jumpscare"]["s"] = 0.5
	var aud := ""
	for aid in (p["assets"] as Dictionary).keys():
		if String(p["assets"][aid].get("kind", "")) == "audio" and MODEL.asset_uses(p, String(aid)).is_empty():
			aud = String(aid)
			break
	if not aud.is_empty():
		p["bgm"]["night_2"] = aud
		p["menu"]["buttons"]["start"]["sound_hover"] = aud
		p["office"]["doors"]["R"]["button"]["sound_open"] = aud
	var r := EXPORT.export_project(p, out_dir)
	if not bool(r["ok"]):
		_fail("导出失败：%s" % [MODEL.describe(r["errors"])])
		return
	var js := FileAccess.get_file_as_string(String(r["dir"]).path_join("game.js"))
	var g: Variant = JSON.parse_string(js.trim_prefix("window.GAME = ").strip_edges().trim_suffix(";"))
	if not (g is Dictionary):
		_fail("game.js 解析不了")
		return
	var G: Dictionary = g
	if not _near(float(G["menu"]["layout"]["title"]["s"]), 1.5):
		_fail("主菜单标题的摆放没进 game.js")
	if not _near(float(G["hud"]["clock"]["x"]), 300.0):
		_fail("时间的摆放没进 game.js")
	if not _near(float(G["office"]["doors"]["L"]["button"]["rot"]), 30.0):
		_fail("门按钮的旋转没进 game.js")
	if String(G["toys"][tid]["jumpscare"]["fit"]) != "custom":
		_fail("跳杀图 fit 没进 game.js")
	# 声音 / 背景音乐（2026-09-12）：设进去的那几首**进了 game.js、文件也跟着拷过去了**
	if aud.is_empty():
		_fail("示例工程里一个声音素材都没有，声音那几条导出测不了")
	else:
		for want: Array in [[["bgm", "night_2"], "第 2 夜的音乐"], [["menu", "buttons", "start", "sound_hover"], "开始键的悬停音"],
				[["office", "doors", "R", "button", "sound_open"], "右门的开门音"]]:
			var v: Variant = G
			for k in want[0]:
				v = (v as Dictionary).get(k) if v is Dictionary else null
			if String(v) != aud:
				_fail("%s没进 game.js：%s" % [want[1], v])
		if not (G["assets"] as Dictionary).has(aud):
			_fail("只被声音槽引用的那个文件没跟着导出（assets 里没有 %s）" % aud)
		elif not FileAccess.file_exists(String(r["dir"]).path_join(String(G["assets"][aud]["file"]))):
			_fail("声音文件没拷到导出目录：%s" % G["assets"][aud]["file"])
	print("[lay] 导出查完：%s" % r["dir"])


# ---------------------------------------------------------------- 7. 地图上那颗机位按钮
## 用户令 2026-09-12「游戏引擎每个监控地图每个房间应该是都有一个按钮 并且可以自定义材质」。
##
## **防的是"两处走散"**：按钮多大、摆哪儿，编辑器地图（`eng_map.gd` 的 BTN_* / `btn_rect`）
## 和导出的游戏（`engine.js` 的 CAMBTN / camBtnRect）各写了一份。数对不上的表现是
## "编辑器里点得到、导出的游戏里点偏"，**不报错**。这儿把 engine.js 里那几个数抠出来逐个比。
func _check_map_btn() -> void:
	var MAP: GDScript = load("res://code/engine/eng_map.gd")
	if MAP == null or not MAP.can_instantiate():
		_fail("eng_map.gd 载不进来")
		return
	# 新房间自带、老房间 ensure 补得上、已有的值不覆盖
	var p := MODEL.new_project("mapbtn")
	MODEL.add_room(p, "A", Vector2(0, 0))
	var rid := String((p["room_order"] as Array)[0])
	var room: Dictionary = p["rooms"][rid]
	if not (room.get("map_button") is Dictionary and room["map_button"].has("icon")
			and room["map_button"].has("icon_on")):
		_fail("新房间没有 map_button：%s" % room.keys())
	room["map_button"]["icon"] = "a700"
	var old_room: Dictionary = p["rooms"][rid].duplicate(true)
	old_room.erase("map_button")
	p["rooms"]["old1"] = old_room
	(p["room_order"] as Array).append("old1")
	MODEL.ensure(p)
	if not (p["rooms"]["old1"].get("map_button") is Dictionary):
		_fail("老房间 ensure 之后还是没有 map_button")
	if String(p["rooms"][rid]["map_button"]["icon"]) != "a700":
		_fail("ensure 把已经设好的按钮图覆盖了")
	# 自定义图要算进被引用的资源（不然导出不带那张图）
	p["rooms"][rid]["map_button"]["icon_on"] = "a701"
	var refs := MODEL.referenced_assets(p)
	if not (refs.has("a700") and refs.has("a701")):
		_fail("机位按钮的图没算进被引用的资源：%s" % refs.keys())
	var uses := MODEL.asset_uses(p, "a700")
	if uses.is_empty():
		_fail("asset_uses 认不出机位按钮那张图（文档树预览会说「还没用上」）")
	# 尺寸：两处的数必须一样
	var js := FileAccess.get_file_as_string("res://engine_web/engine.js")
	var want := {"w": MAP.BTN_MAX.x, "h": MAP.BTN_MAX.y, "pad": MAP.BTN_PAD, "bar": MAP.BTN_BAR, "r": MAP.BTN_R}
	var re := RegEx.new()
	re.compile("CAMBTN\\s*=\\s*\\{([^}]*)\\}")
	var m := re.search(js)
	if m == null:
		_fail("engine.js 里找不到 CAMBTN")
	else:
		var body := m.get_string(1)
		for k in want.keys():
			var re2 := RegEx.new()
			# `\\b` 不能省：没有它的话 "r" 会先撞上 "bar: 4"（这条探针第一版就这么自己咬了自己一口）
			re2.compile("\\b" + String(k) + "\\s*:\\s*([0-9.]+)")
			var m2 := re2.search(body)
			if m2 == null:
				_fail("engine.js 的 CAMBTN 里没有 %s" % k)
			elif absf(float(m2.get_string(1)) - float(want[k])) > 0.001:
				_fail("按钮 %s 两处不一样：eng_map %.1f / engine.js %s" % [k, float(want[k]), m2.get_string(1)])
	for fn in ["camBtnRect", "drawCamBtn"]:
		if not js.contains("function " + fn):
			_fail("engine.js 里没有 %s()" % fn)
	# 算出来的矩形：塞得进那一格、不超过上限、居中
	var cell := Rect2(100, 200, 40, 30)
	var b: Rect2 = MAP.btn_rect(cell)
	if not cell.grow(0.6).encloses(b):
		_fail("按钮跑到格子外面去了：%s ⊄ %s" % [b, cell])
	if b.size.x > MAP.BTN_MAX.x + 0.01 or b.size.y > MAP.BTN_MAX.y + 0.01:
		_fail("按钮比上限还大：%s" % b)
	if (b.get_center() - cell.get_center()).length() > 1.0:
		_fail("按钮没摆在格子正中：%s vs %s" % [b.get_center(), cell.get_center()])
	var big: Rect2 = MAP.btn_rect(Rect2(0, 0, 400, 400))
	if not big.size.is_equal_approx(MAP.BTN_MAX):
		_fail("格子很大时按钮应该正好是上限：%s" % big.size)
	print("[lay] 机位按钮查完")


# ------------------------------------------------- 8. 监控上下翻动的触发条件
func _check_flip() -> void:
	# 默认必须 = 原来写死的那套：点条子翻 + 空格 / C 也能翻。改了的话所有老作品的手感都变
	var C: Dictionary = MODEL.defaults()["camera"]
	if String(C.get("flip_by", "")) != "click":
		_fail("监控默认不是点着翻：%s" % C.get("flip_by"))
	if C.get("flip_key") != true:
		_fail("键盘翻监控默认应该是开着的：%s" % C.get("flip_key"))
	# 老项目补得上、已经改成 hover 的不许被覆盖
	var p := MODEL.new_project("flip")
	(p["camera"] as Dictionary).erase("flip_by")
	(p["camera"] as Dictionary).erase("flip_key")
	MODEL.ensure(p)
	if String(p["camera"]["flip_by"]) != "click" or p["camera"]["flip_key"] != true:
		_fail("老项目 ensure 之后没补上 flip_by / flip_key：%s" % p["camera"])
	p["camera"]["flip_by"] = "hover"
	p["camera"]["flip_key"] = false
	MODEL.ensure(p)
	if String(p["camera"]["flip_by"]) != "hover" or p["camera"]["flip_key"] != false:
		_fail("ensure 把设好的翻监控方式覆盖了：%s" % p["camera"])
	# engine.js 认得出每一种。**这条是给"以后往 FLIP_BYS 里加一种"用的** ——
	# 只在 GDScript 这边加，导出的游戏会把它当 click，编辑器里选了却没反应
	var js := FileAccess.get_file_as_string("res://engine_web/engine.js")
	var re := RegEx.new()
	re.compile("var\\s+flipBy\\s*=[^;]*;")
	var m := re.search(js)
	if m == null:
		_fail("engine.js 里找不到 flipBy 那一行")
	else:
		var line := m.get_string(0)
		for mode in MODEL.FLIP_BYS:
			# click 是兜底，写在 : 后面；另外两种要出现在判断里
			if not line.contains("'%s'" % mode):
				_fail("engine.js 不认得「%s」这种翻法：%s" % [mode, line])
	for need in ["CAM.flip_by", "CAM.flip_key", "stripArm", "if (flipKey) toggleCam()"]:
		if not js.contains(need):
			_fail("engine.js 里没有 %s" % need)
	# 每一种都要有中英文字（下拉里空一格看不出是什么）
	var csv := FileAccess.get_file_as_string("res://i18n/ui.csv")
	for mode in MODEL.FLIP_BYS:
		var key := String(MODEL.FX_KEY.get(mode, ""))
		if key.is_empty():
			_fail("FX_KEY 里没有「%s」的字" % mode)
		elif not csv.contains("\n" + key + ","):
			_fail("ui.csv 里没有 %s" % key)
	for key in ["FE_S_FLIP_BY", "FE_S_FLIP_BY_HELP", "FE_S_FLIP_KEY", "FE_S_FLIP_KEY_HELP"]:
		if not csv.contains("\n" + key + ","):
			_fail("ui.csv 里没有 %s" % key)
	print("[lay] 监控怎么翻查完")


# --------------------------------------- 10. 点击 / 交互音效 + 背景音乐
## 用户令 2026-09-12「fnaf引擎可以自定义点击或者交互效果音效 以及背景音乐」。
##
## 防的三件**不报错**的事：
##   · 新槽只加在 GDScript 这边、engine.js 不认 —— 编辑器里设了，导出的游戏里没声音；
##   · 新键不算资源 —— 导出不带那个文件（游戏里静音），「清理没人用的」还会把它删掉；
##   · 老作品 `audio.menu_music` 那个槽拿掉以后没搬家 —— 主菜单音乐凭空没了。
func _check_sounds() -> void:
	var D := MODEL.defaults()
	for k in ["click", "hover", "door", "door_open", "cam_switch"]:
		if not MODEL.AUDIO_SLOTS.has(k) or not (D["audio"] as Dictionary).has(k):
			_fail("全局音效没有「%s」这个槽" % k)
	if MODEL.AUDIO_SLOTS.has("menu_music") or (D["audio"] as Dictionary).has("menu_music"):
		_fail("audio.menu_music 应该拿掉了（主菜单音乐只剩 menu.music 一个槽）")
	if MODEL.BGM_SLOTS.size() != 12 or not (D.get("bgm") is Dictionary) or (D["bgm"] as Dictionary).size() != 12:
		_fail("背景音乐应该 12 个槽：%s" % [D.get("bgm")])
	for i in 5:
		if not MODEL.BGM_SLOTS.has("night_%d" % (i + 1)):
			_fail("背景音乐没有第 %d 夜" % (i + 1))
	for b in MODEL.MENU_BTNS:
		var bd: Dictionary = D["menu"]["buttons"][b]
		if not (bd.has("sound") and bd.has("sound_hover")):
			_fail("主菜单「%s」键没有自己的点击音 / 悬停音槽" % b)
	for side in MODEL.SIDES:
		var db: Dictionary = D["office"]["doors"][side]["button"]
		if not (db.has("sound") and db.has("sound_open")):
			_fail("%s 门按钮没有关门音 / 开门音槽" % side)
	if not MODEL.new_map_button().has("sound"):
		_fail("地图按钮没有切换音槽")

	# ---- 老作品：补得上、不覆盖、menu_music 搬家
	var p := MODEL.new_project("snd")
	p.erase("bgm")
	(p["audio"] as Dictionary).erase("hover")
	(p["menu"]["buttons"]["start"] as Dictionary).erase("sound")
	(p["office"]["doors"]["L"]["button"] as Dictionary).erase("sound_open")
	p["audio"]["menu_music"] = "a_old_menu"
	p["menu"]["music"] = null
	MODEL.ensure(p)
	if not (p.get("bgm") is Dictionary) or (p["bgm"] as Dictionary).size() != 12:
		_fail("老作品 ensure 之后没补上 bgm")
	if not (p["audio"] as Dictionary).has("hover"):
		_fail("老作品 ensure 之后没补上 audio.hover")
	if not (p["menu"]["buttons"]["start"] as Dictionary).has("sound"):
		_fail("老作品 ensure 之后开始键没补上 sound")
	if not (p["office"]["doors"]["L"]["button"] as Dictionary).has("sound_open"):
		_fail("老作品 ensure 之后左门按钮没补上 sound_open")
	if String(p["menu"]["music"]) != "a_old_menu" or (p["audio"] as Dictionary).has("menu_music"):
		_fail("audio.menu_music 没搬进 menu.music：menu.music=%s audio=%s" % [p["menu"]["music"], p["audio"].keys()])
	# 两边都有值：**audio 那个赢**（原来游戏里响的就是它）
	var p2 := MODEL.new_project("snd2")
	p2["audio"]["menu_music"] = "a_won"
	p2["menu"]["music"] = "a_lost"
	MODEL.ensure(p2)
	if String(p2["menu"]["music"]) != "a_won":
		_fail("两个主菜单音乐槽都有值时，应该留原来运行时响的那个（audio.menu_music）：%s" % p2["menu"]["music"])
	# 已经设好的不许被 ensure 覆盖
	p["bgm"]["night_3"] = "a_n3"
	p["menu"]["buttons"]["quit"]["sound_hover"] = "a_qh"
	p["rooms"]["rX"] = MODEL.new_room_data("x", Vector2.ZERO)
	p["rooms"]["rX"]["map_button"]["sound"] = "a_sw"
	p["office"]["doors"]["R"]["button"]["sound"] = "a_shut"
	MODEL.ensure(p)
	if String(p["bgm"]["night_3"]) != "a_n3" or String(p["menu"]["buttons"]["quit"]["sound_hover"]) != "a_qh" 			or String(p["rooms"]["rX"]["map_button"]["sound"]) != "a_sw" 			or String(p["office"]["doors"]["R"]["button"]["sound"]) != "a_shut":
		_fail("ensure 把设好的声音覆盖了")

	# ---- 算资源 + 说得出用在哪
	var refs := MODEL.referenced_assets(p)
	for aid in ["a_old_menu", "a_n3", "a_qh", "a_sw", "a_shut"]:
		if not refs.has(aid):
			_fail("%s 没算进引用的资源（导出不带、清理会删）" % aid)
	var want_path := {"a_n3": ["bgm", "night_3"], "a_qh": ["menu", "buttons", "quit", "sound_hover"],
		"a_sw": ["rooms", "rX", "map_button", "sound"]}
	for aid in want_path.keys():
		var uses: Array = MODEL.asset_uses(p, aid)
		if uses.size() != 1 or uses[0] != want_path[aid]:
			_fail("%s 用在哪说错了：%s（应该 %s）" % [aid, uses, want_path[aid]])

	# ---- engine.js 认得：每个槽 / 键都真的被读
	var js := FileAccess.get_file_as_string("res://engine_web/engine.js")
	for need in ["function setMusic", "function hoverSfx", "sound_hover", "sound_open", "MB.sound", "DB.sound",
			"'door_open'", "A.hover", "bgm('intro')", "bgm('six_am')", "bgm('game_over')", "bgm('ending')",
			"bgm('custom_menu')", "bgm('extras')", "'night_' + n", "'custom'", "menuMusic()"]:
		if not js.contains(need):
			_fail("engine.js 里没有 %s" % need)
	# 背景音乐的每个槽名都得出现在 engine.js 里（night_1..5 是拼出来的，单独算）
	for slot in MODEL.BGM_SLOTS:
		if slot.begins_with("night_"):
			continue
		if not js.contains("'%s'" % slot):
			_fail("engine.js 不认得背景音乐槽「%s」" % slot)
	# ---- 每个槽都有中英文字
	var csv := FileAccess.get_file_as_string("res://i18n/ui.csv")
	var keys: Array[String] = ["FE_S_MUSIC", "FE_S_MUSIC_NOTE", "FE_BGM_NIGHT_N", "FE_P_SOUND", "FE_P_SOUND_NOTE",
		"FE_P_SND_CLICK", "FE_P_SND_HOVER", "FE_P_SND_SHUT", "FE_P_SND_OPEN", "FE_P_SND_SWITCH", "FE_MENU_MUSIC"]
	for slot in MODEL.AUDIO_SLOTS:
		keys.append("FE_AUDIO_" + slot.to_upper())
	for slot in MODEL.BGM_SLOTS:
		if not slot.begins_with("night_"):
			keys.append("FE_BGM_" + slot.to_upper())
	for key in keys:
		if not csv.contains("
" + key + ","):
			_fail("ui.csv 里没有 %s" % key)
	print("[lay] 声音 / 背景音乐查完")


# --------------------------------------- 9. 时间 / 电量：画字还是画图 + 字体
func _check_hud_style() -> void:
	var D := MODEL.defaults()
	var HS: Dictionary = D["hud_style"]
	for k in ["clock", "power", "usage", "usage_icon"]:
		if not (HS.get(k) is Dictionary):
			_fail("hud_style 里没有 %s" % k)
			continue
		var st: Dictionary = HS[k]
		# **默认必须还是画字**：老作品补上这一段之后长相不能变
		if String(st.get("mode", "")) != "text":
			_fail("%s 默认不是画字：%s" % [k, st.get("mode")])
		if st.get("font") != null:
			_fail("%s 默认不该带字体" % k)
	# 图槽数：时间跟着「一晚几小时」走，耗电格子固定 USAGE_MAX
	var p := MODEL.new_project("hud")
	var ck: Dictionary = p["hud_style"]["clock"]
	if (ck["pics"] as Array).size() != MODEL.hours_of(p) + 1:
		_fail("整点图槽 %d 个，应该 %d 个" % [(ck["pics"] as Array).size(), MODEL.hours_of(p) + 1])
	if (p["hud_style"]["usage_icon"]["pics"] as Array).size() != MODEL.USAGE_MAX:
		_fail("耗电格子的图槽数不对")
	# 改成 9 小时 -> 槽和「几点写什么字」都要跟着长出来
	p["night"]["hours"] = 9
	MODEL.pad_hud(p)
	if (ck["pics"] as Array).size() != 10 or (p["night"]["hour_labels"] as Array).size() != 10:
		_fail("改成 9 小时之后槽 %d 个、字 %d 条（都该是 10）" % [(ck["pics"] as Array).size(),
				(p["night"]["hour_labels"] as Array).size()])
	# 老项目：整段缺了要补上，已经设好的不许被覆盖
	p["hud_style"]["clock"]["mode"] = "image"
	var old_p := MODEL.new_project("hud_old")
	old_p.erase("hud_style")
	MODEL.ensure(old_p)
	if not (old_p["hud_style"] is Dictionary) or String(old_p["hud_style"]["clock"]["mode"]) != "text":
		_fail("老项目 ensure 之后没补上 hud_style")
	MODEL.ensure(p)
	if String(p["hud_style"]["clock"]["mode"]) != "image":
		_fail("ensure 把设好的「画图」覆盖回「画字」了")
	# 图和字体都要算进被引用的资源（不然导出不带、清理还会删）
	(ck["pics"][0] as Dictionary)["icon"] = "a900"
	ck["font"] = "a901"
	p["hud_style"]["power"]["icon"] = "a902"
	(p["hud_style"]["usage_icon"]["pics"][2] as Dictionary)["icon"] = "a903"
	var refs := MODEL.referenced_assets(p)
	for aid in ["a900", "a901", "a902", "a903"]:
		if not refs.has(aid):
			_fail("%s 没算进被引用的资源" % aid)
		if MODEL.asset_uses(p, aid).is_empty():
			_fail("asset_uses 认不出 %s（文档树会说它没人用）" % aid)
	# 字体是一种资源
	for ext in ["ttf", "otf", "woff", "woff2"]:
		if STORE.kind_of("x." + ext) != "font":
			_fail("kind_of 不认 .%s" % ext)
	# engine.js 那边认得
	var js := FileAccess.get_file_as_string("res://engine_web/engine.js")
	for need in ["G.hud_style", "function hudSt", "function stPic", "function stIcon",
			"function withFont", "function imgH", "a.kind === 'font'", "new FontFace"]:
		if not js.contains(need):
			_fail("engine.js 里没有 %s" % need)
	# 耗电格子几档：两处的数必须一样（engine.js 的 usage() 上限）
	var re := RegEx.new()
	re.compile("Math\\.min\\(([0-9]+), u\\)")
	var m := re.search(js)
	if m == null:
		_fail("engine.js 里找不到 usage() 的上限")
	elif int(m.get_string(1)) != MODEL.USAGE_MAX:
		_fail("耗电档数两处不一样：MODEL %d / engine.js %s" % [MODEL.USAGE_MAX, m.get_string(1)])
	# 摆放台那边也得照着画（不然「看到的 != 做出来的」）
	var stage := FileAccess.get_file_as_string("res://code/engine/eng_stage.gd")
	for need in ["_st_pic", "_st_icon", "_st_font", "font_over"]:
		if not stage.contains(need):
			_fail("eng_stage.gd 里没有 %s" % need)
	print("[lay] 时间 / 电量怎么显示查完")
