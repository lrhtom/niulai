extends Node
## 举着手机时屋里证据按钮还在不在的回归探针（headless）。
##
##     Godot --headless --path <项目> art/script/promo/_probe_pickup_phone.tscn
##
## 用户 2026-09-10 报：「2/5/6 楼是不是证据在手机举起的时候会消失」。
## 第一版 `pickups.gd` 把「手机举着」跟「走路过场」一样当成「现在别碰」，整颗藏掉。
## 现在的规矩：**手机盖到哪儿、按钮就缺到哪儿**，没盖到的那一截看得见也点得着。
##
## 四间屋各走一遍（2F 经理办公室 / 5F 影厅笔记本 / 6F 首席研究员 / 6F 创始人）：
##
##   1. 手机收着：按钮在
##   2. 举起手机、按钮在屏幕正中：还在、不透明、收点击
##   3. 把按钮挪到机身右边沿上（一半压在机身底下）：
##        点左半截（机身上）-> 没拿到；点右半截 -> 拿到了
##      —— 2F 靠 `_clip` 切，5F/6F 靠手机那层（2）本来就在上面，两条路一起验
##   4. 2F 顺带：走路过场里仍然藏
##
## 鼠标是合成的（`Input.parse_input_event`，坐标先过 root 的 final transform，
## 同 check_f4.gd）。**不碰 5F 看电影那颗**（会真的开浏览器）。9 号位，跑完删掉。

const SCRATCH := 9
const CASES := [
	{"scene": "res://floor_scene/floor2.tscn", "entry": 4, "room": "", "flag": "evid_tax"},
	{"scene": "res://floor_scene/f5/floor5.tscn", "entry": -1, "room": "cine", "flag": "evid_bribe"},
	{"scene": "res://floor_scene/f6/floor6.tscn", "entry": -1, "room": "chief", "flag": "evid_log"},
	{"scene": "res://floor_scene/f6/floor6.tscn", "entry": -1, "room": "founder", "flag": "evid_will"},
]

var _ok := 0
var _bad := 0
var _mouse := Vector2.ZERO


func _ready() -> void:
	if name != "runner":
		var r := Node.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(120.0).timeout.connect(func() -> void:
			print("[pkphone] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _exit_tree() -> void:
	if name == "runner":
		var p := PlayersData.slot_path(SCRATCH)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-46s %s" % [what, extra])
	else:
		_bad += 1
		print("  错!  %-46s %s" % [what, extra])


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _mouse_to(p: Vector2) -> void:
	_mouse = p
	var w: Vector2 = get_tree().root.get_final_transform() * p
	var e := InputEventMouseMotion.new()
	e.position = w
	e.global_position = w
	Input.parse_input_event(e)


func _click(p: Vector2) -> void:
	_mouse_to(p)
	await _frames(2)
	var hov := get_viewport().gui_get_hovered_control()
	print("  ..   点 %s  压在 %s" % [p, hov.get_path() if hov != null else "（没有控件）"])
	var w: Vector2 = get_tree().root.get_final_transform() * p
	for down: bool in [true, false]:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = down
		b.position = w
		b.global_position = w
		Input.parse_input_event(b)
		await _frames(2)


func _cam_of(f: Node) -> Camera2D:
	for c in f.get_children():
		if c is Camera2D:
			return c
	return null


## 转相机，让按钮的中心落在屏幕 x = `tx` 上。几轮逼近（相机有限位，一次不一定到）。
func _aim(cam: Camera2D, b: Control, tx: float) -> void:
	for _i in 6:
		var d := b.get_global_rect().get_center().x - tx
		if absf(d) < 2.0:
			return
		cam.position.x += d / cam.zoom.x
		var feel: Object = cam.get("_feel")
		if feel != null:
			feel.call("stop")
		cam.force_update_scroll()
		await _frames(2)


func _space(phone: Node) -> void:
	var k := InputEventKey.new()
	k.keycode = KEY_SPACE
	k.pressed = true
	phone.call("_unhandled_key_input", k)


func _case(c: Dictionary) -> void:
	var flag := String(c["flag"])
	print("\n[pkphone] >>> %s  %s  (%s)" % [String(c["scene"]).get_file(),
			c["room"] if String(c["room"]) != "" else "room %d" % int(c["entry"]), flag])
	PlayersData.slot = SCRATCH
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	PlayersData.data["night"] = 6
	PlayersData.data["rank"] = PlayersData.Rank.MANAGER
	PlayersData.save_data()
	if int(c["entry"]) >= 0:
		Global.f2_entry = int(c["entry"])
	get_tree().change_scene_to_file(String(c["scene"]))
	await get_tree().create_timer(1.3).timeout
	var f := get_tree().current_scene
	if String(c["room"]) != "":
		f.call("enter", String(c["room"]))
	var vr := get_viewport().get_visible_rect()
	_mouse_to(vr.get_center())            # 鼠标停在正中，别让相机靠边转
	await _frames(3)
	var pk := f.find_child("pickups", true, false)
	var b := pk.find_child("pk_" + flag, true, false) as Control if pk else null
	var cam := _cam_of(f)
	var phone := pk.get("_phone") as Sprite2D if pk else null
	var clip := pk.get("_clip") as Control if pk else null
	if b == null or cam == null or phone == null or clip == null:
		_check("找得到 按钮/相机/手机/切框", false, "%s %s %s %s" % [b, cam, phone, clip])
		return

	await _aim(cam, b, vr.get_center().x)
	_check("手机收着：按钮在", b.is_visible_in_tree() and b.modulate.a > 0.99)

	# ---- 举起手机
	_space(phone)
	await get_tree().create_timer(0.7).timeout
	_check("手机举到位了", int(phone.get("state")) == 2 and phone.visible)
	await _aim(cam, b, vr.get_center().x)
	_check("举着手机：按钮还在", b.is_visible_in_tree(), str(b.visible))
	_check("举着手机：不透明", b.modulate.a > 0.99, str(b.modulate.a))
	_check("举着手机：收点击", b.mouse_filter == Control.MOUSE_FILTER_STOP)
	var pxf := phone.get_global_transform_with_canvas()
	var pr: Rect2 = pxf * phone.get_rect()
	# 看得见的机身边 = 贴图框右边沿 - 透明边（headless 读不到图时 pad = 0）
	var edge := pr.end.x - float(pk.get("_phone_pad")) * absf(pxf.get_scale().x)
	var on_top := bool(pk.get("_phone_on_top"))
	if on_top:
		_check("手机那层在上面 -> 不切（框左边沿 0）", is_equal_approx(clip.position.x, 0.0),
				"%.1f" % clip.position.x)
	else:
		_check("手机那层在下面 -> 框左边沿对齐机身右边沿", absf(clip.position.x - edge) < 1.0,
				"框 %.1f  机身 %.1f" % [clip.position.x, edge])
	_check("按钮在正中时整颗都在框里", clip.get_global_rect().encloses(b.get_global_rect()),
			"框 %s  按钮 %s" % [clip.get_global_rect(), b.get_global_rect()])

	# ---- 按钮一半压在机身底下
	await _aim(cam, b, edge)
	# **点之前把相机钉住**：2026-09-14 画面改 16:9 之后这颗按钮落在屏幕下沿那条「往下看」的带子里，
	# 鼠标一挪过去相机就往下转、按钮当场往上跑 70 px，按下去的时候已经不在鼠标底下了
	# （真玩的时候就是人往下看了一眼，没毛病；探针要的是「点得着」这件事本身）
	cam.set_process(false)
	var r := b.get_global_rect()
	var y := r.get_center().y
	if r.position.x < edge and r.end.x > edge:
		print("  ..   按钮压在机身右边沿上  按钮 %.0f..%.0f  机身边 %.0f" % [r.position.x, r.end.x, edge])
		await _click(Vector2(r.position.x + minf(r.size.x * 0.25, (edge - r.position.x) * 0.5), y))
		_check("点机身上那半截：没拿到", not bool(PlayersData.get_v(flag, false)))
		r = b.get_global_rect()
		await _click(Vector2(r.end.x - minf(r.size.x * 0.25, (r.end.x - edge) * 0.5), y))
		_check("点露在外面那半截：拿到了", bool(PlayersData.get_v(flag, false)))
	else:
		# 5F 影厅那台笔记本在全景 107 度，相机最多转 99 度 —— 它**永远到不了**机身边上
		# （转到头也在屏幕正中偏右），这间屋测不了半压，改成举着手机点正中。
		print("  --   相机限位，按钮转不到机身边上（%.0f..%.0f，机身边 %.0f），改点正中"
				% [r.position.x, r.end.x, edge])
		await _click(r.get_center())
		_check("举着手机点正中：拿到了", bool(PlayersData.get_v(flag, false)))
	cam.set_process(true)

	# ---- 2F 顺带：走路过场里仍然藏（5F/6F 的 is_walking 走同一段）
	if not on_top:
		pk.set("_room", "")                   # 让它重新 _refresh，按钮再长出来要 flag=false
		PlayersData.set_v(flag, false)
		await _frames(2)
		f.set("_busy", true)
		await _frames(2)
		_check("走路过场里：藏（透明 + 不收点击）",
				b.modulate.a < 0.01 and b.mouse_filter == Control.MOUSE_FILTER_IGNORE,
				"a=%.2f" % b.modulate.a)
		f.set("_busy", false)

	_space(phone)
	await get_tree().create_timer(0.5).timeout
	_check("收起手机：框复位", is_equal_approx(clip.position.x, 0.0), "%.1f" % clip.position.x)


func _run() -> void:
	print("[pkphone] 举着手机时屋里的证据按钮（2F / 5F / 6F）")
	print("[pkphone] 可见区 %s" % get_viewport().get_visible_rect())
	for c: Dictionary in CASES:
		await _case(c)
	print("\n[pkphone] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)
