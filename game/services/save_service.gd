class_name SaveService
extends RefCounted
## Saves and loads worlds, and makes automatic backups.
##
## On Windows, user:// is %APPDATA%\KidsBlocks, so a world lives in
##   %APPDATA%\KidsBlocks\worlds\<world>\world.json      (seed, player, times)
##   %APPDATA%\KidsBlocks\worlds\<world>\chunks\c_X_Z.bin (compressed blocks)
##   %APPDATA%\KidsBlocks\worlds\<world>\picture.png      (shown in the menu)
## and backups in %APPDATA%\KidsBlocks\backups\<world>_<date-time>.zip
## Copies that a parent fetched from other PCs are in ...\KidsBlocks\from_other_pcs
##
## A deleted island moves to %APPDATA%\KidsBlocks\recycle_bin\<world>~<seconds>
## and is only erased after 30 days.
##
## Every file is written to a temporary name first and then renamed, so a power
## cut in the middle of a save cannot leave a half-written file behind.

const FORMAT_VERSION := 1
const BACKUPS_TO_KEEP := 10
const MAX_ISLANDS := 6  # per PC, so the menu fits on one screen
const PICTURE_FILE := "picture.png"
const RECYCLE_DAYS := 30

var root: String


func _init(p_root: String = "user://") -> void:
	root = p_root.trim_suffix("/") + "/"


func worlds_dir() -> String:
	return root + "worlds/"


func backups_dir() -> String:
	return root + "backups/"


func recycle_dir() -> String:
	return root + "recycle_bin/"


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


## A name for a new island. Children never see it: they know their islands by
## picture. All names have the same length, so none is the start of another.
static func new_name() -> String:
	return "island_" + Crypto.new().generate_random_bytes(6).hex_encode()


## Every island on this PC, oldest first, so each keeps its place in the menu:
## [{"name", "created", "made_by": a player's id or ""}].
func list_islands() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for folder in list_worlds():
		if not world_exists(folder):
			continue
		var info = JSON.parse_string(_read(world_dir(folder) + "world.json", false).get_string_from_utf8())
		if not (info is Dictionary):
			info = {}  # damaged: still listed, because opening it restores a backup
		out.append({"name": folder, "created": str(info.get("created", "")), "made_by": str(info.get("made_by", ""))})
	out.sort_custom(func(a, b): return [a["created"], a["name"]] < [b["created"], b["name"]])
	return out


func save_picture(world_name: String, image: Image) -> void:
	var png := image.save_png_to_buffer()
	if not png.is_empty():
		_write_atomic(world_dir(world_name) + PICTURE_FILE, png, false)


## The island's picture for the menu, or null if it has none yet.
func picture(world_name: String) -> Texture2D:
	var bytes := _read(world_dir(world_name) + PICTURE_FILE, false)
	var image := Image.new()
	if bytes.is_empty() or image.load_png_from_buffer(bytes) != OK:
		return null
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## The same as a small JPG to send to a parent's PC, or empty if there is none.
func small_picture(folder: String) -> PackedByteArray:
	var bytes := _read(folder + PICTURE_FILE, false)
	var image := Image.new()
	if bytes.is_empty() or image.load_png_from_buffer(bytes) != OK:
		return PackedByteArray()
	image.resize(320, 180, Image.INTERPOLATE_LANCZOS)
	return image.save_jpg_to_buffer(0.8)


# ---------- recycle bin ----------

## Moves an island to the recycle bin. The folder is moved as a whole, so it is
## always complete in one place or the other.
func recycle(world_name: String, now := Time.get_unix_time_from_system()) -> Error:
	var err := DirAccess.make_dir_recursive_absolute(recycle_dir())
	if err != OK:
		return err
	return DirAccess.rename_absolute(world_dir(world_name).trim_suffix("/"),
		recycle_dir() + "%s~%d" % [slug(world_name), int(now)])


## Deleted islands: [{"name", "folder", "deleted": seconds}]. For the page for
## grown-ups, see ParentDesk.
func list_recycled() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if DirAccess.dir_exists_absolute(recycle_dir()):
		for folder in DirAccess.get_directories_at(recycle_dir()):
			var parts := folder.split("~")
			if parts.size() == 2 and parts[1].is_valid_int():
				out.append({"name": parts[0], "folder": folder, "deleted": int(parts[1])})
	return out


## The id of the player who made a deleted island, or "".
func recycled_maker(folder: String) -> String:
	var info = JSON.parse_string(_read(recycle_dir() + folder + "/world.json", false).get_string_from_utf8())
	return str(info.get("made_by", "")) if info is Dictionary else ""


## Puts a deleted island back. If there is no room, `instead` goes to the bin.
func trade_recycled(folder: String, instead: String) -> Error:
	if world_exists(folder.get_slice("~", 0)):
		return ERR_ALREADY_EXISTS
	var now := Time.get_unix_time_from_system()
	var err := recycle(instead, now)
	if err != OK:
		return err
	err = restore_recycled(folder)
	if err != OK:
		restore_recycled("%s~%d" % [slug(instead), int(now)])
	return err


## Puts a deleted island back.
func restore_recycled(folder: String) -> Error:
	var world_name := folder.get_slice("~", 0)
	if world_exists(world_name):
		return ERR_ALREADY_EXISTS
	return DirAccess.rename_absolute(recycle_dir() + folder, world_dir(world_name).trim_suffix("/"))


## Erases islands that were deleted more than 30 days ago, with their backups.
func empty_old_recycled(now := Time.get_unix_time_from_system()) -> void:
	for one in list_recycled():
		if now - one["deleted"] > RECYCLE_DAYS * 86400:
			_erase_folder(recycle_dir() + one["folder"] + "/")
			if not world_exists(one["name"]):
				_prune_backups(one["name"], 0)


func _erase_folder(path: String) -> void:
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path + f)
	for sub in DirAccess.get_directories_at(path):
		_erase_folder(path + sub + "/")
	DirAccess.remove_absolute(path.trim_suffix("/"))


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
	if not _zip_world(dir, path):
		return ""
	_prune_backups(world_name, keep)
	return path


## An island as one zip, for a parent's PC. Empty if it failed.
func pack_world(world_name: String) -> PackedByteArray:
	var path := root + "for_parent.zip"
	var bytes := PackedByteArray()
	if world_exists(world_name) and _zip_world(world_dir(world_name), path):
		bytes = FileAccess.get_file_as_bytes(path)
	DirAccess.remove_absolute(path)
	return bytes


func copies_dir() -> String:
	return root + "from_other_pcs/"


## Keeps an island of another PC, after checking that it can be opened. These
## copies are never erased by the game. Returns the path, or "" if it is damaged.
func keep_copy(world_name: String, bytes: PackedByteArray) -> String:
	if DirAccess.make_dir_recursive_absolute(copies_dir()) != OK:
		return ""
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var path := copies_dir() + "%s_%s.zip" % [slug(world_name), stamp]
	if _write_atomic(path, bytes, false) != OK:
		return ""
	var zip := ZIPReader.new()
	if zip.open(path) == OK:
		var info = JSON.parse_string(zip.read_file("world.json").get_string_from_utf8()) if zip.file_exists("world.json") else null
		var chunks := Array(zip.get_files()).filter(func(f): return f.begins_with("chunks/") and f.ends_with(".bin")).size()
		zip.close()
		if info is Dictionary and chunks > 0 and chunks == int(info.get("chunks_x", 0)) * int(info.get("chunks_z", 0)):
			return path
	DirAccess.remove_absolute(path)
	return ""


func _zip_world(dir: String, path: String) -> bool:
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return false
	for rel in _files_under(dir, ""):
		zip.start_file(rel)
		zip.write_file(FileAccess.get_file_as_bytes(dir + rel))
		zip.close_file()
	return zip.close() == OK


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
