extends Node

## 探针：B2 黑屏那段放完 -> 2 秒 -> agent 牛来 boss 战；boss 战开场一下白 + 雷、白再淡掉
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_boss_open.tscn --headless
##     python art/script/run_isolated.py res://art/script/promo/_probe_boss_open.tscn     （带窗口 = 顺便截图）
##
## 用户令 2026-09-11：「b2里面b2_void.tscn播放完后2秒后跳到agent_boss 并且agent_boss开场是
## 突然白一下伴随雷声 然后白色去掉淡出」
##
## **走真的换场景**：runner 挂在 root 底下，先 change_scene 到 b2_void.tscn（它就是
## current_scene，跟玩家从 B2 点进去一样），之后只看不碰 —— 它自己放完、自己换到 agent_boss。
## 查：
##
##   · 碎裂声放完（进黑）到换场景 = HOLD = 2 秒（差不过 3 帧）；换到的是 agent_boss.tscn
##   · boss 战第一帧：open_flash 那层在、层号压过数码屏蔽（30）又低于输了那一下（90）、
##     满白、整屏大、吃鼠标；老的「从黑里淡出来」那层（scene_fade_in）没了
##   · 雷：复音播放器里那一条在放，流是 thunder.wav、7 秒
##   · 白在 OPEN_HOLD 里不动，之后一路只降不升，淡到一半剩一成多（CUBIC 先快后慢），
##     OPEN_HOLD + OPEN_FADE 之后那层收掉了
##   · 带窗口时：黑屏最后一帧是黑的、boss 第一帧是白的、淡完不是白的；鼠标还回来了
##     （headless 下 mouse_mode 恒为 VISIBLE，查了也白查，所以只在窗口模式查）
##
## 只在单独的 user 目录里跑（这两屏都不写盘，但 PlayersData 会载入存档目录）。
## 超时按真实时间盯：`--fixed-fps` 下 create_timer 走的是游戏时间。

const GUARD := "niulai_probe"
const VOID_SCENE := "res://floor_scene/b2_void.tscn"
const BOSS_SCENE := "res://floor_scene/boss/agent_boss.tscn"
const ST_BLACK := 4                    ## agent_void.St.BLACK
const TIMEOUT_MS := 180000
const FRAME := 1.0 / 60.0

var _ok := 0
var _bad := 0
var _t0 := 0
var _gt := 0.0                         ## 游戏时间（逐帧累加 delta）
var _windowed := false
var _out := "user://boss_open"


func _ready() -> void:
	if name != "runner":
		var dir := OS.get_user_data_dir().replace("\\", "/")
		if not dir.contains("/" + GUARD + "/"):
			printerr("[open] 拒绝跑：user 目录是 %s，不在 %s 里面。走 art/script/run_isolated.py" % [dir, GUARD])
			get_tree().quit(2)
			return
		var r := Node.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		return
	_t0 = Time.get_ticks_msec()
	_windowed = DisplayServer.get_name() != "headless"
	if _windowed:
		DirAccess.make_dir_recursive_absolute(_out)
	_run()


func _process(delta: float) -> void:
	if name != "runner":
		return
	_gt += delta
	if Time.get_ticks_msec() - _t0 > TIMEOUT_MS:
		print("[open] TIMEOUT")
		get_tree().quit(3)


func _check(label: String, cond: bool) -> void:
	if cond:
		_ok += 1
		print("[open] 对    ", label)
	else:
		_bad += 1
		print("[open] 错!   ", label)


func _run() -> void:
	get_tree().change_scene_to_file(VOID_SCENE)
	var v: Node = null
	for i in 30:
		await get_tree().process_frame
		v = get_tree().current_scene
		if v != null and v.scene_file_path == VOID_SCENE:
			break
	_check("进了 B2 黑屏那段", v != null and v.scene_file_path == VOID_SCENE)
	if v == null or v.scene_file_path != VOID_SCENE:
		_finish()
		return
	_check("黑屏那段的出口是 agent_boss（%s）" % v.get("NEXT_SCENE"), String(v.get("NEXT_SCENE")) == BOSS_SCENE)
	var hold := float(v.get("HOLD"))
	_check("放完到换场景等 %.2f 秒（用户令 2 秒）" % hold, is_equal_approx(hold, 2.0))

	# ---- 等它自己放完、进黑
	var t_black := -1.0
	var boss: Node = null
	var last_void_img: Image = null
	while true:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		if cur != null and cur.scene_file_path == BOSS_SCENE:
			boss = cur
			break
		if cur == v and is_instance_valid(v) and t_black < 0.0 and int((v.call("state") as Dictionary)["st"]) == ST_BLACK:
			t_black = _gt
		if _windowed and t_black >= 0.0 and _gt - t_black > hold - 0.2:
			last_void_img = get_viewport().get_texture().get_image()
	var t_boss := _gt
	_check("碎裂声放完进了黑", t_black >= 0.0)
	var gap := t_boss - t_black
	_check("进黑到换成 boss 战 %.3f 秒（应 %.2f，差不过 3 帧）" % [gap, hold], absf(gap - hold) <= 3.0 * FRAME + 0.001)
	_check("换到的是 agent_boss.tscn（%s）" % boss.scene_file_path, boss.scene_file_path == BOSS_SCENE)

	# ---- boss 战第一帧
	var lay := boss.get_node_or_null("open_flash") as CanvasLayer
	_check("开场那层 open_flash 在", lay != null)
	_check("老的「从黑里淡出来」那层没了", boss.get_node_or_null("scene_fade_in") == null)
	var white: ColorRect = lay.get_node_or_null("white") as ColorRect if lay != null else null
	if lay != null and white != null:
		var shield_l := (boss.get_node("shield_layer") as CanvasLayer).layer
		_check("层号 %d：压过数码屏蔽（%d），低于输了那一下（90）" % [lay.layer, shield_l],
				lay.layer > shield_l and lay.layer < 90)
		_check("第一帧满白（a=%.3f，色 %s）" % [white.color.a, white.color],
				white.color.a > 0.99 and white.color.r > 0.95 and white.color.g > 0.95 and white.color.b > 0.95)
		var vp := boss.get_viewport().get_visible_rect().size
		_check("整屏大（%s vs 视口 %s）" % [white.size, vp],
				white.position == Vector2.ZERO and white.size.distance_to(vp) < 1.0)
		_check("白着的时候吃鼠标", white.mouse_filter == Control.MOUSE_FILTER_STOP)

	var id := int(boss.get("open_voice"))
	var voices := boss.get("_voices") as AudioStreamPlaybackPolyphonic
	_check("雷放出去了（复音编号 %d）" % id, id >= 0 and voices != null)
	if id >= 0 and voices != null:
		_check("雷正在响", voices.is_stream_playing(id))
	var st: AudioStream = boss.get("S_THUNDER")
	_check("流是 thunder.wav（%s，%.2f 秒）" % [st.resource_path.get_file(), st.get_length()],
			st.resource_path.get_file() == "thunder.wav" and absf(st.get_length() - 7.0) < 0.05)
	if _windowed:
		_check("从黑屏出来鼠标还回来了（mouse_mode %d）" % Input.mouse_mode,
				Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)

	var first_img: Image = null
	if _windowed:
		await RenderingServer.frame_post_draw
		first_img = get_viewport().get_texture().get_image()

	# ---- 白怎么退
	var o_hold := float(boss.get("OPEN_HOLD"))
	var o_fade := float(boss.get("OPEN_FADE"))
	var prev := 1.0
	var rose := false
	var held := true
	var half_a := -1.0
	var mid_img: Image = null
	var t_open := t_boss
	while white != null and is_instance_valid(white) and _gt - t_open < o_hold + o_fade + 0.5:
		await get_tree().process_frame
		if not is_instance_valid(white):
			break
		var a := white.color.a
		var k := _gt - t_open
		if k < o_hold - 2.0 * FRAME and a < 0.99:
			held = false
		if a > prev + 0.0001:
			rose = true
		prev = a
		if half_a < 0.0 and k >= o_hold + o_fade * 0.5:
			half_a = a
			if _windowed:
				await RenderingServer.frame_post_draw
				mid_img = get_viewport().get_texture().get_image()
	_check("满白停满 OPEN_HOLD（%.2f 秒）才开始退" % o_hold, held)
	_check("退的过程中一路只降不升", not rose)
	_check("淡到一半剩 %.3f（CUBIC 先快后慢，应在 0.07~0.2）" % half_a, half_a > 0.07 and half_a < 0.2)
	for i in 6:
		await get_tree().process_frame
	_check("淡完那层收掉了（%.2f 秒后）" % (_gt - t_open), boss.get_node_or_null("open_flash") == null)

	if _windowed:
		await RenderingServer.frame_post_draw
		var end_img := get_viewport().get_texture().get_image()
		var m_void := _mean(last_void_img)
		var m_first := _mean(first_img)
		var m_mid := _mean(mid_img)
		var m_end := _mean(end_img)
		print("[open] 亮度：黑屏最后 %.3f  boss 第一帧 %.3f  淡到一半 %.3f  淡完 %.3f" % [m_void, m_first, m_mid, m_end])
		_check("黑屏最后一帧是黑的（%.3f）" % m_void, m_void >= 0.0 and m_void < 0.02)
		_check("boss 第一帧是白的（%.3f）" % m_first, m_first > 0.95)
		_check("淡到一半比满白暗、比淡完亮", m_mid < m_first and m_mid > m_end)
		_check("淡完不是白的（%.3f）" % m_end, m_end < 0.6)
		for pair: Array in [["0_void_black", last_void_img], ["1_boss_white", first_img],
				["2_fading", mid_img], ["3_after", end_img]]:
			if pair[1] != null:
				(pair[1] as Image).save_png("%s/%s.png" % [_out, pair[0]])
		print("[open] 截图 ", ProjectSettings.globalize_path(_out))
	_finish()


## 整张图的平均亮度（0..1）。缩到 64 宽再算，不用逐像素扫 2560x1600
func _mean(img: Image) -> float:
	if img == null:
		return -1.0
	var s := img.duplicate() as Image
	s.resize(64, maxi(1, int(64.0 * s.get_height() / s.get_width())), Image.INTERPOLATE_BILINEAR)
	var tot := 0.0
	for y in s.get_height():
		for x in s.get_width():
			var c := s.get_pixel(x, y)
			tot += (c.r + c.g + c.b) / 3.0
	return tot / float(s.get_width() * s.get_height())


func _finish() -> void:
	print("[open] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)
