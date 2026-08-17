class_name DebugLine3D
extends MeshInstance3D

@export var line_color: Color = Color.RED
@export var point_color: Color = Color.GREEN
@export var point_size: float = 0.08

var _immediate_mesh: ImmediateMesh
var _material: StandardMaterial3D

func _ready() -> void:
	_immediate_mesh = ImmediateMesh.new()
	mesh = _immediate_mesh
	
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true
	material_override = _material

func draw_ray(from: Vector3, to: Vector3, hit_point: Vector3 = Vector3.ZERO, hit: bool = false) -> void:
	_immediate_mesh.clear_surfaces()
	
	# 1. Desenha a linha do raio
	_immediate_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_immediate_mesh.surface_set_color(line_color)
	_immediate_mesh.surface_add_vertex(from)
	_immediate_mesh.surface_add_vertex(to)
	_immediate_mesh.surface_end()
	
	# 2. Desenha uma pequena caixa/ponto onde o raio colidiu
	if hit:
		_draw_point(hit_point, point_size, point_color)

func _draw_point(pos: Vector3, size: float, color: Color) -> void:
	_immediate_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_immediate_mesh.surface_set_color(color)
	
	# Desenha uma cruz (3D Cross) no ponto de colisão
	_immediate_mesh.surface_add_vertex(pos + Vector3(-size, 0, 0))
	_immediate_mesh.surface_add_vertex(pos + Vector3(size, 0, 0))
	
	_immediate_mesh.surface_add_vertex(pos + Vector3(0, -size, 0))
	_immediate_mesh.surface_add_vertex(pos + Vector3(0, size, 0))
	
	_immediate_mesh.surface_add_vertex(pos + Vector3(0, 0, -size))
	_immediate_mesh.surface_add_vertex(pos + Vector3(0, 0, size))
	
	_immediate_mesh.surface_end()
