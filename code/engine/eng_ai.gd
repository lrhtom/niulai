extends Node

## AI 生成（用户令：「可以填写 api key AI 生成」）
##
## 走 **OpenAI 兼容**接口（base_url + key + 模型名都在设置页，存 settings.cfg）：
##
##     文本  POST {base}/chat/completions      -> choices[0].message.content
##     图片  POST {base}/images/generations    -> data[i].b64_json（或 url，再拉一次）
##
## base_url 里带 anthropic.com 的话，文本改走 Anthropic 的 /messages
## （x-api-key + anthropic-version），图片那家没有，直接报「不支持」。
##
## 一次只跑一个请求（_busy）：图片一张几十秒，叠着发只会把额度烧掉。
## 回调签名：文本 `cb(text: String, err: String)`；图片 `cb(pngs: Array, err: String)`，
## err 非空就是失败原因（已经是给人看的句子，界面直接 say 出去）。

const STORE := preload("res://code/engine/eng_store.gd")

const TIMEOUT_TEXT := 60.0
const TIMEOUT_IMAGE := 180.0

var _busy := false


func busy() -> bool:
	return _busy


func _settings() -> Dictionary:
	return STORE.settings_load()


func _is_anthropic(base: String) -> bool:
	return base.findn("anthropic.com") >= 0


func gen_text(prompt: String, cb: Callable) -> void:
	var S := _settings()
	var key := String(S["key"])
	var base := String(S["base_url"]).trim_suffix("/")
	if key.is_empty():
		cb.call("", tr("FE_AI_NO_KEY"))
		return
	if _busy:
		cb.call("", tr("FE_AI_BUSY"))
		return
	var url: String
	var headers := PackedStringArray(["Content-Type: application/json"])
	var body: Dictionary
	if _is_anthropic(base):
		url = base + "/messages"
		headers.append("x-api-key: " + key)
		headers.append("anthropic-version: 2023-06-01")
		body = {"model": String(S["text_model"]), "max_tokens": 1024,
			"messages": [{"role": "user", "content": prompt}]}
	else:
		url = base + "/chat/completions"
		headers.append("Authorization: Bearer " + key)
		body = {"model": String(S["text_model"]),
			"messages": [{"role": "user", "content": prompt}], "temperature": 0.9}
	_post(url, headers, body, TIMEOUT_TEXT, func(ok: bool, code: int, j: Variant, raw: String):
		if not ok or not (j is Dictionary):
			cb.call("", _http_err(code, raw))
			return
		var txt := ""
		if j.has("choices"):
			var ch: Array = j["choices"]
			if not ch.is_empty() and ch[0] is Dictionary and ch[0].has("message"):
				txt = String(ch[0]["message"].get("content", ""))
		elif j.has("content"):
			for part in j["content"]:
				if part is Dictionary and part.get("type", "") == "text":
					txt += String(part.get("text", ""))
		if txt.is_empty():
			cb.call("", _api_err(j, raw))
		else:
			cb.call(txt, ""))


func gen_images(prompt: String, n: int, cb: Callable) -> void:
	var S := _settings()
	var key := String(S["key"])
	var base := String(S["base_url"]).trim_suffix("/")
	if key.is_empty():
		cb.call([], tr("FE_AI_NO_KEY"))
		return
	if _is_anthropic(base):
		cb.call([], tr("FE_AI_NO_IMAGES_HERE"))
		return
	if _busy:
		cb.call([], tr("FE_AI_BUSY"))
		return
	var model := String(S["image_model"])
	var body := {"model": model, "prompt": prompt, "n": clampi(n, 1, 4), "size": String(S["image_size"])}
	if model.begins_with("dall-e"):
		body["response_format"] = "b64_json"
		if model == "dall-e-3":
			body["n"] = 1
	var headers := PackedStringArray(["Content-Type: application/json", "Authorization: Bearer " + key])
	_post(base + "/images/generations", headers, body, TIMEOUT_IMAGE,
		func(ok: bool, code: int, j: Variant, raw: String):
			if not ok or not (j is Dictionary) or not j.has("data"):
				cb.call([], _http_err(code, raw) if not (j is Dictionary) else _api_err(j, raw))
				return
			var pngs: Array = []
			var urls: Array = []
			for item in j["data"]:
				if not (item is Dictionary):
					continue
				if item.has("b64_json") and not String(item["b64_json"]).is_empty():
					pngs.append(Marshalls.base64_to_raw(String(item["b64_json"])))
				elif item.has("url"):
					urls.append(String(item["url"]))
			if urls.is_empty():
				cb.call(pngs, "" if not pngs.is_empty() else tr("FE_AI_EMPTY"))
			else:
				_download_all(urls, pngs, cb))


## 有些服务只回 url，不回 base64 —— 挨个拉下来。
func _download_all(urls: Array, acc: Array, cb: Callable) -> void:
	if urls.is_empty():
		cb.call(acc, "" if not acc.is_empty() else tr("FE_AI_EMPTY"))
		return
	var url := String(urls.pop_front())
	var req := HTTPRequest.new()
	req.timeout = TIMEOUT_IMAGE
	add_child(req)
	req.request_completed.connect(func(_r: int, code: int, _h: PackedStringArray, body: PackedByteArray):
		req.queue_free()
		if code == 200 and not body.is_empty():
			acc.append(body)
		_download_all(urls, acc, cb))
	if req.request(url) != OK:
		req.queue_free()
		_download_all(urls, acc, cb)


func _post(url: String, headers: PackedStringArray, body: Dictionary, timeout: float, cb: Callable) -> void:
	var req := HTTPRequest.new()
	req.timeout = timeout
	add_child(req)
	_busy = true
	req.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, raw: PackedByteArray):
		_busy = false
		req.queue_free()
		var text := raw.get_string_from_utf8()
		var j: Variant = JSON.parse_string(text) if not text.is_empty() else null
		cb.call(result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300, code, j, text))
	var err := req.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		_busy = false
		req.queue_free()
		cb.call(false, 0, null, error_string(err))


func _http_err(code: int, raw: String) -> String:
	if code == 0:
		return tr("FE_AI_NET_FAIL") + "  " + raw.left(120)
	var j: Variant = JSON.parse_string(raw)
	if j is Dictionary:
		return _api_err(j, raw)
	return "HTTP %d  %s" % [code, raw.left(160)]


func _api_err(j: Dictionary, raw: String) -> String:
	if j.has("error"):
		var e: Variant = j["error"]
		if e is Dictionary and e.has("message"):
			return String(e["message"]).left(200)
		return str(e).left(200)
	return raw.left(160)
