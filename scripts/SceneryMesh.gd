extends RefCounted

## Build the stationary scenery as two meshes: diffuse surfaces and luminous details.
## All dimensions use the same metres and Y-up coordinates as the racetrack.
var frame := Transform3D.IDENTITY
var _stone := SurfaceTool.new()
var _lit := SurfaceTool.new()
var _cube := BoxMesh.new().get_faces()
var _round: PackedVector3Array
var _post: PackedVector3Array
var _point: PackedVector3Array
var _has_lights := false


func _init() -> void:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 8
	sphere.rings = 4
	_round = sphere.get_faces()
	var cylinder := CylinderMesh.new()
	cylinder.radial_segments = 8
	cylinder.rings = 0
	cylinder.height = 1
	_post = cylinder.get_faces()
	cylinder.top_radius = 0
	_point = cylinder.get_faces()
	for surface in [_stone, _lit]:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_smooth_group(-1)


func _shape(faces: PackedVector3Array, offset: Vector3, scale: Vector3, color: Color, rot: Basis, lit: bool) -> void:
	var surface := _lit if lit else _stone
	_has_lights = _has_lights or lit
	var transform := frame * Transform3D(rot * Basis.from_scale(scale), offset)
	surface.set_color(color)
	for vertex in faces:
		surface.add_vertex(transform * vertex)


func block(p: Vector3, size: Vector3, color: Color, yaw := 0.0, lit := false) -> void:
	_shape(_cube, p, size, color, Basis(Vector3.UP, yaw), lit)


func oval(p: Vector3, size: Vector3, color: Color, lit := false) -> void:
	_shape(_round, p, size, color, Basis.IDENTITY, lit)


func cone(p: Vector3, width: float, height: float, color: Color) -> void:
	_shape(_point, p, Vector3(width, height, width), color, Basis.IDENTITY, false)


func beam(a: Vector3, b: Vector3, width: float, color: Color, lit := false) -> void:
	var delta := b - a
	_shape(_post, (a + b) * 0.5, Vector3(width, delta.length(), width), color,
			Basis(Quaternion(Vector3.UP, delta.normalized())), lit)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_stone.set_color(color)
	for p in [a, b, c, a, c, d]:
		_stone.add_vertex(frame * p)


func bake(parent: Node3D, title: String) -> void:
	var mesh := ArrayMesh.new()
	for surface in [_stone, _lit]:
		if surface == _lit and not _has_lights:
			continue
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.93
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		if surface == _lit:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		surface.generate_normals()
		surface.index()
		surface.set_material(mat)
		surface.commit(mesh)
	var instance := MeshInstance3D.new()
	instance.name = title
	instance.mesh = mesh
	parent.add_child(instance)
