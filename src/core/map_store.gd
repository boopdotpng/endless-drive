class_name MapStore
extends RefCounted
## Resolves map data across res://data, user://data, and sidecar <exe>/data,
## and handles optional on-demand map pack downloads from GitHub Releases.

const MANIFEST_PATH := "res://data_manifest.json"
const USER_DATA_ROOT := "user://data"

## Maps each playable mode to its downloadable pack ID ("" = built-in procedural, always installed).
const MODE_PACK := {
	"lot": "",
	"highway": "",
	"city": "",
	"manhattan": "manhattan",
	"charlotte": "charlotte",
	"miami": "miami",
	"miami_city": "miami",
	"valley": "valley",
	"dubai": "dubai",
	"vegas": "vegas",
	"tokyo": "tokyo",
	"sf": "sf",
	"london": "london",
	"paris": "paris",
	"riviera": "riviera",
	"hong_kong": "hong_kong",
	"cape_town": "cape_town",
	"rio": "rio",
	"sydney": "sydney",
	"pch": "pch",
	"keys": "keys",
	"blue_ridge": "blue_ridge",
	"alps": "alps",
}

## Relative sentinel file inside data/ that proves a pack is completely installed.
const PACK_SENTINEL := {
	"manhattan": "manhattan/tiles.bin",
	"charlotte": "charlotte/tiles.bin",
	"miami": "miami/tiles.bin",
	"valley": "valley/tiles.bin",
	"dubai": "dubai/tiles.bin",
	"vegas": "vegas/tiles.bin",
	"tokyo": "tokyo/tiles.bin",
	"sf": "sf/tiles.bin",
	"london": "london/tiles.bin",
	"paris": "paris/tiles.bin",
	"riviera": "riviera/tiles.bin",
	"hong_kong": "hong_kong/tiles.bin",
	"cape_town": "cape_town/tiles.bin",
	"rio": "rio/tiles.bin",
	"sydney": "sydney/tiles.bin",
	"pch": "routes/pch/route.bin",
	"keys": "routes/keys/route.bin",
	"blue_ridge": "routes/blue_ridge/route.bin",
	"alps": "alps/route.bin",
}

static var _manifest: Dictionary = {}
static var _manifest_loaded := false
static var _installed_cache: Dictionary = {}
static var _active_job: _DownloadJob = null
static var _queue: Array[String] = []
static var _queue_total := 0
static var _queue_done := 0
static var _queue_host: Node = null
static var _queue_cb: Callable = Callable()


static func pack_for(mode: String) -> String:
	return str(MODE_PACK.get(mode, ""))


static func _search_roots() -> Array[String]:
	var roots: Array[String] = ["res://data", USER_DATA_ROOT]
	var exe_dir := OS.get_executable_path().get_base_dir()
	if exe_dir != "":
		roots.append(exe_dir.path_join("data"))
		# macOS .app bundle: check sibling data/ next to Endless Drive.app (and parent folder for dist/).
		if exe_dir.ends_with(".app/Contents/MacOS"):
			var app_parent := exe_dir.get_base_dir().get_base_dir().get_base_dir()
			roots.append(app_parent.path_join("data"))
			roots.append(app_parent.get_base_dir().path_join("data"))
	return roots


static func _rel_from_data(path: String) -> String:
	var p := path
	if p.begins_with("res://data/"):
		return p.substr("res://data/".length())
	if p == "res://data":
		return ""
	if p.begins_with("user://data/"):
		return p.substr("user://data/".length())
	if p.begins_with("data/"):
		return p.substr("data/".length())
	return ""


## Resolves a file path like "res://data/tokyo/trains.json" across res://data, user://data, and sidecar data/.
static func resolve(path: String) -> String:
	var rel := _rel_from_data(path)
	if rel == "":
		return path
	for root: String in _search_roots():
		var candidate := root.path_join(rel)
		if FileAccess.file_exists(candidate):
			return candidate
	return path


## Resolves a pack directory like "res://data/tokyo" or "res://data/routes/pch".
static func resolve_dir(dir_path: String) -> String:
	var clean := dir_path.trim_suffix("/")
	var rel := _rel_from_data(clean)
	if rel == "":
		return dir_path
	var probes: Array[String] = ["meta.json", "route.json", "faces.json", "tiles.bin", "route.bin"]
	for root: String in _search_roots():
		var cand_dir := root.path_join(rel)
		for probe: String in probes:
			if FileAccess.file_exists(cand_dir.path_join(probe)):
				return cand_dir + ("/" if dir_path.ends_with("/") else "")
		if DirAccess.dir_exists_absolute(cand_dir):
			return cand_dir + ("/" if dir_path.ends_with("/") else "")
	return dir_path


## Returns true if the world mode's data is available locally (procedural modes are always true).
static func is_installed(mode: String) -> bool:
	var pack_id := pack_for(mode)
	if pack_id == "":
		return true
	if _installed_cache.has(pack_id):
		return bool(_installed_cache[pack_id])
	var sentinel: String = str(PACK_SENTINEL.get(pack_id, pack_id + "/tiles.bin"))
	var found := false
	for root: String in _search_roots():
		if FileAccess.file_exists(root.path_join(sentinel)):
			found = true
			break
	_installed_cache[pack_id] = found
	return found


static func clear_cache() -> void:
	_installed_cache.clear()


static func load_manifest() -> Dictionary:
	if _manifest_loaded:
		return _manifest
	_manifest_loaded = true
	if FileAccess.file_exists(MANIFEST_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
		if parsed is Dictionary:
			_manifest = parsed
	return _manifest


static func pack_info(mode: String) -> Dictionary:
	var pack_id := pack_for(mode)
	if pack_id == "":
		return {}
	var m := load_manifest()
	var packs: Dictionary = m.get("packs", {})
	var info: Dictionary = packs.get(pack_id, {})
	if info.is_empty():
		return {"id": pack_id, "size_mb": 0.0, "url": ""}
	var out := info.duplicate()
	out["id"] = pack_id
	var base_url := OS.get_environment("ENDLESS_DRIVE_MAPS_URL").strip_edges()
	if base_url == "":
		base_url = str(m.get("base_url", "")).strip_edges()
	if base_url != "" and out.has("archive"):
		out["url"] = base_url.trim_suffix("/") + "/" + str(out.archive)
	else:
		out["url"] = str(out.get("url", ""))
	return out


static func is_downloading(mode := "") -> bool:
	if _active_job == null or not is_instance_valid(_active_job):
		return false
	if mode == "":
		return true
	var pid := pack_for(mode)
	return _active_job.pack_id == pid or pid in _queue


static func is_downloading_all() -> bool:
	return _queue_total > 1 and is_downloading()


static func missing_packs() -> Array[String]:
	var m := load_manifest()
	var packs: Dictionary = m.get("packs", {})
	var out: Array[String] = []
	for pid: String in packs.keys():
		if not is_pack_installed(pid):
			out.append(pid)
	out.sort_custom(func(a: String, b: String) -> bool:
		return float(packs[a].get("size_mb", 0.0)) < float(packs[b].get("size_mb", 0.0)))
	return out


static func is_pack_installed(pack_id: String) -> bool:
	if pack_id == "":
		return true
	if _installed_cache.has(pack_id):
		return bool(_installed_cache[pack_id])
	var sentinel: String = str(PACK_SENTINEL.get(pack_id, pack_id + "/tiles.bin"))
	var found := false
	for root: String in _search_roots():
		if FileAccess.file_exists(root.path_join(sentinel)):
			found = true
			break
	_installed_cache[pack_id] = found
	return found


static func missing_size_mb() -> float:
	var m := load_manifest()
	var packs: Dictionary = m.get("packs", {})
	var tot := 0.0
	for pid: String in missing_packs():
		tot += float(packs[pid].get("size_mb", 0.0))
	return tot


static func installed_mode_count(modes: Array) -> int:
	var n := 0
	for m: Variant in modes:
		if is_installed(str(m)):
			n += 1
	return n


static func download_progress() -> float:
	if _active_job == null or not is_instance_valid(_active_job):
		return 0.0
	if _queue_total > 1:
		return clampf((float(_queue_done) + _active_job.progress) / float(_queue_total), 0.0, 1.0)
	return _active_job.progress


static func download_status() -> String:
	if _active_job == null or not is_instance_valid(_active_job):
		return ""
	if _queue_total > 1:
		return "(%d/%d) %s" % [_queue_done + 1, _queue_total, _active_job.status]
	return _active_job.status


static func format_size(size_mb: float) -> String:
	if size_mb <= 0.1:
		return ""
	if size_mb >= 1024.0:
		return "%.1f GB" % (size_mb / 1024.0)
	if size_mb >= 100.0:
		return "%d MB" % roundi(size_mb)
	return "%.0f MB" % maxf(1.0, size_mb)


static func cancel_download() -> void:
	_queue.clear()
	_queue_total = 0
	_queue_done = 0
	_queue_host = null
	_queue_cb = Callable()
	if _active_job != null and is_instance_valid(_active_job):
		_active_job.cancel()
		_active_job = null


## Downloads every uninstalled map pack sequentially in-game (smallest first).
static func start_download_all(host: Node, on_done: Callable = Callable()) -> bool:
	if is_downloading():
		return false
	var list := missing_packs()
	if list.is_empty():
		if on_done.is_valid():
			on_done.call("", true, "All maps are already installed")
		return false
	_queue = list.duplicate()
	_queue_total = _queue.size()
	_queue_done = 0
	_queue_host = host
	_queue_cb = on_done
	return _pump_queue()


static func _pump_queue() -> bool:
	if _queue.is_empty() or _queue_host == null or not is_instance_valid(_queue_host):
		var done_cb := _queue_cb
		var count := _queue_done
		_queue.clear()
		_queue_total = 0
		_queue_done = 0
		_queue_host = null
		_queue_cb = Callable()
		if done_cb.is_valid():
			done_cb.call("", true, "Installed %d map pack%s" % [count, "" if count == 1 else "s"])
		return false
	var next_pack: String = _queue.pop_front()
	return _start_pack_download(_queue_host, next_pack, func(pid: String, ok: bool, msg: String) -> void:
		if not ok:
			var cb := _queue_cb
			_queue.clear()
			_queue_total = 0
			_queue_done = 0
			_queue_host = null
			_queue_cb = Callable()
			if cb.is_valid():
				cb.call(pid, false, msg)
			return
		_queue_done += 1
		_pump_queue())


## Begins an async download + SHA-256 verify + background ZIP extraction into user://data/.
## `on_done` receives `(pack_id: String, ok: bool, message: String)`.
static func start_download(host: Node, mode: String, on_done: Callable = Callable()) -> bool:
	if is_installed(mode):
		if on_done.is_valid():
			on_done.call(pack_for(mode), true, "Already installed")
		return false
	if is_downloading():
		return false
	_queue.clear()
	_queue_total = 1
	_queue_done = 0
	return _start_pack_download(host, pack_for(mode), func(pid: String, ok: bool, msg: String) -> void:
		_queue_total = 0
		_queue_done = 0
		if on_done.is_valid():
			on_done.call(pid, ok, msg))


static func _start_pack_download(host: Node, pack_id: String, on_done: Callable = Callable()) -> bool:
	var info := pack_info(pack_id)
	var url: String = str(info.get("url", ""))
	if url == "" or url.contains("OWNER/"):
		if on_done.is_valid():
			on_done.call(pack_id, false, "Configure base_url in data_manifest.json")
		return false
	var job := _DownloadJob.new()
	job.pack_id = pack_id
	job.url = url
	job.expected_sha256 = str(info.get("sha256", "")).to_lower()
	job.expected_bytes = int(info.get("archive_bytes", 0))
	job.on_done = on_done
	host.add_child(job)
	_active_job = job
	return true


class _DownloadJob extends Node:
	var pack_id := ""
	var url := ""
	var expected_sha256 := ""
	var expected_bytes := 0
	var on_done: Callable
	var progress := 0.0
	var status := "Connecting..."

	var _http: HTTPRequest
	var _tmp_zip := ""
	var _extract_task := -1
	var _extract_ok := false
	var _extract_err := ""

	func _ready() -> void:
		begin()

	func begin() -> void:
		DirAccess.make_dir_recursive_absolute(USER_DATA_ROOT)
		_tmp_zip = USER_DATA_ROOT.path_join("_tmp_%s.zip" % pack_id)
		if FileAccess.file_exists(_tmp_zip):
			DirAccess.remove_absolute(_tmp_zip)
		_http = HTTPRequest.new()
		_http.download_file = _tmp_zip
		_http.download_chunk_size = 262144
		_http.max_redirects = 8
		_http.use_threads = true
		_http.request_completed.connect(_on_http_done)
		add_child(_http)
		var err := _http.request(url)
		if err != OK:
			_finish(false, "Download request failed (%d)" % err)

	func cancel() -> void:
		if _http != null:
			_http.cancel_request()
		if _extract_task >= 0:
			WorkerThreadPool.wait_for_task_completion(_extract_task)
			_extract_task = -1
		if _tmp_zip != "" and FileAccess.file_exists(_tmp_zip):
			DirAccess.remove_absolute(_tmp_zip)
		queue_free()

	func _process(_dt: float) -> void:
		if _http != null and _extract_task < 0:
			var got := _http.get_downloaded_bytes()
			var tot := _http.get_body_size()
			if tot <= 0:
				tot = expected_bytes
			if tot > 0:
				progress = clampf(float(got) / float(tot) * 0.85, 0.0, 0.85)
				status = "Downloading %s (%.0f / %.0f MB)" % [pack_id.capitalize(), got / 1048576.0, tot / 1048576.0]
			elif got > 0:
				status = "Downloading %s (%.1f MB)" % [pack_id.capitalize(), got / 1048576.0]
		elif _extract_task >= 0 and WorkerThreadPool.is_task_completed(_extract_task):
			WorkerThreadPool.wait_for_task_completion(_extract_task)
			_extract_task = -1
			if FileAccess.file_exists(_tmp_zip):
				DirAccess.remove_absolute(_tmp_zip)
			MapStore.clear_cache()
			_finish(_extract_ok, "Installed %s" % pack_id.capitalize() if _extract_ok else _extract_err)

	func _on_http_done(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
		if result != HTTPRequest.RESULT_SUCCESS or code < 200 or code >= 300:
			if FileAccess.file_exists(_tmp_zip):
				DirAccess.remove_absolute(_tmp_zip)
			_finish(false, "Download failed (HTTP %d)" % code)
			return
		progress = 0.88
		status = "Verifying & extracting..."
		_extract_task = WorkerThreadPool.add_task(_extract_worker)

	func _extract_worker() -> void:
		if expected_sha256 != "":
			var actual := FileAccess.get_sha256(_tmp_zip).to_lower()
			if actual != expected_sha256:
				_extract_ok = false
				_extract_err = "Checksum mismatch for %s" % pack_id
				return
		var zr := ZIPReader.new()
		var err := zr.open(_tmp_zip)
		if err != OK:
			_extract_ok = false
			_extract_err = "Could not open zip archive (%d)" % err
			return
		var files := zr.get_files()
		for rel: String in files:
			if rel.ends_with("/"):
				continue
			# Guard against path traversal in untrusted archives.
			var clean := rel.replace("\\", "/")
			if clean.begins_with("/") or clean.contains(".."):
				zr.close()
				_extract_ok = false
				_extract_err = "Unsafe path in archive: " + rel
				return
			if clean.begins_with("data/"):
				clean = clean.substr(5)
			var dst := USER_DATA_ROOT.path_join(clean)
			DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
			var buf := zr.read_file(rel)
			var out := FileAccess.open(dst, FileAccess.WRITE)
			if out == null:
				zr.close()
				_extract_ok = false
				_extract_err = "Failed writing " + dst
				return
			out.store_buffer(buf)
			out.close()
		zr.close()
		_extract_ok = true

	func _finish(ok: bool, msg: String) -> void:
		if MapStore._active_job == self:
			MapStore._active_job = null
		if on_done.is_valid():
			on_done.call(pack_id, ok, msg)
		queue_free()
