extends TestCase
## Every text in the code has a Spanish version, and no translation is left over.


func test_every_text_is_translated() -> void:
	var before := Words.language
	var used := {}
	var literal := RegEx.create_from_string('Words\\.t\\("((?:[^"\\\\]|\\\\.)*)"\\)')
	var spoken := RegEx.create_from_string('(?:_ask|voice\\.say|prompt\\.emit)\\("([^"]+)"\\)')
	var said := {}
	for file in ["res://main.gd", "res://ui/hud.gd", "res://ui/island_pages.gd", "res://ui/together_panel.gd",
			"res://ui/challenge_pages.gd", "res://ui/robot_panel.gd", "res://ui/challenge_tracker.gd",
			"res://ui/parent_pages.gd", "res://ui/settings_pages.gd", "res://ui/hours_pages.gd", "res://ui/versions_page.gd", "res://ui/phone_page.gd", "res://ui/stop_page.gd", "res://services/parent_desk.gd",
			"res://ui/basket_view.gd", "res://player/collecting.gd",
			"res://player/driving.gd", "res://ui/drive_view.gd",
			"res://player/racing.gd", "res://player/rewards.gd", "res://ui/points_view.gd", "res://ui/race_view.gd"]:
		for m in literal.search_all(FileAccess.get_file_as_string(file)):
			used[m.get_string(1).c_unescape()] = true
		for m in spoken.search_all(FileAccess.get_file_as_string(file)):
			said[m.get_string(1)] = true
	assert_true(used.size() > 50, "the search still finds the texts")
	assert_true(said.size() >= 8, "and the spoken ones")
	used.merge(said)
	for id in Blocks.PALETTE:
		said[Blocks.display_name(id)] = true
	for kind in Animals.KINDS.size():
		said[Animals.display_name(kind)] = true
		used[Animals.display_name(kind)] = true
	for landscape in Landscapes.ALL:
		said[Landscapes.DEFS[landscape]["say"]] = true
		used[Landscapes.DEFS[landscape]["say"]] = true
		used[Landscapes.DEFS[landscape]["name"]] = true
	for id in Challenges.all():
		said[Challenges.get_one(id)["say"]["en"]] = true
	for language in Words.NAMES:
		Words.language = language
		for text in said:
			assert_true(Voice.recording(text) != null, "no %s recording of: %s" % [language, text])
	for id in Blocks.DEFS:
		used[Blocks.display_name(id)] = true
	for text in used:
		assert_true(Words.SPANISH.has(text), "no Spanish for: " + text)
	for text in Words.SPANISH:
		assert_true(used.has(text), "not used any more: " + text)
		assert_eq(Words.SPANISH[text].count("%"), text.count("%"), "blanks to fill in: " + text)
	Words.language = "en"
	assert_eq(Words.t("Grass"), "Grass")
	assert_eq(Words.next(), "es")
	Words.language = "es"
	assert_eq(Words.t("Grass"), "La hierba")
	Words.language = before
