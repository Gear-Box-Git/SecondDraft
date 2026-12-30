class_name Thumbs
extends Node
## Small pictures of parts and ships, each rendered once from the real model and kept.

static var _done := {}
## Pictures of whole ships kept at most; every change to a ship's outside makes a new one. The oldest go first.
const MOST_SHIPS := 240
static var _me: Thumbs
var _queue := []
var _view: SubViewport
var _cam: Camera3D
var _busy := false


## A picture that fills in as soon as it is rendered.
static func rect(part: String, px: float) -> TextureRect:
	return _rect(part, Vector2(px, px), {})


## A picture of a whole ship, as wide as `wide` pixels and 40% as tall.
static func ship(design: Dictionary, wide: float, ember := false) -> TextureRect:
	return _rect("ship:%d:%s" % [[design["hull"], design["outside"]].hash(), ember], Vector2(wide, wide * 0.4), design)


static func _rect(part: String, px: Vector2, design: Dictionary) -> TextureRect:
	var t := TextureRect.new()
	t.custom_minimum_size = px
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _done.has(part):
		t.texture = _done[part]
	elif DisplayServer.get_name() != "headless":
		if not is_instance_valid(_me):
			_me = Thumbs.new()
			App.add_child(_me)
			_me._setup()
		_me._queue.append([part, weakref(t), design])
	return t


## Are any pictures still to be drawn?
static func waiting() -> bool:
	return is_instance_valid(_me) and (_me._busy or not _me._queue.is_empty())


func _setup() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(160, 160)
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.basis = Basis(Vector3.UP, 0.62) * Basis(Vector3.RIGHT, -0.6)
	_cam.position = _cam.basis.z * 20.0
	_view.add_child(_cam)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8fa3c4")
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	_view.add_child(we)
	var l := DirectionalLight3D.new()
	l.basis = Basis.looking_at(Vector3(0.4, -0.8, -0.5))
	l.light_energy = 2.4
	_view.add_child(l)


func _process(_dt: float) -> void:
	if _busy or _queue.is_empty():
		return
	_busy = true
	var j: Array = _queue.pop_front()
	var t: TextureRect = j[1].get_ref()
	if not _done.has(j[0]) and t:
		var whole: bool = not j[2].is_empty()
		var n: Node3D = Models.ship(j[2], j[0].ends_with("true")) if whole else PartModel.make(j[0])
		_view.size = Vector2i(400, 160) if whole else Vector2i(160, 160)
		_view.add_child(n)
		if whole:
			Models.plumes(n, 0.0)
			n.basis = Basis(Vector3.RIGHT, 0.28) * Basis(Vector3.UP, 0.4)
			_cam.basis = Basis.IDENTITY
		else:
			_cam.basis = Basis(Vector3.UP, 0.62) * Basis(Vector3.RIGHT, -0.6)
		var box := bounds(n)
		_cam.position = box.get_center() + _cam.basis.z * 30.0
		_cam.size = maxf(box.size.y * 0.8, box.size.x * 0.4) * 0.92 if whole else maxf(box.size.length() * 0.82, 0.8) * {"S": 1.5, "M": 1.2}.get(Core.part(j[0]).get("size", "L"), 1.0)
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var im := _view.get_texture().get_image()
		_done[j[0]] = ImageTexture.create_from_image(im)
		n.queue_free()
		if whole:
			var ships := _done.keys().filter(func(k: String) -> bool: return k.begins_with("ship:"))
			for k in ships.slice(0, maxi(0, ships.size() - MOST_SHIPS)):
				_done.erase(k)
	if t and _done.has(j[0]):
		t.texture = _done[j[0]]
	_busy = false


static func bounds(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var b := m.global_transform * m.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


static func forget() -> void:
	_done.clear()
