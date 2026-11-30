class_name SafeSave
extends RefCounted

## Corruption-safe saving for config files (Free Race records, AI level).
##  - Writes to "<file>.tmp" first and checks it reads back before it replaces
##    the real file, so a crash mid-save can never leave half a file.
##  - Keeps the last good file as "<file>.bak".
##  - Every file carries a version number ([meta] version) so future updates
##    can migrate old saves instead of breaking them.
##  - A damaged file is set aside as "<file>.corrupt", the backup is tried,
##    and if that fails too the game starts clean (never crashes).
## last_notice says what happened so a screen can tell the player ("" = fine).

static var last_notice := ""

## -> {"data": {key: value}, "version": int, "status": "new" | "ok" | "legacy" | "restored" | "reset"}
static func read(path: String, section: String) -> Dictionary:
	var out := {"data": {}, "version": 0, "status": "new"}
	var has_main := FileAccess.file_exists(path)
	var has_bak := FileAccess.file_exists(path + ".bak")
	if not has_main and not has_bak:
		return out
	if has_main:
		var good := _try_load(path, section)
		if not good.is_empty():
			return good
		_quarantine(path)
	if FileAccess.file_exists(path + ".bak"):
		var bak := _try_load(path + ".bak", section)
		if not bak.is_empty():
			bak["status"] = "restored"
			last_notice = "SAVE FILE WAS DAMAGED - BACKUP RESTORED"
			return bak
	out["status"] = "reset"
	last_notice = "SAVE FILE WAS DAMAGED - STARTED FRESH"
	return out

static func write(path: String, section: String, data: Dictionary, version: int) -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", version)
	cfg.set_value("meta", "saved", int(Time.get_unix_time_from_system()))
	for k in data:
		cfg.set_value(section, str(k), data[k])
	var tmp := path + ".tmp"
	if cfg.save(tmp) != OK:
		push_warning("SafeSave: could not write " + tmp)
		return false
	var check := ConfigFile.new()
	if check.load(tmp) != OK or not check.has_section(section):
		push_warning("SafeSave: temp file did not read back, keeping the old save")
		_remove(tmp)
		return false
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(_g(path), _g(path + ".bak"))
		_remove(path)
	if DirAccess.rename_absolute(_g(tmp), _g(path)) != OK:
		var ok := cfg.save(path) == OK        # rename failed: write straight to the file
		_remove(tmp)
		return ok
	return true

## Copy of a save kept next to it (e.g. a file made by a newer game version).
static func keep_copy(path: String, suffix: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(_g(path), _g(path + suffix))

## Deletes a save and its backups (used by "reset Free Race data").
static func wipe(path: String) -> void:
	for s in ["", ".bak", ".tmp", ".corrupt"]:
		_remove(path + s)

static func _try_load(path: String, section: String) -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK or not cfg.has_section(section):
		return {}
	var data := {}
	for k in cfg.get_section_keys(section):
		data[k] = cfg.get_value(section, k)
	return {
		"data": data,
		"version": int(cfg.get_value("meta", "version", 0)),
		"status": "ok" if cfg.has_section("meta") else "legacy",   # legacy = saved before versions existed
	}

static func _quarantine(path: String) -> void:
	DirAccess.copy_absolute(_g(path), _g(path + ".corrupt"))
	_remove(path)

static func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(_g(path))

static func _g(path: String) -> String:
	return ProjectSettings.globalize_path(path)
