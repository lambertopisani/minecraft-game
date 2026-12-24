extends "res://tests/play_together_bot.gd"
## The same for tools/parent_test.py: a child's PC, a visitor and a parent's PC.
## The parent presses the buttons of the real pages.


func _obey(o: Dictionary) -> void:
	var pages: ParentPages = main.panel.parents
	match o["do"]:
		"prepare":  # a child's PC with six islands, and one more in the recycle bin
			main.store.set_pin("4821")
			main.desk.stop_seconds = o["seconds"]
			var small := VoxelWorld.new(2, 2)
			for i in 6:
				main.saves.save_world(small, "island_%d" % i, {"made_by": main.profiles.current_id, "created": "20%02d" % i}, true)
			main.saves.recycle("island_5")
			main._open_door()
			_say("prepare")
		"hurry":  # the countdown takes this long
			main.desk.stop_seconds = o["seconds"]
			_say("hurry")
		"allow":
			main.panel.grown_ups_pressed.emit()
			_press("Allow")
			await _type("4821")
			_say("allow", {"code": main.parent_host.code, "id": main.store.device_id})
		"manage":
			main.panel.grown_ups_pressed.emit()
			_press("Manage")
			if not main.store.extra_addresses.has("127.0.0.1"):
				main.panel.address_entered.emit("127.0.0.1")
			while not pages.finder.found.has(o["id"]):
				await process_frame
			_press("PC_" + o["id"])
			if o.get("code", "") != "":
				await _type(o["code"])
			while pages._state.is_empty() or pages._islands.is_empty():
				await process_frame
			_say("manage", {"pcs": pages._state["pcs"].size(), "here": pages._islands["here"].size(), "bin": pages._islands["bin"].size()})
		"press":  # buttons one after the other, then the PIN if there is one
			for name in o["buttons"]:
				_press(name)
			if o.get("card", -1) >= 0:
				for i in o["cards"]:
					main.panel._page.find_children("*", "GridContainer", true, false)[0].get_child(i).pressed.emit()
			if o.has("pin"):
				await _type(o["pin"])
				await create_timer(1.6).timeout
			_say("press", {"toast": main.panel._toast_label.text, "code": pages._state.get("code", ""), "page": main.panel.mode()})
		"look":
			_say("look", {"frozen": main.desk.is_frozen(), "covered": main.desk.page.covers(), "clock": main.desk.page._clock.visible, "visiting": main.visiting,
				"islands": main.desk.islands_here().size(), "bin": main.saves.list_recycled().map(func(r): return r["name"]),
				"sum": main.world.checksum(), "page": main.panel.mode(), "pcs": main.store.linked_pcs().size()})
		"earn":  # points for who plays here, told to the others like any others
			main.rewards._give(func(me): return main.profiles.earn(me, o["points"]))
			await create_timer(0.8).timeout
			_say("earn")
		"points":
			_say("points", {"points": main.profiles.players.reduce(func(all, p): return all.merged({p["name"]: main.profiles.points_of(p["id"])}), {}),
				"ids": main.profiles.players.reduce(func(all, p): return all.merged({p["name"]: p["id"]}), {}), "shown": pages._islands.get("players", []).size()})
		"red":  # tries to build
			main._on_place(Vector3i(main.player.position) + Vector3i(2, 3, 0))
			_say("red")
		"copied":  # opens the copy that was saved here
			main.saves.restore_backup("copied", pages._copied)
			_say("copied", {"sum": main.saves.load_world("copied")["world"].checksum()})
		"wake":  # the child's PC, with the lock and the PIN
			main.desk.page.lock_pressed.emit()
			await _type("4821")
			_say("wake")
		_:
			super(o)


func _press(name: String) -> void:
	var b: Node = main.panel._page.find_child(name, true, false)
	if b == null:
		push_error("no button %s on the page %s" % [name, main.panel.mode()])
		return
	b.pressed.emit()


func _type(digits: String) -> void:
	for d in digits:
		main.panel._press_digit(d)
	await process_frame
