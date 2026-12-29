extends TextureRect
## The headset plate is for onboarding. Plates 1–4 follow both tutorial flows.
const PLATES := [
	preload("res://assets/manual/headset.png"),
	preload("res://assets/manual/sneak.png"),
	preload("res://assets/manual/search.png"),
	preload("res://assets/manual/cooling.png"),
	preload("res://assets/manual/exit.png"),
]

var page := 0:
	set(value):
		page = clampi(value, 0, PLATES.size() - 1)
		texture = PLATES[page]

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size.y = 154
	expand_mode = EXPAND_IGNORE_SIZE
	stretch_mode = STRETCH_KEEP_ASPECT_CENTERED
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture = PLATES[0]
