class_name PhotoCropper
extends Control
## Shows a photo behind a circle. A grown-up drags and zooms it until the face
## fills the circle; result() is the small square that the game keeps.

signal loaded

const VIEW := 380.0
const MAX_ZOOM := 8.0
const MAX_FILE := 60_000_000
const INK := Color("1d3557")

var _image: Image
var _texture: ImageTexture
var _zoom := 1.0  # 1 = the photo's shorter side fills the view
var _middle := Vector2.ZERO  # the photo's point in the middle of the circle


func _init() -> void:
	size = Vector2(VIEW, VIEW)
	clip_contents = true
	mouse_default_cursor_shape = Control.CURSOR_DRAG


func has_photo() -> bool:
	return _image != null


func load_file(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_FILE:
		return false
	var image := _decode(f.get_buffer(f.get_length()))
	if image == null or image.is_empty():
		return false
	var longest := maxi(image.get_width(), image.get_height())
	if longest > 1600:
		image.resize(maxi(1, image.get_width() * 1600 / longest), maxi(1, image.get_height() * 1600 / longest),
			Image.INTERPOLATE_BILINEAR if longest < 3200 else Image.INTERPOLATE_TRILINEAR)
	image.convert(Image.FORMAT_RGBA8)
	# White behind see-through parts.
	_image = Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
	_image.fill(Color.WHITE)
	_image.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i.ZERO)
	_start()
	loaded.emit()
	return true


## Looks at the content, because photos are often saved under a wrong ending.
static func _decode(bytes: PackedByteArray) -> Image:
	var image := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if bytes.size() < 16:
		return null
	if bytes[0] == 0xFF and bytes[1] == 0xD8:
		err = image.load_jpg_from_buffer(bytes)
	elif bytes.slice(1, 4).get_string_from_ascii() == "PNG":
		err = image.load_png_from_buffer(bytes)
	elif bytes.slice(8, 12).get_string_from_ascii() == "WEBP":
		err = image.load_webp_from_buffer(bytes)
	return image if err == OK else null


func _start() -> void:
	_texture = ImageTexture.create_from_image(_image)
	_zoom = 1.0
	_middle = Vector2(_image.get_size()) / 2.0
	queue_redraw()


func turn() -> void:
	if _image:
		_image.rotate_90(CLOCKWISE)
		_start()


func zoom_by(factor: float) -> void:
	_zoom = clampf(_zoom * factor, 1.0, MAX_ZOOM)
	_keep_inside()


## Screen pixels per photo pixel.
func _scale() -> float:
	return VIEW / minf(_image.get_width(), _image.get_height()) * _zoom


func _keep_inside() -> void:
	if _image == null:
		return
	var half := Vector2.ONE * VIEW / 2.0 / _scale()
	_middle = _middle.clamp(half, Vector2(_image.get_size()) - half)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _image == null:
		return
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_middle -= event.relative / _scale()
		_keep_inside()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(1.1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / 1.1)


func result() -> Image:
	var side := VIEW / _scale()
	var corner := Vector2i((_middle - Vector2.ONE * side / 2.0).round())
	var out := _image.get_region(Rect2i(corner, Vector2i.ONE * roundi(side)))
	out.convert(Image.FORMAT_RGB8)
	out.resize(ProfileService.PHOTO_SIZE, ProfileService.PHOTO_SIZE, Image.INTERPOLATE_LANCZOS)
	return out


func _draw() -> void:
	draw_rect(Rect2(0, 0, VIEW, VIEW), Color("dfe8f2"))
	var c := Vector2.ONE * VIEW / 2.0
	if _image:
		draw_texture_rect(_texture, Rect2(c - _middle * _scale(), Vector2(_image.get_size()) * _scale()), false)
	draw_arc(c, VIEW / 2.0 + 58.0, 0, TAU, 96, Color("f4faff", 0.8), 120.0)
	draw_arc(c, VIEW / 2.0 - 3.0, 0, TAU, 96, INK, 6.0, true)
