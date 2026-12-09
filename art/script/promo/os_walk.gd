extends Node

## 牛来 OS 走一遍 —— **进游戏**逐个 app 截图 + 量文字有没有超框
##
##     Godot --path . --windowed --resolution 640x400 --audio-driver Dummy \
##           --quit-after 3000 art/script/promo/os_walk.tscn -- user://oswalk zh_CN
##
##     参数 1  截图输出目录（user:// 下）
##     参数 2  语言（en / zh_CN），默认 zh_CN。**不写盘**，见下面 `_loc()`
##
## ## 为什么要有这个
##
## `floor_walk.gd` 走的是楼层场景（一间屋一张全景图），这一屏不是 ——
## 它是一整棵运行时搭出来的控件树，能出的错也不一样：
##
##   · 窗口开不出来 / 开出来是空白（app 的 `build()` 挂了）
##   · 贴图路径写错，图标和壁纸变成一片透明
##   · **文字超框** —— 中文那一档比英文宽 70%，英文放得下不代表中文放得下
##     （memory/ui-text-label-i18n：版面一律按中文排）
##
## 前两样看截图，第三样看不出来 —— 一个超了 20 像素的按钮在 2560 宽的图上
## 就是"字有点挤"。所以这里**顺手量一遍**：拿控件当前的字体字号去算这行字
## 实际多宽，跟控件宽一比，超了就报。
##
## ## 两个坑（跟 floor_walk.gd 同）
##
## **1. 渲到 SubViewport，不要主窗口。** `--headless` 下 `get_viewport_rect()`
## 会退化成 64x64，截出来的图没法看。SubViewport 钉死 2560x1600 = 项目基准分辨率。
##
## **2. 进场有 0.8 秒黑幕**（`os_desktop.ENTER_FADE`）。不等它淡完就截，
## 截到的是一张黑图 —— 而"黑图"跟"窗口没开出来"长得一模一样，最难查。

const SCENE := "res://niulai_os.tscn"
## 等黑幕淡完 + 布局跑完。0.8 秒 x 60 fps = 48 帧，留到 70 有富余。
const SETTLE := 70
## 开一扇窗之后等几帧再截。控件树是这一帧建的，下一帧才排版。
const AFTER_OPEN := 12

var vp: SubViewport
var desk: Node


## 截图专用的存档位。**9 号是游戏里不存在的位**（`PlayersData.SLOTS = 5`），
## 对应 `user://save_9.json`，跟玩家那三个号毫无关系。
##
## 2026-09-09 加的。起因：邮箱一开就会发那封军火广告
## （`PlayersData.ensure_arms_mail()`，一个存档一封），于是**光是跑一遍
## 这个截图工具，玩家的存档里就凭空多一封信**。
##
## 上面那段 `handle_input_locally` 防的是「探针误点了按钮」，
## 防不住「界面自己在打开的时候写了一笔」—— 换个位才是根上的解法。
const SCRATCH := 9


## 切到截图用的那个位，并把它清干净。
func _use_scratch() -> void:
	_wipe_scratch()
	PlayersData.slot = SCRATCH
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	# 摆一点进度出来，不然通话记录一份都不解锁、截图上整列全是灰的。
	PlayersData.data["night"] = 6
	PlayersData.data["money"] = 3000
	PlayersData.save_data()
	print("[os] 用 %d 号位跑：%s" % [SCRATCH, PlayersData.slot_path(SCRATCH)])


## 幂等；删的是玩家永远看不到的文件。
func _wipe_scratch() -> void:
	# 正本 + .tmp/.bak/.broken 一起删（players_data.slot_files，2026-09-11）
	for p: String in PlayersData.slot_files(SCRATCH):
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _exit_tree() -> void:
	_wipe_scratch()


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var out: String = a[0] if a.size() > 0 else "user://oswalk"
	var loc: String = a[1] if a.size() > 1 else "zh_CN"
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	_loc(loc)
	_use_scratch()

	vp = SubViewport.new()
	vp.size = Vector2i(
			int(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)),
			int(ProjectSettings.get_setting("display/window/size/viewport_height", 1600)))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# **`true` = 这个 SubViewport 自己吃输入，也就是谁都别想往里送。**
	#
	# 设成 false 的话它接的是**主窗口**的事件，而主窗口是 640x400、
	# 场景渲在 2560x1600 —— 项目的 stretch 是 canvas_items，引擎会把窗口坐标
	# 按 4 倍换算送进来。于是"在这个小窗口里随手点一下"就等于在桌面上
	# 精准点中某颗按钮：2026-09-07 实测被这么点中了邮箱的「领取」，
	# **把用户存档里两封没领的赏金给领了**（钱没丢，但状态被我改了）。
	#
	# 这个探针全程用直接调方法驱动（`desk.call("open_app", ...)`），
	# 一次真鼠标事件都不需要。要模拟悬停请照 promo/shot.gd 那样
	# 临时打开 + `push_input`，别把口子一直敞着。
	vp.handle_input_locally = true
	add_child(vp)

	var ps: PackedScene = load(SCENE)
	if ps == null:
		printerr("[os] 载不进 ", SCENE)
		get_tree().quit(2)
		return
	desk = ps.instantiate()
	vp.add_child(desk)
	DirAccess.make_dir_recursive_absolute(out)
	for _i in SETTLE:
		await get_tree().process_frame

	print("[os] 语言 %s   壁纸 %s   共 %d 张可选"
			% [loc, desk.call("wall_id"), (desk.call("wall_ids") as Array).size()])
	await _shot(out, "00_desktop")
	_measure("桌面")

	# 开始菜单单独来一张 —— 它是 `visible = false` 的，不点开永远看不见。
	desk.call("_menu_show", true)
	for _i in AFTER_OPEN:
		await get_tree().process_frame
	await _shot(out, "01_startmenu")
	_measure("开始菜单")
	desk.call("_menu_show", false)

	var apps: Array = desk.get("APPS")
	for i in apps.size():
		var id := String((apps[i] as Dictionary)["id"])
		desk.call("open_app", id)
		for _j in AFTER_OPEN:
			await get_tree().process_frame
		await _shot(out, "%02d_%s" % [i + 2, id])
		_measure(id)
	# **没有"全开着"那张**：窗是一扇扇累加开的，最后一个 app 那张图里
	# 五扇本来就全在（前四扇露着标题栏摞在后面）。再截一张是同一张图。

	# ---- 档案：一个人一张
	#
	# 那扇窗只截一张的话，永远只看得到名单里第一条（你自己）。
	# 而每个人的字段是不一样的（自己有夜班和资金、CEO 有办公室、
	# 导演有姓名和版权声明），后面那几条谁超框都看不见。
	#
	# **不点按钮，直接调 `_select(i)`** —— 理由见文件头那段
	# `handle_input_locally`：这个探针一次真鼠标事件都不发。
	var fw: Variant = (desk.get("_open") as Dictionary).get("file")
	var body: Node = _find_method(fw as Node, "_select") if fw != null else null
	if body != null:
		# **先把这扇窗提到最上面** —— 五个 app 是累加开的，档案是第一个，
		# 不提上来截到的是压在最上面那扇（系统设置）。
		desk.call("raise", fw)
		for _k in AFTER_OPEN:
			await get_tree().process_frame
		var ppl: Array = body.get("PEOPLE")
		for i in ppl.size():
			body.call("_select", i)
			for _j in AFTER_OPEN:
				await get_tree().process_frame
			await _shot(out, "07_file_%d_%s" % [i, String((ppl[i] as Dictionary)["id"])])
			_measure("file:" + String((ppl[i] as Dictionary)["id"]))

	# ---- 文件夹：一个夹子一张
	#
	# 三栏那一屏最容易出的事是**中间那栏的文件名超框**：通话记录是
	# 「第 %d 夜通话」，英文那档 NIGHT 1 CALL 比中文长一半。
	# 而且各夹子里的行数、锁没锁全不一样，只截第一夹等于三分之二没看过。
	var dw: Variant = (desk.get("_open") as Dictionary).get("doc")
	var doc: Node = _find_method(dw as Node, "_pick_fold") if dw != null else null
	if doc != null:
		desk.call("raise", dw)
		for _k in AFTER_OPEN:
			await get_tree().process_frame
		# 夹子有几个问界面要，别在这儿抄一份数（os_docs.FOLDERS 会长）。
		var nf: int = (doc.get("_fold_btn") as Array).size()
		for i in nf:
			doc.call("_pick_fold", i)
			for _j in AFTER_OPEN:
				await get_tree().process_frame
			await _shot(out, "09_doc_%d" % i)
			_measure("doc:%d" % i)

	# ---- 邮箱：三页各一张 + 挑附件那一层
	#
	# **一颗按钮都不按**，全是直接调方法（理由见文件头的 `handle_input_locally`）。
	# 尤其是**绝不调 `_on_send`** —— 那会往玩家的真存档里塞一封信
	# （memory/probe-deleted-user-save：碰存档的探针先在项目外备份）。
	# 挑收件人、挑附件、开那一层浮窗都只动内存里的草稿，不写盘。
	var mw: Variant = (desk.get("_open") as Dictionary).get("mail")
	var mail: Node = _find_method(mw as Node, "_go_tab") if mw != null else null
	if mail != null:
		desk.call("raise", mw)
		for _k in AFTER_OPEN:
			await get_tree().process_frame
		for t: int in [int(mail.get("T_OUT")), int(mail.get("T_NEW"))]:
			mail.call("_go_tab", t)
			for _j in AFTER_OPEN:
				await get_tree().process_frame
			await _shot(out, "10_mail_%d" % t)
			_measure("mail:%d" % t)
		# 写信那一页摆成"正要寄举报"的样子：收件人挑最后一条（市场局）、
		# 附件挑一份、再把挑文件那一层打开。三样都是这次新加的东西。
		var cts: Array = mail.get("CONTACTS")
		mail.call("_pick_to", cts.size() - 1)
		mail.call("_toggle_att", "me_card")
		mail.call("_open_pick")
		for _j2 in AFTER_OPEN:
			await get_tree().process_frame
		await _shot(out, "10_mail_pick")
		_measure("mail:pick")
		# 再收起浮层拍一张 —— 这一张看的是**挑完之后写信页上那一行附件**，
		# 浮层开着的时候它被盖住了。
		(mail.get("_pick") as Control).visible = false
		for _j3 in AFTER_OPEN:
			await get_tree().process_frame
		await _shot(out, "10_mail_att")
		_measure("mail:att")
		mail.call("_go_tab", int(mail.get("T_IN")))

	# ---- 浏览器：角色表那一页，翻三只（第一只 / 一只锁着的 / 最后一只）
	#
	# 默认停在首页，不翻过去的话角色表整页都没人看过 —— 而它是这个 app 里
	# 最容易出事的一页（立绘、跳杀图、锁定判定、四段文字全在那儿）。
	var ww: Variant = (desk.get("_open") as Dictionary).get("web")
	var web: Node = _find_method(ww as Node, "go") if ww != null else null
	if web != null:
		desk.call("raise", ww)
		web.call("go", "cast", true)
		for _k in AFTER_OPEN:
			await get_tree().process_frame
		# **按 `_play_demo` 找，不是按 `_step` 找** —— 看图器
		# （gallery_view）也有 `_step`，而且它先进树，照 `_step` 找会翻到
		# 那个藏着的看图器上，角色表一页都不动（第一版就是这样，
		# 三张截图全是第 1 只）。
		var cv: Node = _find_method(ww as Node, "_play_demo")
		for n in 3:
			if n > 0 and cv != null:
				cv.call("_step", 5 if n == 1 else 2)
				for _m in AFTER_OPEN:
					await get_tree().process_frame
			await _shot(out, "08_cast_%d" % n)
			_measure("cast:%d" % n)

		# 跳杀演示：翻回第 1 只按一下，播到一半拍一张。
		# **这是唯一能看出"那一层黑幕 + 雪碧图分格对不对"的地方** ——
		# 分格错了会是一张糊在一起的四宫格，静态截图一眼就看得出来。
		if cv != null:
			cv.call("_step", -7)
			for _m in AFTER_OPEN:
				await get_tree().process_frame
			cv.call("_play_demo")
			for _m2 in 10:
				await get_tree().process_frame
			await _shot(out, "08_cast_demo")

	print("[os] 图 -> ", ProjectSettings.globalize_path(out))
	get_tree().quit()


## 在一棵子树里找出**带某个方法**的那个节点。
##
## app 的窗体是运行时 `new()` 出来的，节点名是引擎给的（`@Control@42`），
## 写死路径找不到（memory/niulai-os-desktop：别拿节点路径找代码搭的 UI）。
## 按"它会不会这个方法"找，改名字也不会断。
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


## 换语言但**不写盘** —— 截个图不该把用户自己的游戏改成英文
## （同 promo/shot.gd 里那句 `loc:`）。
func _loc(code: String) -> void:
	var i18n: Node = get_node_or_null(^"/root/I18n")
	if i18n != null:
		i18n.call("_set_locale_internal", code, false)


func _shot(dir: String, name: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(dir.path_join(name + ".png"))


# ============================================================================
#  量文字
# ============================================================================
## 走一遍控件树，**用控件自己当前的字体和字号**去算它那行字实际多宽，
## 跟控件宽一比。超了就报。
##
## 只量**一行的**（`autowrap_mode == OFF` 而且文字里没有换行）——
## 会自动换行的 Label 超宽是正常的，它自己会折。
func _measure(tag: String) -> void:
	var over: Array[String] = []
	_walk(desk, over)
	if over.is_empty():
		print("[fit] %-10s 全部放得下" % tag)
		return
	print("[fit] %-10s %d 处超框:" % [tag, over.size()])
	for s in over:
		print("        " + s)


func _walk(n: Node, out: Array[String]) -> void:
	var c := n as Control
	if c != null and c.is_visible_in_tree():
		var txt := String(c.get("text")) if (c is Label or c is Button) else ""
		if txt != "" and not txt.contains("\n"):
			var wrap: int = int(c.get("autowrap_mode")) if c is Label else 0
			if wrap == TextServer.AUTOWRAP_OFF:
				var f: Font = c.get_theme_font("font")
				var fs: int = c.get_theme_font_size("font_size")
				if f != null and fs > 0 and c.size.x > 1.0:
					# 按钮的左右内边距要从可用宽里扣掉，不然会漏报
					var pad := 0.0
					if c is Button:
						var sb: StyleBox = c.get_theme_stylebox("normal")
						if sb != null:
							pad = sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)
						if (c as Button).icon != null:
							pad += c.size.y      # 图标大约占一个行高
					var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT,
							-1.0, fs).x
					if w > c.size.x - pad + 1.0:
						out.append("%-22s %.0f px 装不进 %.0f  「%s」"
								% [c.name, w, c.size.x - pad, txt])
	for ch in n.get_children():
		_walk(ch, out)
