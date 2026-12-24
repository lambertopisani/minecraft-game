class_name VersionsPage
extends RefCounted
## A page for grown-ups: which version of the game each linked PC has, and one button to give
## the one on this PC to all of them. Updates does the work.

const CARD := Vector2(204, 232)

var panel: TogetherPanel
var main: Node
var pages: ParentPages
var _shown := 0


func _init(p_pages: ParentPages) -> void:
	pages = p_pages
	panel = pages.panel
	main = pages.main
	main.updates.changed.connect(look)


## True while a grown-up may want to look at this page.
func has_news() -> bool:
	var u: Updates = main.updates
	return u.gave_up() or (u.can_share() and not u.is_shared() and not main.store.linked_pcs().is_empty())


## The way to this page, in the menu for grown-ups.
func add_button() -> void:
	var b := panel._text_button(Words.t("Version %d") % main.updates.build, Vector2(250, 80), show_page)
	b.name = "Versions"
	b.position = Vector2(37, 24)
	if has_news():
		b.add_theme_stylebox_override("normal", panel._box(Color("ffd93d"), 18, TogetherPanel.INK, 4))
	panel._page.add_child(b)


func show_page() -> void:
	_shown = _looks()
	var u: Updates = main.updates
	panel._new_page("versions", Words.t("Versions of the game"), ParentPages.PAGE)
	pages._back(pages.show_menu)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	var scroll := pages._scroll(Rect2(40, 124, 1120, 246))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.add_child(box)
	for id in [main.store.device_id] + main.store.linked_pcs():
		box.add_child(_pc(id))
	var says := ""
	if u.gave_up():
		says = Words.t("Version %d arrived, but Windows or the antivirus did not let it install. Run the installer on this PC yourself.") % u.waiting
	elif u.waiting > 0:
		says = Words.t("Version %d is here. It will be installed the next time the game starts on this PC.") % u.waiting
	elif u.progress >= 0.0:
		says = Words.t("A newer version is arriving: %d%%") % int(u.progress * 100)
	elif not u.can_share():
		says = Words.t("This game was not put here by its installer, so it cannot give its version to other PCs.")
	elif main.store.linked_pcs().is_empty():
		says = Words.t("No other PC is linked with this one yet.")
	elif u.is_shared():
		says = Words.t("Linked PCs with an older version get this one by themselves while the game is open on both. They install it the next time the game starts there. The islands stay as they are.")
	else:
		says = Words.t("Shall the linked PCs get version %d too? They fetch it from this PC and install it the next time the game starts there. The islands stay as they are.") % u.build
		var b := panel._text_button(Words.t("Give it to the other PCs"), Vector2(520, 100), func(): main._ask_pin("share_version"))
		b.name = "Give"
		b.position = Vector2((ParentPages.PAGE.x - 520) / 2, 500)
		panel._page.add_child(b)
	panel._text(says, 23, Vector2(60, 384), Vector2(1080, 104))


## The PIN was right.
func on_pin() -> void:
	main.updates.share()
	show_page()
	panel.toast("yes", Words.t("Done. The other PCs can get it now."))


func _pc(id: String) -> Control:
	var me: bool = id == main.store.device_id
	var known: Dictionary = main.updates.known(id)
	var card := Panel.new()
	card.name = "PC_" + id
	card.custom_minimum_size = CARD
	card.add_theme_stylebox_override("panel", panel._box(Color.WHITE, 18, TogetherPanel.INK, 3))
	var badge := panel._badge(id, 96)
	badge.position = Vector2(54, 10)
	badge.modulate.a = 1.0 if me or not known.is_empty() else 0.35
	card.add_child(badge)
	card.add_child(panel._name_label(Words.t("This PC") if me else str(main.store.note(id, "name", "")), Vector2(5, 108), Vector2(194, 36)))
	var words := Words.t("Game not open, or not installed yet")
	if me:
		words = Words.t("Version %d") % main.updates.build
	elif not known.is_empty():
		words = Words.t("Version %d") % known["build"]
		if known["waiting"] > 0:
			words += "\n" + Words.t("%d at the next start") % known["waiting"]
		elif known["waiting"] < 0:
			words += "\n" + Words.t("%d did not install") % -known["waiting"]
	pages._words(card, words, 20, Vector2(8, 146), Vector2(188, 80)).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return card


func look() -> void:
	if panel.mode() == "versions" and _looks() != _shown:
		show_page()


func _looks() -> int:
	var u: Updates = main.updates
	var ids: Array = main.store.linked_pcs()
	return hash([ids, ids.map(func(id): return [u.known(id).get("build"), u.known(id).get("waiting")]), u.waiting, u.gave_up(), int(u.progress * 20), u.can_share(), u.is_shared()])
