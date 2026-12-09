extends RefCounted

## 制作引擎的**文档树** + **文件预览**（用户令 2026-09-11：「fnaf引擎那里 添加一个文档树
## 可以显示图片和媒体文件」）。
##
## ## 摆在哪
##
## 树在左边六颗步骤按钮**底下**（engine.gd `_build_steps`）。照 Godot：左上是场景、
## 左下是文件系统；步骤列本来只用了上半截。列能拖宽（engine.gd 的 Drawer），名字长就拖宽一点。
## 预览在右边「在这里改」那块（engine.gd `show_file`）—— 跟 Godot 选中文件在检查器里看一样，
## 地方大，图能看清楚。
##
## ## 树里列什么
##
##   根 = 这个作品的文件夹（项目 id 就是它的路径，eng_store.gd 文件头）
##   只列文件夹 + 媒体文件（图 / 声音 / 视频），project.json 那种不列。
##   不列：以 . 开头的；导出文件夹（export/ 或自己设的导出路径 —— 里面的 assets/ 是同一批图的副本，
##         列出来每张图出现两遍）；一个媒体文件都没有的文件夹。
##   assets/ 里**登记过的**文件显示登记的名字（原文件名 / 默认素材的中文名），不显示 a12.png；
##   assets/ 里没登记的 aN.xxx（撤回「导进一张图」之后留在盘上、谁都不认的）不列。
##   认得的几个文件夹换成人话：assets/starter = 默认素材，starter/menu = 主菜单……
##   默认素材按清单的顺序排（生成脚本排好的），别的按名字排（自然序：图 2 在图 10 前面）。
##
##   **摆法不照磁盘一层一层来**（FileTree._tops）：根那行不画，「默认素材」提到最上面，
##   assets 里剩下的叫「我导进来的」。照磁盘的话文件缩进四层，三百来宽的列里名字只剩两个字
##   （2026-09-11 第一版走查截图）。默认素材在树里用清单里的短名（tree_zh / tree_en）。
##
## ## 怎么用
##
##   点一下文件     右边变成它的预览：大图 / 播放 / 用在哪一步（点了跳过去）/ 适合放在哪
##   点一下文件夹   打开 / 收起
##   按住拖         拖到右边的图片槽 / 声音槽上就放进去（eng_widgets 的 ImageSetBox / ImageSlot /
##                  AudioSlot 收）。**一开始拖，右边自动切回这一页的设置，能放的槽全亮起来**
##                  （engine.gd `_notification`）—— 不然刚点过一个文件，右边还是预览，槽都看不见。
##   点工作区 / 地图 / 换步骤 / Esc / 「返回这一页的设置」   预览收起
##
## 项目文件夹里玩家自己丢进来的图（不在 assets/ 里）也列、也能拖：放到槽上时先拷进 assets/ 登记
## （跟「添加图片」一样），作品从来不引用文件夹外面的路径。
##
## ## 什么时候重扫
##
## 每秒看一眼登记表变没变（导图 / AI 出图 / 清理 / 撤回都改它）；窗口重新拿到焦点时整个重扫
## （玩家可能刚在资源管理器里往文件夹里丢了图）。**不每帧扫盘**，扫的时候也有上限
## （MAX_FILES / MAX_DIRS）：项目文件夹是玩家自己挑的，挑到「文档」根目录这种也不能卡死。

const UI := preload("res://code/os/os_ui.gd")
const W := preload("res://code/engine/eng_widgets.gd")
const INSP := preload("res://code/engine/eng_insp.gd")
const MODEL := preload("res://code/engine/eng_model.gd")
const STORE := preload("res://code/engine/eng_store.gd")
const STARTER := preload("res://code/engine/eng_starter.gd")
const EXPORT := preload("res://code/engine/eng_export.gd")

## 视频：只列出来 + 能放的放（Godot 4 只放得了 Ogg Theora，见 memory/jumpscare-pipeline）。
## 做出来的网页游戏暂时用不上视频，所以槽都不收它。
const VIDEO_EXT: Array[String] = ["ogv", "mp4", "webm", "mov", "avi", "mkv"]
const MAX_DEPTH := 6
const MAX_FILES := 1500
const MAX_DIRS := 400
## 行高 / 缩进 / 缩略图 / 字号都比别处小一档：左边那列只有三百来宽（六颗步骤按钮的字宽，
## 玩家存的也是这个宽），第一版照检查器的尺寸排，名字只剩「按钮」两个字（2026-09-11 走查截图）。
const ROW_H := 46
const INDENT := 18
const THUMB := Vector2(60, 38)
## 树里的字号：FONT_MIN 那一档（英文 term5x7 x3 = 21，中文 cjk x3 = 36，都是整数倍不糊），
## 比引擎里最小的 S_TINY（28 / 48）再小一档
const F_TREE := 21
## 每帧最多出几张缩略图：一下展开二十张 2048 宽的 webp，同一帧里全解码会卡一下
const THUMBS_PER_FRAME := 2
## 每一步叫什么（跟 engine.gd 的 PAGES 一个顺序）—— 预览里「用在第几步」
const STEP_KEYS := ["FE_TAB_LOGO", "FE_TAB_MENU", "FE_TAB_PHONE", "FE_TAB_ROOMS", "FE_TAB_TOYS",
	"FE_TAB_SETTINGS"]
const KIND_KEY := {"image": "FE_FT_KIND_IMAGE", "audio": "FE_FT_KIND_AUDIO",
	"video": "FE_FT_KIND_VIDEO", "font": "FE_FT_KIND_FONT"}
## 声音 / 视频没有缩略图，画一个记号（钉 cjk：term5x7 里没有这两个字形）
const KIND_GLYPH := {"audio": "♪", "video": "▶", "font": "A"}

## 这个文件的全部静态工具。**放在内部类里，不放外层**：内部类叫不到外层的 static func
## （memory/fnaf-engine-sandbox「这一轮踩的坑」），树和预览都是内部类，外面（engine.gd、探针）
## 也照样叫得到：`FILES.Lib.scan(p)`。
class Lib:
	static var _thumbs := {}
	static var _orphan: RegEx = null


	static func kind_of(path: String) -> String:
		var k := STORE.kind_of(path)
		if not k.is_empty():
			return k
		return "video" if path.get_extension().to_lower() in VIDEO_EXT else ""


	static func tr_(key: String) -> String:
		return String(TranslationServer.translate(key))


	# ============================================================================
	#  扫盘
	# ============================================================================
	## 扫这个作品的文件夹。节点是字典：
	##
	##     文件夹  {name, path, rel, dir: true, kids: [...], n: 底下一共几个媒体文件}
	##     文件    {name, path, rel, dir: false, kind, aid}     aid = 登记过的资源 id，没登记 ""
	##
	## rel 是相对作品文件夹的路径（根是 ""），「哪些文件夹开着」按它记。
	static func scan(p: Dictionary) -> Dictionary:
		var root := String(p.get("id", "")).replace("\\", "/").rstrip("/")
		var reg := {}
		for aid in (p.get("assets", {}) as Dictionary).keys():
			reg[String((p["assets"][aid] as Dictionary).get("file", ""))] = String(aid)
		var skip := {}
		skip[STORE.export_dir(root).replace("\\", "/")] = true
		var custom := String(p.get("export_path", "")).strip_edges()
		if not custom.is_empty():
			skip[STORE.globalize(custom).replace("\\", "/").rstrip("/")] = true
		var st := {"files": MAX_FILES, "dirs": MAX_DIRS, "cut": false}
		var node := _scan_dir(root, "", 0, reg, skip, st)
		node["cut"] = st["cut"]
		return node


	static func _scan_dir(abs: String, rel: String, depth: int, reg: Dictionary, skip: Dictionary,
			st: Dictionary) -> Dictionary:
		var node := {"name": abs.get_file(), "path": abs, "rel": rel, "dir": true, "kids": [], "n": 0}
		st["dirs"] = int(st["dirs"]) - 1
		var d := DirAccess.open(abs)
		if d == null:
			return node
		var sub: Array = []
		var files: Array = []
		d.list_dir_begin()
		var n := d.get_next()
		while n != "":
			if n.begins_with("."):
				n = d.get_next()
				continue
			var child := abs.path_join(n)
			var crel := n if rel.is_empty() else rel + "/" + n
			if d.current_is_dir():
				if depth < MAX_DEPTH and not skip.has(child):
					sub.append([child, crel])
			else:
				var k := kind_of(n)
				if not k.is_empty():
					if int(st["files"]) <= 0:
						st["cut"] = true
						break
					var aid := ""
					if crel.begins_with("assets/"):
						aid = String(reg.get(crel.substr(7), ""))
					if not (aid.is_empty() and crel.begins_with("assets/") and _is_orphan(n)):
						files.append({"name": n, "path": child, "rel": crel, "dir": false, "kind": k, "aid": aid})
						st["files"] = int(st["files"]) - 1
			n = d.get_next()
		d.list_dir_end()
		for pair in sub:
			if int(st["dirs"]) <= 0:
				st["cut"] = true
				break
			var kid := _scan_dir(String(pair[0]), String(pair[1]), depth + 1, reg, skip, st)
			if int(kid["n"]) > 0:
				(node["kids"] as Array).append(kid)
				node["n"] = int(node["n"]) + int(kid["n"])
		for f in files:
			(node["kids"] as Array).append(f)
		node["n"] = int(node["n"]) + files.size()
		return node


	## assets/ 里「aN.扩展名」这种、又没登记的 = 撤回导图留下的，谁都不认
	static func _is_orphan(file: String) -> bool:
		if _orphan == null:
			_orphan = RegEx.new()
			_orphan.compile("^a\\d+\\.[A-Za-z0-9]+$")
		return _orphan.search(file) != null


	# ============================================================================
	#  名字 / 缩略图 / 用在哪
	# ============================================================================
	static func label_of(p: Dictionary, node: Dictionary) -> String:
		var rel := String(node["rel"])
		if bool(node["dir"]):
			# 「默认素材」被提到了最上层（FileTree._tops），assets 里剩下的就是玩家自己导进来的
			if rel == "assets":
				return tr_("FE_FT_MINE")
			if rel == "assets/starter":
				return tr_("FE_FT_STARTER")
			if rel.begins_with("assets/starter/") and rel.count("/") == 2:
				var g := rel.get_file()
				if STARTER.GROUP_KEY.has(g):
					return tr_(String(STARTER.GROUP_KEY[g]))
			return String(node["name"])
		var aid := String(node.get("aid", ""))
		if aid.is_empty():
			return String(node["name"])
		# 默认素材在树里用短名（清单里的 tree_zh / tree_en）；预览抬头照旧是完整的登记名
		if STORE.is_starter(p, aid):
			var short := STARTER.tree_label(String((p["assets"][aid] as Dictionary).get("file", "")))
			if not short.is_empty():
				return short
		return STORE.asset_name(p, aid)


	## 缩略图：登记过的走 eng_store 那份缓存（跟检查器里的缩略图共用），没登记的自己读、自己缓存
	static func thumb_for(p: Dictionary, node: Dictionary) -> Texture2D:
		var aid := String(node.get("aid", ""))
		if not aid.is_empty():
			return STORE.thumb(p, aid)
		return _file_tex(String(node["path"]), STORE.THUMB)


	static func thumb_ready(p: Dictionary, node: Dictionary) -> bool:
		var aid := String(node.get("aid", ""))
		if not aid.is_empty():
			return STORE.thumb_ready(p, aid)
		return _thumbs.has(_tkey(String(node["path"]), STORE.THUMB))


	static func _tkey(path: String, side: int) -> String:
		return "%s|%d|%d" % [path, FileAccess.get_modified_time(path), side]


	## 从磁盘任意位置读一张图，最长边压到 `side`。读不了返回 null（也缓存 —— 坏图别每次都去读）。
	static func _file_tex(path: String, side: int) -> Texture2D:
		var key := _tkey(path, side)
		if _thumbs.has(key):
			return _thumbs[key]
		var t: Texture2D = null
		var img := Image.new()
		if FileAccess.file_exists(path) and img.load(path) == OK and not img.is_empty():
			var w := img.get_width()
			var h := img.get_height()
			if maxi(w, h) > side:
				var s := float(side) / float(maxi(w, h))
				img.resize(maxi(1, int(w * s)), maxi(1, int(h * s)), Image.INTERPOLATE_BILINEAR)
			t = ImageTexture.create_from_image(img)
		_thumbs[key] = t
		return t


	## 登记表里的一处用法 -> {text: 「第 4 步  房间 · 走廊」, go: engine._go 认的 id}
	static func use_label(p: Dictionary, path: Array) -> Dictionary:
		var top := String(path[0]) if not path.is_empty() else ""
		var step := 6
		var go := "page:settings"
		var extra := ""
		match top:
			"logo":
				step = 1
				go = "page:logo"
			"menu":
				step = 2
				go = "page:menu"
			"phone":
				step = 3
				go = "sec:phone"
				if path.size() > 2 and String(path[1]) == "nights":
					go = "night:%d" % int(path[2])
					extra = tr_("FE_NIGHT_N") % (int(path[2]) + 1)
			"office":
				step = 4
				go = "room:office"
				extra = tr_("FE_OFFICE")
			"rooms":
				step = 4
				var rid := String(path[1]) if path.size() > 1 else ""
				go = "room:" + rid if not rid.is_empty() else "sec:rooms"
				extra = String(((p.get("rooms", {}) as Dictionary).get(rid, {}) as Dictionary).get("name", ""))
			"toys":
				step = 5
				var tid := String(path[1]) if path.size() > 1 else ""
				go = "toy:" + tid if not tid.is_empty() else "sec:toys"
				extra = String(((p.get("toys", {}) as Dictionary).get(tid, {}) as Dictionary).get("name", ""))
			"audio":
				if path.size() > 1:
					extra = tr_("FE_AUDIO_" + String(path[1]).to_upper())
			# 背景音乐（2026-09-12）：第 6 步「背景音乐」那一组，说出是哪一首
			"bgm":
				if path.size() > 1:
					var slot := String(path[1])
					if slot.begins_with("night_"):
						extra = tr_("FE_BGM_NIGHT_N") % int(slot.trim_prefix("night_"))
					else:
						extra = tr_("FE_BGM_" + slot.to_upper())
		var t := "%s  %s" % [tr_("FE_STEP_N") % step, tr_(String(STEP_KEYS[step - 1]))]
		if not extra.is_empty():
			t += " · " + extra
		return {"text": t, "go": go}


	static func load_audio(path: String) -> AudioStream:
		if not FileAccess.file_exists(path):
			return null
		match path.get_extension().to_lower():
			"ogg":
				return AudioStreamOggVorbis.load_from_file(path)
			"mp3":
				return AudioStreamMP3.load_from_file(path)
			"wav":
				return AudioStreamWAV.load_from_file(path)
		return null


	static func size_text(bytes: int) -> String:
		if bytes >= 1024 * 1024:
			return "%.1f MB" % (bytes / 1048576.0)
		return "%d KB" % maxi(1, int(round(bytes / 1024.0)))


# ============================================================================
#  文档树
# ============================================================================
class FileTree extends VBoxContainer:
	signal picked(path: String)
	## 哪些文件夹开着（按相对路径记；静态 = 重建、换语言、换项目都还记得）。
	## 没记过的按 `_is_open` 里的默认：根 / 素材 / 默认素材开着，默认素材底下四组收着
	## （一共六十来个，全开一屏装不下，小孩一打开看到的是一面墙）。
	static var opened := {}
	var ctx: Node
	var sel := ""
	var _root: Dictionary = {}
	var _scroll: ScrollContainer
	var _list: VBoxContainer
	var _note: Label
	var _rows := {}
	var _queue: Array = []
	var _sig := ""
	var _poll := 0.0

	func _init(c: Node) -> void:
		ctx = c
		add_theme_constant_override("separation", 6)
		_note = Label.new()
		_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_note.visible = false
		add_child(_note)
		_scroll = ScrollContainer.new()
		_scroll.name = "scroll"
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_scroll.custom_minimum_size = Vector2(0, 120)
		add_child(_scroll)
		_list = VBoxContainer.new()
		_list.name = "list"
		_list.add_theme_constant_override("separation", 2)
		_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_scroll.add_child(_list)

	## `rescan` = 重新扫盘；不扫就只按记着的那棵重画（开合 / 换语言）
	func refresh(rescan := true) -> void:
		var P: Dictionary = ctx.project()
		if P.is_empty():
			_root = {}
			_sig = ""
			sel = ""
		elif rescan or _root.is_empty():
			_root = Lib.scan(P)
			_sig = _signature(P)
		_rebuild()

	func refresh_lang() -> void:
		refresh(false)

	static func _signature(P: Dictionary) -> String:
		var a: Dictionary = P.get("assets", {})
		return "%s|%d|%d" % [String(P.get("id", "")), a.size(), a.keys().hash()]

	func _process(delta: float) -> void:
		for i in THUMBS_PER_FRAME:
			if _queue.is_empty():
				break
			var job: Array = _queue.pop_front()
			var t: TextureRect = job[0]
			if is_instance_valid(t):
				t.texture = Lib.thumb_for(ctx.project(), job[1])
		_poll += delta
		if _poll < 1.0:
			return
		_poll = 0.0
		var P: Dictionary = ctx.project()
		if P.is_empty():
			if not _root.is_empty():
				refresh(false)
		elif _signature(P) != _sig:
			refresh(true)

	func _notification(what: int) -> void:
		# 从资源管理器切回来：玩家可能刚往作品文件夹里丢了图
		if what == NOTIFICATION_APPLICATION_FOCUS_IN and not (ctx.project() as Dictionary).is_empty():
			refresh(true)

	func set_selected(path: String) -> void:
		if sel == path:
			return
		var old := sel
		sel = path
		for pth in [old, path]:
			if _rows.has(pth) and is_instance_valid(_rows[pth]):
				_style(_rows[pth], pth == sel)

	func _style(b: Button, on: bool) -> void:
		UI.row(b, on)
		var lab: Label = b.get_meta(&"lab")
		UI.tint(lab, UI.C_KEY if on else UI.C_INK)

	func _rebuild() -> void:
		var keep := _scroll.scroll_vertical
		for c in _list.get_children():
			_list.remove_child(c)
			c.queue_free()
		_rows.clear()
		_queue.clear()
		_note.visible = false
		if _root.is_empty():
			return
		if int(_root.get("n", 0)) == 0:
			_say(tr("FE_FT_EMPTY"))
		elif bool(_root.get("cut", false)):
			_say(tr("FE_FT_CUT") % MAX_FILES)
		for top in _tops():
			if bool(top["dir"]):
				_add(top, 0)
			else:
				_list.add_child(_row(top, 0))
		# 开合一个文件夹不该把列表滚回顶上
		_scroll.set_deferred(&"scroll_vertical", keep)

	## 最上面一层摆什么。**不照磁盘一层一层画**：照磁盘的话是
	## 「作品文件夹 > assets > starter > menu > 文件」，文件缩进四层，三百来宽的列里名字就没地方了。
	## 所以：
	##   · 根那一行不画（作品名顶条上写着）
	##   · 「默认素材」（assets/starter）提到最上面
	##   · assets 里剩下的（玩家自己导进来的）叫「我导进来的」，排第二
	##   · 作品文件夹里别的文件夹、直接放在根上的文件，照常排在后面
	## 开合状态照旧按磁盘上的相对路径记，所以换了摆法记住的东西不乱。
	func _tops() -> Array:
		var out: Array = []
		var assets := {}
		for k in _root.get("kids", []):
			if bool(k["dir"]) and String(k["rel"]) == "assets":
				assets = k
		if not assets.is_empty():
			var mine := assets.duplicate()
			mine["kids"] = []
			mine["n"] = 0
			for k in assets["kids"]:
				if bool(k["dir"]) and String(k["rel"]) == "assets/starter":
					out.append(k)
				else:
					(mine["kids"] as Array).append(k)
					mine["n"] = int(mine["n"]) + (int(k["n"]) if bool(k["dir"]) else 1)
			if int(mine["n"]) > 0:
				out.append(mine)
		for k in _sorted(_root):
			if String(k["rel"]) != "assets":
				out.append(k)
		return out

	func _say(msg: String) -> void:
		UI.put_fit(_note, msg, F_TREE)
		UI.tint(_note, UI.C_DIM)
		_note.visible = true

	func _add(node: Dictionary, depth: int) -> void:
		_list.add_child(_row(node, depth))
		if not bool(node["dir"]) or not _is_open(node):
			return
		for kid in _sorted(node):
			if bool(kid["dir"]):
				_add(kid, depth + 1)
			else:
				_list.add_child(_row(kid, depth + 1))

	func _is_open(node: Dictionary) -> bool:
		var rel := String(node["rel"])
		if opened.has(rel):
			return bool(opened[rel])
		return rel == "assets" or rel == "assets/starter"

	## 文件夹在前、文件在后；默认素材那几组按清单的顺序，别的按显示的名字（自然序）
	func _sorted(node: Dictionary) -> Array:
		var P: Dictionary = ctx.project()
		var dirs: Array = []
		var files: Array = []
		for k in node["kids"]:
			(dirs if bool(k["dir"]) else files).append(k)
		var rel := String(node["rel"])
		if rel == "assets/starter":
			var order := STARTER.groups()
			dirs.sort_custom(func(a, b): return order.find(String(a["name"])) < order.find(String(b["name"])))
		else:
			# 素材里「默认素材」排最前；根上「素材」排最前
			dirs.sort_custom(func(a, b):
				var pa := 0 if String(a["name"]) in ["assets", "starter"] else 1
				var pb := 0 if String(b["name"]) in ["assets", "starter"] else 1
				if pa != pb:
					return pa < pb
				return Lib.label_of(P, a).naturalnocasecmp_to(Lib.label_of(P, b)) < 0)
		if rel.begins_with("assets/starter/"):
			var idx := {}
			var i := 0
			for e in STARTER.entries():
				idx[STARTER.SUB + "/" + String(e["file"])] = i
				i += 1
			files.sort_custom(func(a, b):
				return int(idx.get(String(a["rel"]).substr(7), 9999)) < int(idx.get(String(b["rel"]).substr(7), 9999)))
		else:
			files.sort_custom(func(a, b):
				return Lib.label_of(P, a).naturalnocasecmp_to(Lib.label_of(P, b)) < 0)
		return dirs + files

	func _row(node: Dictionary, depth: int) -> Button:
		var P: Dictionary = ctx.project()
		var b := Row.new()
		b.node = node
		b.tree = self
		b.name = "row_%d" % _list.get_child_count()
		var path := String(node["path"])
		var on := not bool(node["dir"]) and path == sel
		UI.row(b, on)
		b.custom_minimum_size = Vector2(0, ROW_H)
		b.clip_contents = true
		var label := Lib.label_of(P, node)
		b.tooltip_text = label if String(node["rel"]).is_empty() else "%s\n%s" % [label, String(node["rel"])]
		var h := HBoxContainer.new()
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 6 + depth * INDENT
		h.offset_right = -8
		h.add_theme_constant_override("separation", 8)
		b.add_child(h)
		if bool(node["dir"]):
			var ar := Label.new()
			ar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			ar.size_flags_vertical = Control.SIZE_FILL
			ar.custom_minimum_size = Vector2(20, 0)
			UI.put(ar, "▾" if _is_open(node) else "▸", F_TREE, true)
			UI.tint(ar, UI.C_KEY)
			h.add_child(ar)
		else:
			h.add_child(icon(node, false))
		var lab := Label.new()
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lab.clip_text = true
		lab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lab.size_flags_vertical = Control.SIZE_FILL
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.put_fit(lab, label, F_TREE)
		UI.tint(lab, UI.C_KEY if on else UI.C_INK)
		h.add_child(lab)
		b.set_meta(&"lab", lab)
		if bool(node["dir"]):
			var cnt := Label.new()
			cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cnt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cnt.size_flags_vertical = Control.SIZE_FILL
			UI.put(cnt, str(int(node["n"])), F_TREE)
			UI.tint(cnt, UI.C_DIM)
			h.add_child(cnt)
		b.pressed.connect(func(): _on_row(node))
		_rows[path] = b
		return b

	## 一格缩略图（图）/ 一个记号（声音 / 视频）。`now` = 当场出图（拖的时候那张小预览）
	func icon(node: Dictionary, now: bool) -> Control:
		var box := PanelContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.custom_minimum_size = THUMB
		box.add_theme_stylebox_override("panel", UI.box(UI.C_WELL, UI.C_LO, 2, 0, 0))
		var kind := String(node["kind"])
		if kind == "image":
			var t := TextureRect.new()
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			box.add_child(t)
			var P: Dictionary = ctx.project()
			if now or Lib.thumb_ready(P, node):
				t.texture = Lib.thumb_for(P, node)
			else:
				_queue.append([t, node])
		else:
			var g := Label.new()
			g.mouse_filter = Control.MOUSE_FILTER_IGNORE
			g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			g.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			UI.put(g, String(KIND_GLYPH.get(kind, "?")), F_TREE, true)
			UI.tint(g, UI.C_KEY)
			box.add_child(g)
		return box

	func _on_row(node: Dictionary) -> void:
		if bool(node["dir"]):
			opened[String(node["rel"])] = not _is_open(node)
			_rebuild()
			return
		set_selected(String(node["path"]))
		picked.emit(String(node["path"]))

	## 拖的时候跟着鼠标的那一小块：缩略图 + 名字
	func drag_preview(node: Dictionary) -> Control:
		var holder := Control.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pan := PanelContainer.new()
		pan.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pan.add_theme_stylebox_override("panel", UI.box(UI.C_FACE, UI.C_KEY, 3, 0, 12))
		pan.position = Vector2(18, -34)
		pan.modulate.a = 0.92
		holder.add_child(pan)
		var h := HBoxContainer.new()
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_theme_constant_override("separation", 10)
		pan.add_child(h)
		h.add_child(icon(node, true))
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		UI.put_fit(l, Lib.label_of(ctx.project(), node), F_TREE)
		UI.tint(l, UI.C_KEY)
		h.add_child(l)
		return holder


## 树里的一行。**只为了能拖**：Button 自己没有 `_get_drag_data`。
## 按下去挪开就是拖（Button 的 pressed 在松手时才发，拖过就不发 —— 所以拖不会顺手弹出预览）。
class Row extends Button:
	var node: Dictionary
	var tree: Node

	func _get_drag_data(_at: Vector2) -> Variant:
		if bool(node["dir"]):
			return null
		set_drag_preview(tree.call("drag_preview", node))
		return {"fe_file": String(node["path"]), "kind": String(node["kind"])}


# ============================================================================
#  文件预览（右边「在这里改」那块）
# ============================================================================
class FilePreview extends VBoxContainer:
	signal back
	var ctx: Node
	var path := ""
	var _player: AudioStreamPlayer
	var _video: VideoStreamPlayer = null
	var _play: Button = null
	var _time: Label = null
	var _bar: Bar = null
	var _len := 0.0

	func _init(c: Node) -> void:
		ctx = c
		add_theme_constant_override("separation", 12)
		_player = AudioStreamPlayer.new()
		_player.name = "player"
		_player.finished.connect(_sync)
		add_child(_player)

	func stop() -> void:
		if _player.playing:
			_player.stop()
		if _video != null and is_instance_valid(_video) and _video.is_playing():
			_video.stop()
		_sync()

	func show_path(pth: String) -> void:
		stop()
		path = pth
		for ch in get_children():
			if ch != _player:
				remove_child(ch)
				ch.queue_free()
		_play = null
		_time = null
		_bar = null
		_video = null
		_len = 0.0
		_player.stream = null
		var P: Dictionary = ctx.project()
		if P.is_empty() or pth.is_empty():
			return
		var kind := Lib.kind_of(pth)
		var aid := STORE.aid_for_path(P, pth)
		var nm := STORE.asset_name(P, aid) if not aid.is_empty() else pth.get_file()
		INSP.header(self, nm, String(KIND_KEY.get(kind, "")))
		match kind:
			"image":
				_image(P, aid, pth)
			"audio":
				_audio(pth)
			"video":
				_video_view(pth)
		_info(P, aid, pth, kind)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		add_child(row)
		var show := W.button(row, "FE_FT_SHOW", false)
		show.pressed.connect(func(): OS.shell_show_in_file_manager(ProjectSettings.globalize_path(path)))
		var bk := W.button(row, "FE_P_BACK", false)
		bk.pressed.connect(func(): back.emit())
		if kind != "video":
			W.note(self, "FE_FT_DRAG_NOTE")

	func refresh_lang() -> void:
		if not path.is_empty():
			show_path(path)

	func _image(P: Dictionary, aid: String, pth: String) -> void:
		var pic := Pic.new()
		pic.tex = STORE.texture(P, aid) if not aid.is_empty() else Lib._file_tex(pth, STORE.MAX_TEX)
		add_child(pic)

	func _audio(pth: String) -> void:
		var stream := Lib.load_audio(pth)
		_player.stream = stream
		_len = stream.get_length() if stream != null else 0.0
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 16)
		add_child(h)
		_play = Button.new()
		UI.button(_play, true, 24)
		_play.custom_minimum_size = Vector2(260, W.ROW_H + 10)
		_play.disabled = stream == null
		_play.pressed.connect(_toggle)
		h.add_child(_play)
		_time = Label.new()
		_time.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_time.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_time.size_flags_vertical = Control.SIZE_FILL
		h.add_child(_time)
		_bar = Bar.new()
		_bar.seek.connect(func(r: float):
			if _player.stream == null:
				return
			_player.play(r * _len)
			_sync())
		add_child(_bar)
		_sync()

	func _video_view(pth: String) -> void:
		if pth.get_extension().to_lower() != "ogv":
			W.note(self, "FE_FT_VIDEO_NO")
			return
		var pan := PanelContainer.new()
		UI.well(pan, 0)
		add_child(pan)
		_video = VideoStreamPlayer.new()
		_video.expand = true
		_video.custom_minimum_size = Vector2(0, 440)
		var vs := VideoStreamTheora.new()
		vs.file = pth
		_video.stream = vs
		_video.finished.connect(_sync)
		pan.add_child(_video)
		var h := HBoxContainer.new()
		add_child(h)
		_play = Button.new()
		UI.button(_play, true, 24)
		_play.custom_minimum_size = Vector2(260, W.ROW_H + 10)
		_play.pressed.connect(_toggle)
		h.add_child(_play)
		W.note(self, "FE_FT_VIDEO_GAME")
		_sync()

	func _toggle() -> void:
		if _video != null and is_instance_valid(_video):
			if _video.is_playing():
				_video.stop()
			else:
				_video.play()
		elif _player.stream != null:
			if _player.playing:
				_player.stop()
			else:
				_player.play()
		_sync()

	func _playing() -> bool:
		if _video != null and is_instance_valid(_video):
			return _video.is_playing()
		return _player.playing

	func _sync() -> void:
		if _play != null and is_instance_valid(_play):
			UI.put(_play, tr("FE_FT_STOP") if _playing() else tr("FE_FT_PLAY"), UI.S_TINY)
		if _time != null and is_instance_valid(_time):
			var at := _player.get_playback_position() if _player.playing else 0.0
			UI.put(_time, "%.1f / %.1f %s" % [at, _len, tr("FE_FT_SEC")], UI.S_TINY)
			UI.tint(_time, UI.C_INK)
		if _bar != null and is_instance_valid(_bar):
			_bar.set_ratio((_player.get_playback_position() / _len) if (_player.playing and _len > 0.0) else 0.0)

	func _process(_d: float) -> void:
		if _player.playing:
			_sync()

	## 下面那几行：文件 / 大小 / 用在哪 / 适合放在哪
	func _info(P: Dictionary, aid: String, pth: String, kind: String) -> void:
		var root := String(P["id"]).replace("\\", "/")
		var rel := pth.replace("\\", "/")
		if rel.begins_with(root + "/"):
			rel = rel.substr(root.length() + 1)
		_line("FE_FT_FILE", rel, true)
		var bytes := 0
		var f := FileAccess.open(pth, FileAccess.READ)
		if f != null:
			bytes = f.get_length()
			f.close()
		var sz := Lib.size_text(bytes)
		if kind == "image":
			var wh := STORE.asset_size(P, aid) if not aid.is_empty() else Vector2i.ZERO
			if wh.x <= 0:
				var t: Texture2D = null
				for ch in get_children():
					if ch is Pic:
						t = (ch as Pic).tex
				if t != null and aid.is_empty():
					var img := Image.new()
					if img.load(pth) == OK:
						wh = Vector2i(img.get_width(), img.get_height())
			if wh.x > 0:
				sz = "%d x %d   %s" % [wh.x, wh.y, sz]
		elif kind == "audio" and _len > 0.0:
			sz = "%.1f %s   %s" % [_len, tr("FE_FT_SEC"), sz]
		_line("FE_FT_SIZE", sz, false)
		if kind == "video":
			return
		# 用在哪：一条一颗，点了跳到那一步（预览顺手收起）
		if aid.is_empty():
			_line("FE_FT_USED", tr("FE_FT_NOT_IN"), true, UI.C_DIM)
		else:
			var uses := MODEL.asset_uses(P, aid)
			if uses.is_empty():
				_line("FE_FT_USED", tr("FE_FT_UNUSED"), true, UI.C_DIM)
			else:
				var col := VBoxContainer.new()
				col.add_theme_constant_override("separation", 4)
				var seen := {}
				for u in uses:
					var d := Lib.use_label(P, u)
					if seen.has(d["text"]):
						continue
					seen[d["text"]] = true
					var b := Button.new()
					UI.row(b, false)
					b.clip_text = true
					b.custom_minimum_size = Vector2(0, INSP.ROW_H - 10)
					UI.put_fit(b, String(d["text"]), UI.S_TINY)
					var go := String(d["go"])
					b.tooltip_text = tr("FE_CONSOLE_GO")
					b.pressed.connect(func(): ctx.call("go_to", go))
					col.add_child(b)
					if seen.size() >= 5:
						break
				INSP.row(self, "FE_FT_USED", col)
		if not aid.is_empty() and STORE.is_starter(P, aid):
			var hint := STARTER.hint(String((P["assets"][aid] as Dictionary).get("file", "")))
			if not hint.is_empty():
				_line("FE_FT_FITS", hint, true)

	func _line(key: String, txt: String, wrap: bool, col := UI.C_INK) -> void:
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if wrap:
			# 路径没有空格，按词折不开 —— 任意处都能折
			l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		else:
			l.clip_text = true
		UI.put_fit(l, txt, UI.S_TINY)
		UI.tint(l, col)
		INSP.row(self, key, l)


## 预览大图：棋盘格垫底（透明的地方看得出来是透明），图按比例放进来
class Pic extends Control:
	var tex: Texture2D = null

	func _init() -> void:
		custom_minimum_size = Vector2(0, 440)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), UI.C_WELL)
		if tex == null or tex.get_width() <= 0:
			return
		var ts := Vector2(tex.get_size())
		var k := minf(size.x / ts.x, size.y / ts.y)
		var d := ts * k
		var r := Rect2((size - d) * 0.5, d)
		var cs := 16.0
		var a := Color(0.15, 0.16, 0.17)
		var b := Color(0.10, 0.11, 0.12)
		var y := 0.0
		var j := 0
		while y < r.size.y:
			var x := 0.0
			var i := j
			while x < r.size.x:
				var cell := Rect2(r.position + Vector2(x, y), Vector2(minf(cs, r.size.x - x), minf(cs, r.size.y - y)))
				draw_rect(cell, a if i % 2 == 0 else b)
				x += cs
				i += 1
			y += cs
			j += 1
		draw_texture_rect(tex, r, false)
		draw_rect(r, UI.C_LO, false, 2.0)


## 播放进度条：点哪儿跳到哪儿
class Bar extends Control:
	signal seek(r: float)
	var ratio := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, 22)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func set_ratio(r: float) -> void:
		ratio = clampf(r, 0.0, 1.0)
		queue_redraw()

	func _gui_input(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and size.x > 0.0:
			seek.emit(clampf(mb.position.x / size.x, 0.0, 1.0))
			accept_event()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), UI.C_WELL)
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * ratio, size.y)), UI.C_KEY)
		draw_rect(Rect2(Vector2.ZERO, size), UI.C_DIM, false, 2.0)
