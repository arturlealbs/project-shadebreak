extends Node3D

enum AmmoType { SEED, WATER }
var current_ammo : int = AmmoType.SEED

signal ammo_changed(ammo_type: int)

@export var seed_projectile_scene : PackedScene = preload("res://entities/projectiles/seed_projectile.tscn")
@export var water_points_per_second : float = 10.0
@export var laser_damage : float = 20.0

@export_group("Spawn Offsets")
@export var spawn_offset_seed : Vector3 = Vector3(0, 1.5, 0)
@export var spawn_offset_water : Vector3 = Vector3(0, 1.5, 0)
@export var spawn_offset_laser : Vector3 = Vector3(0, 1.5, 0)
@export var spawn_forward_offset_seed : float = 1.0

@export_group("Ranges")
@export var seed_launch_speed : float = 25.0 # Aumentado para dar mais velocidade
@export var max_aim_distance : float = 1000.0
@export var water_range : float = 10.0
@export var laser_range : float = 1000.0
@export var convergence_distance : float = 25.0

@export_group("Forces")
@export var upward_force_seed : float = 2.0
@export var upward_force_water : float = 0.5

@onready var orbit_view = $"../OrbitView"
@onready var camera = orbit_view.get_node("%Camera3D")
@onready var visual_root = %VisualRoot

# Visuals
var water_particles : GPUParticles3D
var laser_mesh : MeshInstance3D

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
	# Simple laser line visual (cylinder)
	laser_mesh = MeshInstance3D.new()
	var cyl = CylinderMesh.new()
	cyl.top_radius = 0.05
	cyl.bottom_radius = 0.05
	cyl.height = 1.0
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1, 0, 0)
	mat.emission_enabled = true
	mat.emission = Color(1, 0, 0)
	cyl.material = mat
	laser_mesh.mesh = cyl
	laser_mesh.visible = false
	add_child(laser_mesh)

	# Water particles
	water_particles = GPUParticles3D.new()
	var pmat = ParticleProcessMaterial.new()
	pmat.direction = Vector3(0, 0, -1)
	pmat.spread = 0.0
	pmat.initial_velocity_min = 40.0
	pmat.initial_velocity_max = 40.0
	pmat.gravity = Vector3(0, -9.8, 0) # Gravidade restaurada
	water_particles.process_material = pmat
	water_particles.amount = 50
	
	var wmesh = SphereMesh.new()
	wmesh.radius = 0.1
	wmesh.height = 0.2
	var wmat = StandardMaterial3D.new()
	wmat.albedo_color = Color(0, 0.5, 1)
	wmesh.material = wmat
	water_particles.draw_pass_1 = wmesh
	water_particles.emitting = false
	water_particles.local_coords = false # Faz a água se comportar como uma mangueira real (desconectada do movimento da arma após disparada)
	water_particles.lifetime = water_range / 40.0 # Ajustado para velocidade = 40
	add_child(water_particles)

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
	# Laser logic
	if Input.is_action_pressed("right_click"):
		_fire_laser(delta)
	else:
		laser_mesh.visible = false

	# Water logic
	if Input.is_action_pressed("left_click") and current_ammo == AmmoType.WATER:
		_fire_water(delta)
	else:
		water_particles.emitting = false

func _get_aim_target() -> Vector3:
	var space_state = get_world_3d().direct_space_state
	var center = get_viewport().get_visible_rect().size / 2.0
	var ray_origin = camera.project_ray_origin(center)
	var ray_end = ray_origin + camera.project_ray_normal(center) * max_aim_distance
	
	var query = PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.exclude = _player_rids
	var result = space_state.intersect_ray(query)
	
	if result:
		return result.position
	return ray_end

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

func _fire_laser(delta):
	var start_pos = visual_root.to_global(spawn_offset_laser)
	var target = _get_aim_target()
	var dir = (target - start_pos).normalized()
	
	target = start_pos + dir * laser_range
	var distance = laser_range
	
	laser_mesh.visible = true
	laser_mesh.global_position = start_pos + dir * 0.5
	if dir.length_squared() > 0.001:
		laser_mesh.look_at(target, Vector3.UP)
		laser_mesh.rotate_object_local(Vector3.RIGHT, PI/2.0)
	laser_mesh.scale = Vector3(1, distance, 1)

	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(start_pos, target)
	query.exclude = _player_rids
	var result = space_state.intersect_ray(query)
	if result and result.collider:
		if result.collider.has_method("take_damage"):
			result.collider.take_damage(laser_damage * delta)

func _fire_water(delta):
	var start_pos = visual_root.to_global(spawn_offset_water)
	var target = _get_aim_target()
	var dir = (target - start_pos).normalized()
	
	water_particles.emitting = true
	water_particles.global_position = start_pos
	if dir.length_squared() > 0.001:
		var water_speed = 40.0
		var force_dir = (dir + Vector3.UP * (upward_force_water / water_speed)).normalized()
		var look_target = start_pos + force_dir * water_range
		water_particles.look_at(look_target, Vector3.UP)
	
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(start_pos, start_pos + dir * water_range)
	query.exclude = _player_rids
	var result = space_state.intersect_ray(query)
	if result and result.collider:
		if result.collider.has_method("receive_water"):
			result.collider.receive_water(water_points_per_second * delta)
