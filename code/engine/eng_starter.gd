extends RefCounted

## 制作引擎的**默认素材** —— 每个新作品建出来就自带一份
## （用户令 2026-09-11：「生成一些默认素材 每个项目创建都自带这些素材」）。
##
## 追问之后定下的三条（同一天）：
##
##   · 四类：主菜单字图 / 场景图 / 玩偶图 / 声音
##   · 场景和玩偶用**本作现成的渲染图**
##   · **只放进素材库，不装上**：文档树里看得见（eng_files.gd），要用就拖到槽上；
##     「清理没人用的」**不删**它们（eng_store.gc_assets 看 `starter` 记号跳过）
##
## ## 源头
##
## `res://engine_web/starter/` —— 由 `art/script/gen_engine_starter.py` 生成，
## 清单是同目录的 `starter.json`（每条：file / group / kind / zh / en / for_zh / for_en / w / h / loop）。
## 那些文件的 .import 全是 `importer="keep"`：不导入、导出 exe 时原样打包，
## 所以编辑器里和 exe 里 FileAccess 读到的都是原字节（脚本文件头有细说）。
##
## ## 装进项目长什么样
##
##     <项目>/assets/starter/<group>/<文件名>        文件（原样拷）
##     p.assets[aid] = {file: "starter/<group>/<文件名>", name: 按项目语言的名字,
##                      kind, w, h, starter: "<group>"}
##
## `starter` 记号就是 group 名（menu / scenes / toys / sounds）：文档树拿它分组，
## gc 拿它跳过，「素材管理与默认素材」那张表拿它把「没人用」换成「默认素材」。
##
## **不依赖 eng_store.gd**（它反过来 preload 这里）：两边互相 preload 在 GDScript 里
## 容易解析不出来，路径就在这里自己拼（跟 eng_store.assets_dir 一样是 `<id>/assets`）。

const MODEL := preload("res://code/engine/eng_model.gd")

const SRC := "res://engine_web/starter"
const MANIFEST := SRC + "/starter.json"
## 装进项目 assets/ 底下的哪一层
const SUB := "starter"
## 分组的显示名（文档树的文件夹 / 预览里「它是什么」）
const GROUP_KEY := {"menu": "FE_ST_MENU", "scenes": "FE_ST_SCENES", "toys": "FE_ST_TOYS",
	"sounds": "FE_ST_SOUNDS"}

static var _man: Dictionary = {}
static var _by_file: Dictionary = {}


static func manifest() -> Dictionary:
	if _man.is_empty() and FileAccess.file_exists(MANIFEST):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
		if j is Dictionary:
			_man = j
			for e in _man.get("files", []):
				if e is Dictionary:
					_by_file[SUB + "/" + String(e["file"])] = e
	return _man


static func entries() -> Array:
	return manifest().get("files", []) as Array


static func groups() -> Array:
	return manifest().get("groups", ["menu", "scenes", "toys", "sounds"]) as Array


## 清单里那一条（按项目里登记的 file 查，比如 "starter/menu/btn_start_zh.png"）。没有返回 {}。
static func entry_for(file: String) -> Dictionary:
	manifest()
	return _by_file.get(file, {})


## 「适合放在哪」那句话（按**界面**语言，不按项目语言 —— 这是说给正在用编辑器的人听的）。
static func hint(file: String) -> String:
	var e := entry_for(file)
	if e.is_empty():
		return ""
	var en := TranslationServer.get_locale().begins_with("en")
	return String(e.get("for_en" if en else "for_zh", ""))


## 文档树里那一行的短名（按界面语言）。左边那列只有三百来宽，「按钮字 · 开始游戏」放不下，
## 而树里已经有「默认素材 / 主菜单」两层文件夹说明它是什么了。清单里没有就返回 ""（用登记名）。
static func tree_label(file: String) -> String:
	var e := entry_for(file)
	if e.is_empty():
		return ""
	var en := TranslationServer.get_locale().begins_with("en")
	return String(e.get("tree_en" if en else "tree_zh", ""))


## 这个项目里有几个默认素材登记着（给「放入默认素材」那颗按钮判断要不要亮）。
static func count_in(p: Dictionary) -> int:
	var n := 0
	for aid in (p.get("assets", {}) as Dictionary).keys():
		if not String((p["assets"][aid] as Dictionary).get("starter", "")).is_empty():
			n += 1
	return n


## 还差几个没装（老项目 / 玩家删过文件）
static func missing_in(p: Dictionary) -> int:
	var have := {}
	for aid in (p.get("assets", {}) as Dictionary).keys():
		have[String((p["assets"][aid] as Dictionary).get("file", ""))] = true
	var n := 0
	for e in entries():
		if not have.has(SUB + "/" + String(e["file"])):
			n += 1
	return n


## 清单里已经没有的默认素材：**摘掉 `starter` 记号**，变回普通资源。返回摘了几个。
##
## 默认素材改过（2026-09-11 用户令「删除灯按钮 不需要灯」撤了开灯图 / 灯按钮图标 / 开关灯声），
## 用旧清单建的作品里那几个还挂着 starter 记号 —— 挂着就「清理没人用的」清不掉、文档树里还归在
## 「默认素材」底下。摘了记号就是普通的没人用的文件，清理照常收走。**文件不在这里删**：
## 万一玩家已经把它拖到哪个槽上用了，删文件就是弄坏作品。打开项目时调（eng_store.load_project）。
static func prune(p: Dictionary) -> int:
	if entries().is_empty():
		return 0            # 清单读不到（exe 里文件丢了之类）就别动 —— 不然全部摘光
	var n := 0
	for aid in (p.get("assets", {}) as Dictionary).keys():
		var a: Dictionary = p["assets"][aid]
		if String(a.get("starter", "")).is_empty():
			continue
		if entry_for(String(a.get("file", ""))).is_empty():
			a.erase("starter")
			n += 1
	return n


## 装进项目：拷文件 + 登记。返回新装了几个。
##
## **已经登记过的跳过**（按 file 认），所以重复调不会装两份 —— 老项目补一份也走这儿。
## 文件已经在磁盘上（登记丢了）就不再拷，只补登记。
## 名字按**项目语言**取：它是存进项目里的数据，跟导出的游戏一个语言。
static func install(p: Dictionary) -> int:
	var id := String(p.get("id", ""))
	if id.is_empty():
		return 0
	var lang := "en" if String(p.get("lang", "zh")) == "en" else "zh"
	var have := {}
	for aid in (p["assets"] as Dictionary).keys():
		have[String((p["assets"][aid] as Dictionary).get("file", ""))] = true
	var n := 0
	for e in entries():
		var file := SUB + "/" + String(e["file"])
		if have.has(file):
			continue
		var dst := id.path_join("assets").path_join(file)
		if not FileAccess.file_exists(dst):
			var bytes := FileAccess.get_file_as_bytes(SRC + "/" + String(e["file"]))
			if bytes.is_empty():
				push_warning("eng_starter: 读不到 %s" % String(e["file"]))
				continue
			DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
			var f := FileAccess.open(dst, FileAccess.WRITE)
			if f == null:
				push_warning("eng_starter: 写不了 %s" % dst)
				continue
			f.store_buffer(bytes)
			f.close()
		var aid := MODEL.next_id(p, "asset")
		p["assets"][aid] = {"file": file, "name": String(e.get(lang, e["file"])),
			"kind": String(e["kind"]), "w": int(e.get("w", 0)), "h": int(e.get("h", 0)),
			"starter": String(e["group"])}
		have[file] = true
		n += 1
	return n
