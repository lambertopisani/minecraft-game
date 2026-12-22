extends TestCase
## Every text in the code has a Spanish version, and no translation is left over.


func test_every_text_is_translated() -> void:
	var before := Words.language
	var used := {}
	var literal := RegEx.create_from_string('Words\\.t\\("((?:[^"\\\\]|\\\\.)*)"\\)')
	for file in ["res://main.gd", "res://ui/hud.gd", "res://ui/island_pages.gd", "res://ui/together_panel.gd"]:
		for m in literal.search_all(FileAccess.get_file_as_string(file)):
			used[m.get_string(1).c_unescape()] = true
	assert_true(used.size() > 50, "the search still finds the texts")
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
	assert_eq(Words.t("Grass"), "Hierba")
	Words.language = before
