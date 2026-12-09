extends Node2D

## 探针：**全项目界面文字的溢出体检**
##
##     Godot --path <项目> --resolution 1280x800 --position 0,0 \
##           res://art/script/promo/_probe_textfit.tscn -- [en|zh]
##
## 用户令 2026-09-08：「这个项目全部 2d 字体应该是自适应文本框大小」。
## 那条规矩的**执行**在 `I18n.apply_font()`（按框宽一档一档缩字号）；
## 这个探针负责**验收**：哪一处还在溢出，它会点名。
##
## ## 判据
##
## 对每个 `Label` / `Button` / `LineEdit`：拿它当前的字体和字号量出文字宽，
## 跟它自己的 `size.x`（减去 StyleBox 的左右内边距）比。
## 超出 `TOL` 像素就记一条。
##
## **只报"框有宽度"的控件**：`size.x <= 0` 的是还没排版 / 自动尺寸的，
## 它们本来就不受框约束（父容器会给它们让位），报了全是噪声。
## 同理跳过 `autowrap_mode != OFF` 的 Label —— 那种是靠换行解决的，
## 宽度上超出是正常的（它会往下长）。
##
## ## **必须带窗口跑**
##
## headless 下 `get_visible_rect()` 永远是 64x64（memory/godot-verify-loop），
## 所有按视口算的版面都会算错，报出来的溢出全是假的。
##
## ## 中英**两门都要跑**
##
## 英文用 term5x7、中文用 cjk.ttf，同一句话宽度差很多，而且**通常是英文更宽**
## （9 个汉字 vs 28 个字符）。只跑中文等于没测。

## 要体检哪几屏。**只列纯界面 / 菜单类**的：正片那几层的 HUD 是跟着
## 玩法实时变的，静态加载一下量不出真实状态，报出来意义不大。
const SCENES := [
	"res://gate.tscn",
	# `settings.tscn` 2026-09-12 删了（用户令「清除开发残留」）：设置早就改成
	# 主菜单左滑进来的那一层（`code/gate_settings.gd`），那个场景从 2026-09-08
	# 起就没有任何入口，只是还跟着导出包一起打包。它那一屏的文字现在由
	# `gate.tscn` 这一行覆盖到 —— 设置面板是 gate 的子层，不是独立场景。
	"res://help_pre.tscn",
	"res://shift_win.tscn",
	"res://shift_fail.tscn",
	"res://game_over.tscn",
	"res://custom_night.tscn",
	"res://home-behind_the_screen.tscn",
	"res://niulai_os.tscn",
	"res://promotion.tscn",
	"res://power_out.tscn",
	"res://shift_over.tscn",
	"res://fnaf_engine.tscn",
	# ---- 正片那几层。**静态加载量不到全部状态**（很多 HUD 是玩到某一步
	# 才出现的），但布局骨架、常驻的那几行字、门牌按钮都建出来了，
	# 溢出的大头就在这些地方。
	"res://main.tscn",
	"res://floor_scene/floor2.tscn",
	"res://floor_scene/fix_room.tscn",
	"res://floor_scene/f3/floor3.tscn",
	"res://floor_scene/f3/wolf_fix.tscn",
	"res://floor_scene/f4/floor4.tscn",
	"res://floor_scene/f5/floor5.tscn",
	"res://floor_scene/f5/dream_you_are_niulai_ma.tscn",
	"res://floor_scene/f6/floor6.tscn",
]

## 超出多少像素才算数。给 2 px 的余量：StyleBox 的内边距和字形的
## 右边承距（bearing）会带来一两个像素的误差，不留余量全是假阳性。
const TOL := 2.0

## 换行符。**单独拎出来当常量**，不在下面的表达式里写字面量。
##
## 这个文件被 shell heredoc 改过几轮，`"\n"` 里那个反斜杠每次都在传递途中
## 被吃掉，落到文件里成了一个**真的换行**夹在引号中间。GDScript 居然照样
## 解析通过（不报错），于是 `split()` / `replace()` 静悄悄地按"空串"工作 ——
## 体检报告一直把三行的提示当成一行量，报了个假阳性，还查了两轮。
##
## 教训跟 memory/godot-verify-loop 里那条一样：**长内容 / 带转义的内容
## 不要走 bash heredoc**，用编辑工具直接写。
const NL := "\n"

var _bad := 0
var _seen := 0


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(120.0).timeout.connect(func() -> void:
			print("[fit] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "en" or a == "zh":
			I18n.set_locale("en" if a == "en" else "zh_CN")
	print("[fit] locale = %s" % I18n.current_locale())
	# ---- 把玩家名换成**最长的那种**再体检（`-- long`）
	#
	# 界面文案是我们自己写的、长度可控；玩家名字不是 —— 16 个汉字是允许的
	# 上限（`PlayersData.NAME_MAX`），而名字会被拼进员工档案、邮件抬头、
	# 账号卡片。静态加载时那儿放的是当前存档里的短名字，**量不出风险**。
	#
	# **只改内存，一个字节都不写盘**：直接动 `PlayersData.data`，
	# 不碰 `set_player_name()` 也不碰 `save_data()`
	# （memory/probe-deleted-user-save：这是用户的真存档）。
	if OS.get_cmdline_user_args().has("long"):
		var n := "牛来夜班保安部主任副总" if I18n.is_cjk() else "MAXIMUMLENGTHNAME"
		PlayersData.data["name"] = n
		print("[fit] 玩家名临时换成 '%s'（只在内存里）" % n)
	for path: String in SCENES:
		await _check(path)
	print("[fit] === %d 屏 / %d 个控件 / %d 处溢出 ===" % [SCENES.size(), _seen, _bad])
	get_tree().quit(0 if _bad == 0 else 1)


func _check(path: String) -> void:
	if not ResourceLoader.exists(path):
		print("[fit] %s 不在，跳过" % path)
		return
	var ps := load(path) as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate()
	add_child(inst)
	# 给它几帧把版面排完（很多屏是在 _ready 之后才 _layout 的）
	for i in 8:
		await get_tree().process_frame
	var hits: Array[String] = []
	_walk(inst, inst, hits)
	if hits.is_empty():
		print("[fit] %-40s ok" % path.get_file())
	else:
		_bad += hits.size()
		print("[fit] %-40s %d 处溢出" % [path.get_file(), hits.size()])
		for h: String in hits:
			print("        " + h)
	inst.queue_free()
	await get_tree().process_frame


func _walk(n: Node, root: Node, hits: Array[String]) -> void:
	var c := n as Control
	if c != null and c.visible:
		var txt := ""
		var wrap := false
		if c is Label:
			txt = (c as Label).text
			wrap = (c as Label).autowrap_mode != TextServer.AUTOWRAP_OFF
		elif c is Button:
			txt = (c as Button).text
		if not txt.is_empty() and not wrap and c.size.x > 1.0:
			_seen += 1
			var f := c.get_theme_font("font")
			var px := c.get_theme_font_size("font_size")
			if f != null and px > 0:
				# **多行要逐行量**。`get_string_size()` 不认换行符，整串塞进去
				# 会当成一行 —— 一段三行的提示被算成三倍宽，报出来是假阳性
				# （floor3 那条 hint 就这么误报过一次）。
				var tw := 0.0
				for line: String in txt.split(NL):
					tw = maxf(tw, f.get_string_size(
							line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x)
				# 按钮的左右内边距要减掉，那部分本来就不给文字用
				var pad := 0.0
				if c is Button:
					var sb := c.get_theme_stylebox("normal")
					if sb != null:
						pad = sb.content_margin_left + sb.content_margin_right
				if tw > c.size.x - pad + TOL:
					hits.append("%s  '%s'  文字 %.0f > 框 %.0f"
							% [root.get_path_to(c),
							   txt.replace(NL, " / ").substr(0, 34),
							   tw, c.size.x - pad])
	for ch in n.get_children():
		_walk(ch, root, hits)
