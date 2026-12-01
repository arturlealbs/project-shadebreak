class_name GrassManager
extends Node3D

## Gerenciador de grama procedural volumétrica (Cross-Quad 3D) otimizado para mobile.
## Renderiza milhares de tufos de grama com 1 Draw Call, visibilidade perfeita de cima e iluminação estável.

static var instance: GrassManager = null

@export_group("Mesh & Style")
## Modo de malha dos tufos:
## - 0: Cross Quad (2 Quads em X) - Visível de todos os lados e de cima, 3D real!
## - 1: Star Mesh (3 Quads em *) - Máxima densidade volumétrica.
## - 2: Single Billboard Y - 1 Quad que gira para a câmera.
@export_enum("Cross Quad (2 Quads X)", "Star Mesh (3 Quads *)", "Single Billboard Y") var mesh_mode: int = 0:
	set(value):
		mesh_mode = value
		if is_node_ready():
			_setup_multimesh()

@export var grass_texture: Texture2D = preload("res://assets/grassbushcc008.png")
@export var grass_size: Vector2 = Vector2(1.1, 0.95):
	set(value):
		grass_size = value
		if is_node_ready():
			_setup_multimesh()

@export var scale_variation: Vector2 = Vector2(0.85, 1.25)
@export var color_tint_min: Color = Color(0.92, 0.96, 0.90)
@export var color_tint_max: Color = Color(1.0, 1.12, 0.95)

@export_group("Grid & Area Spreading")
## Raio em metros ao redor do ponto de colisão da água onde a grama pode brotar.
@export var growth_radius: float = 1.4
## Quantidade máxima de novos tufos brotados por frame de impacto de água.
@export var max_sprouts_per_hit: int = 2
## Tamanho da célula do grid espacial (em metros). Impede acúmulo infinito de grama no mesmo ponto.
@export var cell_size: float = 0.55
## Variação aleatória na posição horizontal para aspecto orgânico.
@export var position_jitter: float = 0.15
## Inclinação máxima do chão para permitir grama (em graus).
@export var max_slope_angle_deg: float = 45.0
## Deslocamento vertical acima da colisão para evitar Z-fighting com o chão.
@export var vertical_offset: float = 0.02
## Alinha a altura de cada tufo ao chão por raycast vertical (evita tufos flutuando em ladeiras/dunas).
@export var align_to_terrain: bool = true

@export_group("Capacity & Performance")
## Quantidade máxima de tufos de grama mantidos em memória no buffer do MultiMesh.
@export var max_grass_instances: int = 3000

@export_group("Animation")
## Duração da animação de brotamento da grama (em segundos).
@export var growth_duration: float = 0.45
## Fator de overshoot elástico ao brotar (pulinho cartoon no ápice).
@export var bounce_overshoot: float = 1.15

signal grass_sprouted(sprout_position: Vector3)

var _multi_mesh_instance: MultiMeshInstance3D = null
var _planted_cells: Dictionary = {} # Vector2i -> int (instance_index)
var _index_to_cell: Dictionary = {} # int (instance_index) -> Vector2i
var _current_count: int = 0
var _ring_head: int = 0
var _growing_instances: Array[Dictionary] = []


func _enter_tree() -> void:
	instance = self
	add_to_group("grass_manager")


func _exit_tree() -> void:
	if instance == self:
		instance = null


func _ready() -> void:
	_setup_multimesh()


## Método estático para chamada rápida e desacoplada de qualquer script (ex: WeaponSystem)
static func grow_at(pos: Vector3, normal: Vector3) -> bool:
	if instance and is_instance_valid(instance):
		return instance.grow_grass_at(pos, normal)
	return false


## Constrói a geometria 3D dos tufos com SurfaceTool.
## Ao apontar todas as normais dos vértices para CIMA (Vector3.UP), a iluminação do sol e do céu
## se torna perfeitamente uniforme independentemente do ângulo da câmera!
func _create_grass_mesh(mode: int, size: Vector2) -> Mesh:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var w = size.x
	var h = size.y
	
	# Ângulos dos quads na base
	var angles: Array[float] = []
	match mode:
		0: # Cross Quad (X): 2 planos a -45° e +45°
			angles = [-PI * 0.25, PI * 0.25]
		1: # Star Mesh (*): 3 planos a 0°, 60° e 120°
			angles = [0.0, PI / 3.0, 2.0 * PI / 3.0]
		2: # Single Quad (Billboard): 1 plano frontal
			angles = [0.0]
	
	var up_normal = Vector3.UP
	
	for angle in angles:
		var dir = Vector3(cos(angle), 0.0, sin(angle)) * (w * 0.5)
		
		# Vértices do quad (ancorados no chão em y = 0)
		var v_bl = -dir
		var v_br = dir
		var v_tr = dir + Vector3(0.0, h, 0.0)
		var v_tl = -dir + Vector3(0.0, h, 0.0)
		
		# Triângulo 1 (bl -> br -> tr)
		st.set_normal(up_normal); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(v_bl)
		st.set_normal(up_normal); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(v_br)
		st.set_normal(up_normal); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(v_tr)
		
		# Triângulo 2 (bl -> tr -> tl)
		st.set_normal(up_normal); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(v_bl)
		st.set_normal(up_normal); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(v_tr)
		st.set_normal(up_normal); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(v_tl)
	
	st.generate_tangents()
	return st.commit()


func _setup_multimesh() -> void:
	_multi_mesh_instance = get_node_or_null("MultiMeshInstance3D") as MultiMeshInstance3D
	if not _multi_mesh_instance:
		_multi_mesh_instance = MultiMeshInstance3D.new()
		_multi_mesh_instance.name = "MultiMeshInstance3D"
		add_child(_multi_mesh_instance)
	
	_multi_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	
	var mesh = _create_grass_mesh(mesh_mode, grass_size)
	
	# Material Standard configurado para folhagem e estabilidade de iluminação
	var mat = StandardMaterial3D.new()
	mat.albedo_texture = grass_texture
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.vertex_color_use_as_albedo = true
	
	# Evita escurecimento brusco ao girar a câmera:
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	mat.backlight_enabled = true
	mat.backlight = Color(0.35, 0.45, 0.25) # Transluscência de folha contra o sol
	
	# No modo Cross-Quad ou Star Mesh, os quads já são 3D reais, logo o billboard é desnecessário.
	# No modo 2, ativa o billboard Y clássico.
	if mesh_mode == 2:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	else:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	
	_multi_mesh_instance.material_override = mat
	
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = max_grass_instances
	mm.visible_instance_count = _current_count
	_multi_mesh_instance.multimesh = mm


func grow_grass_at(pos: Vector3, normal: Vector3) -> bool:
	if not _multi_mesh_instance or not _multi_mesh_instance.multimesh:
		return false
	
	var mm = _multi_mesh_instance.multimesh
	var center_x = roundi(pos.x / cell_size)
	var center_z = roundi(pos.z / cell_size)
	var center_cell = Vector2i(center_x, center_z)
	
	# Coleta células vazias dentro do raio de alcance ao redor do impacto
	var r_cells = int(ceil(growth_radius / cell_size))
	var candidates: Array[Dictionary] = []
	
	for dx in range(-r_cells, r_cells + 1):
		for dz in range(-r_cells, r_cells + 1):
			var cell = center_cell + Vector2i(dx, dz)
			if _planted_cells.has(cell):
				continue
			
			var cell_world_x = float(cell.x) * cell_size
			var cell_world_z = float(cell.y) * cell_size
			var dist = Vector2(cell_world_x - pos.x, cell_world_z - pos.z).length()
			if dist <= growth_radius:
				candidates.append({
					"cell": cell,
					"dist": dist,
					"world_x": cell_world_x,
					"world_z": cell_world_z
				})
	
	if candidates.is_empty():
		return false
	
	# Ordena pelo mais próximo do impacto: cresce em ondas orgânicas do centro para as bordas
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.dist < b.dist)
	
	var spawned_any = false
	var count_to_spawn = mini(candidates.size(), max_sprouts_per_hit)
	
	for c_idx in range(count_to_spawn):
		var candidate = candidates[c_idx]
		
		# Posição com jitter aleatório
		var jitter_x = randf_range(-position_jitter, position_jitter)
		var jitter_z = randf_range(-position_jitter, position_jitter)
		var spawn_pos = Vector3(candidate.world_x + jitter_x, pos.y, candidate.world_z + jitter_z)
		var surface_normal = normal
		
		# Alinha verticalmente à altura exata do terreno no ponto sorteado
		if align_to_terrain:
			var space_state = get_world_3d().direct_space_state
			var ray_from = Vector3(spawn_pos.x, pos.y + 1.2, spawn_pos.z)
			var ray_to = Vector3(spawn_pos.x, pos.y - 2.5, spawn_pos.z)
			var query = PhysicsRayQueryParameters3D.create(ray_from, ray_to)
			var hit = space_state.intersect_ray(query)
			if hit and hit.collider:
				if _is_ground_surface(hit.collider):
					spawn_pos = hit.position
					surface_normal = hit.normal
				else:
					continue
			else:
				continue
		
		# Valida inclinação da superfície (não cresce em paredes íngremes)
		var min_up = cos(deg_to_rad(max_slope_angle_deg))
		if surface_normal.y < min_up:
			continue
		
		# Aloca índice do buffer circular
		var index: int
		if _current_count < max_grass_instances:
			index = _current_count
			_current_count += 1
			mm.visible_instance_count = _current_count
		else:
			index = _ring_head
			_ring_head = (_ring_head + 1) % max_grass_instances
			if _index_to_cell.has(index):
				_planted_cells.erase(_index_to_cell[index])
		
		_planted_cells[candidate.cell] = index
		_index_to_cell[index] = candidate.cell
		
		# Cancela animação anterior desse índice se estivesse em progresso (reciclagem)
		for g_idx in range(_growing_instances.size() - 1, -1, -1):
			if _growing_instances[g_idx].index == index:
				_growing_instances.remove_at(g_idx)
		
		# Rotação Y aleatória no solo (360° de variedade para que cada tufo seja único)
		var rand_angle = randf_range(0.0, TAU)
		var base_rot = Basis(Vector3.UP, rand_angle)
		
		# Variação de escala
		var s = randf_range(scale_variation.x, scale_variation.y)
		var target_basis = base_rot.scaled(Vector3(s, s, s))
		
		# Variação sutil de cor
		var tint = Color(
			randf_range(color_tint_min.r, color_tint_max.r),
			randf_range(color_tint_min.g, color_tint_max.g),
			randf_range(color_tint_min.b, color_tint_max.b),
			1.0
		)
		mm.set_instance_color(index, tint)
		
		var final_pos = Vector3(spawn_pos.x, spawn_pos.y + vertical_offset, spawn_pos.z)
		var final_transform = Transform3D(target_basis, final_pos)
		
		if growth_duration <= 0.001:
			mm.set_instance_transform(index, final_transform)
		else:
			# Inicia com escala mínima (0.001) mantendo a orientação
			var start_basis = base_rot.scaled(Vector3(0.001, 0.001, 0.001))
			mm.set_instance_transform(index, Transform3D(start_basis, final_pos))
			_growing_instances.append({
				"index": index,
				"final_transform": final_transform,
				"spawn_pos": final_pos,
				"target_basis": target_basis,
				"elapsed": -randf_range(0.0, 0.04), # Micro-stagger para efeito pipoca natural
				"duration": maxf(0.05, growth_duration * randf_range(0.95, 1.08))
			})
		
		grass_sprouted.emit(final_pos)
		spawned_any = true
	
	return spawned_any


func _process(delta: float) -> void:
	if _growing_instances.is_empty():
		return
	
	var mm = _multi_mesh_instance.multimesh
	var i = 0
	while i < _growing_instances.size():
		var item = _growing_instances[i]
		item.elapsed += delta
		if item.elapsed < 0.0:
			i += 1
			continue
		
		var t = clampf(item.elapsed / item.duration, 0.0, 1.0)
		
		# Curva elástica suave e visível:
		# De 0.0 até 0.8: sobe de 0.0 a bounce_overshoot (1.15)
		# De 0.8 até 1.0: assenta suavemente de bounce_overshoot até 1.0
		var p: float
		if t < 0.8:
			var sub_t = t / 0.8
			p = sin(sub_t * PI * 0.5) * bounce_overshoot
		else:
			var sub_t = (t - 0.8) / 0.2
			p = lerpf(bounce_overshoot, 1.0, sub_t * (2.0 - sub_t))
		
		p = maxf(0.001, p)
		
		if t >= 1.0:
			mm.set_instance_transform(item.index, item.final_transform)
			_growing_instances.remove_at(i)
		else:
			var curr_basis = item.target_basis.scaled(Vector3(p, p, p))
			mm.set_instance_transform(item.index, Transform3D(curr_basis, item.spawn_pos))
			i += 1


## Verifica se o collider atingido pelo raycast vertical pertence à superfície de chão
func _is_ground_surface(collider: Object) -> bool:
	if not collider:
		return false
	if collider.is_in_group("ground") or collider.is_in_group("chao"):
		return true
	if collider is Node:
		var node = collider as Node
		if node.has_meta("is_ground"):
			return true
		if node.get_parent() and (node.get_parent().is_in_group("ground") or node.get_parent().is_in_group("chao") or node.get_parent().has_meta("is_ground")):
			return true
		if node.owner and (node.owner.is_in_group("ground") or node.owner.is_in_group("chao") or node.owner.has_meta("is_ground")):
			return true
		var n_lower = node.name.to_lower()
		if "ground" in n_lower or "floor" in n_lower or "chao" in n_lower or "novomapa" in n_lower:
			return true
		if node.get_parent():
			var p_lower = node.get_parent().name.to_lower()
			if "ground" in p_lower or "floor" in p_lower or "chao" in p_lower or "novomapa" in p_lower:
				return true
	return false


## Limpa toda a grama plantada no mapa
func clear_grass() -> void:
	_planted_cells.clear()
	_index_to_cell.clear()
	_growing_instances.clear()
	_current_count = 0
	_ring_head = 0
	if _multi_mesh_instance and _multi_mesh_instance.multimesh:
		_multi_mesh_instance.multimesh.visible_instance_count = 0
