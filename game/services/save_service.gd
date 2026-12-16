class_name SaveService
extends RefCounted
## Saves and loads worlds, and makes automatic backups.
##
## On Windows, user:// is %APPDATA%\KidsBlocks, so a world lives in
##   %APPDATA%\KidsBlocks\worlds\<world>\world.json      (seed, player, times)
##   %APPDATA%\KidsBlocks\worlds\<world>\chunks\c_X_Z.bin (compressed blocks)
## and backups in %APPDATA%\KidsBlocks\backups\<world>_<date-time>.zip
##
## Every file is written to a temporary name first and then renamed, so a power
## cut in the middle of a save cannot leave a half-written file behind.

const FORMAT_VERSION := 1
const BACKUPS_TO_KEEP := 10

var root: String


func _init(p_root: String = "user://") -> void:
	root = p_root.trim_suffix("/") + "/"


func worlds_dir() -> String:
	return root + "worlds/"


func backups_dir() -> String:
	return root + "backups/"


static func slug(world_name: String) -> String:
	var out := ""
	for ch in world_name.strip_edges():
		out += ch if (ch.is_valid_identifier() or ch.is_valid_int()) else "_"
	return out if out != "" else "world"


func world_dir(world_name: String) -> String:
	return worlds_dir() + slug(world_name) + "/"


func world_exists(world_name: String) -> bool:
	var dir := world_dir(world_name)
	return FileAccess.file_exists(dir + "world.json") or FileAccess.file_exists(dir + "world.json.tmp")


func list_worlds() -> PackedStringArray:
	var names := PackedStringArray()
	var d := DirAccess.open(worlds_dir())
	if d:
		for sub in d.get_directories():
			names.append(sub)
	return names


## Writes changed chunks (or all of them) and the world's settings.
## meta can hold anything JSON-friendly, e.g. the player's position.
func save_world(world: VoxelWorld, world_name: String, meta: Dictionary, all_chunks := false) -> Error:
	var dir := world_dir(world_name)
	var err := DirAccess.make_dir_recursive_absolute(dir + "chunks")
	if err != OK:
		return err
	var keys: Array = []
	if all_chunks:
		for cz in world.chunks_z:
			for cx in world.chunks_x:
				keys.append(Vector2i(cx, cz))
	else:
		keys = world.dirty.keys()
	for key in keys:
		var chunk := world.get_chunk(key.x, key.y)
		err = _write_atomic(dir + "chunks/c_%d_%d.bin" % [key.x, key.y], chunk.data, true)
		if err != OK:
			return err
	var info := meta.duplicate(true)
	info["format"] = FORMAT_VERSION
	info["name"] = world_name
	info["chunks_x"] = world.chunks_x
	info["chunks_z"] = world.chunks_z
	info["saved"] = Time.get_datetime_string_from_system()
	if not info.has("created"):
		info["created"] = info["saved"]
	err = _write_atomic(dir + "world.json", JSON.stringify(info, "  ").to_utf8_buffer(), false)
	if err == OK:
		world.dirty.clear()
	return err


## Returns {"world": VoxelWorld, "meta": Dictionary}, or {} if it cannot load.
func load_world(world_name: String) -> Dictionary:
	var dir := world_dir(world_name)
	var meta_bytes := _read(dir + "world.json", false)
	if meta_bytes.is_empty():
		return {}
	var meta = JSON.parse_string(meta_bytes.get_string_from_utf8())
	if not (meta is Dictionary) or int(meta.get("format", 0)) > FORMAT_VERSION:
		return {}
	var world := VoxelWorld.new(int(meta["chunks_x"]), int(meta["chunks_z"]))
	for cz in world.chunks_z:
		for cx in world.chunks_x:
			var bytes := _read(dir + "chunks/c_%d_%d.bin" % [cx, cz], true)
			if bytes.is_empty():
				return {}  # a missing chunk means the save is incomplete
			if not world.get_chunk(cx, cz).load_bytes(bytes):
				return {}
	return {"world": world, "meta": meta}


## Zips the whole world folder into backups/, keeping the newest few.
## Returns the backup's path, or "" if it failed.
func backup_world(world_name: String, keep := BACKUPS_TO_KEEP) -> String:
	var dir := world_dir(world_name)
	if not DirAccess.dir_exists_absolute(dir):
		return ""
	DirAccess.make_dir_recursive_absolute(backups_dir())
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var path := backups_dir() + "%s_%s_%d.zip" % [slug(world_name), stamp, Time.get_ticks_msec() % 1000]
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return ""
	for rel in _files_under(dir, ""):
		zip.start_file(rel)
		zip.write_file(FileAccess.get_file_as_bytes(dir + rel))
		zip.close_file()
	zip.close()
	_prune_backups(world_name, keep)
	return path


func list_backups(world_name: String) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(backups_dir())
	if d == null:
		return out
	var prefix := slug(world_name) + "_"
	for f in d.get_files():
		if f.begins_with(prefix) and f.ends_with(".zip"):
			out.append(backups_dir() + f)
	out.sort()  # names start with the date, so sorting = oldest first
	return out


## Replaces a world with the contents of a backup zip.
func restore_backup(world_name: String, zip_path: String) -> Error:
	var zip := ZIPReader.new()
	var err := zip.open(zip_path)
	if err != OK:
		return err
	var dir := world_dir(world_name)
	for rel in zip.get_files():
		if rel.ends_with("/"):
			continue  # a folder entry, not a file
		var target := dir + rel
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		err = _write_atomic(target, zip.read_file(rel), false, true)
		if err != OK:
			break
	zip.close()
	return err


func _prune_backups(world_name: String, keep: int) -> void:
	var all := list_backups(world_name)
	for i in maxi(0, all.size() - keep):
		DirAccess.remove_absolute(all[i])


func _files_under(base: String, rel: String) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(base + rel)
	if d == null:
		return out
	for f in d.get_files():
		if not f.ends_with(".tmp"):
			out.append(rel + f)
	for sub in d.get_directories():
		out.append_array(_files_under(base, rel + sub + "/"))
	return out


func _write_atomic(path: String, bytes: PackedByteArray, compressed: bool, raw := false) -> Error:
	var tmp := path + ".tmp"
	var f: FileAccess
	if compressed and not raw:
		f = FileAccess.open_compressed(tmp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	else:
		f = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(bytes)
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(tmp, path)


## Reads a file; falls back to a leftover .tmp if a save was interrupted
## between removing the old file and renaming the new one.
func _read(path: String, compressed: bool) -> PackedByteArray:
	for p in [path, path + ".tmp"]:
		if not FileAccess.file_exists(p):
			continue
		var f: FileAccess
		if compressed:
			f = FileAccess.open_compressed(p, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		else:
			f = FileAccess.open(p, FileAccess.READ)
		if f == null:
			continue
		var bytes := f.get_buffer(f.get_length())
		f.close()
		if not bytes.is_empty():
			return bytes
	return PackedByteArray()
