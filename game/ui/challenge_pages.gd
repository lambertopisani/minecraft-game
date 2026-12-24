class_name ChallengePages
extends RefCounted
## The page with all challenges, drawn in the TogetherPanel window. Every card is
## a picture; a star shows which ones this player has done before.

signal challenge_chosen(id: String)
signal put_away_pressed
signal robot_pressed
## What happens with a picture on a wall: it stays on the island, or goes away.
signal keep_answered(keep: bool)

const ART := {
	"star": preload("res://ui/challenges/star.svg"), "star_none": preload("res://ui/challenges/star_none.svg"),
	"two": preload("res://ui/challenges/two.svg"), "robot": preload("res://ui/challenges/robot.svg"),
}
const CARD := Vector2(144, 146)  # part of the next row shows, so a child sees there is more
## The three pages, and the challenge whose picture is on the tab.
const PAGES := {
	"paint": "paint_heart",
	"build": "build_plane",
	"more": "pet_three",
}

var panel: TogetherPanel


func _init(p_panel: TogetherPanel) -> void:
	panel = p_panel


## tab: a page of PAGES, or "" for the one that suits this child best.
## stars: ids this player has done. active: the one that is open now, or "".
func show_all(age: String, stars: Array, active: String, friends_here: bool, tab := "", animals_here := true, points := 0, scale := age) -> void:
	panel._new_page("challenges", "", IslandPages.PAGE)
	match tab:
		"paint": panel._ask("Pictures to paint!")
		"build": panel._ask("Models to build!")
		"more": panel._ask("Animals, numbers and robot puzzles!")
		_: panel._ask("What shall we do? Pick a picture!")
	if tab == "":  # everybody can open all three; the age only says which one is first
		tab = Challenges.page_of(Challenges.get_one(active)) if active != "" else "paint" if age == "little" else "build"
	var page := panel._page
	for row in [[ART["star"], stars.size(), 12], [PointsView.POINT, points, 62]]:
		page.add_child(PointsView._picture(row[0], 46, Vector2(262, row[2])))
		panel._text(str(row[1]), 34, Vector2(320, row[2] - 2), Vector2(116, 48), HORIZONTAL_ALIGNMENT_LEFT)
	for i in PAGES.size():
		var name: String = PAGES.keys()[i]
		var b := panel._card_button(Color("ffd93d") if name == tab else Color.WHITE,
			func(): show_all(age, stars, active, friends_here, name, animals_here, points, scale))
		b.name = "Tab_" + name
		b.custom_minimum_size = Vector2(170, 92)
		b.position = Vector2(440 + 182 * i, 14)
		page.add_child(b)
		var sample := ChallengePicture.new(Challenges.get_one(PAGES[name]))
		sample.position = Vector2(20, 11)
		sample.size = Vector2(130, 70)
		b.add_child(sample)
	# Left: the robot, to build with.
	var robot := panel._card_button(Color("d9f2f2"), func(): robot_pressed.emit())
	robot.name = "Robot"
	robot.custom_minimum_size = Vector2(204, 300)
	robot.position = Vector2(30, 124)
	page.add_child(robot)
	var figure := panel._icon(ART["robot"], 176)
	figure.position = Vector2(14, 20)
	robot.add_child(figure)
	var cards := panel._icon(RobotPanel.CARDS["up"], 54)
	cards.position = Vector2(20, 222)
	robot.add_child(cards)
	for i in 2:
		var more := panel._icon(RobotPanel.CARDS[["right", "block"][i]], 54)
		more.position = Vector2(75 + 55 * i, 222)
		robot.add_child(more)
	if active != "":
		var now := panel._card_button(Color("ffd93d"), func(): put_away_pressed.emit())
		now.name = "PutAway"
		now.custom_minimum_size = Vector2(204, 160)
		now.position = Vector2(30, 440)
		page.add_child(now)
		var small := ChallengePicture.new(Challenges.get_one(active))
		small.position = Vector2(12, 40)
		small.size = Vector2(90, 80)
		now.add_child(small)
		var bin := panel._icon(TogetherPanel.ICONS["bin"], 84)
		bin.position = Vector2(110, 38)
		now.add_child(bin)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(256, 120)
	scroll.size = Vector2(932, 520)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	for c in Challenges.on_page(tab, age, animals_here):
		var id: String = c["id"]
		var together := Challenges.is_together(c)
		var b := panel._card_button(Color("ffd93d") if id == active else Color.WHITE, func(): challenge_chosen.emit(id))
		b.name = id
		b.custom_minimum_size = CARD
		b.mouse_filter = Control.MOUSE_FILTER_PASS  # so the wheel still scrolls
		var picture := ChallengePicture.new(c)
		picture.position = Vector2(12, 12)
		picture.size = Vector2(120, 84)
		b.add_child(picture)
		var done := panel._icon(ART["star" if stars.has(id) else "star_none"], 42)
		done.position = Vector2(94, 98)
		b.add_child(done)
		if together:
			var two := panel._icon(ART["two"], 40)
			two.position = Vector2(8, 98)
			b.add_child(two)
			if not friends_here:
				picture.modulate.a = 0.35
		for i in Points.level(c, scale):  # what it is worth: one, two or three
			b.add_child(PointsView._picture(PointsView.POINT, 25, Vector2((48 if together else 12) + 22 * i, 107)))
		grid.add_child(b)


## A picture that somebody painted: keep the wall on the island?
func show_keep() -> void:
	panel._new_page("keep", "", TogetherPanel.PAGE)
	panel._ask("Shall we keep your picture on the island?")
	for answer in [[true, "yes", 250], [false, "bin", 610]]:
		var b := panel._picture_button(TogetherPanel.ICONS[answer[1]], Vector2(180, 180), func(): keep_answered.emit(answer[0]))
		b.name = "Keep" if answer[0] else "Bin"
		b.position = Vector2(answer[2], 190)
		panel._page.add_child(b)
