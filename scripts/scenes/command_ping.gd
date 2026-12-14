extends RefCounted
class_name CommandPing
## Spawns a brief expanding ground ring at a world position to give
## visual feedback for move / attack-move / attack-target orders.
## No particle systems, no per-frame cost after the tween finishes —
## the ring queue_frees itself when the animation ends.

const DURATION := 0.6
const START_RADIUS := 0.6
const END_RADIUS := 2.2
const THICKNESS := 0.18
const SEGMENTS := 16
const COLOR_HARVEST := Color(0.96, 0.82, 0.30)
const COLOR_REPAIR := Color(0.42, 0.94, 0.55)

const COLOR_MOVE := Color(0.36, 0.72, 0.96)      # friendly blue
const COLOR_ATTACK_MOVE := Color(0.96, 0.66, 0.24)  # warning orange
const COLOR_ATTACK := Color(0.94, 0.30, 0.26)    # ember red


static func spawn(parent: Node, at: Vector3, color: Color) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	if DisplayServer.get_name().to_lower() == "headless":
		return
	var fx := MeshInstance3D.new()
	fx.name = "CommandOrderMarker"
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# Segmented ring with a center mark unique to each order.
	for i in range(SEGMENTS):
		var a: float = TAU * float(i) / float(SEGMENTS)
		var b: float = TAU * (float(i) + 0.72) / float(SEGMENTS)
		var inner: float = START_RADIUS - THICKNESS
		_quad(mesh, Vector2(cos(a), sin(a)) * inner, Vector2(cos(a), sin(a)) * START_RADIUS,
			Vector2(cos(b), sin(b)) * START_RADIUS, Vector2(cos(b), sin(b)) * inner)
	if color == COLOR_ATTACK or color == COLOR_ATTACK_MOVE:
		_bar(mesh, Vector2(-0.23, -0.23), Vector2(0.23, 0.23), 0.10)
		_bar(mesh, Vector2(-0.23, 0.23), Vector2(0.23, -0.23), 0.10)
	elif color == COLOR_REPAIR:
		_bar(mesh, Vector2(-0.24, 0.0), Vector2(0.24, 0.0), 0.10)
		_bar(mesh, Vector2(0.0, -0.24), Vector2(0.0, 0.24), 0.10)
	elif color == COLOR_HARVEST:
		_quad(mesh, Vector2(0.0, -0.24), Vector2(0.20, 0.0), Vector2(0.0, 0.24), Vector2(-0.20, 0.0))
	else:
		_bar(mesh, Vector2(-0.24, 0.03), Vector2(-0.06, 0.21), 0.10)
		_bar(mesh, Vector2(-0.06, 0.21), Vector2(0.25, -0.23), 0.10)
	mesh.surface_end()
	fx.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Don't depth-test against the ground — keep the ring visible even
	# when partially clipped by terrain micro-bumps.
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	mat.render_priority = 1
	fx.material_override = mat
	parent.add_child(fx)
	fx.global_position = Vector3(at.x, 0.08, at.z)

	# Animate radius + alpha in parallel, then free.
	var tween := fx.create_tween()
	tween.set_parallel(true)
	tween.tween_property(fx, "scale", Vector3.ONE * (END_RADIUS / START_RADIUS), DURATION)
	var target_color: Color = color
	target_color.a = 0.0
	tween.tween_property(mat, "albedo_color", target_color, DURATION)
	tween.chain().tween_callback(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)


static func _quad(mesh: ImmediateMesh, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	for p in [a, b, c, a, c, d]:
		mesh.surface_add_vertex(Vector3(p.x, 0.0, p.y))


static func _bar(mesh: ImmediateMesh, a: Vector2, b: Vector2, width: float) -> void:
	var normal: Vector2 = (b - a).normalized().orthogonal() * width * 0.5
	_quad(mesh, a - normal, a + normal, b + normal, b - normal)
