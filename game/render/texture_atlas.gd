class_name TextureAtlas
extends RefCounted
## Paints every block texture in code and packs them into one image.
##
## Why in code: the art is 100% original (no copied textures), there are no
## image files to manage, and a new block needs only a colour and a pattern
## name in Blocks.DEFS. Each tile is 16 x 16 pixels, drawn with a fixed random
## seed so the textures look the same every time.

const TILE := 16
const COLUMNS := 8

var image: Image
var texture: ImageTexture
## tiles[block_id] = PackedInt32Array([top_tile, side_tile, bottom_tile])
var tiles: Array[PackedInt32Array] = []
var tile_count := 0


static func build() -> TextureAtlas:
	var atlas := TextureAtlas.new()
	atlas._build()
	return atlas


func _build() -> void:
	var keys := {}  # "pattern|colour" -> tile index, so identical faces share a tile
	var order: Array = []
	tiles.resize(Blocks.COUNT)
	for id in Blocks.COUNT:
		var faces := PackedInt32Array([0, 0, 0])
		if Blocks.DEFS.has(id):
			var d: Dictionary = Blocks.DEFS[id]
			var i := 0
			for face in ["top", "side", "bottom"]:
				var spec: Array = d[face]
				var key := "%s|%s" % [spec[0], spec[1].to_html()]
				if not keys.has(key):
					keys[key] = order.size()
					order.append(spec)
				faces[i] = keys[key]
				i += 1
		tiles[id] = faces
	tile_count = order.size()
	var rows := int(ceil(float(tile_count) / COLUMNS))
	image = Image.create_empty(COLUMNS * TILE, rows * TILE, false, Image.FORMAT_RGBA8)
	for t in tile_count:
		var spec: Array = order[t]
		_paint(t, spec[0], spec[1])
	texture = ImageTexture.create_from_image(image)


func rows() -> int:
	return image.get_height() / TILE


## UV rectangle (in 0..1 atlas space) of a tile, shrunk by a tiny margin so
## neighbouring tiles never bleed into each other.
func tile_uv_rect(tile: int) -> Rect2:
	var cols := float(COLUMNS)
	var r := float(rows())
	var col := tile % COLUMNS
	var row := tile / COLUMNS
	var eps := 0.01 / TILE
	return Rect2(col / cols + eps, row / r + eps, 1.0 / cols - 2.0 * eps, 1.0 / r - 2.0 * eps)


## A small picture of a block for the picture bar.
func icon(block_id: int) -> Texture2D:
	var side := tiles[block_id][1]
	var region := Rect2i((side % COLUMNS) * TILE, (side / COLUMNS) * TILE, TILE, TILE)
	var img := image.get_region(region)
	img.resize(64, 64, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)


func _paint(tile: int, pattern: String, base: Color) -> void:
	var ox := (tile % COLUMNS) * TILE
	var oy := (tile / COLUMNS) * TILE
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(pattern + base.to_html())
	for y in TILE:
		for x in TILE:
			var c := base
			var jitter := rng.randf_range(-0.06, 0.06)
			match pattern:
				"speckle":
					c = base.lightened(jitter) if jitter > 0 else base.darkened(-jitter)
				"grass_side":
					var edge := 3 + int(rng.randf() < 0.4)
					c = Color("6cc24a") if y < edge else base
					c = c.lightened(jitter) if jitter > 0 else c.darkened(-jitter)
				"water":
					c = base.lightened(0.12) if (x + y * 2) % 7 == 0 else base
					c.a = 0.72
				"log_side":
					c = base.darkened(0.18) if x % 4 == 0 else base.lightened(jitter * 0.5)
				"log_top":
					var ring := int(Vector2(x - 7.5, y - 7.5).length()) % 3 == 0
					c = base.darkened(0.15) if ring else base
				"leaves":
					c = base.darkened(0.25) if rng.randf() < 0.25 else base.lightened(jitter)
				"snow":
					c = base.lightened(0.5) if jitter > 0.045 else base.darkened(maxf(0.0, jitter))
				"ice":
					c = base.lightened(0.45) if (x - y + 32) % 11 in [0, 1] and (x + y) % 16 > 4 else base.lightened(jitter * 0.5)
				"cactus":
					c = base.darkened(0.2) if x % 5 == 0 else base.lightened(jitter * 0.5)
					if x % 5 == 3 and y % 4 == 1:
						c = Color("f4f0c4")
				"cactus_top":
					var far := Vector2(x - 7.5, y - 7.5).length()
					c = Color("ffd93d") if far < 2.0 else Color("ff8fc8") if far < 5.0 else base
				"palm":
					c = base.darkened(0.22) if (x + absi(y - 8)) % 4 == 0 else base.lightened(jitter)
				"pine":
					c = base.darkened(0.25) if rng.randf() < 0.3 else base.lightened(jitter)
					if y < 3 + (x * 7 % 5) / 2:
						c = Color("f4f9ff")
				"chequered":
					c = base if (x / 4 + y / 4) % 2 == 0 else Color("35353f")
				"planks":
					c = base.darkened(0.2) if y % 4 == 3 else base.lightened(jitter * 0.5)
					if y % 4 != 3 and x == (4 if (y / 4) % 2 == 0 else 11):
						c = base.darkened(0.15)
				"brick":
					var row := y / 4
					var shift := 4 if row % 2 == 0 else 0
					var mortar := y % 4 == 3 or (x + shift) % 8 == 7
					c = Color("e8dccb") if mortar else base.lightened(jitter * 0.5)
				"soft":
					# Bright toy-like colour with a soft bevel, so edges read clearly.
					var edge_dist := mini(mini(x, y), mini(TILE - 1 - x, TILE - 1 - y))
					if edge_dist == 0:
						c = base.darkened(0.22)
					elif edge_dist == 1:
						c = base.lightened(0.12)
			image.set_pixel(ox + x, oy + y, c)
