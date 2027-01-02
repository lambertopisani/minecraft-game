extends TestCase
## The link with the phone page. tools/phone_test.py tries it with the real program.

const KEY := "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"


func test_addresses() -> void:
	assert_eq(PhoneLink.read_address(" 192.168.1.20 "), ["192.168.1.20", 24685])
	assert_eq(PhoneLink.read_address("http://my_nas:8080/"), ["my_nas", 8080])
	for wrong in ["", "a b", "x:y", "1.2.3.4:99999", "nas:1:2", "-x", "nas\r\nX: 1"]:
		assert_eq(PhoneLink.read_address(wrong), [], wrong)


func test_address_and_key_travel_to_linked_pcs() -> void:
	var a := GameSettings.new()
	var b := GameSettings.new()
	assert_false(a.to_dict().has("phone"), "nothing to tell")
	a.choose_phone("nas:24685", KEY)
	assert_true(b.merge(JSON.parse_string(JSON.stringify(a.to_dict()))), "also as saved")
	assert_eq(b.phone, a.phone)
	assert_false(a.merge(b.to_dict()), "nothing new")
	b.choose_phone("", "")
	assert_true(a.merge(b.to_dict()))
	assert_eq(a.phone[0], "", "stopped everywhere")


func test_nonsense_is_not_taken() -> void:
	var s := GameSettings.new()
	for wrong in [1, [], ["nas", KEY], ["nas", "xy", 9], ["a b", KEY, 9], ["", KEY, 9], ["nas", "", 9], [3, KEY, 9], ["nas", KEY, "9"], ["nas", KEY, 0]]:
		assert_false(s.merge({"phone": wrong}), str(wrong))
	assert_eq(s.phone, ["", "", 0])
