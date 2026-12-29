class_name PartModel
extends Node3D
## One part, inside or outside, with the small motions that make it feel solid.

var part_id := ""
var body: Node3D


static func make(id: String) -> PartModel:
	var p := PartModel.new()
	p.part_id = id
	p.body = Models.part(id)
	p.add_child(p.body)
	return p


## Away from what it stands on, in its own axes.
func out() -> Vector3:
	return Vector3.BACK if Models.is_side_part(part_id) else Vector3.UP


## Falls the last stretch and lands with weight. Calls `on_hit` at the moment of contact.
func clunk(height: float, on_hit: Callable) -> void:
	var up := out()
	var rest := body.position
	if UI.still():
		on_hit.call()
		return
	body.position = rest + up * height
	var t := create_tween()
	t.tween_property(body, "position", rest, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(on_hit)
	t.tween_property(body, "scale", Vector3.ONE * 1.03 - up * 0.1, 0.045)
	t.tween_property(body, "position", rest + up * height * 0.06, 0.05).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(body, "scale", Vector3.ONE, 0.07)
	t.tween_property(body, "position", rest, 0.06).set_ease(Tween.EASE_IN)


## A blue or red wash while it is held.
func wash(c: Color, amount: float) -> void:
	Models.tell(self, "mark", Vector4(c.r, c.g, c.b, amount))
