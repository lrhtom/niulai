extends RefCounted

## 制作引擎的**磁盘层** —— 项目列表 / 存取 / 资源导入 / 贴图缓存 / 设置。
##
## ## 一个项目 = 磁盘上的一个文件夹（用户令 2026-09-08：「新建是要绑定目录」）
##
##     <项目文件夹>/project.json      项目（eng_model 那套字典）
##     <项目文件夹>/assets/<aid>.png  导进来的图 / 音频（**拷贝**，不引用原路径 ——
##                                    用户的原图挪走了项目不能跟着坏）
##     <项目文件夹>/assets/starter/<分组>/…   新建时自带的默认素材（eng_starter.gd），
##                                    登记里 file 带着子路径，`starter` 记号 = 分组名
##     <项目文件夹>/export/           导出的网页（index.html 是入口），就在项目旁边
##
## 文件夹是玩家自己挑的（新建时选，跟 Godot 自己的项目管理器一个路子），
## 所以**项目的 id 就是那个文件夹的绝对路径**。引擎这边只留一份索引：
##
##     user://fnaf_engine/projects.json   记得住哪些文件夹（最近打开的在前）
##     user://fnaf_engine/settings.cfg    AI 的 base_url / key / 模型（**不进项目文件**，
##                                        项目文件夹可能被拷给别人，key 不能跟着走）
##
## 索引丢了不算数据丢了 —— 项目还在它自己的文件夹里，用「打开文件夹」找回来就行。
## 反过来，索引里那条**指到一个已经没有 project.json 的文件夹**（用户手动删了 / 挪走了），
## 列表里就自动摘掉，不报错。
##
## 记忆消除器（players_data.reset）**不动这些东西**：这是玩家的作品，不是存档。

const MODEL := preload("res://code/engine/eng_model.gd")
const STARTER := preload("res://code/engine/eng_starter.gd")

const ROOT := "user://fnaf_engine"
const INDEX := ROOT + "/projects.json"
const SETTINGS := ROOT + "/settings.cfg"
## 老版本（2026-09-07）把项目放这儿。第一次跑到时会把里面的项目登记进索引，
## **不搬文件** —— 搬了万一中途断电就两头都不全。
const LEGACY_PROJECTS := ROOT + "/projects"

const IMAGE_EXT: Array[String] = ["png", "jpg", "jpeg", "webp", "bmp", "tga", "svg"]
const AUDIO_EXT: Array[String] = ["ogg", "mp3", "wav"]
## 字体也是资源（用户令 2026-09-12「并且可以设置字体」）。做出来的是**网页**游戏，
## 所以认的是浏览器 @font-face 认的那几种；woff2 最小，ttf / otf 最常见。
const FONT_EXT: Array[String] = ["ttf", "otf", "woff", "woff2"]
## 编辑器里贴图最长边（省显存；导出用的是原文件，不受影响）
const MAX_TEX := 2048
const THUMB := 256

static var _tex: Dictionary = {}
static var _thumb: Dictionary = {}
static var _font: Dictionary = {}


static func globalize(path: String) -> String:
	return ProjectSettings.globalize_path(path)


static func ensure_dirs() -> void:
	DirAccess.make_dir_recursive_absolute(globalize(ROOT))


## 新建项目时**默认**摆在哪儿（对话框里预填的那一截，玩家可以改）。
## 系统的「文档」文件夹；拿不到就退回 user://。
static func default_root() -> String:
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if docs.is_empty():
		docs = globalize(ROOT)
	return docs.path_join("FNAF Engine")


## 项目 id **就是文件夹的绝对路径**。这三个函数留着是为了读起来清楚。
static func project_dir(id: String) -> String:
	return id


static func assets_dir(id: String) -> String:
	return id.path_join("assets")


static func project_file(id: String) -> String:
	return id.path_join("project.json")


static func export_dir(id: String) -> String:
	return id.path_join("export")


## 这个文件夹里有项目吗。
static func is_project_dir(dir: String) -> bool:
	return not dir.is_empty() and FileAccess.file_exists(project_file(dir))


# ================================================================ 索引
static func _index() -> Array:
	ensure_dirs()
	var out: Array = []
	var j: Variant = null
	if FileAccess.file_exists(INDEX):
		var f := FileAccess.open(INDEX, FileAccess.READ)
		if f != null:
			j = JSON.parse_string(f.get_as_text())
			f.close()
	if j is Array:
		for it in j:
			if it is String and not String(it).is_empty() and not out.has(it):
				out.append(String(it))
	return _adopt_legacy(out)


## 老版本那批（`user://fnaf_engine/projects/<pid>/`）登记进来。**只登记不搬家**。
static func _adopt_legacy(list: Array) -> Array:
	var d := DirAccess.open(LEGACY_PROJECTS)
	if d == null:
		return list
	var changed := false
	d.list_dir_begin()
	var n := d.get_next()
	while n != "":
		if d.current_is_dir() and not n.begins_with("."):
			var dir := globalize(LEGACY_PROJECTS + "/" + n)
			if is_project_dir(dir) and not list.has(dir):
				list.append(dir)
				changed = true
		n = d.get_next()
	d.list_dir_end()
	if changed:
		_write_index(list)
	return list


static func _write_index(list: Array) -> void:
	ensure_dirs()
	var f := FileAccess.open(INDEX, FileAccess.WRITE)
	if f == null:
		push_error("eng_store: 写不了 %s" % INDEX)
		return
	f.store_string(JSON.stringify(list, "\t"))
	f.close()


## 记住这个文件夹（已经在里面就提到最前 —— 列表按最近打开排）。
static func register(dir: String) -> void:
	if dir.is_empty():
		return
	var list := _index()
	list.erase(dir)
	list.push_front(dir)
	_write_index(list)


static func unregister(dir: String) -> void:
	var list := _index()
	if list.has(dir):
		list.erase(dir)
		_write_index(list)


# ================================================================ 项目
## 索引里那些还在的项目。**指到空处的条目顺手摘掉**。
static func list_projects() -> Array:
	var list := _index()
	var out: Array = []
	var alive: Array = []
	for dir in list:
		var d := String(dir)
		if not is_project_dir(d):
			continue
		alive.append(d)
		var p := _read_json(project_file(d))
		if p.is_empty():
			continue
		out.append({"id": d, "dir": d, "name": String(p.get("name", d.get_file())),
			"modified": String(p.get("modified", "")),
			"rooms": (p.get("rooms", {}) as Dictionary).size(),
			"toys": (p.get("toys", {}) as Dictionary).size()})
	if alive.size() != list.size():
		_write_index(alive)
	return out


static func load_project(dir: String) -> Dictionary:
	var p := _read_json(project_file(dir))
	if p.is_empty():
		return {}
	p["id"] = dir
	register(dir)
	MODEL.ensure(p)
	# 默认素材清单改过的话，旧清单里有、新清单里没有的那几个摘掉记号（eng_starter.prune）
	STARTER.prune(p)
	return p


static func save_project(p: Dictionary) -> bool:
	var dir := String(p.get("id", ""))
	if dir.is_empty():
		return false
	DirAccess.make_dir_recursive_absolute(assets_dir(dir))
	var f := FileAccess.open(project_file(dir), FileAccess.WRITE)
	if f == null:
		push_error("eng_store: 写不了 %s (%s)" % [project_file(dir), error_string(FileAccess.get_open_error())])
		return false
	f.store_string(JSON.stringify(p, "\t"))
	f.close()
	return true


## 在 `dir` 里建一个新项目。`dir` 不存在就建出来。
##
## **返回空字典 = 没建成**，理由三种：路径空、建不了文件夹、那儿已经有项目了
## （已经有项目的话不许覆盖 —— 调用方应该改成"打开"）。
static func create_project(name: String, lang := "zh", dir := "") -> Dictionary:
	if dir.is_empty():
		dir = unique_dir(default_root(), slug(name))
	if is_project_dir(dir):
		return {}
	if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
		return {}
	var p := MODEL.new_project(name, lang)
	p["id"] = dir
	DirAccess.make_dir_recursive_absolute(assets_dir(dir))
	# **每个新作品都自带一份默认素材**（用户令 2026-09-11），只进素材库、不装到任何槽上
	STARTER.install(p)
	if not save_project(p):
		return {}
	register(dir)
	return p


## `<root>/<base>` 没被占就用它，占了就 `<base> 2`、`<base> 3`…
static func unique_dir(root: String, base: String) -> String:
	if base.is_empty():
		base = "game"
	var dir := root.path_join(base)
	var n := 2
	while DirAccess.dir_exists_absolute(dir) or FileAccess.file_exists(dir):
		dir = root.path_join("%s %d" % [base, n])
		n += 1
		if n > 999:
			break
	return dir


## `wipe = false`（默认）只把它从列表里摘掉，**文件一个不动**；
## `wipe = true` 才连文件夹一起删。
##
## 玩家自己挑的文件夹里可能还放着别的东西（他自己的源图、笔记），
## 所以"删除"默认是"从列表移除" —— 真删要调用方显式点第二颗按钮。
static func delete_project(dir: String, wipe := false) -> void:
	if dir.is_empty():
		return
	unregister(dir)
	if wipe:
		rm_rf(dir)
	_tex.clear()
	_thumb.clear()


## 复制到 `dst`（不给就在同一层旁边找个没被占的名字）。
static func duplicate_project(dir: String, dst := "") -> Dictionary:
	var src := load_project(dir)
	if src.is_empty():
		return {}
	var en := String(src.get("lang", "zh")) == "en"
	var new_name := String(src["name"]) + (" copy" if en else " 副本")
	if dst.is_empty():
		dst = unique_dir(dir.get_base_dir(), slug(new_name))
	if is_project_dir(dst):
		return {}
	copy_tree(dir, dst)
	# 导出物不跟着复制 —— 那是上一份项目的产物，留着只会让人以为改动已经导出了
	rm_rf(export_dir(dst))
	src["id"] = dst
	src["name"] = new_name
	MODEL.touch(src)
	if not save_project(src):
		return {}
	register(dst)
	return src


# ================================================================ 资源
static func kind_of(path: String) -> String:
	var ext := path.get_extension().to_lower()
	if ext in IMAGE_EXT:
		return "image"
	if ext in AUDIO_EXT:
		return "audio"
	if ext in FONT_EXT:
		return "font"
	return ""


## 从磁盘任意位置导一个文件进项目。返回资源 id，"" = 失败（类型不认识 / 拷贝失败）。
static func import_asset(p: Dictionary, abs_path: String) -> String:
	var kind := kind_of(abs_path)
	if kind.is_empty():
		return ""
	var ext := abs_path.get_extension().to_lower()
	var aid := MODEL.next_id(p, "asset")
	var file := aid + "." + ext
	var dst := assets_dir(String(p["id"])).path_join(file)
	DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
	var err := DirAccess.copy_absolute(abs_path, dst)
	if err != OK:
		push_warning("eng_store: 拷不动 %s -> %s (%s)" % [abs_path, dst, error_string(err)])
		return ""
	var a := {"file": file, "name": abs_path.get_file(), "kind": kind, "w": 0, "h": 0}
	if kind == "image":
		var img := Image.new()
		if img.load(dst) == OK:
			a["w"] = img.get_width()
			a["h"] = img.get_height()
	p["assets"][aid] = a
	return aid


## 把内存里的 Image 存成 png 进项目（示例工程 / AI 生成的图都走这儿）。
static func import_image(p: Dictionary, img: Image, name := "image.png") -> String:
	if img == null or img.is_empty():
		return ""
	if img.is_compressed():
		img = img.duplicate()
		img.decompress()
	var aid := MODEL.next_id(p, "asset")
	var file := aid + ".png"
	var dst := assets_dir(String(p["id"])).path_join(file)
	DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
	if img.save_png(dst) != OK:
		return ""
	p["assets"][aid] = {"file": file, "name": name, "kind": "image", "w": img.get_width(),
		"h": img.get_height()}
	return aid


## 一段字节存成文件进项目（AI 返回的 png / 网上下载的音频）。
static func import_bytes(p: Dictionary, bytes: PackedByteArray, ext: String, name := "") -> String:
	ext = ext.to_lower().trim_prefix(".")
	var kind := kind_of("x." + ext)
	if kind.is_empty() or bytes.is_empty():
		return ""
	var aid := MODEL.next_id(p, "asset")
	var file := aid + "." + ext
	var dst := assets_dir(String(p["id"])).path_join(file)
	DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(bytes)
	f.close()
	var a := {"file": file, "name": name if not name.is_empty() else file, "kind": kind, "w": 0, "h": 0}
	if kind == "image":
		var img := Image.new()
		if img.load(dst) == OK:
			a["w"] = img.get_width()
			a["h"] = img.get_height()
	p["assets"][aid] = a
	return aid


static func asset_abs(p: Dictionary, aid: String) -> String:
	var a: Variant = p["assets"].get(aid)
	if a == null:
		return ""
	return assets_dir(String(p["id"])).path_join(String(a["file"]))


static func asset_kind(p: Dictionary, aid: String) -> String:
	var a: Variant = p["assets"].get(aid)
	return String(a["kind"]) if a != null else ""


static func asset_name(p: Dictionary, aid: String) -> String:
	var a: Variant = p["assets"].get(aid)
	return String(a["name"]) if a != null else aid


## 是不是项目自带的默认素材（eng_starter.gd）
static func is_starter(p: Dictionary, aid: String) -> bool:
	var a: Variant = p["assets"].get(aid)
	return a != null and not String((a as Dictionary).get("starter", "")).is_empty()


## 按磁盘上的绝对路径找登记过的资源 id（文档树里拖出来的是文件路径）。没登记过返回 ""。
static func aid_for_path(p: Dictionary, abs_path: String) -> String:
	var want := abs_path.replace("\\", "/")
	var base := assets_dir(String(p["id"])).replace("\\", "/")
	if not want.begins_with(base + "/"):
		return ""
	var rel := want.substr(base.length() + 1)
	for aid in (p["assets"] as Dictionary).keys():
		if String((p["assets"][aid] as Dictionary).get("file", "")) == rel:
			return String(aid)
	return ""


static func asset_size(p: Dictionary, aid: String) -> Vector2i:
	var a: Variant = p["assets"].get(aid)
	if a == null:
		return Vector2i.ZERO
	return Vector2i(int(a.get("w", 0)), int(a.get("h", 0)))


## 编辑器里用的贴图（最长边压到 MAX_TEX）。缓存；拿不到返回 null。
static func texture(p: Dictionary, aid: String) -> Texture2D:
	return _load_tex(p, aid, MAX_TEX, _tex)


## 缩略图（最长边 THUMB）。
static func thumb(p: Dictionary, aid: String) -> Texture2D:
	return _load_tex(p, aid, THUMB, _thumb)


## 缩略图已经在缓存里了吗（文档树拿它判断：在的当场贴，不在的排队慢慢出，别一帧解几十张图）
static func thumb_ready(p: Dictionary, aid: String) -> bool:
	return _thumb.has(String(p.get("id", "")) + "/" + aid)


static func _load_tex(p: Dictionary, aid: String, max_side: int, cache: Dictionary) -> Texture2D:
	if aid.is_empty() or asset_kind(p, aid) != "image":
		return null
	var key := String(p["id"]) + "/" + aid
	if cache.has(key):
		return cache[key]
	var path := asset_abs(p, aid)
	var img := Image.new()
	if path.is_empty() or img.load(path) != OK:
		cache[key] = null
		return null
	var w := img.get_width()
	var h := img.get_height()
	if maxi(w, h) > max_side:
		var s := float(max_side) / float(maxi(w, h))
		img.resize(maxi(1, int(w * s)), maxi(1, int(h * s)), Image.INTERPOLATE_BILINEAR)
	var t := ImageTexture.create_from_image(img)
	cache[key] = t
	return t


## 编辑器里预览用的字体（摆放台上那几块字照做出来的样子画）。缓存；拿不到返回 null。
##
## 只给**编辑器**看 —— 导出的游戏走 engine.js 的 @font-face，两边各认各的文件，
## 但读的是同一个资源 id，所以看到的和玩到的是同一套字。
static func font(p: Dictionary, aid: String) -> FontFile:
	if aid.is_empty() or asset_kind(p, aid) != "font":
		return null
	var key := String(p["id"]) + "/" + aid
	if _font.has(key):
		return _font[key]
	var path := asset_abs(p, aid)
	var f: FontFile = null
	if not path.is_empty() and FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			f = FontFile.new()
			# woff2 Godot 4 认（FreeType 带 woff2 支持），载不进去就当没这回事
			f.data = bytes
			if f.get_face_count() <= 0:
				f = null
	_font[key] = f
	return f


static func forget_textures() -> void:
	_tex.clear()
	_thumb.clear()
	_font.clear()


## 删掉没被任何地方引用的资源（文件 + 登记）。返回删了几个。
##
## **默认素材不删**（`starter` 记号，eng_starter.gd）：用户令 2026-09-11 它们「只放进素材库」，
## 本来就是一直没人用、等着被拖到槽上的；清一下就没了的话，素材库就白给了。
static func gc_assets(p: Dictionary) -> int:
	var refs := MODEL.referenced_assets(p)
	var n := 0
	for aid in (p["assets"] as Dictionary).keys():
		if refs.has(aid) or is_starter(p, aid):
			continue
		var path := asset_abs(p, aid)
		if not path.is_empty() and FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		p["assets"].erase(aid)
		n += 1
	return n


# ================================================================ 设置（AI）
static func settings_load() -> Dictionary:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	return {
		"base_url": String(cf.get_value("ai", "base_url", "https://api.openai.com/v1")),
		"key": String(cf.get_value("ai", "key", "")),
		"text_model": String(cf.get_value("ai", "text_model", "gpt-4o-mini")),
		"image_model": String(cf.get_value("ai", "image_model", "gpt-image-1")),
		"image_size": String(cf.get_value("ai", "image_size", "1536x1024")),
	}


static func settings_save(d: Dictionary) -> void:
	ensure_dirs()
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	for k in d.keys():
		cf.set_value("ai", k, d[k])
	cf.save(SETTINGS)


## 四块面板的分隔条拖到哪儿了（Unity 那种版面，用户令 2026-09-08）。
##
## 跟 AI 那几项**分开一节存**：`settings_load()` 返回的是写死的那五个键，
## 往里塞别的东西读不回来。
static func layout_load() -> Dictionary:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	var out := {}
	if cf.has_section("layout"):
		for k in cf.get_section_keys("layout"):
			out[k] = cf.get_value("layout", k)
	return out


static func layout_save(d: Dictionary) -> void:
	ensure_dirs()
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	for k in d.keys():
		cf.set_value("layout", k, d[k])
	cf.save(SETTINGS)


## 「重置布局」—— 忘掉存的位置，下次进来重新按默认量。
static func layout_clear() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) != OK:
		return
	if cf.has_section("layout"):
		cf.erase_section("layout")
		cf.save(SETTINGS)


# ================================================================ 文件小工具
static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var j: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return j if j is Dictionary else {}


## 项目名 -> 能当文件夹名的字符串（导出目录用）。汉字保留，别的怪字符换下划线。
static func slug(name: String) -> String:
	var out := ""
	for i in name.length():
		var c := name.unicode_at(i)
		var ch := name[i]
		if ch.is_valid_identifier() or (c >= 0x4E00 and c <= 0x9FFF) or ch == "-" or ch == "." or ch == " ":
			out += ch if ch != " " else "_"
		else:
			out += "_"
	out = out.strip_edges().trim_prefix(".")
	if out.is_empty():
		out = "game"
	return out.substr(0, 40)


static func rm_rf(abs: String) -> void:
	if not DirAccess.dir_exists_absolute(abs):
		return
	var d := DirAccess.open(abs)
	if d == null:
		return
	d.list_dir_begin()
	var n := d.get_next()
	while n != "":
		if n != "." and n != "..":
			var child := abs.path_join(n)
			if d.current_is_dir():
				rm_rf(child)
			else:
				DirAccess.remove_absolute(child)
		n = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(abs)


static func copy_tree(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	var d := DirAccess.open(src)
	if d == null:
		return
	d.list_dir_begin()
	var n := d.get_next()
	while n != "":
		if n != "." and n != "..":
			if d.current_is_dir():
				copy_tree(src.path_join(n), dst.path_join(n))
			else:
				DirAccess.copy_absolute(src.path_join(n), dst.path_join(n))
		n = d.get_next()
	d.list_dir_end()
