extends TestCase
## Managing this PC from a parent's PC: linking, the PIN, encryption, and what
## the actions do to the islands. Whole games do it in tools/parent_test.py.

const PORT := 24704
const FIND := 24705


## Stands in for ParentDesk, which needs the whole game.
class Desk:
	var store: PairingStore
	var did := []

	func state() -> Dictionary:
		return {"open": true, "stopping": "", "left": 0, "frozen": false, "pcs": []}

	func islands() -> Dictionary:
		return {"here": [], "bin": []}

	func perform(pin: String, action: String, args: Dictionary) -> Array:
		if not store.check_pin(pin):
			return ["pin_wait" if store.pin_locked() else "pin", {}]
		did.append([action, args])
		return ["ok", {"zip": PackedByteArray([1, 2, 3])}]


var root := ""
var store: PairingStore
var desk: Desk
var child: ParentHost
var links: Array[ParentLink] = []
var ended := []
var answers := []


func before_each() -> void:
	root = "user://test_parent_%d/" % Time.get_ticks_usec()
	store = PairingStore.new(root + "child")
	store.set_pin("4821")
	desk = Desk.new()
	desk.store = store
	child = ParentHost.new()
	child.setup(store, desk, PORT, FIND)


func _finish() -> void:
	for l in links:
		l.free()
	child.free()
	SaveService.new(root)._erase_folder(root)


func _until(done: Callable, what: String, seconds := 6.0) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		child.poll(0.005)
		for l in links:
			l.poll(0.005)
		if done.call():
			return
		OS.delay_msec(5)
	assert_true(false, "waited too long: " + what)


func _link(folder: String, code := "") -> ParentLink:
	var l := ParentLink.new()
	l.ended.connect(func(reason): ended.append(reason))
	l.done.connect(func(action, result, data): answers.append([action, result, data]))
	links.append(l)
	l.join(PairingStore.new(root + folder), store.device_id, "127.0.0.1", PORT, code)
	return l


func test_nobody_can_connect_until_a_grown_up_shows_a_code() -> void:
	child.poll(0.1)
	assert_false(child.is_listening())
	assert_eq(child.open_code().length(), 6)
	assert_true(child.is_listening())
	child.close_code()
	child.poll(0.1)
	assert_false(child.is_listening(), "and not after it either")
	_finish()


func test_link_look_and_act() -> void:
	var parent := _link("parent", child.open_code())
	var seen := []
	parent.state_received.connect(func(s): seen.append(s))
	_until(func(): return not seen.is_empty(), "the parent sees how things are")
	assert_eq(seen[0]["open"], true)
	assert_eq(child.code, "", "one code links one PC")
	parent.act("4821", "copy", {"name": "x"})
	_until(func(): return answers.size() == 1, "an answer")
	assert_eq(answers[0], ["copy", "ok", {"zip": PackedByteArray([1, 2, 3])}])
	assert_eq(desk.did, [["copy", {"name": "x"}]])
	assert_false(parent.busy())
	parent.leave()
	_link("parent")
	_until(func(): return links[1].is_connected_now, "no code the next time")
	_finish()


func test_every_action_needs_the_pin() -> void:
	var parent := _link("parent", child.open_code())
	_until(func(): return parent.is_connected_now, "linked")
	for i in PairingStore.PIN_TRIES:
		parent.act("0000", "end")
	_until(func(): return answers.size() == PairingStore.PIN_TRIES, "answers")
	parent.act("4821", "end")
	_until(func(): return answers.size() == PairingStore.PIN_TRIES + 1, "answer")
	assert_eq(answers[0][1], "pin")
	assert_eq(answers[-1][1], "pin_wait", "guessing has to wait")
	assert_eq(desk.did, [], "nothing was done")
	_finish()


func test_strangers_and_visitors_are_refused() -> void:
	# This PC may visit, with a token and a code that are only for visiting.
	var visitor := PairingStore.new(root + "visitor")
	var token := Crypto.new().generate_random_bytes(32)
	store.link_old(visitor.device_id, token)
	store.allow_parent("ab".repeat(16), Crypto.new().generate_random_bytes(32))  # so it listens
	child.poll(0.1)
	_link("visitor")
	_until(func(): return ended.size() == 1, "refused")
	assert_eq(ended[0], "not_paired")
	visitor.remember_managed(store.device_id, token, "127.0.0.1", PORT, store.tls_certificate)
	_link("visitor")
	_until(func(): return ended.size() == 2, "refused")
	assert_eq(ended[1], "not_paired", "the token for visiting does not manage")
	_link("visitor", "123456")
	_until(func(): return ended.size() == 3, "refused")
	assert_eq(ended[2], "no_code")
	var code := child.open_code()
	for i in NetHost.CODE_TRIES:
		_link("visitor", "000000" if code != "000000" else "111111")
		_until(func(): return ended.size() == 4 + i, "refused")
		assert_eq(ended[-1], "wrong_code")
	assert_eq(child.code, "", "five misses end the code")
	assert_eq(store.parents.size(), 1)
	_finish()


func test_a_removed_parent_is_out_at_once() -> void:
	var parent := _link("parent", child.open_code())
	_until(func(): return parent.is_connected_now, "linked")
	assert_true(store.remove_pc(parent.store.device_id))
	child.turn_away(parent.store.device_id)
	_until(func(): return ended.size() == 1, "told")
	assert_eq(ended[0], "not_paired")
	assert_false(store.remove_pc(parent.store.device_id), "it is not there any more")
	_finish()


## Another PC that says it is the child's PC, but has another certificate.
func test_an_impostor_gets_nothing() -> void:
	var parent := _link("parent", child.open_code())
	_until(func(): return parent.is_connected_now, "linked")
	parent.leave()
	child.stop()
	var known := store.tls_certificate
	store.tls_key = ""
	store.identity()
	assert_ne(store.tls_certificate, known)
	var again := _link("parent")
	_until(func(): return ended.size() == 1, "no connection")
	assert_eq(ended[0], "unreachable")
	assert_false(again.is_connected_now)
	_finish()


func test_trading_an_island_for_a_deleted_one() -> void:
	var saves := SaveService.new(root + "islands")
	for n in ["a", "b"]:
		saves.save_world(VoxelWorld.new(1, 1), n, {"made_by": "me"}, true)
	saves.recycle("a", 1000)
	assert_eq(saves.recycled_maker("a~1000"), "me")
	assert_eq(saves.trade_recycled("a~1000", "b"), OK)
	assert_true(saves.world_exists("a"))
	assert_false(saves.world_exists("b"))
	assert_eq(saves.list_recycled().map(func(r): return r["name"]), ["b"])
	assert_ne(saves.trade_recycled("gone~5", "a"), OK)
	assert_true(saves.world_exists("a"), "a failed trade changes nothing")
	_finish()


func test_a_copy_is_whole_or_not_there() -> void:
	var saves := SaveService.new(root + "islands")
	var world := VoxelWorld.new(2, 1)
	world.set_block(Vector3i(20, 5, 3), Blocks.RED)
	saves.save_world(world, "castle", {}, true)
	var zip := saves.pack_world("castle")
	assert_true(zip.size() > 100)
	assert_false(FileAccess.file_exists(saves.root + "for_parent.zip"), "nothing is left behind")
	var parent := SaveService.new(root + "parent")
	var path := parent.keep_copy("castle_abc", zip)
	assert_true(FileAccess.file_exists(path))
	assert_eq(parent.restore_backup("again", path), OK)
	assert_eq(parent.load_world("again")["world"].checksum(), world.checksum(), "it can be opened")
	assert_eq(parent.keep_copy("broken", zip.slice(0, zip.size() / 2)), "")
	assert_eq(DirAccess.get_files_at(parent.copies_dir()).size(), 1, "a damaged copy is not kept")
	assert_eq(saves.pack_world("nothing").size(), 0)
	_finish()


func test_odd_answers_from_the_other_pc_are_cleaned() -> void:
	var s := ParentPages._checked_state({"pcs": [3, {"id": "x"}, {"id": "ab".repeat(16), "name": "A\n[b]"}], "stopping": 7})
	assert_eq(s["pcs"], [{"id": "ab".repeat(16), "name": ProfileService.clean_name("A\n[b]"), "parent": false}])
	assert_eq(ParentPages._checked_cards([1, {"name": 5}, {"name": "a", "picture": "no"}], "name").size(), 1)
	_finish()
