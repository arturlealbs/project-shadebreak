extends Node3D

enum AmmoType { SEED, WATER }
var current_ammo : int = AmmoType.SEED

signal ammo_changed(ammo_type: int)

@export var seed_projectile_scene : PackedScene = preload("res://entities/projectiles/seed_projectile.tscn")
@export var water_points_per_second : float = 10.0
@export var laser_damage : float = 20.0
@export_flags_3d_physics var laser_collision_mask : int = 3 

@export_group("Spawn Offsets")
@export var spawn_offset_seed : Vector3 = Vector3(0, 1.5, 0)
@export var spawn_offset_water : Vector3 = Vector3(0, 1.5, 0)
@export var spawn_offset_laser : Vector3 = Vector3(0, 1.5, 0)
@export var spawn_forward_offset_seed : float = 1.0

@export_group("Ranges")
@export var seed_launch_speed : float = 25.0 # Aumentado para dar mais velocidade
@export var min_aim_distance : float = 4.0 # Distância mínima para ignorar objetos colados no player
@export var max_aim_distance : float = 1000.0
@export var water_range : float = 10.0
@export var laser_range : float = 1000.0
@export var convergence_distance : float = 25.0

@export_group("Forces")
@export var upward_force_seed : float = 2.0
@export var upward_force_water : float = 0.5

@export_group("Water Physics")
@export var water_speed : float = 40.0
@export var water_gravity : float = 9.8
@export var water_segments : int = 10

@export_group("Laser Settings")
@export var laser_thickness : float = 0.08
@export var laser_beam_color : Color = Color(1.0, 0.15, 0.12, 1.0)
@export var laser_core_color : Color = Color(1.0, 0.95, 0.85, 1.0)
@export var laser_beam_energy : float = 3.5
@export var laser_core_energy : float = 7.0

@onready var orbit_view = $"../CameraPivot"
@onready var camera = $"../CameraPivot/SpringArm3D/Camera3D"
@onready var visual_root = %VisualRoot

# Visuals
var water_particles : GPUParticles3D
var water_spray_particles : GPUParticles3D
var water_splash_particles : GPUParticles3D
var laser_mesh : MeshInstance3D
var laser_impact_particles : GPUParticles3D
var laser_muzzle_particles : GPUParticles3D

var shoot_l_blend : float = 0.0
var shoot_r_blend : float = 0.0

var _player_rids: Array[RID] = []

func _ready():
	_setup_visuals()
	_update_player_rids()
	call_deferred("emit_signal", "ammo_changed", current_ammo)

func _update_player_rids():
	_player_rids.clear()
	var to_check = [$".."]
	while to_check.size() > 0:
		var node = to_check.pop_back()
		if node is CollisionObject3D:
			_player_rids.append(node.get_rid())
		for child in node.get_children():
			to_check.append(child)

func _setup_visuals():
	# Curves compartilhadas para transição suave de tamanho e fade de transparência
	var scale_curve = Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.6))
	scale_curve.add_point(Vector2(0.2, 1.1))
	scale_curve.add_point(Vector2(0.7, 1.0))
	scale_curve.add_point(Vector2(1.0, 0.3))
	var scale_texture = CurveTexture.new()
	scale_texture.curve = scale_curve

	var alpha_curve = Curve.new()
	alpha_curve.add_point(Vector2(0.0, 0.0))
	alpha_curve.add_point(Vector2(0.08, 1.0))
	alpha_curve.add_point(Vector2(0.8, 0.95))
	alpha_curve.add_point(Vector2(1.0, 0.0))
	var alpha_texture = CurveTexture.new()
	alpha_texture.curve = alpha_curve

	# Configura feixe e partículas do laser
	_setup_laser_visuals(scale_texture, alpha_texture)

	# Material translúcido e brilhante de água
	var water_mat = StandardMaterial3D.new()
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.albedo_color = Color(0.25, 0.75, 1.0, 0.85)
	water_mat.roughness = 0.05
	water_mat.metallic = 0.1
	water_mat.emission_enabled = true
	water_mat.emission = Color(0.06, 0.22, 0.4)

	# Mesh da gota
	var wmesh = SphereMesh.new()
	wmesh.radius = 0.12
	wmesh.height = 0.24
	wmesh.radial_segments = 8
	wmesh.rings = 4
	wmesh.material = water_mat

	# 1. Jato Principal de Água (Main Jet Stream)
	water_particles = GPUParticles3D.new()
	var pmat = ParticleProcessMaterial.new()
	pmat.direction = Vector3(0, 0, -1)
	pmat.spread = 1.2
	pmat.initial_velocity_min = water_speed * 0.96
	pmat.initial_velocity_max = water_speed * 1.04
	pmat.gravity = Vector3(0, -water_gravity, 0)
	pmat.scale_curve = scale_texture
	pmat.alpha_curve = alpha_texture
	water_particles.process_material = pmat
	water_particles.amount = 160
	water_particles.draw_pass_1 = wmesh
	water_particles.emitting = false
	water_particles.local_coords = false
	water_particles.lifetime = water_range / water_speed
	add_child(water_particles)

	# 2. Névoa / Gotículas de Spray ao redor do jato
	var spray_mat = StandardMaterial3D.new()
	spray_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spray_mat.albedo_color = Color(0.65, 0.9, 1.0, 0.45)
	spray_mat.roughness = 0.2
	
	var smesh = SphereMesh.new()
	smesh.radius = 0.06
	smesh.height = 0.12
	smesh.radial_segments = 6
	smesh.rings = 3
	smesh.material = spray_mat

	water_spray_particles = GPUParticles3D.new()
	var spmat = ParticleProcessMaterial.new()
	spmat.direction = Vector3(0, 0, -1)
	spmat.spread = 4.5
	spmat.initial_velocity_min = water_speed * 0.88
	spmat.initial_velocity_max = water_speed * 1.02
	spmat.gravity = Vector3(0, -water_gravity, 0)
	spmat.scale_curve = scale_texture
	spmat.alpha_curve = alpha_texture
	water_spray_particles.process_material = spmat
	water_spray_particles.amount = 70
	water_spray_particles.draw_pass_1 = smesh
	water_spray_particles.emitting = false
	water_spray_particles.local_coords = false
	water_spray_particles.lifetime = (water_range / water_speed) * 0.85
	add_child(water_spray_particles)

	# 3. Partículas de Respingo no Impacto (Splash on Hit)
	water_splash_particles = GPUParticles3D.new()
	var splash_pmat = ParticleProcessMaterial.new()
	splash_pmat.direction = Vector3(0, 1, 0)
	splash_pmat.spread = 65.0
	splash_pmat.initial_velocity_min = 2.5
	splash_pmat.initial_velocity_max = 6.0
	splash_pmat.gravity = Vector3(0, -12.0, 0)
	splash_pmat.scale_curve = scale_texture
	splash_pmat.alpha_curve = alpha_texture
	water_splash_particles.process_material = splash_pmat
	water_splash_particles.amount = 40
	water_splash_particles.lifetime = 0.35
	water_splash_particles.draw_pass_1 = smesh
	water_splash_particles.emitting = false
	water_splash_particles.local_coords = false
	add_child(water_splash_particles)

func _input(event):
	if event.is_action_pressed("change_ammo"):
		if current_ammo == AmmoType.SEED:
			current_ammo = AmmoType.WATER
		else:
			current_ammo = AmmoType.SEED
		print("Ammo changed to: ", "Water" if current_ammo == AmmoType.WATER else "Seed")
		ammo_changed.emit(current_ammo)

	if event.is_action_released("left_click"):
		if current_ammo == AmmoType.SEED:
			_fire_seed()
			

func _physics_process(delta):
	var is_shooting_l = false
	var is_shooting_r = false
	
	# Laser logic
	if Input.is_action_pressed("right_click"):
		is_shooting_r = true
		_fire_laser(delta)
	else:
		_stop_laser_vfx()

	# Water logic
	if Input.is_action_pressed("left_click"):
		is_shooting_l = true
		if current_ammo == AmmoType.WATER:
			_fire_water(delta)
	else:
		water_particles.emitting = false
		water_spray_particles.emitting = false
		water_splash_particles.emitting = false

	# Apply blends
	shoot_l_blend = lerp(shoot_l_blend, 1.0 if is_shooting_l else 0.0, 15.0 * delta)
	shoot_r_blend = lerp(shoot_r_blend, 1.0 if is_shooting_r else 0.0, 15.0 * delta)
	var skin = $"../VisualRoot/GodotPlushSkin"
	if skin and skin.has_method("set_shoot_r_blend"):
		skin.set_shoot_r_blend(shoot_r_blend)
		skin.set_shoot_l_blend(shoot_l_blend)

func _get_aim_target(custom_distance: float = -1.0, min_dist: float = -1.0) -> Vector3:
	var space_state = get_world_3d().direct_space_state
	var center = get_viewport().get_visible_rect().size / 2.0
	var ray_origin = camera.project_ray_origin(center)
	var ray_dir = camera.project_ray_normal(center)
	var ray_end = ray_origin + ray_dir * max_aim_distance
	
	var effective_min = min_dist if min_dist >= 0.0 else min_aim_distance
	var ray_start = ray_origin + ray_dir * effective_min
	
	var query = PhysicsRayQueryParameters3D.create(ray_start, ray_end)
	query.exclude = _player_rids
	var result = space_state.intersect_ray(query)
	
	if result:
		return result.position
	
	var default_dist = custom_distance if custom_distance > 0.0 else convergence_distance
	default_dist = max(default_dist, effective_min)
	return ray_origin + ray_dir * default_dist

func _fire_seed():
	var start_pos = visual_root.to_global(spawn_offset_seed)
	var target = _get_aim_target()
	var dir = (target - start_pos).normalized()
	
	var seed_inst = seed_projectile_scene.instantiate()
	get_tree().current_scene.add_child(seed_inst)
	
	var spawn_pos = start_pos + dir * spawn_forward_offset_seed
	seed_inst.global_position = spawn_pos
	
	# Usando a lógica de força para cima
	var force_dir = (dir + Vector3.UP * (upward_force_seed / seed_launch_speed)).normalized()
	seed_inst.linear_velocity = force_dir * seed_launch_speed

func _setup_laser_visuals(scale_texture: CurveTexture, alpha_texture: CurveTexture):
	# Feixe Laser com Shader Dinâmico de Plasma e Núcleo Quente
	laser_mesh = MeshInstance3D.new()
	var cyl = CylinderMesh.new()
	cyl.top_radius = laser_thickness
	cyl.bottom_radius = laser_thickness
	cyl.height = 1.0
	cyl.radial_segments = 24
	cyl.rings = 6
	cyl.cap_top = false
	cyl.cap_bottom = false
	
	var laser_shader_mat = ShaderMaterial.new()
	laser_shader_mat.shader = preload("res://addons/PlayerCharacter/WeaponSystem/laser_beam.gdshader")
	laser_shader_mat.set_shader_parameter("beam_color", laser_beam_color)
	laser_shader_mat.set_shader_parameter("core_color", laser_core_color)
	laser_shader_mat.set_shader_parameter("beam_energy", laser_beam_energy)
	laser_shader_mat.set_shader_parameter("core_energy", laser_core_energy)
	cyl.material = laser_shader_mat
	
	laser_mesh.mesh = cyl
	laser_mesh.top_level = true
	laser_mesh.visible = false
	add_child(laser_mesh)

	# Partículas de Faíscas no Ponto de Impacto (Hit Sparks)
	laser_impact_particles = GPUParticles3D.new()
	laser_impact_particles.top_level = true
	laser_impact_particles.amount = 35
	laser_impact_particles.lifetime = 0.22
	laser_impact_particles.explosiveness = 0.05
	laser_impact_particles.local_coords = false
	
	var spark_pmat = ParticleProcessMaterial.new()
	spark_pmat.direction = Vector3(0, 1, 0)
	spark_pmat.spread = 55.0
	spark_pmat.initial_velocity_min = 4.0
	spark_pmat.initial_velocity_max = 8.5
	spark_pmat.gravity = Vector3(0, -9.8, 0)
	spark_pmat.scale_curve = scale_texture
	spark_pmat.alpha_curve = alpha_texture
	laser_impact_particles.process_material = spark_pmat
	
	var spark_mat = StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.albedo_color = Color(1.0, 0.75, 0.2)
	var spark_mesh = BoxMesh.new()
	spark_mesh.size = Vector3(0.04, 0.04, 0.08)
	spark_mesh.material = spark_mat
	laser_impact_particles.draw_pass_1 = spark_mesh
	laser_impact_particles.emitting = false
	add_child(laser_impact_particles)

	# Efeito de Descarga / Muzzle Flare na Mão
	laser_muzzle_particles = GPUParticles3D.new()
	laser_muzzle_particles.top_level = true
	laser_muzzle_particles.amount = 16
	laser_muzzle_particles.lifetime = 0.14
	laser_muzzle_particles.explosiveness = 0.1
	laser_muzzle_particles.local_coords = false
	
	var muzzle_pmat = ParticleProcessMaterial.new()
	muzzle_pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	muzzle_pmat.emission_sphere_radius = 0.06
	muzzle_pmat.spread = 180.0
	muzzle_pmat.initial_velocity_min = 0.5
	muzzle_pmat.initial_velocity_max = 2.0
	muzzle_pmat.gravity = Vector3.ZERO
	muzzle_pmat.scale_curve = scale_texture
	laser_muzzle_particles.process_material = muzzle_pmat
	
	var muzzle_mat = StandardMaterial3D.new()
	muzzle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	muzzle_mat.albedo_color = Color(1.0, 0.45, 0.2)
	var muzzle_mesh = SphereMesh.new()
	muzzle_mesh.radius = 0.04
	muzzle_mesh.height = 0.08
	muzzle_mesh.material = muzzle_mat
	laser_muzzle_particles.draw_pass_1 = muzzle_mesh
	laser_muzzle_particles.emitting = false
	add_child(laser_muzzle_particles)

func _fire_laser(delta):
	var start_pos = visual_root.to_global(spawn_offset_laser)
	var aim_target = _get_aim_target(laser_range)
	var dir = (aim_target - start_pos).normalized()
	
	if dir.length_squared() < 0.001:
		_stop_laser_vfx()
		return
	
	var max_reach = start_pos + dir * laser_range
	var end_pos = max_reach
	var hit_normal = -dir
	
	# Raycast de dano para acertar inimigos
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(start_pos, max_reach)
	query.exclude = _player_rids
	query.collision_mask = laser_collision_mask
	
	var result = space_state.intersect_ray(query)
	var has_hit = false
	if result and result.collider:
		end_pos = result.position
		hit_normal = result.normal
		has_hit = true
		if result.collider.has_method("take_damage"):
			result.collider.take_damage(laser_damage * delta)
	else:
		end_pos = aim_target if start_pos.distance_to(aim_target) <= laser_range else max_reach
	
	# Renderização visual: liga exatamente start_pos (mão) até end_pos (alvo)
	var dir_vec = end_pos - start_pos
	var length = dir_vec.length()
	if length > 0.001:
		laser_mesh.visible = true
		var y_axis = dir_vec / length # Eixo Y do cilindro alinhado na direção do disparo
		
		# Vetor auxiliar perpendicular
		var aux = Vector3.UP if abs(y_axis.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
		var x_axis = y_axis.cross(aux).normalized()
		var z_axis = x_axis.cross(y_axis).normalized()
		
		# O CylinderMesh do Godot tem altura no eixo Y, então a base do feixe escala em Y
		var basis = Basis(x_axis, y_axis * length, z_axis)
		var center_pos = (start_pos + end_pos) / 2.0
		laser_mesh.global_transform = Transform3D(basis, center_pos)
		
		_update_laser_vfx(start_pos, end_pos, hit_normal, has_hit)
	else:
		_stop_laser_vfx()

func _update_laser_vfx(start_pos: Vector3, end_pos: Vector3, hit_normal: Vector3, has_hit: bool):
	if laser_muzzle_particles:
		laser_muzzle_particles.global_position = start_pos
		laser_muzzle_particles.emitting = true
		
	if laser_impact_particles:
		if has_hit:
			laser_impact_particles.global_position = end_pos
			var pmat = laser_impact_particles.process_material as ParticleProcessMaterial
			if pmat:
				pmat.direction = hit_normal
			laser_impact_particles.emitting = true
		else:
			laser_impact_particles.emitting = false

func _stop_laser_vfx():
	if laser_mesh:
		laser_mesh.visible = false
	if laser_muzzle_particles:
		laser_muzzle_particles.emitting = false
	if laser_impact_particles:
		laser_impact_particles.emitting = false

func _fire_water(delta):
	var start_pos = visual_root.to_global(spawn_offset_water)
	var target = _get_aim_target(water_range, min_aim_distance)
	
	# Vetor do ponto de saída até o alvo sob o crosshair
	var delta_pos = target - start_pos
	var dist = delta_pos.length()
	if dist < min_aim_distance:
		var center = get_viewport().get_visible_rect().size / 2.0
		var ray_origin = camera.project_ray_origin(center)
		var ray_dir = camera.project_ray_normal(center)
		target = ray_origin + ray_dir * max(convergence_distance, min_aim_distance)
		delta_pos = target - start_pos
		dist = delta_pos.length()
	
	dist = clamp(dist, min_aim_distance, water_range)
	
	# Tempo de voo estimado baseado na velocidade da água
	var time_of_flight = dist / water_speed
	
	# Equação Balística para atingir exatamente o ponto sob o crosshair:
	# P(T) = P0 + v0*T + 0.5*g*T^2 = Target  =>  v0 = (Target - P0)/T - 0.5*g*T
	var gravity_vec = Vector3(0, -water_gravity, 0)
	var v0 = (delta_pos / time_of_flight) - (0.5 * gravity_vec * time_of_flight)
	var initial_speed = v0.length()
	var v0_dir = v0.normalized()
	
	# Ativa o jato principal e o spray fino
	water_particles.emitting = true
	water_particles.global_position = start_pos
	
	water_spray_particles.emitting = true
	water_spray_particles.global_position = start_pos
	
	# Atualiza dinamicamente a velocidade e tempo de vida das partículas para a trajetória exata
	var pmat = water_particles.process_material as ParticleProcessMaterial
	if pmat:
		pmat.initial_velocity_min = initial_speed * 0.97
		pmat.initial_velocity_max = initial_speed * 1.03
	water_particles.lifetime = max(0.1, time_of_flight * 1.1)
	
	var spmat = water_spray_particles.process_material as ParticleProcessMaterial
	if spmat:
		spmat.initial_velocity_min = initial_speed * 0.90
		spmat.initial_velocity_max = initial_speed * 1.02
	water_spray_particles.lifetime = max(0.1, time_of_flight * 0.95)
	
	if initial_speed > 0.001:
		var up = Vector3.UP if abs(v0_dir.dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
		water_particles.look_at(start_pos + v0, up)
		water_spray_particles.look_at(start_pos + v0, up)
	
	# Calcula a colisão ao longo da mesma curva parabólica exata
	var space_state = get_world_3d().direct_space_state
	var total_time = time_of_flight * 1.15
	var dt = total_time / float(water_segments)
	
	var hit_anything = false
	var prev_pos = start_pos
	for i in range(1, water_segments + 1):
		var t = i * dt
		# Equação do movimento balístico: P(t) = P0 + v0*t + 0.5*g*t^2
		var next_pos = start_pos + v0 * t + 0.5 * gravity_vec * (t * t)
		
		var query = PhysicsRayQueryParameters3D.create(prev_pos, next_pos)
		query.exclude = _player_rids
		var result = space_state.intersect_ray(query)
		
		if result and result.collider:
			if result.collider.has_method("receive_water"):
				result.collider.receive_water(water_points_per_second * delta)
			
			_check_grass_growth(result.collider, result.position, result.normal)
			
			# Emite o respingo de impacto na superfície atingida
			water_splash_particles.global_position = result.position
			water_splash_particles.emitting = true
			hit_anything = true
			break
		
		prev_pos = next_pos
	
	if not hit_anything:
		water_splash_particles.emitting = false


func _check_grass_growth(collider: Object, hit_pos: Vector3, hit_normal: Vector3) -> void:
	if not collider:
		return
	
	# Identifica se o objeto atingido é chão (grupo "ground" ou "chao", metadata "is_ground", ou nome de terreno)
	var is_ground = false
	if collider.is_in_group("ground") or collider.is_in_group("chao"):
		is_ground = true
	elif collider is Node:
		var node = collider as Node
		if node.has_meta("is_ground"):
			is_ground = true
		elif node.get_parent() and (node.get_parent().is_in_group("ground") or node.get_parent().is_in_group("chao") or node.get_parent().has_meta("is_ground")):
			is_ground = true
		elif node.owner and (node.owner.is_in_group("ground") or node.owner.is_in_group("chao") or node.owner.has_meta("is_ground")):
			is_ground = true
		else:
			var n_lower = node.name.to_lower()
			if "ground" in n_lower or "floor" in n_lower or "chao" in n_lower or "novomapa" in n_lower:
				is_ground = true
			elif node.get_parent():
				var p_lower = node.get_parent().name.to_lower()
				if "ground" in p_lower or "floor" in p_lower or "chao" in p_lower or "novomapa" in p_lower:
					is_ground = true
	
	if is_ground:
		GrassManager.grow_at(hit_pos, hit_normal)
