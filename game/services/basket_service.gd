class_name BasketService
extends RefCounted
## Remembers every child's basket on this PC, in baskets.json, and whether that
## child collects or builds freely.
##
## A basket belongs to the child and not to an island, so snow from the snow
## island can become a snowman in the desert, also during a visit.

var path: String
var _saved := {}  # player id -> {"on": bool, "blocks": {}}


func _init(root := "user://") -> void:
	path = root.trim_suffix("/") + "/baskets.json"
	for p in [path, path + ".tmp"]:  # .tmp: the power went out while saving
		if FileAccess.file_exists(p):
			var data = JSON.parse_string(FileAccess.get_file_as_string(p))
			if data is Dictionary:
				_saved = data
				return


func is_on(player: String) -> bool:
	var one = _saved.get(player)
	return one is Dictionary and one.get("on") == true


func basket_of(player: String) -> Basket:
	var one = _saved.get(player)
	return Basket.from_dict(one.get("blocks") if one is Dictionary else null)


## `players`: everybody on the list. Baskets of removed players go away.
func keep(player: String, on: bool, basket: Basket, players: Array) -> void:
	var before := JSON.stringify(_saved)
	_saved[player] = {"on": on, "blocks": basket.to_dict()}
	for id in _saved.keys():
		if id != player and not players.has(id):
			_saved.erase(id)
	if JSON.stringify(_saved) != before:
		_write()


func _write() -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		push_warning("Could not save " + path)
		return
	f.store_string(JSON.stringify(_saved, "  "))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	DirAccess.rename_absolute(path + ".tmp", path)
