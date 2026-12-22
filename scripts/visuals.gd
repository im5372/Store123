extends RefCounted

var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/visuals.json"))
var textures := {}

func _texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if not textures.has(path):
		if not ResourceLoader.exists(path, "Texture2D"):
			return null
		textures[path] = load(path)
	return textures[path]

func character(id: String, region := "body") -> AtlasTexture:
	var spec: Dictionary = config.characters.get(id,{})
	var source := _texture(spec.get("path",""))
	if source == null:
		return null
	var crop: Array = spec[region]
	var image := AtlasTexture.new()
	image.atlas = source
	image.region = Rect2(crop[0],crop[1],crop[2],crop[3])
	image.filter_clip = true
	return image

func _layer(image: Texture2D) -> TextureRect:
	var layer := TextureRect.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	layer.texture = image
	return layer

func thumbnail(id: String, side: int, illustration := "") -> TextureRect:
	var image := _texture(illustration)
	if not image:
		image = character(id,"portrait")
	var layer := _layer(image)
	layer.custom_minimum_size = Vector2(side,side)
	layer.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	layer.visible = image != null
	return layer

func available(id: String) -> bool:
	return _texture(config.backgrounds.get(id,{}).get("path","")) != null

func choose(id: String) -> void:
	config.background = id if available(id) else "basic"

func background_layer() -> TextureRect:
	var background: Dictionary = config.backgrounds.get(config.background,{})
	var shop := _layer(_texture(background.get("path","")))
	shop.name = "Background"
	shop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	return shop

func stage(id: String, fallback: Label) -> Control:
	var frame := Control.new()
	frame.name = "ShopArt"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.clip_contents = true
	var shop := background_layer()
	frame.add_child(shop)
	shop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var actor := _layer(character(id))
	actor.name = "Visitor"
	frame.add_child(actor)
	actor.visible = actor.texture != null
	if actor.visible:
		var spec: Dictionary = config.characters[id]
		actor.anchor_right = 1
		actor.anchor_bottom = spec.floor
		actor.anchor_top = spec.floor - spec.height
	fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(fallback)
	fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fallback.visible = not shop.texture or (not id.is_empty() and not actor.visible)
	actor.visible = actor.visible and not fallback.visible
	return frame
