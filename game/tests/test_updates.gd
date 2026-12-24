extends TestCase
## New versions of the game: only an installer that we signed counts, and only a newer one.

var root: String
var key: CryptoKey
var public_key: String
static var _made: CryptoKey  # making a key takes a moment


func before_each() -> void:
	root = "user://test_updates_%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(root + "update")
	if _made == null:
		_made = Crypto.new().generate_rsa(2048)
	key = _made
	public_key = key.save_to_string(true)


## The same as tools/make_installer.py does.
static func sign_file(path: String, body: PackedByteArray, which: int, with: CryptoKey) -> void:
	var text := ("block-island|%d|%d|%s" % [which, body.size(), Updates._sha256(body).hex_encode()]).to_ascii_buffer()
	var signature := Crypto.new().sign(HashingContext.HASH_SHA256, Updates._sha256(text), with)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(body)
	f.store_buffer(text)
	f.store_buffer(signature)
	f.store_32(text.size())
	f.store_32(signature.size())
	f.store_buffer(Updates.MAGIC.to_ascii_buffer())


func _body() -> PackedByteArray:
	return "this is the installer".repeat(1000).to_ascii_buffer()


func test_a_signed_installer_says_its_version() -> void:
	sign_file(root + "a.exe", _body(), 7, key)
	assert_eq(Updates.read_build(root + "a.exe", public_key), 7)
	assert_eq(Updates.read_build(root + "a.exe", Updates.PUBLIC_KEY), 0, "signed by somebody else")
	assert_eq(Updates.read_build(root + "none.exe", public_key), 0)


func test_the_real_key_can_be_read() -> void:
	assert_eq(CryptoKey.new().load_from_string(Updates.PUBLIC_KEY, true), OK)


func test_one_changed_byte_anywhere_is_noticed() -> void:
	sign_file(root + "a.exe", _body(), 7, key)
	var good := FileAccess.get_file_as_bytes(root + "a.exe")
	for at in [0, 9000, _body().size() - 1, _body().size() + 13, _body().size() + 40, good.size() - 100, good.size() - 14, good.size() - 10, good.size() - 1]:
		var bad := good.duplicate()
		bad[at] ^= 1
		var f := FileAccess.open(root + "b.exe", FileAccess.WRITE)
		f.store_buffer(bad)
		f.close()
		assert_eq(Updates.read_build(root + "b.exe", public_key), 0, "byte %d" % at)
	for size in [0, 10, 40, good.size() - 1]:
		var f := FileAccess.open(root + "b.exe", FileAccess.WRITE)
		f.store_buffer(good.slice(0, size))
		f.close()
		assert_eq(Updates.read_build(root + "b.exe", public_key), 0, "only %d bytes" % size)


func test_only_a_newer_version_waits() -> void:
	var u := Updates.new(PairingStore.new(root), root)
	u.build = 5
	for name in ["BlockIslandSetup-4.exe", "BlockIslandSetup-5.exe", "BlockIslandSetup-5.part", "BlockIslandSetup-7.part", "BlockIslandSetup-6.exe", "tries.json"]:
		FileAccess.open(root + "update/" + name, FileAccess.WRITE).store_string("{}")
	assert_eq(u.waiting_build(), 6)
	assert_eq(Array(DirAccess.get_files_at(root + "update")), ["BlockIslandSetup-6.exe", "BlockIslandSetup-7.part"], "the rest is cleared away")
	u.free()


func test_giving_up_after_two_tries() -> void:
	var u := Updates.new(PairingStore.new(root), root)
	u.build = 5
	u.waiting = 6
	FileAccess.open(u.folder + "tries.json", FileAccess.WRITE).store_string('{"build": 6, "tries": 1}')
	assert_false(u.gave_up())
	FileAccess.open(u.folder + "tries.json", FileAccess.WRITE).store_string('{"build": 6, "tries": 2}')
	assert_true(u.gave_up())
	u.waiting = 7
	assert_false(u.gave_up(), "another version gets its own tries")
	u.free()


func test_a_new_version_has_to_be_given_again() -> void:
	var store := PairingStore.new(root)
	var u := Updates.new(store, root)
	u._own = Updates.BUILD
	assert_false(u.is_shared())
	u.share()
	assert_true(u.is_shared())
	assert_eq(PairingStore.new(root).shared_build, Updates.BUILD, "still so after a restart")
	u.build += 1
	assert_false(u.is_shared())
	u.free()


func test_nonsense_questions_are_ignored() -> void:
	var u := Updates.new(PairingStore.new(root), root)
	for wrong in [["block-island", "update?", 1], ["block-island", "update?", 1, 5, 0], ["block-island", "update?", 1, "a".repeat(32), 0]]:
		u.on_question(wrong)
	assert_true(u.others.is_empty(), "not from a linked PC")
	u.free()
