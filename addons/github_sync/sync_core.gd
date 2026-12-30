@tool
extends Node

# Downloads the repository as a zip and brings the project folder in line with it:
# new files are added, changed files are overwritten, files that were removed from
# the repository (and were put here by an earlier sync) are deleted.
# The editor plugin (plugin.gd) is the UI; this file has no editor dependencies,
# so it can also be tested from a plain script.

signal progress(text: String)

var repo := "ali090/Thunder-Counter"
var branch := "main"
var base_dir := "res://"
var state_path := "res://addons/github_sync/state.json"
var zip_path := "user://github_sync_download.zip"

const USER_AGENT := "User-Agent: godot-github-sync"


func sync() -> Dictionary:
	var result := {"ok": false, "message": "", "added": 0, "changed": 0, "removed": 0,
		"unchanged": 0, "restart": false}
	var state := _load_state()

	progress.emit("Checking GitHub...")
	var sha := await _get_latest_sha()
	if sha != "" and sha == str(state.get("sha", "")):
		result["ok"] = true
		result["message"] = "Already up to date."
		return result

	progress.emit("Downloading...")
	var err := await _download_zip()
	if err != "":
		result["message"] = err
		if sha == "":
			result["message"] += "\n(Version check: %s)" % _last_error
		return result

	progress.emit("Updating files...")
	var zr := ZIPReader.new()
	if zr.open(zip_path) != OK:
		result["message"] = "The downloaded file is not a valid zip."
		return result

	var written: Array = []
	var failed := 0
	for f in zr.get_files():
		if f.ends_with("/"):
			continue
		var slash := f.find("/")
		if slash < 0:
			continue
		var rel := f.substr(slash + 1)
		if rel == "" or _is_skipped(rel):
			continue
		written.append(rel)
		var data := zr.read_file(f)
		var dest := base_dir.path_join(rel)
		var existed := FileAccess.file_exists(dest)
		if existed and FileAccess.get_file_as_bytes(dest) == data:
			result["unchanged"] += 1
			continue
		DirAccess.make_dir_recursive_absolute(dest.get_base_dir())
		var fa := FileAccess.open(dest, FileAccess.WRITE)
		if fa == null:
			failed += 1
			continue
		fa.store_buffer(data)
		fa.close()
		if existed:
			result["changed"] += 1
		else:
			result["added"] += 1
		if existed and rel == "project.godot":
			result["restart"] = true
	zr.close()
	DirAccess.remove_absolute(zip_path)

	# Remove files that earlier syncs wrote and the repository no longer has
	var old_files: Array = state.get("files", [])
	for rel in old_files:
		if not written.has(rel):
			var path := base_dir.path_join(str(rel))
			if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) == OK:
				result["removed"] += 1

	if failed > 0:
		result["message"] = "%d files could not be written (storage permission?). Nothing was marked as synced." % failed
		return result

	_save_state({"sha": sha, "files": written})
	result["ok"] = true
	result["message"] = "Updated: %d changed, %d new, %d removed, %d unchanged." % [
		result["changed"], result["added"], result["removed"], result["unchanged"]]
	if result["restart"]:
		result["message"] += "\nproject.godot changed: close and reopen the project to apply it."
	return result


func _is_skipped(rel: String) -> bool:
	return rel.begins_with(".git/") or rel.begins_with(".godot/") \
		or rel.begins_with("addons/github_sync/")


var _last_error := ""


func _describe(res: Array) -> String:
	return "result=%s http=%s" % [str(res[0]), str(res[1])]


func _get_latest_sha() -> String:
	var http := HTTPRequest.new()
	add_child(http)
	var url := "https://api.github.com/repos/%s/commits/%s" % [repo, branch]
	if http.request(url, ["Accept: application/vnd.github.sha", USER_AGENT]) != OK:
		http.queue_free()
		return ""
	var res: Array = await http.request_completed
	http.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS or res[1] != 200:
		_last_error = _describe(res)
		return ""
	return (res[3] as PackedByteArray).get_string_from_utf8().strip_edges()


func _download_zip() -> String:
	var http := HTTPRequest.new()
	http.download_file = zip_path
	add_child(http)
	var url := "https://codeload.github.com/%s/zip/refs/heads/%s" % [repo, branch]
	if http.request(url, [USER_AGENT]) != OK:
		http.queue_free()
		return "Could not start the download."
	var res: Array = await http.request_completed
	http.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS or res[1] != 200:
		return "Could not download from GitHub (%s). Check the internet connection and try again." % _describe(res)
	return ""


func _load_state() -> Dictionary:
	if not FileAccess.file_exists(state_path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(state_path))
	return parsed if parsed is Dictionary else {}


func _save_state(state: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(state_path.get_base_dir())
	var fa := FileAccess.open(state_path, FileAccess.WRITE)
	if fa != null:
		fa.store_string(JSON.stringify(state))
		fa.close()
