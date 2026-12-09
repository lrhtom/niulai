extends Node2D

## 探针：**牛来 OS 那三条声音在对的时机响**
##
##     Godot --headless --path <项目> art/script/promo/_probe_os_sfx.tscn
##
## 用户令 2026-09-09（分几次给的）：「os 启动使用 os_start.mp3 离开使用 os_close.mp3
## app 打开关闭使用 app_open_close.mp3 其他不动」。
##
## ## 查的是「哪一条流被装上了」，不是「有没有出声」
##
## headless 下音频驱动是 Dummy，听不见也量不到波形。但**接线错没错**是能查的：
## 读 `os_desktop._sfx.stream` 看装的是哪一条、`playing` 是不是 true。
## 接错流、接错时机、忘了接 —— 这三种都逃不掉，而它们正是会犯的错。
##
## ## 关机音单独查，因为它不在这一屏上
##
## `os_close.mp3` 3.34 秒，而关机是「淡出 0.8 秒 -> 换场景」，挂在 OS 这一屏上
## 会被掐掉四分之三。所以它走 `Global.play_oneshot()`，播放器挂在 autoload 底下。
## 这里就去 **Global 的孩子**里找那个 `oneshot`，找不到就说明又挂回场景里了。
##
## ## 探针不能是 current_scene
##
## `_shutdown()` 最后一句是 `change_scene_to_file()`，会把当前场景释放掉，
## 之后所有 `await` 都不再恢复（memory/godot-verify-loop）。所以正事在挂到
## `get_tree().root` 底下的 `runner` 里做，OS 作为它的**子节点**实例化。
##
## **不碰 user://**：只读存档不写。

const OS_SCENE := "res://niulai_os.tscn"
const TIMEOUT := 120.0

var _ok := 0
var _bad := 0


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
			print("[ossfx] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _run() -> void:
	var os_node: Node = (load(OS_SCENE) as PackedScene).instantiate()
	add_child(os_node)
	for i in 12:
		await get_tree().process_frame

	# ---- 1. 开机
	_expect(os_node, "进 OS 那一下", "os_start.mp3", os_node.OS_START_DB)

	# ---- 2. 开一扇窗
	os_node.call("open_app", "shop")
	_expect(os_node, "开一个 app", "app_open_close.mp3", os_node.APP_DB)

	# ---- 3. 关掉它。**从窗口自己的 closed 信号走**，不直接调 _close_win ——
	# 玩家点的是窗口右上角那颗叉，测的就该是那条路。
	var win: Control = null
	for c in os_node.get_node("wins").get_children():
		if c is Control:
			win = c
	_check("找到了刚开的那扇窗", win != null)
	if win != null:
		# 先把流换掉，否则「关窗响的」和「开窗响的」是同一条，分不出来
		os_node._sfx.stream = null
		win.emit_signal("closed", win)
		_expect(os_node, "关掉那个 app", "app_open_close.mp3", os_node.APP_DB)

	# ---- 4. 买东西 / 收赏金那一声（用户令：「只买东西按钮使用 buy.mp3」
	# 「收赏金也使用这个」）。
	#
	# **查的是那条管道，不是那两颗按钮。** 真去点「买」和「领赏金」会**写存档**
	# （扣钱 / 加钱），那是玩家的真档，探针不碰（memory/probe-deleted-user-save）。
	# 新写的那段正是管道：app 自己不放声音，`sfx()` 转给桌面的 `play_sfx()` ——
	# 窗可能正在关，挂窗里会跟着一起没。两处触发点各只有一行，写在已经确认过的
	# 「买成功了」/「领到钱了」分支后面。
	#
	# **上一步把窗关掉了，这里要重开一扇。** 找 app 节点不按属性名找，
	# 而是在窗底下走一遍、挑有 `sfx()` 那个 —— 找的正好就是被测的东西。
	os_node.call("open_app", "shop")
	await get_tree().process_frame
	var app: Node = null
	for c in os_node.get_node("wins").get_children():
		for d in _walk(c):
			if d.has_method("sfx") and d.get("S_BUY") != null:
				app = d
	_check("窗里找得到带 sfx() 的 app 节点", app != null)
	if app != null:
		os_node._sfx.stream = null
		app.call("sfx", app.get("S_BUY"), app.get("BUY_DB"))
		_expect(os_node, "买/领赏金那一声", "buy.mp3", -13.0)

	# ---- 4b. 删信那一声（用户令：「删除邮件 delete mail 使用」）。
	# 同样只查管道 —— 真按「确定删」会**把玩家的信删掉**，探针不碰。
	# 常量挂在 app_mail 上（只有邮箱用它），所以要开邮箱那扇窗来拿。
	os_node.call("open_app", "mail")
	await get_tree().process_frame
	var mail: Node = null
	for c in os_node.get_node("wins").get_children():
		for d in _walk(c):
			# **按 `_on_claim` 认邮箱，不按 S_DEL 认** —— 2026-09-09 那一声
			# 搬进了基类 os_app（文件夹也要删东西），于是每个 app 身上
			# 都有 S_DEL，按它认会认到第一个 app 上去。
			if d.has_method("sfx") and d.has_method("_on_claim"):
				mail = d
	_check("找得到邮箱 app（身上有 _on_claim）", mail != null)
	if mail != null:
		os_node._sfx.stream = null
		mail.call("sfx", mail.get("S_DEL"), mail.get("DEL_DB"))
		_expect(os_node, "删信那一声", "delete mail.mp3", -5.0)

	# ---- 4c. 其余按钮的点击音（用户令：「os 其他没有音效的按钮使用
	# os_click.mp3（并且音量同步」「只点击使用这个音效」）。
	#
	# 不去挑一颗「恰好没有专用音」的真按钮 —— 那种按钮是哪颗会随版本变，
	# 测试跟着漂。直接**新建一颗普通按钮挂到桌面底下**，测的就是那套自动接线。
	var plain := Button.new()
	os_node.add_child(plain)
	await get_tree().process_frame
	_check("挂到桌面底下的普通按钮被自动接上了",
			plain.pressed.is_connected(os_node._click))
	os_node._sfx.stream = null
	plain.emit_signal("pressed")
	await get_tree().process_frame   # 点击音推到帧末了，等它冲刷
	_expect(os_node, "普通按钮点一下", "os_click.mp3", os_node.CLICK_DB)

	# **范围**：出了牛来 OS 一颗都不接。悬停音那次就是栽在范围上 ——
	# 我把「这一屏的按钮」做成了「全作的按钮」（memory/ui-hover-sound）。
	var outside := Button.new()
	add_child(outside)
	await get_tree().process_frame
	_check("OS 之外的按钮不接（范围没有溢出）",
			not outside.pressed.is_connected(os_node._click))

	# **专用音要赢，而且两种先后都要赢** —— 谁先连上 `pressed` 是不定的，
	# 光靠「后放的盖掉先放的」会时对时错。
	os_node._sfx.stream = null
	plain.emit_signal("pressed")                              # 先点击音（推到帧末）
	os_node.call("play_sfx", os_node.S_APP, os_node.APP_DB)   # 后专用音
	await get_tree().process_frame
	_expect(os_node, "点击音先、专用音后", "app_open_close.mp3", os_node.APP_DB)

	os_node._sfx.stream = null
	os_node.call("play_sfx", os_node.S_APP, os_node.APP_DB)   # 先专用音
	plain.emit_signal("pressed")                              # 后点击音，应让路
	await get_tree().process_frame
	_expect(os_node, "专用音先、点击音后", "app_open_close.mp3", os_node.APP_DB)
	# ---- 5. 关机。查的是 **Global 底下**那个一次性播放器
	var before := _oneshots()
	os_node.call("_shutdown")
	await get_tree().process_frame
	await get_tree().process_frame
	var found := ""
	var vol := 999.0
	for c in Global.get_children():
		if c is AudioStreamPlayer and String(c.name).begins_with("oneshot"):
			var st: AudioStream = (c as AudioStreamPlayer).stream
			if st != null:
				found = st.resource_path.get_file()
				vol = (c as AudioStreamPlayer).volume_db
	_check("离开 OS -> Global 底下多了一个一次性播放器（%d -> %d）"
			% [before, _oneshots()], _oneshots() == before + 1)
	_check("放的是 os_close.mp3（实际 %s）" % (found if found != "" else "没有"),
			found == "os_close.mp3")
	_check("关机音音量 %.1f dB（应 %.1f）" % [vol, os_node.OS_CLOSE_DB],
			is_equal_approx(vol, os_node.OS_CLOSE_DB))

	print("[ossfx] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)


## 把一棵子树摊平（找 app 节点用）。
func _walk(n: Node) -> Array[Node]:
	var out: Array[Node] = [n]
	for c in n.get_children():
		out.append_array(_walk(c))
	return out


func _oneshots() -> int:
	var n := 0
	for c in Global.get_children():
		if c is AudioStreamPlayer and String(c.name).begins_with("oneshot"):
			n += 1
	return n


## 查 OS 这一屏自己那个播放器：装的是哪条流、音量对不对、在不在放。
func _expect(os_node: Node, label: String, file: String, db: float) -> void:
	var p: AudioStreamPlayer = os_node._sfx
	if not is_instance_valid(p) or p.stream == null:
		_bad += 1
		print("[ossfx] 错!   %-20s 播放器上没有流" % label)
		return
	var got := p.stream.resource_path.get_file()
	_check("%-20s 放 %s  %+.1f dB  playing=%s"
			% [label, got, p.volume_db, p.playing],
			got == file and is_equal_approx(p.volume_db, db) and p.playing)


func _check(label: String, cond: bool) -> void:
	if cond:
		_ok += 1
		print("[ossfx] ok    %s" % label)
	else:
		_bad += 1
		print("[ossfx] 错!   %s" % label)
