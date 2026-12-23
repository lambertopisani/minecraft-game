extends TestCase
## Saving, loading, backups and recovery. Uses a scratch folder in user://.

var root := "user://test_scratch/"
var saves: SaveService


func before_each() -> void:
	_wipe(root)
	saves = SaveService.new(root)


func _wipe(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for f in d.get_files():
		DirAccess.remove_absolute(path + f)
	for sub in d.get_directories():
		_wipe(path + sub + "/")
	DirAccess.remove_absolute(path)


func _sample_world() -> VoxelWorld:
	var w := VoxelWorld.new(2, 2)
	TerrainGen.generate(w, 99)
	w.set_block(Vector3i(3, 60, 3), Blocks.PINK)
	return w


func test_save_and_load_round_trip() -> void:
	var w := _sample_world()
	assert_eq(saves.save_world(w, "Test World", {"seed": 99, "player": {"x": 1.5}}, true), OK)
	assert_true(w.dirty.is_empty(), "saving clears the changed list")
	var loaded := saves.load_world("Test World")
	assert_false(loaded.is_empty())
	assert_eq(loaded["world"].checksum(), w.checksum())
	assert_eq(loaded["meta"]["seed"], 99.0)
	assert_eq(loaded["meta"]["player"]["x"], 1.5)


func test_only_changed_chunks_are_rewritten() -> void:
	var w := _sample_world()
	saves.save_world(w, "W", {}, true)
	w.set_block(Vector3i(20, 61, 20), Blocks.BLUE)
	assert_eq(w.dirty.size(), 1)
	saves.save_world(w, "W", {})
	assert_eq(saves.load_world("W")["world"].get_block(Vector3i(20, 61, 20)), Blocks.BLUE)


func test_interrupted_save_is_recovered() -> void:
	var w := _sample_world()
	saves.save_world(w, "W", {}, true)
	# Simulate a power cut after the old file was removed but before the
	# rename: only the .tmp copy is left.
	var path := saves.world_dir("W") + "chunks/c_0_0.bin"
	DirAccess.copy_absolute(path, path + ".tmp")
	DirAccess.remove_absolute(path)
	assert_eq(saves.load_world("W")["world"].checksum(), w.checksum())


func test_backup_restore_and_pruning() -> void:
	var w := _sample_world()
	saves.save_world(w, "W", {}, true)
	var first := saves.backup_world("W", 3)
	assert_true(first != "")
	w.set_block(Vector3i(3, 60, 3), Blocks.AIR)
	saves.save_world(w, "W", {})
	assert_eq(saves.restore_backup("W", first), OK)
	assert_eq(saves.load_world("W")["world"].get_block(Vector3i(3, 60, 3)), Blocks.PINK)
	for i in 5:
		saves.backup_world("W", 3)
	assert_eq(saves.list_backups("W").size(), 3, "only the newest 3 are kept")


func test_missing_world_loads_as_empty() -> void:
	assert_true(saves.load_world("does not exist").is_empty())


func test_islands_are_listed_oldest_first() -> void:
	var w := _sample_world()
	saves.save_world(w, "island_b", {"created": "2026-12-23T10:00:00", "made_by": "abc"}, true)
	saves.save_world(w, "My Island", {"created": "2026-12-16T10:00:00"}, true)  # from before Milestone 3
	DirAccess.make_dir_recursive_absolute(saves.worlds_dir() + "empty")
	var list := saves.list_islands()
	assert_eq(list.map(func(i): return i["name"]), ["My_Island", "island_b"])
	assert_eq(list[1]["made_by"], "abc")
	assert_true(saves.world_exists("My_Island"), "the listed name opens it")
	assert_ne(SaveService.new_name(), SaveService.new_name())


func test_island_picture() -> void:
	saves.save_world(_sample_world(), "W", {}, true)
	assert_true(saves.picture("W") == null)
	saves.save_picture("W", Image.create_empty(64, 36, false, Image.FORMAT_RGB8))
	assert_eq(saves.picture("W").get_size(), Vector2(64, 36))


func test_recycle_bin_keeps_islands_for_30_days() -> void:
	var w := _sample_world()
	saves.save_world(w, "W", {}, true)
	saves.backup_world("W")
	var day := 86400.0
	assert_eq(saves.recycle("W", 1000 * day), OK)
	assert_false(saves.world_exists("W"))
	saves.empty_old_recycled(1029 * day)
	assert_eq(saves.list_recycled().size(), 1, "still there after 29 days")
	assert_eq(saves.restore_recycled(saves.list_recycled()[0]["folder"]), OK)
	assert_eq(saves.load_world("W")["world"].checksum(), w.checksum())
	saves.recycle("W", 1000 * day)
	saves.empty_old_recycled(1031 * day)
	assert_eq(saves.list_recycled().size(), 0, "gone after 31 days")
	assert_eq(saves.list_backups("W").size(), 0, "and its backups")
