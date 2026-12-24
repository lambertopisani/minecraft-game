extends TestCase
## The settings that a grown-up chooses for all linked PCs.

var root: String


func before_each() -> void:
	root = "user://test_settings_%d/" % Time.get_ticks_usec()


func after_each() -> void:
	for folder in [root, root + "a", root + "b"]:
		DirAccess.remove_absolute(folder.trim_suffix("/") + "/profiles.json")
	for folder in [root + "a", root + "b", root.trim_suffix("/")]:
		DirAccess.remove_absolute(folder)


func test_the_later_choice_wins_everywhere() -> void:
	var a := ProfileService.new(root + "a")
	var b := ProfileService.new(root + "b")
	assert_eq(a.settings.value("speed"), 1.5, "fast is usual")
	a.settings.choose("speed", 2)
	a.settings.choose("laps", 0)
	assert_true(b.merge(a.to_message()))
	assert_eq([b.settings.value("speed"), b.settings.value("laps")], [2.0, 1])
	b.settings.choose("speed", 0)
	assert_true(a.merge(b.to_message()))
	assert_false(b.merge(a.to_message()), "nothing new")
	assert_eq([a.settings.value("speed"), a.settings.value("laps")], [1.0, 1])
	assert_eq(ProfileService.new(root + "a").settings.value("speed"), 1.0, "and it is still so after a restart")


func test_nonsense_from_another_pc_changes_nothing() -> void:
	var s := GameSettings.new()
	for wrong in [null, [], {"speed": 3}, {"speed": [9, 99]}, {"speed": [-1, 99]}, {"speed": ["x", 99]}, {"other": [1, 99]}]:
		assert_false(s.merge(wrong))
	assert_eq(s.value("speed"), 1.5)


func test_the_same_points_for_all() -> void:
	var p := ProfileService.new(root)
	p.add("Leo", "face1")
	var little := p.current_id
	p.add("Anna", "face2")
	var big := p.current_id
	p.set_age(big, "big")
	assert_eq([p.finish_challenge(little, "build_castle"), p.finish_challenge(big, "build_castle")], [30, 20])
	p.settings.choose("points", 1)
	assert_eq([p.finish_challenge(little, "build_garage"), p.finish_challenge(big, "build_garage")], [30, 30])
