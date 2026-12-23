class_name Family
extends RefCounted
## The PCs that belong together. A PC joins once, with the code that any one of
## them shows, and from then on all of them know each other, in both directions.
##
## How a PC gets to trust another one it has never met: every PC has a key of its own
## that never leaves it. The PC that showed (or typed) the code signs an introduction,
## "this PC belongs to us". The newcomer shows that to the others, who know the
## signature. So nobody has to type a code twice, and a stranger has nothing to show.
##
## Removing a PC is signed too and travels the same way. The later of the two counts.

const MAX_PCS := 12
const MAX_TEXT := 4096  # of a key or a certificate

var my_id := ""
var certificate := ""
var public_key := ""
## The other PCs: id -> {"public", "certificate", "when": seconds, "by": who introduced it, "signature": hex}
var members := {}
## Introductions of this PC, to show to others: who signed it -> {"when", "signature"}
var mine := {}
## PCs that were removed: id -> {"when", "by", "signature"}
var removed := {}

var _key: CryptoKey


func setup(id: String, key: CryptoKey, p_certificate: String) -> void:
	my_id = id
	_key = key
	certificate = p_certificate
	public_key = key.save_to_string(true)


func has(id: String) -> bool:
	return members.has(id)


func is_empty() -> bool:
	return members.is_empty()


# ---------- joining and leaving ----------

## A grown-up let this PC in, here.
func introduce(id: String, p_public: String, p_certificate: String) -> void:
	if id == my_id or not _is_id(id):
		return
	var when := maxi(_now(), int(removed.get(id, {}).get("when", 0)) + 1)
	if members.has(id):
		when = maxi(when, members[id]["when"] + 1)
	elif members.size() >= MAX_PCS:
		return
	removed.erase(id)
	members[id] = {"public": p_public, "certificate": p_certificate, "when": when, "by": my_id,
		"signature": _sign(_welcome_text(id, p_public, p_certificate, when)).hex_encode()}


## A grown-up took this PC off the list, here.
func remove(id: String) -> void:
	if not members.has(id):
		return
	var when := maxi(_now(), members[id]["when"] + 1)
	_forget(id, {"when": when, "by": my_id, "signature": _sign(_goodbye_text(id, when)).hex_encode()})


## Only here, without telling anybody: that PC does not know this one any more.
func lose(id: String) -> void:
	members.erase(id)
	mine.erase(id)


func _forget(id: String, goodbye: Dictionary) -> void:
	lose(id)
	removed[id] = goodbye
	while removed.size() > MAX_PCS * 2:
		var oldest: String = removed.keys().reduce(func(a, b): return a if removed[a]["when"] <= removed[b]["when"] else b)
		removed.erase(oldest)
	# Its word no longer counts for others, so vouch for the PCs it introduced.
	for other in members:
		var m: Dictionary = members[other]
		if m["by"] == id:
			m["by"] = my_id
			m["signature"] = _sign(_welcome_text(other, m["public"], m["certificate"], m["when"])).hex_encode()


# ---------- telling each other ----------

## This PC's own introductions, for a PC that may not know it yet.
func introductions() -> Array:
	var out := []
	for by in mine:
		out.append([my_id, public_key, certificate, mine[by]["when"], by, mine[by]["signature"]])
	return out


## Everything this PC knows. A removed PC has no key.
func to_message() -> Array:
	var out := introductions()
	for id in members:
		var m: Dictionary = members[id]
		out.append([id, m["public"], m["certificate"], m["when"], m["by"], m["signature"]])
	for id in removed:
		out.append([id, "", "", removed[id]["when"], removed[id]["by"], removed[id]["signature"]])
	return out


## Adds what another PC knows, as far as a PC that this one knows has signed it.
## Returns true if something here changed.
func merge(list) -> bool:
	if not (list is Array) or list.size() > MAX_PCS * 5:
		return false
	var news := false
	var left: Array = list.filter(_is_entry)
	var again := true
	while again:  # a new PC may vouch for the next one
		again = false
		for e in left.duplicate():
			if e[4] != my_id and not members.has(e[4]):
				continue
			left.erase(e)
			if _merge_one(e):
				news = true
				again = true
	return news


func _merge_one(e: Array) -> bool:
	var id: String = e[0]
	var goodbye: bool = e[1] == ""
	if id == my_id:
		if goodbye or e[1] != public_key or e[2] != certificate or mine.has(e[4]) and mine[e[4]]["when"] >= e[3]:
			return false
	elif e[3] <= int(removed.get(id, {}).get("when", -1)) or (members.has(id) and e[3] <= members[id]["when"]):
		return false
	elif not goodbye and not members.has(id) and members.size() >= MAX_PCS:
		return false
	var text := _goodbye_text(id, e[3]) if goodbye else _welcome_text(id, e[1], e[2], e[3])
	if not verify(public_key if e[4] == my_id else members[e[4]]["public"], text, e[5].hex_decode()):
		return false
	if id == my_id:
		mine[e[4]] = {"when": e[3], "signature": e[5]}
	elif goodbye:
		_forget(id, {"when": e[3], "by": e[4], "signature": e[5]})
	else:
		members[id] = {"public": e[1], "certificate": e[2], "when": e[3], "by": e[4], "signature": e[5]}
		removed.erase(id)
	return true


static func _is_entry(e) -> bool:
	return e is Array and e.size() == 6 and _is_id(e[0]) and e[1] is String and e[2] is String and e[3] is int \
		and _is_id(e[4]) and e[4] != e[0] and e[5] is String and e[5].length() <= 1024 and e[5].is_valid_hex_number() \
		and e[1].length() <= MAX_TEXT and e[2].length() <= MAX_TEXT and (e[1] == "") == (e[2] == "")


static func _is_id(value) -> bool:
	return value is String and value.length() == 32 and value.is_valid_hex_number()


# ---------- proving who you are ----------

## Only this PC can make this, and everybody who knows its public key can check it.
func prove(text: String, numbers: PackedByteArray) -> PackedByteArray:
	return _sign(text + numbers.hex_encode())


## True if the owner of this public key said so.
static func verify(p_public: String, text: String, signature: PackedByteArray) -> bool:
	var key := CryptoKey.new()
	if p_public.length() > MAX_TEXT or not p_public.begins_with("-----BEGIN PUBLIC KEY-----") or signature.is_empty() \
			or key.load_from_string(p_public, true) != OK:
		return false
	return Crypto.new().verify(HashingContext.HASH_SHA256, text.sha256_buffer(), signature, key)


func _sign(text: String) -> PackedByteArray:
	return Crypto.new().sign(HashingContext.HASH_SHA256, text.sha256_buffer(), _key)


static func _welcome_text(id: String, p_public: String, p_certificate: String, when: int) -> String:
	return "welcome|%s|%s|%s|%d" % [id, p_public.sha256_text(), p_certificate.sha256_text(), when]


static func _goodbye_text(id: String, when: int) -> String:
	return "goodbye|%s|%d" % [id, when]


static func _now() -> int:
	return int(Time.get_unix_time_from_system())


# ---------- saving ----------

func to_dict() -> Dictionary:
	return {"members": members, "mine": mine, "removed": removed}


func from_dict(d) -> void:
	if not (d is Dictionary):
		return
	for part in [["members", members, ["public", "certificate", "by", "signature"]], ["mine", mine, ["signature"]], ["removed", removed, ["by", "signature"]]]:
		var saved = d.get(part[0])
		for id in saved if saved is Dictionary else {}:
			var one = saved[id]
			if _is_id(id) and one is Dictionary and part[2].all(func(key): return one.get(key) is String):
				var kept := {"when": int(one.get("when", 0))}
				for key in part[2]:
					kept[key] = one[key]
				part[1][id] = kept
