extends TestCase
## Shared play between a host and guests, over this PC's own loopback network.
## Whole-game tests with five copies running are in tools/play_together_test.py.

const PORT := 24690
const FIND := 24691

var root := ""
var world: VoxelWorld
var cmds: WorldCommands
var store: PairingStore
var host: NetHost
var more_hosts: Array[NetHost] = []
var guests: Array[NetGuest] = []
var ended: Array[String] = []


func before_each() -> void:
	root = "user://test_together_%d/" % Time.get_ticks_usec()
	world = VoxelWorld.new(2, 2)
	for x in 32:
		for z in 32:
			world.set_block_raw(x, 10, z, Blocks.GRASS)
	cmds = WorldCommands.new(world)
	store = PairingStore.new(root + "host")
	host = NetHost.new()
	host.spawn_point = Vector3(8.5, 11, 8.5)
	assert_eq(host.start(world, cmds, store, PORT, FIND), OK, "host starts")


func _finish() -> void:
	for g in guests:
		g.free()
	host.free()
	for h in more_hosts:
		h.free()
	for sub in Array(DirAccess.get_directories_at(root)):
		if DirAccess.dir_exists_absolute(root + sub + "/photos"):
			for f in DirAccess.get_files_at(root + sub + "/photos"):
				DirAccess.remove_absolute(root + sub + "/photos/" + f)
			DirAccess.remove_absolute(root + sub + "/photos")
	for sub in DirAccess.get_directories_at(root):
		for f in DirAccess.get_files_at(root + sub):
			DirAccess.remove_absolute(root + sub + "/" + f)
		DirAccess.remove_absolute(root + sub)
	DirAccess.remove_absolute(root)


## Runs everybody until `done` is true, or fails after some seconds.
func _until(done: Callable, what: String, seconds := 5.0) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		host.poll(0.005)
		for h in more_hosts:
			h.poll(0.005)
		for g in guests:
			g.poll(0.005)
		if done.call():
			return
		OS.delay_msec(5)
	assert_true(false, "waited too long: " + what)


func _guest(name: String) -> NetGuest:
	var g := NetGuest.new()
	g.store = PairingStore.new(root + name)
	g.my_pose = func(): return [Vector3(8.5, 11, 8.5), 0.0, 0.0, false]
	g.entered.connect(func(_p, _y): g.finish_loading())
	g.ended.connect(func(reason): ended.append(reason))
	guests.append(g)
	return g


func _join(g: NetGuest, code := "") -> void:
	g.join(g.store, store.device_id, "127.0.0.1", PORT, code)


func _pair(name: String) -> NetGuest:
	var g := _guest(name)
	_join(g, host.open_pairing())
	_until(func(): return g.state == NetGuest.PLAYING, name + " joins")
	return g


func test_building_is_shared_both_ways() -> void:
	var a := _pair("a")
	var b := _pair("b")
	assert_eq(a.world.checksum(), world.checksum(), "same island on arrival")
	a.request_place(Vector3i(10, 11, 8), Blocks.RED)
	cmds.apply(WorldCommands.place(Vector3i(5, 11, 5), Blocks.BLUE))
	_until(func(): return b.world.get_block(Vector3i(10, 11, 8)) == Blocks.RED \
		and a.world.get_block(Vector3i(5, 11, 5)) == Blocks.BLUE, "both blocks everywhere")
	a.request_undo()
	_until(func(): return b.world.get_block(Vector3i(10, 11, 8)) == Blocks.AIR, "undo everywhere")
	assert_eq(world.get_block(Vector3i(5, 11, 5)), Blocks.BLUE, "undo only takes back your own")
	assert_eq(b.world.checksum(), world.checksum())
	_until(func(): return a.poses.has(0) and a.poses.has(b.my_slot), "sees the others")
	b.request_emote(1)
	var seen := []
	a.emote_received.connect(func(slot, e): seen.append([slot, e]))
	_until(func(): return seen == [[b.my_slot, 1]], "emote arrives")
	_finish()


func test_animals_and_time_are_shared() -> void:
	var herd := AnimalHerd.new(world, 1)
	herd.add(Animals.COW, Vector3(10, 11, 10))
	host.nature = func(): return [0.4, herd.state(), Weather.RAIN]
	host.pet_wanted.connect(func(slot, animal):
		herd.pet(animal, slot)
		host.send_petted(animal))
	var a := _pair("a")
	var b := _pair("b")
	var hearts := []
	b.petted.connect(func(animal): hearts.append(animal))
	var heard := []
	a.nature_received.connect(func(time, animals, weather): heard.assign([time, animals, weather]))
	_until(func(): return heard == [0.4, herd.state(), Weather.RAIN], "the visitor hears about the animals and the weather")
	a.request_pet(0)
	_until(func(): return hearts == [0], "everybody sees the heart")
	assert_eq(herd.animals[0]["leader"], a.my_slot)
	assert_ne(host.guest_position(a.my_slot), null)
	assert_eq(host.guest_position(4), null)
	_finish()


func test_everybody_learns_the_names() -> void:
	host.my_name = "Papa"
	var a := _guest("a")
	a.my_name = "Zoë"
	_join(a, host.open_pairing())
	_until(func(): return a.state == NetGuest.PLAYING, "joins")
	var b := _pair("b")
	_until(func(): return b.names == {0: "Papa", 1: "Zoë", 2: ""}, "newcomer knows everybody")
	b.my_name = "Leo"
	_until(func(): return a.names.get(2) == "Leo" and host.names()[2] == "Leo", "a new name reaches all")
	b._send(["name", "x\n<b>\u202e" + "y".repeat(50), 1])
	_until(func(): return a.names.get(2, "").begins_with("x"), "odd names are cleaned")
	assert_eq(a.names[2], "xbyyyyyyyyyy")
	_finish()


## Adds a player with a photo (a plain coloured square, never a real one).
func _add_with_photo(p: ProfileService, name: String, color: Color) -> void:
	var image := Image.create_empty(ProfileService.PHOTO_SIZE, ProfileService.PHOTO_SIZE, false, Image.FORMAT_RGB8)
	image.fill(color)
	p.add(name, ProfileService.PHOTO, p.save_photo(image))


func _complete(p: ProfileService, count: int) -> bool:
	return p.players.size() == count and p.missing_photos().is_empty()


func test_players_are_shared_between_paired_pcs() -> void:
	host.profiles = ProfileService.new(root + "host")
	_add_with_photo(host.profiles, "Anna", Color.RED)
	var a := _guest("a")
	a.profiles = ProfileService.new(root + "a")
	_add_with_photo(a.profiles, "Leo", Color.BLUE)
	_join(a, host.open_pairing())
	_until(func(): return _complete(host.profiles, 2) and _complete(a.profiles, 2), "both lists and photos complete")
	# A third PC gets the photo of a player it has never met from the host.
	var d := _guest("d")
	d.profiles = ProfileService.new(root + "d")
	_join(d, host.open_pairing())
	_until(func(): return _complete(d.profiles, 2), "third PC has both photos")
	# A photo added during a visit reaches everybody.
	_add_with_photo(a.profiles, "Papa", Color.GREEN)
	a.send_players()
	_until(func(): return _complete(host.profiles, 3) and _complete(d.profiles, 3), "new photo travels on")
	d.leave()
	a.leave()
	_until(func(): return host.guests.is_empty(), "leaves")
	# A paired PC can also fetch the list without visiting.
	_add_with_photo(host.profiles, "Mia", Color.WHITE)
	var b := _guest("a")
	b.profiles = ProfileService.new(root + "a")
	_add_with_photo(b.profiles, "Zoe", Color.BLACK)
	b.list_only = true
	_join(b)
	_until(func(): return ended.has("done"), "lists compared")
	assert_true(_complete(b.profiles, 5) and _complete(host.profiles, 5), "photos copied both ways")
	assert_eq(host.online_count(), 0, "nobody took a seat")
	# A new PC can pair with the code the same way, and is paired from then on.
	var n := _guest("new")
	n.profiles = ProfileService.new(root + "new")
	n.list_only = true
	ended.clear()
	_join(n, host.open_pairing())
	_until(func(): return ended.has("done"), "paired without a visit")
	assert_true(_complete(n.profiles, 5), "it has all players and photos")
	ended.clear()
	_join(n)
	_until(func(): return ended.has("done"), "no code needed the next time")
	# A PC that is not paired learns nothing.
	var c := _guest("stranger")
	c.profiles = ProfileService.new(root + "stranger")
	c.list_only = true
	_join(c)
	_until(func(): return ended.has("not_paired"), "refused")
	assert_eq(c.profiles.players.size(), 0)
	assert_false(DirAccess.dir_exists_absolute(root + "stranger/photos"))
	_finish()


func test_unpaired_pc_and_wrong_code_are_refused() -> void:
	var g := _guest("stranger")
	_join(g)
	_until(func(): return ended.size() == 1, "refused")
	assert_eq(ended[0], "not_paired")
	_join(g, "123456")
	_until(func(): return ended.size() == 2, "refused")
	assert_eq(ended[1], "no_code", "codes only work while a grown-up shows one")
	var code := host.open_pairing()
	var wrong := "000000" if code != "000000" else "111111"
	for i in NetHost.CODE_TRIES:
		_join(g, wrong)
		_until(func(): return ended.size() == 3 + i, "wrong code %d" % i)
		assert_eq(ended[-1], "wrong_code")
	assert_eq(host.pairing_code, "", "five misses close the pairing window")
	assert_eq(host.online_count(), 0)
	_finish()


func test_code_works_once_and_pairing_is_remembered() -> void:
	var g := _guest("a")
	var code := host.open_pairing()
	_join(g, code)
	_until(func(): return g.state == NetGuest.PLAYING, "joins")
	assert_eq(host.pairing_code, "", "used up")
	g.leave()
	_until(func(): return host.guests.is_empty(), "leaves")
	var again := NetGuest.new()
	again.my_pose = g.my_pose
	guests.append(again)
	again.entered.connect(func(_p, _y): again.finish_loading())
	again.join(PairingStore.new(root + "a"), store.device_id, "127.0.0.1", PORT)
	_until(func(): return again.state == NetGuest.PLAYING, "joins without a code after a restart")
	_finish()


## PCs that were linked before the game encrypted have a token but no certificate.
func test_pcs_linked_before_encryption_need_no_new_code() -> void:
	var token := Crypto.new().generate_random_bytes(32)
	var g := _guest("a")
	store.link_old(g.store.device_id, token)
	g.store.link_old(store.device_id, token)
	_join(g)
	_until(func(): return g.state == NetGuest.PLAYING, "joins with its old token")
	assert_eq(PairingStore.new(root + "a").certificate_of(store.device_id), store.tls_certificate, "and knows the certificate now")
	assert_true(store.family.has(g.store.device_id) and g.store.family.has(store.device_id), "both are one family now")
	assert_true(store.old_links.is_empty() and g.store.old_links.is_empty())
	_finish()


## Somebody else on the network who took over the address of the host.
func test_an_impostor_learns_and_gets_nothing() -> void:
	var g := _pair("a")
	g.leave()
	_until(func(): return host.guests.is_empty(), "leaves")
	host.stop()
	store.tls_key = ""  # the same id, but another certificate
	host.start(world, cmds, store, PORT, FIND)
	var again := _guest("a")
	_join(again)
	_until(func(): return ended.size() == 1, "gives up")
	assert_eq(ended[0], "unreachable")
	assert_eq(host.guests.size(), 0)
	_finish()


## What travels over the Wi-Fi cannot be read there.
func test_messages_are_encrypted() -> void:
	var front := PacketPeerUDP.new()
	assert_eq(front.bind(PORT + 5, "127.0.0.1"), OK)
	var back := PacketPeerUDP.new()
	back.bind(0, "127.0.0.1")
	back.set_dest_address("127.0.0.1", PORT)
	var heard := [PackedByteArray()]
	var pass_on := func():
		while front.get_available_packet_count() > 0:
			var bytes := front.get_packet()
			heard[0].append_array(bytes)
			back.set_meta("port", front.get_packet_port())
			back.put_packet(bytes)
		while back.get_available_packet_count() > 0:
			var bytes := back.get_packet()
			heard[0].append_array(bytes)
			front.set_dest_address("127.0.0.1", back.get_meta("port"))
			front.put_packet(bytes)
	var g := _guest("a")
	g.my_name = "Secretname"
	g.join(g.store, store.device_id, "127.0.0.1", PORT + 5, host.open_pairing())
	_until(func():
		pass_on.call()
		return host.names().get(1) == "Secretname", "the name arrives")
	assert_true(heard[0].size() > 2000)
	for word in ["Secretname", "welcome", "login", g.store.device_id]:
		assert_eq(heard[0].hex_encode().find(word.to_utf8_buffer().hex_encode()), -1, word + " can be read")
	front.close()
	back.close()
	_finish()


func test_a_removed_pc_goes_home_and_needs_a_new_code() -> void:
	var g := _pair("a")
	g.my_name = "Leo"
	_until(func(): return store.note(g.store.device_id, "name", "") == "Leo", "the host remembers who plays there")
	store.remove_pc(g.store.device_id)
	host.turn_away(g.store.device_id)
	_until(func(): return ended.size() == 1, "told")
	assert_eq(ended[0], "not_paired")
	_join(g)
	_until(func(): return ended.size() == 2, "refused")
	assert_eq(ended[1], "not_paired")
	_finish()


## Lets a guest host an island of its own on the next port, to be visited.
func _host_on(p_store: PairingStore, port: int) -> NetHost:
	var h := NetHost.new()
	assert_eq(h.start(world, WorldCommands.new(world), p_store, port, port + 1), OK, "second host starts")
	more_hosts.append(h)
	return h


func test_one_code_links_a_pc_with_all_others() -> void:
	var a := _pair("a")
	var b := _pair("b")
	a.leave()
	b.leave()
	_until(func(): return host.guests.is_empty(), "both leave")
	assert_true(store.family.has(a.store.device_id) and store.family.has(b.store.device_id))
	assert_true(b.store.family.has(a.store.device_id), "the later one has heard of the earlier one")
	# The PC that showed the code visits the one that typed it.
	var h := _host_on(a.store, PORT + 20)
	var back := NetGuest.new()
	guests.append(back)
	back.my_pose = a.my_pose
	back.entered.connect(func(_p, _y): back.finish_loading())
	back.join(store, a.store.device_id, "127.0.0.1", PORT + 20)
	_until(func(): return back.state == NetGuest.PLAYING, "the link works in the other direction")
	# These two never met, and a has not even heard of b.
	a.store.family.lose(b.store.device_id)
	_join_there(b, a.store)
	_until(func(): return b.state == NetGuest.PLAYING, "two PCs that never met know each other")
	assert_eq(h.online_count(), 2)
	# And the other way round, when only the host can show an introduction.
	b.leave()
	b.store.family.lose(a.store.device_id)
	_join_there(b, a.store)
	_until(func(): return b.state == NetGuest.PLAYING, "the host introduces itself")
	_finish()


func _join_there(g: NetGuest, p_host: PairingStore) -> void:
	g.world = null
	g.join(g.store, p_host.device_id, "127.0.0.1", PORT + 20)


func test_a_removed_pc_is_removed_everywhere() -> void:
	var a := _pair("a")
	var b := _pair("b")
	b.leave()
	store.remove_pc(b.store.device_id)
	host._tell_family()
	_until(func(): return a.store.family.removed.has(b.store.device_id), "a hears it at once")
	a.leave()
	_host_on(a.store, PORT + 20)
	ended.clear()
	_join_there(b, a.store)
	_until(func(): return ended.size() == 1, "refused there too")
	assert_eq(ended[0], "not_paired")
	# With a new code it belongs to the family again.
	_join(b, host.open_pairing())
	_until(func(): return b.state == NetGuest.PLAYING, "linked again")
	b.leave()
	ended.clear()
	_join_there(b, a.store)
	_until(func(): return b.state == NetGuest.PLAYING, "and a accepts it")
	_finish()


func test_nobody_can_forge_an_introduction() -> void:
	var a := _pair("a")
	var evil := PairingStore.new(root + "evil")
	evil.identity()
	var id := evil.device_id
	# Signed by itself, but in the name of a PC that the host knows.
	evil.family.mine[a.store.device_id] = {"when": 2000000000, "signature": evil.family.prove("x", PackedByteArray()).hex_encode()}
	assert_false(store.merge_family(evil.family.to_message()))
	assert_false(store.family.has(id))
	# A PC that says it is another one of the family.
	var g := _guest("evil")
	g.store.device_id = a.store.device_id
	g.store.tls_certificate = ""
	g.store.tls_key = ""
	a.leave()
	g.store.link(store.device_id, store.family.public_key, store.tls_certificate)
	_join(g)
	_until(func(): return ended.size() == 1, "refused")
	assert_eq(ended[0], "not_paired")
	for nonsense in [null, 3, [1], [["x", 1, 2, 3, 4, 5]], [[id, "", "", 5, a.store.device_id, "zz"]]]:
		assert_false(store.merge_family(nonsense))
	_finish()


func test_without_an_island_a_pc_only_answers() -> void:
	host.stop()
	host.start(null, null, store, PORT, FIND)
	host.profiles = ProfileService.new(root + "host")
	host.profiles.add("Anna", "face1")
	var a := _guest("a")
	a.profiles = ProfileService.new(root + "a")
	a.list_only = true
	var cards := []
	a.card_received.connect(func(names, _c, _p): cards.append(names))
	_join(a, host.open_pairing())
	_until(func(): return ended.has("done"), "linked without an island")
	assert_eq(a.profiles.players.size(), 1)
	assert_eq(cards, [[]])
	var b := _guest("a")
	_join(b)
	_until(func(): return ended.has("not_shared"), "but it cannot be visited")
	_finish()


func test_the_card_of_a_shared_island() -> void:
	host.my_name = "Papa"
	host.my_color = 7
	var image := Image.create_empty(NetProtocol.CARD_SIZE.x, NetProtocol.CARD_SIZE.y, false, Image.FORMAT_RGB8)
	image.fill(Color.RED)
	host.picture = func(): return image.get_data()
	_pair("a")
	var b := _guest("b")
	b.profiles = ProfileService.new(root + "b")
	b.list_only = true
	var cards := []
	b.card_received.connect(func(names, colors, picture): cards.append([names, colors[0], picture.get_pixel(3, 3)]))
	_join(b, host.open_pairing())
	_until(func(): return not cards.is_empty(), "the card")
	assert_eq(cards, [[["Papa", ""], 7, Color.RED]])
	_finish()


func test_nobody_wears_the_same_colour() -> void:
	host.my_name = "Papa"
	host.my_color = 4
	var a := _pair("a")
	var b := _pair("b")
	for g in [a, b]:
		g.my_color = 4
		g.my_name = "Leo"
	_until(func(): return host.names() == {0: "Papa", 1: "Leo", 2: "Leo"}, "the names")
	assert_eq(host.colors()[0], 4)
	var worn := host.colors().values()
	assert_true(worn[0] != worn[1] and worn[1] != worn[2] and worn[0] != worn[2], str(worn))
	a.my_color = 9
	a.my_name = "Leo"
	_until(func(): return b.colors.get(1) == 9 and a.colors == b.colors and a.colors == host.colors(), "everybody sees the same colours")
	_finish()


## A PC whose firewall lets nothing in hears no knock, and can say so.
func test_the_others_knock() -> void:
	var other := PairingStore.new(root + "other")
	var h := NetHost.new()
	more_hosts.append(h)
	assert_eq(h.start(null, null, other, PORT + 20, PORT + 21), OK)
	var finder := IslandFinder.new()
	store.extra_addresses = ["127.0.0.1"]
	finder.setup(store, PORT + 21)
	finder.start()
	_until(func():
		finder.poll(0.005)
		return finder.found.has(other.device_id), "found")
	assert_false(finder.found[other.device_id]["sharing"])
	assert_eq(host.knocked_at, 0)
	var question := NetProtocol.encode([NetProtocol.FIND_MAGIC, "knock?", NetProtocol.VERSION, FIND])
	finder._udp.set_dest_address("127.0.0.1", FIND)
	finder._udp.put_packet(question)
	for i in 40:
		host.poll(0.005)
		OS.delay_msec(5)
	assert_eq(host.knocked_at, 0, "its own knock does not count")
	finder._udp.set_dest_address("127.0.0.1", PORT + 21)
	finder._udp.put_packet(question)
	_until(func(): return host.knocked_at > 0, "the knock arrives")
	finder.free()
	_finish()


func test_visitors_share_the_race_cars() -> void:
	var a := _pair("a")
	var b := _pair("b")
	var cars := RaceCars.new(world)
	for i in 2:
		var spot := Vector3(6.5 + i * 5, 11, 8.5)
		cars.cars.append({"driver": -1, "pos": spot, "yaw": 0.0, "steer": 0.0, "laps": 0, "idle": 0.0, "home": spot})
	host.cars = cars
	var there := RaceCars.new(b.world)
	b.cars_received.connect(func(s): there.show(s, b.my_slot))
	a.request_ride(5)
	a.send_car(Vector3(20, 11, 20), 0.0, 0.0, 0)
	a.request_ride(1)
	_until(func(): return there.car_of(a.my_slot) == 1, "b sees a in the car")
	assert_eq(cars.cars[1]["pos"].x, 11.5, "nobody moves a car without sitting in it")
	b.request_ride(1)
	a.send_car(Vector3(20, 11, 20), 1.5, 0.5, 2)
	_until(func(): return there.cars[1]["pos"] == Vector3(20, 11, 20) and there.cars[1]["laps"] == 2, "and where a drives")
	assert_eq(cars.car_of(b.my_slot), -1, "the car is taken")
	host.tell_stop(0, true)
	b.request_ride(0)
	a.request_ride(-1)
	b.request_emote(1)
	var waved := []
	host.emote_received.connect(func(_s, _e): waved.append(true))
	_until(func(): return not waved.is_empty(), "the message after it")
	assert_eq([cars.car_of(a.my_slot), cars.car_of(b.my_slot)], [1, -1], "nothing changes during a pause")
	host.tell_stop(-1, false)
	a.request_ride(-1)
	_until(func(): return there.car_of(a.my_slot) == -1, "a gets out")
	_finish()


func test_visitors_race() -> void:
	var a := _pair("a")
	var b := _pair("b")
	var cars := RaceCars.new(world)
	cars.cars.append({"driver": a.my_slot, "pos": Vector3(6, 11, 8), "yaw": 0.0, "steer": 0.0, "laps": 0, "idle": 0.0, "home": Vector3(6, 11, 8)})
	host.cars = cars
	var wanted := []
	var finished := []
	var heard := []
	host.race_wanted.connect(func(kind): wanted.append(kind))
	host.race_finished.connect(func(slot, seconds): finished.append([slot, seconds]))
	b.race_received.connect(func(kind, grid): heard.append([kind, grid]))
	b.places_received.connect(func(places): heard.append(places))
	b.request_race(Race.WITH_WINNER)
	b.send_finish(12.5)
	a.request_race(Race.FOR_FUN)
	_until(func(): return not wanted.is_empty() and not finished.is_empty(), "the host hears both")
	assert_eq(wanted, [Race.FOR_FUN], "only who sits in a car can start a race")
	assert_eq(finished, [[b.my_slot, 12.5]])
	host.send_race(Race.WITH_WINNER, PackedInt32Array([2, 0, 1]))
	host.send_places(PackedFloat32Array([1, 80.0]))
	_until(func(): return heard.size() == 2, "everybody hears the start and the places")
	assert_eq(heard, [[Race.WITH_WINNER, PackedInt32Array([2, 0, 1])], PackedFloat32Array([1, 80.0])])
	_finish()


func test_a_paused_island_does_not_change() -> void:
	var g := _pair("a")
	var told := []
	g.stop_received.connect(func(seconds, frozen): told.append([seconds, frozen]))
	host.tell_stop(120, false)
	host.tell_stop(0, true)
	_until(func(): return told == [[120, false], [0, true]], "the visitor hears it")
	g.request_place(Vector3i(10, 11, 8), Blocks.RED)
	g.request_emote(1)
	var waved := []
	host.emote_received.connect(func(_s, _e): waved.append(true))
	_until(func(): return not waved.is_empty(), "the message after it")
	assert_eq(world.get_block(Vector3i(10, 11, 8)), Blocks.AIR)
	var late := []
	var b := _guest("b")
	b.stop_received.connect(func(seconds, frozen): late.append([seconds, frozen]))
	_join(b, host.open_pairing())
	_until(func(): return late == [[0, true]], "somebody who comes later hears it too")
	host.tell_stop(-1, false)
	g.request_place(Vector3i(10, 11, 8), Blocks.RED)
	_until(func(): return world.get_block(Vector3i(10, 11, 8)) == Blocks.RED, "and then it goes on")
	_finish()


func test_sixth_player_is_told_the_island_is_full() -> void:
	for i in NetProtocol.MAX_GUESTS:
		_pair("g%d" % i)
	assert_eq(host.online_count(), 4)
	var g := _guest("sixth")
	_join(g, host.open_pairing())
	_until(func(): return ended.size() == 1, "refused")
	assert_eq(ended[0], "full")
	assert_eq(host.online_count(), 4, "the others stay")
	_finish()


func test_host_checks_every_request() -> void:
	var g := _pair("a")
	var before := world.checksum()
	g.request_place(Vector3i(30, 11, 30), Blocks.RED)  # too far away
	g.request_place(Vector3i(9, 11, 9), Blocks.BEDROCK)  # not a building block
	g.request_place(Vector3i(8, 11, 8), Blocks.RED)  # inside a player
	g.request_place(Vector3i(9, 11, 9), 999)
	g._send(["place", "nonsense", 3])
	g._send(["place"])
	g._send(["pose", Vector3(NAN, 0, 0), 0.0, 0.0, false])
	g._send(["pose", Vector3(9999, 0, 0), 0.0, 0.0, false])
	g._send(["emote", 99])
	g._send(["surprise", 1])
	g.request_place(Vector3i(10, 11, 8), Blocks.RED)  # fine, and arrives last
	_until(func(): return g.world.get_block(Vector3i(10, 11, 8)) == Blocks.RED, "good request works")
	assert_eq(host.guests[g.my_slot]["position"], Vector3(8.5, 11, 8.5))
	cmds.undo(g.my_slot)
	assert_eq(world.checksum(), before, "nothing else changed")
	g._send(["place", "x".repeat(5000)])
	_until(func(): return host.online_count() == 0, "oversized messages end the connection")
	_finish()


func test_a_lost_guest_is_parked_and_comes_back() -> void:
	var g := _pair("a")
	var slot := g.my_slot
	var lost := []
	g.connection_lost.connect(func(): lost.append(true))
	host._drop(host.guests[slot]["id"])
	assert_eq(host.roster(), {0: true, slot: false}, "parked")
	cmds.apply(WorldCommands.place(Vector3i(20, 11, 20), Blocks.PINK))  # missed by the guest
	_until(func(): return lost.size() == 1, "guest notices")
	var changed := []
	g.rejoined.connect(func(chunks): changed.append_array(chunks))
	_until(func(): return g.state == NetGuest.PLAYING, "comes back", 10.0)
	assert_eq(g.my_slot, slot, "same seat")
	assert_eq(changed, [Vector2i(1, 1)], "only the changed part is redrawn")
	assert_eq(g.world.checksum(), world.checksum())
	_finish()


func test_parked_guest_leaves_after_a_while() -> void:
	var g := _pair("a")
	guests.clear()  # its program was closed without saying goodbye
	g.free.call_deferred()
	host._drop(host.guests[g.my_slot]["id"])
	host.parked_ms = 50
	_until(func(): return host.guests.is_empty(), "gone")
	assert_eq(host.last_places[g.store.device_id].size(), 4, "their place is remembered")
	_finish()


func test_host_closing_sends_guests_home() -> void:
	_pair("a")
	_stop_host()
	_until(func(): return ended.size() == 1, "told")
	assert_eq(ended[0], "closed")
	_finish()


## The host waits until its visitors have gone, so it needs to run beside them.
func _stop_host(meanwhile := Callable()) -> void:
	var t := Thread.new()
	t.start(host.stop)
	while t.is_alive():
		if meanwhile.is_valid():
			meanwhile.call()
		for g in guests:
			g.poll(0.005)
		OS.delay_msec(5)
	t.wait_to_finish()


## Weak Wi-Fi may swallow a whole packet, so the goodbye must not be in just one.
func test_goodbye_survives_a_lost_packet() -> void:
	var front := PacketPeerUDP.new()  # stands between the guest and the host
	assert_eq(front.bind(PORT + 5, "127.0.0.1"), OK)
	var back := PacketPeerUDP.new()
	back.bind(0, "127.0.0.1")
	back.set_dest_address("127.0.0.1", PORT)
	var pass_on := func(lose: int):
		while front.get_available_packet_count() > 0:
			var bytes := front.get_packet()
			front.set_dest_address("127.0.0.1", front.get_packet_port())
			back.put_packet(bytes)
		while back.get_available_packet_count() > 0:
			var bytes := back.get_packet()
			if lose > 0:
				lose -= 1
			else:
				front.put_packet(bytes)
	var g := _guest("a")
	g.join(g.store, store.device_id, "127.0.0.1", PORT + 5, host.open_pairing())
	_until(func():
		pass_on.call(0)
		return g.state == NetGuest.PLAYING, "joins")
	for i in 40:  # until everything else has been delivered
		host.poll(0.0)
		g.poll(0.0)
		pass_on.call(0)
		OS.delay_msec(5)
	_stop_host(pass_on.bind(1))
	assert_eq(ended, ["closed"] as Array[String])
	front.close()
	back.close()
	_finish()


func test_finds_the_island_without_an_address() -> void:
	var finder := IslandFinder.new()
	var other := PairingStore.new(root + "finder")
	other.extra_addresses = ["127.0.0.1", "8.8.8.8"]
	finder.setup(other, FIND)
	finder.start()
	_until(func():
		finder.poll(0.005)
		return finder.found.has(store.device_id), "found")
	assert_eq(finder.found[store.device_id]["port"], PORT)
	assert_eq(finder.found[store.device_id]["players"], 1)
	finder.free()
	_finish()


func test_only_home_addresses_count() -> void:
	for a in ["192.168.1.20", "10.0.0.5", "172.16.3.4", "127.0.0.1", "::ffff:192.168.0.2"]:
		assert_true(NetProtocol.is_home_address(a), a)
	for a in ["8.8.8.8", "172.32.0.1", "192.169.1.1", "2001:db8::1", "", "192.168.1", "192.168.1.999"]:
		assert_false(NetProtocol.is_home_address(a), a)
	_finish()


func test_grown_up_pin() -> void:
	assert_false(store.has_pin())
	store.set_pin("4821")
	var again := PairingStore.new(root + "host")
	assert_true(again.has_pin(), "remembered")
	assert_eq(again.device_id, store.device_id)
	assert_true(again.check_pin("4821"))
	for i in PairingStore.PIN_TRIES:
		assert_false(again.check_pin("0000"))
	assert_false(again.check_pin("4821"), "rests after too many wrong tries")
	# Value by value: the scrambled PIN is random letters and digits, which may contain 4821 by chance.
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root + "host/together.json"))
	assert_true(saved.has("pin_hash"))
	for key in saved:
		assert_ne(str(saved[key]), "4821", key + " is not the PIN itself")
	_finish()


## The safety promise: the game has no way to reach the internet.
func test_no_internet_code_anywhere() -> void:
	var banned := ["HTTPClient", "HTTPRequest", "UPNP", "WebSocket", "StreamPeerTCP", "TCPServer", "WebRTC", "OS.shell_open"]
	var own_network := ["net_protocol.gd", "net_host.gd", "net_guest.gd", "island_finder.gd", "parent_host.gd", "parent_link.gd", "updates.gd"]
	for dir in ["core", "render", "player", "services", "ui", "net", "."]:
		for f in DirAccess.get_files_at("res://" + dir):
			if not f.ends_with(".gd"):
				continue
			var text := FileAccess.get_file_as_string("res://%s/%s" % [dir, f])
			# Only the installer for linked PCs travels over TCP, and only inside the home network.
			var allowed := ["StreamPeerTCP", "TCPServer"] if dir == "net" and f == "updates.gd" else []
			if dir == "net" and f == "phone_link.gd":  # and the minutes for the phone page, the same
				allowed = ["HTTPClient"]
				assert_eq([text.count("HTTPClient.new()"), text.count("connect_to_host("), text.count("not NetProtocol.is_home_address(")], [1, 1, 1])
			elif not allowed.is_empty():
				assert_eq(text.count("StreamPeerTCP.new()") + text.count("take_connection()"), 2, "one way out and one way in")
				assert_eq(text.count("not NetProtocol.is_home_address("), 2, "and each looks at the address first")
			for word in banned.filter(func(w): return not w in allowed):
				assert_false(text.contains(word), "%s uses %s" % [f, word])
			if not f in own_network:
				for word in ["PacketPeerUDP", "ENetMultiplayerPeer", "ENetConnection"]:
					assert_false(text.contains(word), "%s uses %s" % [f, word])
	_finish()
