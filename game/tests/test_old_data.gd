extends TestCase
## A new version must open what an older one saved: updates arrive by themselves, so nobody
## would be there to repair it. Each zip in tests/old_data is the folder of a real game of that
## version. When the way of saving changes, add one more; never replace the old ones.

const SUM := "42207cc5cebf97c418c51f0b1d5bcdfb1df201121f39fcdd287e765db7f710a9"  # of the island, as that version saw it


func _unpack(zip: String) -> String:
	var root := "user://test_old_%d/" % Time.get_ticks_usec()
	var z := ZIPReader.new()
	assert_eq(z.open(zip), OK)
	for file in z.get_files():
		DirAccess.make_dir_recursive_absolute((root + file).get_base_dir())
		if not file.ends_with("/"):
			FileAccess.open(root + file, FileAccess.WRITE).store_buffer(z.read_file(file))
	z.close()
	return root


func test_everything_from_before_the_installer_is_still_there() -> void:
	var root := _unpack("res://tests/old_data/before_installer.zip")
	var saves := SaveService.new(root)
	var islands := saves.list_islands()
	assert_eq(islands.size(), 1)
	var loaded := saves.load_world(islands[0]["name"])
	assert_eq(loaded["world"].checksum(), SUM, "every block of the island")
	assert_eq(loaded["meta"]["animals"].size(), 24)
	var profiles := ProfileService.new(root)
	assert_eq(profiles.players.map(func(p): return p["name"]), ["Ann", "Ben"])
	assert_true(loaded["meta"]["players"].has(profiles.players[0]["id"]), "where Ann stood")
	for one in profiles.players:
		assert_eq(profiles.hours_of(one["id"]).left(PlayHours.now(), 0), -1.0, "no hours, unless a grown-up chooses them")
	var store := PairingStore.new(root)
	assert_eq(store.device_id, "97e3ab55e9eff9c0a7871c6f1883caf5")
	assert_eq(store.linked_pcs().size(), 1, "still linked")
	assert_true(store.certificate_of(store.linked_pcs()[0]) != "", "and it can fetch a new version from that PC")
	assert_true(store.check_pin("4821"), "the PIN")
	assert_eq(store.shared_build, 0)
