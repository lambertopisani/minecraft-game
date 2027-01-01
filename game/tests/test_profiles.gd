extends TestCase
## The list of players on this PC.

var root := ""


func before_each() -> void:
	root = "user://test_profiles_%d" % Time.get_ticks_usec()


func _finish() -> void:
	DirAccess.remove_absolute(root + "/profiles.json")
	for file in DirAccess.get_files_at(root + "/photos") if DirAccess.dir_exists_absolute(root + "/photos") else PackedStringArray():
		DirAccess.remove_absolute(root + "/photos/" + file)
	DirAccess.remove_absolute(root + "/photos")
	DirAccess.remove_absolute(root)


func test_names_are_remembered() -> void:
	var p := ProfileService.new(root)
	assert_eq(p.current_name(), "")
	p.add("Anna", "face1")
	var anna := p.current_id
	p.add("  Leo ", "face2")
	assert_eq(p.current_name(), "Leo")
	p.choose(anna)
	p.change(anna, "Annie", "face3")
	var again := ProfileService.new(root)
	assert_eq(again.current_name(), "Annie")
	assert_eq(again.players.size(), 2)
	assert_eq(again.picture_of(anna), "face3")
	assert_eq(again.taken_pictures(anna), ["face2"] as Array[String])
	_finish()


func test_empty_names_and_too_many_players_are_ignored() -> void:
	var p := ProfileService.new(root)
	p.add("  ", "face1")
	assert_eq(p.players.size(), 0)
	for i in 14:
		p.add("P%d" % i, "face1")
	assert_eq(p.players.size(), ProfileService.MAX_PLAYERS)
	p.change(p.current_id, "", "face2")
	assert_eq(p.current_name(), "P10", "an empty name changes nothing")
	_finish()


func test_a_damaged_file_starts_afresh() -> void:
	DirAccess.make_dir_recursive_absolute(root)
	var f := FileAccess.open(root + "/profiles.json", FileAccess.WRITE)
	f.store_string('{"players": [7, {"name": 3}, {"id": "a", "name": "Mia"}], "current": "a"}')
	f.close()
	var p := ProfileService.new(root)
	assert_eq(p.current_name(), "Mia")
	_finish()


func test_letters_of_any_language() -> void:
	assert_eq(ProfileService.clean_name("José-María"), "José-María")
	assert_eq(ProfileService.clean_name("Аня"), "Аня")
	assert_eq(ProfileService.clean_name("a\tb;{}\u200bc"), "abc")


func test_two_pcs_share_their_players() -> void:
	var a := ProfileService.new(root)
	a.add("Anna", "face1")
	var b := ProfileService.new(root + "b")
	b.add("Leo", "face2")
	assert_true(a.merge(b.to_message()))
	assert_true(b.merge(a.to_message()))
	assert_eq(a.players.size(), 2)
	assert_eq(b.players.size(), 2)
	assert_eq(b.current_name(), "Leo", "nobody's choice changes")
	assert_false(a.merge(b.to_message()), "no news the second time")
	var anna: String = a.players[0]["id"]
	b.change(anna, "Annie", "face4")
	a.merge(b.to_message())
	assert_eq(a.name_of(anna), "Annie", "the later change wins")
	assert_false(a.merge([7, [], ["x", "y", "face1", 1, "", "big", "free", 0, {}, {}, -1, 0, [], []], ["0123456789abcdef", "Bo", "dragon", 1, "", "big", "free", 0, {}, {}, -1, 0, [], []],
		["0123456789abcdef", "Bo", "photo", 1, "../../secret", "big", "free", 0, {}, {}, -1, 0, [], []],
		["0123456789abcdef", "Bo", "face1", 1, "", "old", "free", 0, {}, {}, -1, 0, [], []]]), "nonsense is ignored")
	DirAccess.remove_absolute(root + "b/profiles.json")
	DirAccess.remove_absolute(root + "b")
	_finish()


func _drawing(seed_color: Color) -> Image:
	var image := Image.create_empty(ProfileService.PHOTO_SIZE, ProfileService.PHOTO_SIZE, false, Image.FORMAT_RGB8)
	image.fill(seed_color)
	image.fill_rect(Rect2i(20, 30, 50, 60), Color.YELLOW)
	return image


func test_a_photo_is_kept_shared_and_deleted() -> void:
	var a := ProfileService.new(root)
	a.add("Anna", ProfileService.PHOTO, a.save_photo(_drawing(Color.RED)))
	var anna := a.current_id
	var photo := a.photo_of(anna)
	assert_true(ProfileService.new(root).round_photo(photo) != null, "still there after a restart")
	var home := root
	root += "b"
	var b := ProfileService.new(root)
	b.merge(a.to_message())
	assert_eq(b.missing_photos(), [photo])
	assert_true(b.round_photo(photo) == null)
	assert_false(b.receive_photo(_drawing(Color.BLUE).get_data()), "a photo nobody asked for")
	assert_false(b.receive_photo(PackedByteArray([1, 2, 3])))
	assert_false(b.receive_photo("x"))
	assert_true(b.receive_photo(a.photo_pixels(photo)))
	assert_eq(b.missing_photos(), [])
	assert_true(b.photo_pixels(photo) == a.photo_pixels(photo), "the same pixels")
	a.change(anna, "Anna", "face5")
	assert_eq(a.photo_of(anna), photo, "a drawn face keeps the photo for later")
	a.remove_photo(anna)
	b.merge(a.to_message())
	assert_eq(DirAccess.get_files_at(root + "/photos").size(), 0, "deleted on the other PC too")
	_finish()
	root = home
	assert_eq(DirAccess.get_files_at(root + "/photos").size(), 0)
	_finish()


func test_cropping_a_photo() -> void:
	DirAccess.make_dir_recursive_absolute(root)
	var file := root + "/drawing.jpg"  # really a PNG: the ending must not matter
	var image := Image.create_empty(2400, 1200, false, Image.FORMAT_RGB8)
	image.fill(Color.BLUE)
	image.fill_rect(Rect2i(0, 0, 1200, 1200), Color.RED)
	image.save_png(file)
	var c := PhotoCropper.new()
	assert_true(c.load_file(file))
	assert_eq(c.result().get_size(), Vector2i(160, 160))
	assert_true(c.result().get_pixel(10, 80).r > 0.9 and c.result().get_pixel(150, 80).b > 0.9, "the middle")
	c._middle = Vector2(-500, 0)
	c._keep_inside()
	assert_true(c.result().get_pixel(150, 80).r > 0.9, "never past the edge")
	c.turn()
	assert_true(c.result().get_pixel(80, 10).r > 0.9, "turned clockwise")
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_string("this is not a picture at all")
	f.close()
	assert_false(c.load_file(file))
	c.free()
	DirAccess.remove_absolute(file)
	_finish()


func test_a_removed_player_stays_removed() -> void:
	var a := ProfileService.new(root)
	a.add("Anna", "face1")
	a.add("Leo", "face2")
	var leo := a.current_id
	var b := ProfileService.new(root + "b")
	b.merge(a.to_message())
	b.set_age(leo, "big")
	b.set_colours(leo, "copy")
	a.merge(b.to_message())
	assert_eq(a.age_of(leo), "big", "the age travels too")
	assert_true(a.copies_colours(leo), "and copying colours or not")
	a.remove(leo)
	assert_eq(a.current_id, "")
	assert_false(a.merge(b.to_message()), "a PC that did not hear of it does not bring Leo back")
	assert_true(b.merge(a.to_message()))
	assert_eq(b.players.size(), 1, "gone there too")
	assert_false(b.merge(a.to_message()), "no news the second time")
	assert_eq(ProfileService.new(root).removed.size(), 1, "remembered after a restart")
	var message := a.to_message()
	message[0] = [leo, "Leo", "face2", a.removed[leo] + 5, "", "big", "free", 0, {}, {}, -1, 0, [], []]
	assert_true(b.merge(message), "changed later on another PC, so that wins")
	assert_eq(b.players.size(), 2)
	for i in 30:
		a._forget("%016x" % i, i)
	assert_eq(a.removed.size(), ProfileService.REMOVED_TO_KEEP)
	assert_true(a.removed.has(leo), "the oldest are forgotten first")
	DirAccess.remove_absolute(root + "b/profiles.json")
	DirAccess.remove_absolute(root + "b")
	_finish()


func test_every_player_has_a_colour_of_their_own() -> void:
	var root := "user://test_colors_%d/" % Time.get_ticks_usec()
	var a := ProfileService.new(root + "a")
	var b := ProfileService.new(root + "b")
	for i in ProfileService.MAX_PLAYERS:
		a.add("P%d" % i, "face1")
	var worn := a.colors().values()
	worn.sort()
	assert_eq(worn, range(ProfileService.MAX_PLAYERS), "eleven players, eleven colours")
	b.merge(a.to_message())
	assert_eq(b.colors(), a.colors(), "the same on another PC, without a word about it")
	var anna: String = a.players[0]["id"]
	var leo: String = a.players[1]["id"]
	assert_false(a.picked_color(anna))
	a.set_color(anna, a.color_of(leo))
	assert_false(a.picked_color(anna), "a colour that is taken cannot be picked")
	a.set_color(anna, 11)
	assert_eq(a.color_of(anna), 11)
	# Leo picks the same colour on a PC that has not heard of it. The first one keeps it.
	b.set_color(leo, 11)
	b.player(leo)["color_when"] += 5
	for i in 2:
		a.merge(b.to_message())
		b.merge(a.to_message())
	assert_eq(a.colors(), b.colors())
	assert_eq(a.color_of(anna), 11)
	assert_ne(a.color_of(leo), 11)
	assert_false(a.merge(b.to_message()), "and that is the end of it")
	assert_eq(ProfileService.new(root + "a").colors(), a.colors(), "saved")
	SaveService.new(root)._erase_folder(root)
