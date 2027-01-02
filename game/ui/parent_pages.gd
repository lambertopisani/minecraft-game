class_name ParentPages
extends Node
## The pages for grown-ups about PCs, drawn in the TogetherPanel window: a menu,
## choosing which PC to manage, and the five things a parent can do there (linked
## PCs, bring back a deleted island, copy an island, points, pause or end play).
##
## The same pages manage this PC itself and, through ParentLink, another PC on
## the home network. Either way ParentDesk on the managed PC does the work, and
## asks for the PIN of that PC with every action.

const PAGE := Vector2(1200, 660)
const CARD := Vector2(250, 192)
const MODES: Array[String] = ["adults", "choose_pc", "enter_code", "show_code", "manage", "swap", "sure", "remote_pin", "all_pcs", "game_settings", "play_time", "hours", "hours_time", "more", "join", "versions", "phone", "phone_code"]
const TABS := ["pcs", "bin", "copy", "points", "stop"]

var panel: TogetherPanel
var main: Node
var finder: IslandFinder
var all: SettingsPages  # about all PCs at once
var versions: VersionsPage
var phone: PhonePage
var link: ParentLink  # set while managing another PC
var tab := "pcs"

var _id := ""  # the PC being managed, "" for this one
var _address := []  # [address, port] of a new PC, until its code is typed
var _state := {}
var _islands := {}
var _drawn := 0  # what the page on the screen shows, to draw it again only after a change
var _todo := []  # [action, args] waiting for the PIN
var _copied := ""  # path of the last copy
var _code_label: Label
var _note: Label


func _init(p_panel: TogetherPanel) -> void:
	panel = p_panel


func setup(p_main: Node, find_port: int) -> void:
	main = p_main
	all = SettingsPages.new(self)
	versions = VersionsPage.new(self)
	phone = PhonePage.new(self)
	finder = IslandFinder.new()
	finder.setup(main.store, find_port)
	finder.changed.connect(func(): if panel.mode() == "choose_pc": show_choose())
	add_child(finder)


func is_open() -> bool:
	return panel.is_open() and panel.mode() in MODES


func _process(_delta: float) -> void:
	if not is_open():
		_hang_up()
		finder.stop()
		if main.parent_host.code != "":
			main.parent_host.close_code()
		return
	all.look()
	versions.look()
	phone.look()
	if panel.mode() == "show_code":
		_show_code(main.parent_host.code, main.parent_host.code_seconds_left())
	elif panel.mode() == "manage" and _id == "":
		_on_state(main.desk.state())


# ---------- the menu ----------

func show_menu() -> void:
	_hang_up()
	finder.stop()
	panel._new_page("adults", "", PAGE)
	panel._text(Words.t("Grown-ups"), 34, Vector2(300, 40), Vector2(PAGE.x - 600, 50))
	versions.add_button()
	phone.add_button()
	all.add_today(Rect2(37, 112, 1126, 64))
	var tiles := [
		["Visit", "friends", Words.t("Link another PC"), Words.t("Do this once for each new PC. Then all of them can play together."), _let_join],
		["All", "sleep", Words.t("Stop play on all PCs"), Words.t("Pause or end play everywhere, after a clock of 2 minutes."), all.open_all],
		["Settings", "colours", Words.t("Settings of the game"), Words.t("Play time a day, speed of the cars, laps, points and night."), func(): main._ask_pin("game_settings")],
		["Manage", "pencil", Words.t("Manage another PC"), Words.t("Pause play, copy islands and more, on a child's PC."), show_choose],
		["Allow", "lock", Words.t("Let a parent's PC manage this one"), Words.t("Shows a code. Do this once, on the child's PC."), func(): main._ask_pin("parent_code")],
		["Here", "bin", Words.t("This PC"), Words.t("Remove linked PCs, bring back deleted islands, and put points back to zero."), _manage_here],
	]
	for i in tiles.size():
		var t: Array = tiles[i]
		var b := panel._card_button(Color.WHITE, t[4])
		b.name = t[0]
		b.custom_minimum_size = Vector2(362, 218)
		b.position = Vector2(37 + 382 * (i % 3), 188 + 232 * (i / 3))
		panel._page.add_child(b)
		var icon := panel._icon(TogetherPanel.ICONS[t[1]], 90)
		icon.position = Vector2(14, 14)
		b.add_child(icon)
		_words(b, t[2], 26, Vector2(116, 8), Vector2(236, 102)).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_words(b, t[3], 20, Vector2(20, 108), Vector2(326, 96))


func _let_join() -> void:
	main._ask_pin("show_code")


## True if the PIN was typed for one of these pages.
func on_pin(purpose: String, pin: String) -> bool:
	if purpose == "parent_code":
		_open_code()
	elif purpose == "all_pcs":
		all.on_pin(pin)
	elif purpose == "share_version":
		versions.on_pin()
	elif purpose == "phone":
		phone.show_page()
	elif purpose == "game_settings":
		all.show_settings()
	elif purpose == "play_time":
		all.show_play_time()
	elif purpose == "more_time":
		all.show_more()
	elif purpose == "act_here":
		_show_manage()
		var answer: Array = main.desk.perform(pin, _todo[0], _todo[1])
		_on_done(_todo[0], answer[0], answer[1])
	else:
		return false
	return true


# ---------- this PC lets a parent's PC in ----------

func _open_code() -> void:
	if main.parent_host.open_code() == "":
		panel.toast("close", Words.t("The game is already open in another window on this PC."))
		show_menu()
		return
	panel._new_page("show_code", Words.t("Let a parent's PC manage this one"))
	var badge := panel._badge(main.store.device_id, 120)
	badge.position = Vector2(50, 130)
	panel._page.add_child(badge)
	panel._text(Words.t("1.  On the parent's PC, click Grown-ups, then Manage another PC, then this badge.\n2.  Type this code there:"), 24,
		Vector2(200, 124), Vector2(780, 104), HORIZONTAL_ALIGNMENT_LEFT)
	_code_label = panel._text("", 76, Vector2(200, 230), Vector2(520, 100), HORIZONTAL_ALIGNMENT_LEFT)
	_note = panel._text("", 20, Vector2(200, 330), Vector2(520, 30), HORIZONTAL_ALIGNMENT_LEFT)
	var again := panel._text_button(Words.t("New code"), Vector2(210, 80), func(): main.parent_host.open_code())
	again.position = Vector2(780, 246)
	panel._page.add_child(again)
	panel._text(Words.t("That PC can then pause play, copy islands, bring back deleted ones, and link or remove PCs. Each time it asks for the PIN of this PC."), 20,
		Vector2(50, 390), Vector2(940, 60), HORIZONTAL_ALIGNMENT_LEFT)
	var addresses := NetProtocol.my_addresses()
	panel._text(Words.t("No badge there? Type this PC's address: %s")
		% (", ".join(addresses) if not addresses.is_empty() else Words.t("(not on a network)")), 20,
		Vector2(50, 470), Vector2(940, 60), HORIZONTAL_ALIGNMENT_LEFT)


func on_parent_linked() -> void:
	panel.toast("yes", Words.t("Linked! That PC can now manage this one."))
	if panel.mode() == "show_code":
		main._close_panel()


func _show_code(code: String, seconds: int) -> void:
	_code_label.text = code.left(3) + " " + code.right(3) if code != "" else "--- ---"
	_note.text = Words.t("Works for one PC, for %d more seconds") % seconds if code != "" else Words.t("This code has ended. Click New code.")


# ---------- which PC? ----------

func show_choose() -> void:
	_hang_up()
	finder.start()
	panel._new_page("choose_pc", Words.t("Which PC do you want to manage?"))
	_back(show_menu)
	var box := HFlowContainer.new()
	box.position = Vector2(50, 124)
	box.size = Vector2(940, 210)
	box.add_theme_constant_override("h_separation", 18)
	panel._page.add_child(box)
	var ids: Array = main.store.managed.keys()
	for id in finder.found:
		if not ids.has(id):
			ids.append(id)
	for id in ids.slice(0, 5):
		var on: bool = finder.found.has(id)
		var known: bool = main.store.managed.has(id)
		var b := panel._card_button(Color.WHITE, _on_pc.bind(id))
		b.name = "PC_" + id
		b.custom_minimum_size = Vector2(170, 206)
		var badge := panel._badge(id, 124)
		badge.position = Vector2(23, 12)
		badge.modulate.a = 1.0 if on else 0.35
		b.add_child(badge)
		b.add_child(panel._name_label(Words.t("New") if not known else (Words.t("Ready") if on else Words.t("Not found")),
			Vector2(5, 150), Vector2(160, 40)))
		box.add_child(b)
	if ids.is_empty():
		var looking := panel._icon(TogetherPanel.ICONS["wifi"], 180)
		looking.modulate.a = 0.6
		box.add_child(looking)
	panel._text(Words.t("The game must be running there. The first time, open this on the child's PC: Grown-ups, then Let a parent's PC manage this one."), 21,
		Vector2(50, 346), Vector2(940, 64), HORIZONTAL_ALIGNMENT_LEFT)
	panel._text(Words.t("No badge? Type the address that the other PC shows under its code:"), 20,
		Vector2(50, 426), Vector2(940, 30), HORIZONTAL_ALIGNMENT_LEFT)
	panel._add_address_row()


func _on_pc(id: String) -> void:
	var f: Dictionary = finder.found.get(id, {})
	var known: Dictionary = main.store.managed.get(id, {})
	if not f.is_empty() and f["version"] != NetProtocol.VERSION:
		main._say_why("version")
	elif not known.is_empty():
		_join(id, f.get("address", known["address"]), int(f.get("port", known["port"])))
	else:
		_address = [f["address"], f["port"]]
		panel._keypad("enter_code", Words.t("Grown-ups: type the code from the other PC"), 6, false,
			func(code): _join(id, _address[0], _address[1], code))


func _join(id: String, address: String, port: int, code := "") -> void:
	_hang_up()
	finder.stop()
	_id = id
	_state = {}
	_islands = {}
	link = ParentLink.new()
	link.connected.connect(func():
		if code != "":
			panel.toast("yes", Words.t("Linked! You can manage that PC from here now."))
		link.ask_islands())
	link.state_received.connect(_on_state)
	link.islands_received.connect(_on_islands)
	link.done.connect(_on_done)
	link.ended.connect(_on_link_ended)
	add_child(link)
	tab = "stop"
	_show_manage()
	link.join(main.store, id, address, port, code)


func _hang_up() -> void:
	if link:
		link.leave()
		link.queue_free()
	link = null


func _on_link_ended(reason: String) -> void:
	var ending: bool = _state.get("stopping", "") == "end"
	if reason == "not_paired":
		main.store.forget_managed(_id)
	show_choose()
	match reason:
		"lost": panel.toast("wifi", Words.t("The game on that PC has closed.") if ending else Words.t("The connection to that PC was lost."))
		"unreachable": panel.toast("wifi", Words.t("Could not reach that PC. Is the game running there?"))
		_: main._say_why(reason)


# ---------- managing a PC ----------

func _manage_here() -> void:
	_hang_up()
	_id = ""
	tab = "pcs"
	_state = main.desk.state()
	_islands = main.desk.islands()
	_show_manage()


func _on_state(now: Dictionary) -> void:
	_state = _checked_state(now)
	if panel.mode() != "manage":
		return
	if _looks() != _drawn:
		_show_manage()
	if _code_label:
		_show_code(_state["code"], _state["code_left"])
	elif _note:
		_note.text = _stop_text()


func _on_islands(now: Dictionary) -> void:
	_islands = {"here": _checked_cards(now.get("here"), "name"), "bin": _checked_cards(now.get("bin"), "folder"), "players": _checked_players(now.get("players"))}
	if panel.mode() == "manage":
		_show_manage()


## Only what these pages understand, whatever the other PC sent.
static func _checked_state(s: Dictionary) -> Dictionary:
	var pcs := []
	if s.get("pcs") is Array:
		for pc in s["pcs"]:
			if pc is Dictionary and str(pc.get("id", "")).length() == 32 and str(pc["id"]).is_valid_hex_number():
				pcs.append({"id": str(pc["id"]), "name": ProfileService.clean_name(str(pc.get("name", ""))), "parent": pc.get("parent") == true})
	return {
		"code": str(s.get("code", "")).left(6), "code_left": int(s.get("code_left", 0)),
		"stopping": str(s.get("stopping", "")), "left": int(s.get("left", 0)), "frozen": s.get("frozen") == true, "pcs": pcs,
	}


static func _checked_cards(list, key: String) -> Array:
	var out := []
	if list is Array:
		for one in list:
			if one is Dictionary and one.get(key) is String:
				var picture = one.get("picture")
				out.append({key: one[key], "maker": ProfileService.clean_name(str(one.get("maker", ""))), "open": one.get("open") == true,
					"days": int(one.get("days", 0)), "picture": picture if picture is PackedByteArray else PackedByteArray()})
	return out


static func _checked_players(list) -> Array:
	var out := []
	for one in list if list is Array else []:
		if one is Dictionary and str(one.get("id", "")).is_valid_hex_number() and out.size() < ProfileService.MAX_PLAYERS:
			out.append({"id": str(one["id"]), "name": ProfileService.clean_name(str(one.get("name", ""))), "picture": str(one.get("picture", "")),
				"points": int(one.get("points", 0)), "stars": int(one.get("stars", 0))})
	return out


## A number that changes when the page has to be drawn again.
func _looks() -> int:
	var s := _state.duplicate()
	s.erase("left")
	s.erase("code_left")
	s["code"] = s.get("code", "") != ""
	return hash([s, tab, _copied])


func _show_manage() -> void:
	_code_label = null
	_note = null
	_drawn = _looks()
	panel._new_page("manage", "", PAGE)
	_back(show_menu if _id == "" else show_choose)
	var badge := panel._badge(_id if _id != "" else main.store.device_id, 84)
	badge.position = Vector2(124, 24)
	panel._page.add_child(badge)
	panel._text(Words.t("This PC") if _id == "" else Words.t("You are managing this PC"), 32,
		Vector2(228, 42), Vector2(840, 50), HORIZONTAL_ALIGNMENT_LEFT)
	if _state.is_empty():
		var looking := panel._icon(TogetherPanel.ICONS["wifi"], 220)
		looking.position = Vector2(490, 220)
		looking.modulate.a = 0.6
		panel._page.add_child(looking)
		return
	var names := {"pcs": Words.t("Linked PCs"), "bin": Words.t("Deleted islands"), "copy": Words.t("Copy an island"), "points": Words.t("Points"), "stop": Words.t("Stop play")}
	var x := 36
	for t in TABS:
		if _id == "" and t in ["copy", "stop"]:
			continue  # these are for another PC
		var b := panel._text_button(names[t], Vector2(216, 80), func():
			tab = t
			_show_manage())
		b.name = "Tab_" + t
		if t == tab:
			b.add_theme_stylebox_override("normal", panel._box(Color("ffd93d"), 18, TogetherPanel.INK, 4))
		b.position = Vector2(x, 128)
		x += 228
		panel._page.add_child(b)
	match tab:
		"pcs": _draw_pcs()
		"bin": _draw_bin()
		"copy": _draw_copy()
		"points": _draw_points()
		"stop": _draw_stop()


func _draw_pcs() -> void:
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	_scroll(Rect2(36, 230, 660, 406)).add_child(rows)
	for pc in _state["pcs"]:
		var id: String = pc["id"]
		var row := Panel.new()
		row.custom_minimum_size = Vector2(636, 98)
		row.add_theme_stylebox_override("panel", panel._box(Color.WHITE, 18, TogetherPanel.INK, 3))
		var badge := panel._badge(id, 76)
		badge.position = Vector2(12, 11)
		row.add_child(badge)
		var about := ""
		if _id != "" and id == main.store.device_id:
			about = Words.t("Your PC")
		elif pc["parent"]:
			about = Words.t("A parent's PC")
		elif pc["name"] != "":
			about = Words.t("%s played there last") % pc["name"]
		row.add_child(panel._name_label(about, Vector2(104, 30), Vector2(360, 40), HORIZONTAL_ALIGNMENT_LEFT))
		var remove := panel._text_button(Words.t("Remove"), Vector2(150, 80), _ask_remove.bind(id))
		remove.name = "Remove_" + id
		remove.position = Vector2(476, 9)
		remove.size = remove.custom_minimum_size
		row.add_child(remove)
		rows.add_child(row)
	if _state["pcs"].is_empty():
		_words(rows, Words.t("No other PC is linked with this one yet."), 24, Vector2.ZERO, Vector2(630, 60))
	if _id == "":
		var here := panel._text_button(Words.t("Let a new PC join"), Vector2(440, 90), _let_join)
		here.name = "Add"
		here.position = Vector2(720, 230)
		panel._page.add_child(here)
		return
	if _state["code"] != "":
		panel._text(Words.t("On the new PC, open the game, click Link PC and type this code:"), 22, Vector2(720, 230), Vector2(450, 96), HORIZONTAL_ALIGNMENT_LEFT)
		_code_label = panel._text("", 72, Vector2(720, 330), Vector2(450, 96), HORIZONTAL_ALIGNMENT_LEFT)
		_note = panel._text("", 20, Vector2(720, 430), Vector2(450, 60), HORIZONTAL_ALIGNMENT_LEFT)
		_show_code(_state["code"], _state["code_left"])
		return
	var add := panel._text_button(Words.t("Let a new PC join"), Vector2(440, 90), _ask.bind("code", {}))
	add.name = "Add"
	add.position = Vector2(720, 230)
	panel._page.add_child(add)
	panel._text(Words.t("Shows a code here. Type it on the new PC."), 21,
		Vector2(720, 334), Vector2(440, 90), HORIZONTAL_ALIGNMENT_LEFT)


func _draw_bin() -> void:
	var bin: Array = _islands.get("bin", [])
	if bin.is_empty():
		panel._text(Words.t("The recycle bin is empty."), 26, Vector2(36, 360), Vector2(1128, 60))
		return
	panel._text(Words.t("Click an island to bring it back."), 22, Vector2(40, 220), Vector2(1120, 32), HORIZONTAL_ALIGNMENT_LEFT)
	var grid := _grid()
	for one in bin:
		grid.add_child(_card(one, Words.t("%d days left") % one["days"], _on_deleted.bind(one)))


## There is room for six islands, and there usually are six: children only
## delete one to make room for another.
func _on_deleted(one: Dictionary) -> void:
	var here: Array = _islands.get("here", [])
	if here.size() < SaveService.MAX_ISLANDS:
		_ask("restore", {"folder": one["folder"]})
		return
	panel._new_page("swap", "", PAGE)
	_back(_show_manage)
	panel._text(Words.t("There are already six islands. Which one goes to the recycle bin instead?"), 27, Vector2(124, 24), Vector2(950, 84), HORIZONTAL_ALIGNMENT_LEFT)
	var grid := _grid(130, 510)
	for other in here:
		var card := _card(other, Words.t("Open now") if other["open"] else "", _ask.bind("restore", {"folder": one["folder"], "instead": other["name"]}))
		card.disabled = other["open"]
		card.modulate.a = 0.35 if other["open"] else 1.0
		grid.add_child(card)


func _draw_copy() -> void:
	var here: Array = _islands.get("here", [])
	if here.is_empty():
		panel._text(Words.t("There are no islands on that PC yet."), 26, Vector2(36, 360), Vector2(1128, 60))
		return
	var about := Words.t("Click an island to save a copy on this PC. The island stays where it is.")
	if _copied != "":
		about = Words.t("Saved: %s") % _copied.get_file()
		var show := panel._text_button(Words.t("Show the file"), Vector2(230, 80), func(): OS.shell_show_in_file_manager(ProjectSettings.globalize_path(_copied)))
		show.name = "ShowFile"
		show.position = Vector2(834, 26)
		panel._page.add_child(show)
	panel._text(about, 22, Vector2(40, 218), Vector2(1120, 32), HORIZONTAL_ALIGNMENT_LEFT)
	var grid := _grid()
	for one in here:
		grid.add_child(_card(one, Words.t("Open now") if one["open"] else "", _ask.bind("copy", {"name": one["name"]})))


func _draw_points() -> void:
	var players: Array = _islands.get("players", [])
	if players.is_empty():
		panel._text(Words.t("Nobody has played on that PC yet."), 26, Vector2(36, 360), Vector2(1128, 60))
		return
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	_scroll(Rect2(36, 230, 760, 406)).add_child(rows)
	for p in players:
		var row := Panel.new()
		row.custom_minimum_size = Vector2(736, 98)
		row.add_theme_stylebox_override("panel", panel._box(Color.WHITE, 18, TogetherPanel.INK, 3))
		row.add_child(PointsView._picture(_face(p), 78, Vector2(10, 10)))
		row.add_child(panel._name_label(p["name"], Vector2(98, 30), Vector2(186, 40), HORIZONTAL_ALIGNMENT_LEFT))
		row.add_child(PointsView._picture(PointsView.cup_picture(p["points"]), 60, Vector2(288, 19)))
		row.add_child(PointsView._picture(PointsView.POINT, 40, Vector2(358, 29)))
		row.add_child(panel._name_label(str(p["points"]), Vector2(404, 30), Vector2(90, 40), HORIZONTAL_ALIGNMENT_LEFT))
		var zero := panel._text_button(Words.t("Back to zero"), Vector2(220, 80), _ask_zero.bind([p]))
		zero.name = "Zero_" + p["id"]
		zero.position = Vector2(504, 9)
		zero.size = zero.custom_minimum_size
		row.add_child(zero)
		rows.add_child(row)
	var all := panel._text_button(Words.t("Everybody back to zero"), Vector2(340, 90), _ask_zero.bind(players))
	all.name = "ZeroAll"
	all.position = Vector2(824, 230)
	panel._page.add_child(all)
	panel._text(Words.t("For a new start, for example every month. First it shows who, and then asks for the PIN."), 21,
		Vector2(824, 336), Vector2(340, 130), HORIZONTAL_ALIGNMENT_LEFT)


## A photo is only on the PCs that play together, so elsewhere there is a plain head.
func _face(p: Dictionary) -> Texture2D:
	var known: Dictionary = main.profiles.player(p["id"])
	if not known.is_empty():
		return panel._portrait(known)
	return TogetherPanel.FACES.get(p["picture"], preload("res://ui/together/player_head.svg"))


## One player, or everybody.
func _ask_zero(players: Array) -> void:
	var one := players.size() == 1
	panel._new_page("sure", Words.t("Put the points of %s back to zero?") % players[0]["name"] if one else Words.t("Put everybody's points back to zero?"))
	var size := 130.0 if one else minf(130.0, 900.0 / players.size() - 12.0)
	var x := TogetherPanel.PAGE.x / 2 - (size + 12.0) * players.size() / 2.0 + 6.0
	for p in players:
		panel._page.add_child(PointsView._picture(_face(p), size, Vector2(x, 104)))
		panel._page.add_child(panel._name_label(str(p["points"]), Vector2(x - 6, 108 + size), Vector2(size + 12, 40)))
		x += size + 12.0
	panel._text(Words.t("Points, cups and stars start again, also on the linked PCs when they next meet. This cannot be undone."), 22,
		Vector2(140, 300), Vector2(760, 70))
	var no := panel._text_button(Words.t("Keep"), Vector2(240, 90), _show_manage)
	no.position = Vector2(260, 400)
	panel._page.add_child(no)
	var yes := panel._text_button(Words.t("Back to zero"), Vector2(240, 90), _ask.bind("zero", {"id": players[0]["id"] if one else ""}))
	yes.name = "Yes"
	yes.position = Vector2(540, 400)
	panel._page.add_child(yes)


func _draw_stop() -> void:
	_note = panel._text(_stop_text(), 30, Vector2(60, 232), Vector2(1080, 50))
	var choices := []
	if _state["stopping"] == "":
		choices = [
			["Pause", "sleep", Words.t("Pause in 2 minutes"), Words.t("The island is saved and sleeps until you wake it up, here or with the PIN on that PC."), "pause"],
			["End", "stop", Words.t("End in 2 minutes"), Words.t("The island is saved and the game closes. Children can start it again; to prevent that, use Pause."), "end"],
		]
	else:
		choices = [["Resume", "yes", Words.t("Go on playing"), Words.t("The children can play again at once."), "resume"]]
		if _state["frozen"]:
			choices.append(["End", "stop", Words.t("Close the game"), Words.t("It stays paused when somebody starts it again."), "end"])
	for i in choices.size():
		var c: Array = choices[i]
		var b := panel._card_button(Color.WHITE, _ask.bind(c[4], {}))
		b.name = c[0]
		b.custom_minimum_size = Vector2(520, 300)
		b.position = Vector2(600 - 270 * choices.size() + 540 * i + 10, 306)
		panel._page.add_child(b)
		var icon := panel._icon(TogetherPanel.ICONS[c[1]], 110)
		icon.position = Vector2(205, 14)
		b.add_child(icon)
		b.add_child(panel._name_label(c[2], Vector2(10, 130), Vector2(500, 40)))
		_words(b, c[3], 20, Vector2(30, 180), Vector2(460, 110)).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _stop_text() -> String:
	if _state["frozen"]:
		return Words.t("Play is paused on that PC.")
	var left := "%d:%02d" % [_state["left"] / 60, _state["left"] % 60]
	match _state["stopping"]:
		"pause": return Words.t("Play pauses in %s. The children see a clock.") % left
		"end": return Words.t("The game closes in %s. The children see a clock.") % left
	return Words.t("Dinner time? The children see a clock for 2 minutes and can finish.")


# ---------- doing something, with the PIN ----------

func _ask_remove(id: String) -> void:
	panel._new_page("sure", Words.t("Remove the PC with this badge?"))
	var badge := panel._badge(id, 180)
	badge.position = Vector2(TogetherPanel.PAGE.x / 2 - 90, 100)
	panel._page.add_child(badge)
	panel._text(Words.t("It cannot visit or manage any more, until a grown-up links it again with a new code."), 22, Vector2(140, 300), Vector2(760, 70))
	var no := panel._text_button(Words.t("Keep"), Vector2(240, 90), _show_manage)
	no.position = Vector2(260, 400)
	panel._page.add_child(no)
	var yes := panel._text_button(Words.t("Remove"), Vector2(240, 90), _ask.bind("remove_pc", {"id": id}))
	yes.name = "Yes"
	yes.position = Vector2(540, 400)
	panel._page.add_child(yes)


func _ask(action: String, args: Dictionary) -> void:
	_todo = [action, args]
	if _id == "":
		main._ask_pin("act_here")
		return
	panel._keypad("remote_pin", Words.t("Type the PIN of the PC you are managing"), 4, true, func(pin):
		_show_manage()
		if link == null:
			return
		link.act(pin, action, args)
		if action == "copy":
			panel.toast("wifi", Words.t("Copying..."), 30.0))
	_back(_show_manage)


func _on_done(action: String, result: String, data: Dictionary) -> void:
	if result != "ok":
		match result:
			"pin": panel.toast("lock", Words.t("That is not the PIN."))
			"pin_wait": panel.toast("lock", Words.t("Too many tries. Wait half a minute."))
			"open": panel.toast("island", Words.t("Somebody is playing on that island now."))
			_: panel.toast("close", Words.t("That did not work. Nothing was changed."))
		if result == "pin" and is_open() and not _todo.is_empty() and _todo[0] == action:
			_ask(_todo[0], _todo[1])
			return
	else:
		match action:
			"restore": panel.toast("yes", Words.t("The island is back."))
			"remove_pc": panel.toast("yes", Words.t("That PC is removed."))
			"copy": _keep(data)
			"zero": panel.toast("yes", Words.t("Back to zero. A new start!"))
			"resume": panel.toast("yes", Words.t("The children can play again."))
	if _id == "":
		_islands = main.desk.islands()
		_on_state(main.desk.state())
		if panel.mode() == "manage":
			_show_manage()
	elif link:
		link.ask_islands()


func _keep(data: Dictionary) -> void:
	var zip = data.get("zip")
	_copied = main.saves.keep_copy("%s_%s" % [str(data.get("name", "")).left(40), _id.left(6)], zip) if zip is PackedByteArray else ""
	if _copied == "":
		panel.toast("close", Words.t("The copy did not arrive in one piece. Try again."))
	else:
		panel.toast("yes", Words.t("The copy is saved on this PC."))


# ---------- small building blocks ----------

func _back(to: Callable) -> void:
	var b := panel._picture_button(TogetherPanel.ICONS["back"], Vector2(84, 84), to)
	b.name = "Back"
	b.position = Vector2(24, 24)
	panel._page.add_child(b)


func _words(to: Control, text: String, size: int, at: Vector2, area: Vector2) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = area
	l.position = at
	l.size = area
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", TogetherPanel.INK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	to.add_child(l)
	return l


func _scroll(area: Rect2) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.position = area.position
	s.size = area.size
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel._page.add_child(s)
	return s


func _grid(y := 252, height := 396) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 10)
	_scroll(Rect2(40, y, 1130, height)).add_child(grid)
	return grid


func _card(one: Dictionary, note: String, action: Callable) -> Button:
	var b := panel._card_button(Color.WHITE, action)
	b.custom_minimum_size = CARD
	var image := Image.new()
	var bytes: PackedByteArray = one["picture"]
	var texture: Texture2D = IslandPages.UNKNOWN
	if bytes.size() > 3 and bytes[0] == 0xFF and bytes[1] == 0xD8 and image.load_jpg_from_buffer(bytes) == OK:
		texture = ImageTexture.create_from_image(image)
	var picture := panel._icon(texture, 100)
	picture.position = Vector2(11, 11)
	picture.size = Vector2(228, 112)
	b.add_child(picture)
	b.add_child(panel._name_label(one["maker"], Vector2(12, 122), Vector2(226, 36), HORIZONTAL_ALIGNMENT_LEFT))
	var l := panel._name_label(note, Vector2(12, 154), Vector2(226, 32), HORIZONTAL_ALIGNMENT_LEFT)
	l.add_theme_font_size_override("font_size", 19)
	b.add_child(l)
	return b
