extends Node
## Autoload "Art". Looks for real art and returns null when there is none,
## so every draw call falls back to its coloured placeholder.
##
## Drop PNGs into:
##   res://assets/world<N>/<name>.png   (per-world art, checked first)
##   res://assets/common/<name>.png     (shared art)
## See README.md for the list of names.

var _cache := {}


func tile(world: int, tex_name: String) -> Texture2D:
	var key := "%d/%s" % [world, tex_name]
	if _cache.has(key):
		return _cache[key]
	var tex: Texture2D = null
	var paths := [
		"res://assets/world%d/%s.png" % [world, tex_name],
		"res://assets/common/%s.png" % tex_name,
	]
	for p in paths:
		if ResourceLoader.exists(p):
			tex = load(p)
			break
	_cache[key] = tex
	return tex
