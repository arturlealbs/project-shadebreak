extends CharacterBody3D

enum State { IDLE, CHASE, ATTACK, DEATH }
var current_state = State.IDLE

@export_group("Stats & Movement")
@export var speed : float = 4.0
@export var chase_distance : float = 15.0
@export var attack_range : float = 1.5
@export var attack_cooldown : float = 0.5

@export_group("Death VFX")
@export var dissolve_duration : float = 1.4
@export var dissolve_delay : float = 0.2
@export var dissolve_edge_color : Color = Color(1.0, 0.45, 0.05, 1.0)
@export var dissolve_edge_emission : float = 6.0
@export var dissolve_edge_width : float = 0.05
@export var dissolve_noise_scale : Vector2 = Vector2(3.0, 3.0)
@export var dissolve_noise_texture : Texture2D = preload("res://entities/enemies/monster_dissolve_noise.tres")

const DISSOLVE_SHADER = preload("res://entities/enemies/monster_dissolve.gdshader")

var _current_attack_cooldown : float = 0.0
var _dissolve_materials : Array[ShaderMaterial] = []

@onready var nav_agent : NavigationAgent3D = $NavigationAgent3D
@onready var anim_player : AnimationPlayer = $trash_monster/AnimationPlayer
@onready var death_particles : GPUParticles3D = get_node_or_null("DeathParticles")

var player : Node3D = null
var gravity = ProjectSettings.get_setting("physics/3d/default_gravity")

func _ready():

	# Tenta encontrar o player na cena
	var root = get_tree().current_scene
	if root:
		_find_player(root)
	
	if anim_player:
		anim_player.play("Idle_001")
		
	# Conecta o sinal da Hitbox se existir
	if has_node("AttackHitbox"):
		$AttackHitbox.monitoring = true
		if not $AttackHitbox.body_entered.is_connected(_on_attack_hitbox_body_entered):
			$AttackHitbox.body_entered.connect(_on_attack_hitbox_body_entered)
		disable_hitbox()

func _find_player(node: Node):
	var p = get_tree().get_first_node_in_group("player")
	if p:
		player = p
		return
	# Fallback por nome
	if node.name == "Player":
		player = node
		return
	for child in node.get_children():
		if not player:
			_find_player(child)

func _physics_process(delta: float):
	if _current_attack_cooldown > 0:
		_current_attack_cooldown -= delta

	if not is_on_floor():
		velocity.y -= gravity * delta

	# Se estiver morto, só aplica física se estiver caindo.
	# Assim que tocar no chão, congela para a animação e dissolve tocarem firmes.
	if current_state == State.DEATH:
		if not is_on_floor():
			move_and_slide()
		return

	if not player:
		if current_state != State.IDLE:
			_set_state(State.IDLE)
		move_and_slide()
		return

	var dist = global_position.distance_to(player.global_position)

	match current_state:
		State.IDLE:
			velocity.x = move_toward(velocity.x, 0, speed)
			velocity.z = move_toward(velocity.z, 0, speed)
			if dist <= chase_distance:
				_set_state(State.CHASE)

		State.CHASE:
			if dist <= attack_range and _current_attack_cooldown <= 0:
				_set_state(State.ATTACK)
			elif dist > chase_distance:
				_set_state(State.IDLE)
			else:
				_process_chase()

		State.ATTACK:
			# Para de andar enquanto ataca
			velocity.x = move_toward(velocity.x, 0, speed)
			velocity.z = move_toward(velocity.z, 0, speed)

	move_and_slide()

func _process_chase():
	nav_agent.target_position = player.global_position
	
	if not nav_agent.is_navigation_finished():
		var next_pos = nav_agent.get_next_path_position()
		var dir = (next_pos - global_position).normalized()
		
		# Mantém a velocidade Y (gravidade)
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		
		# Vira o monstro para a direção que está andando (modelo invertido +Z)
		if Vector2(velocity.x, velocity.z).length() > 0.1:
			var look_target = global_position - Vector3(dir.x, 0, dir.z)
			if global_position.distance_to(look_target) > 0.1:
				look_at(look_target, Vector3.UP)
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)

func _set_state(new_state):
	if current_state == new_state or current_state == State.DEATH:
		return
	
	current_state = new_state
	
	match current_state:
		State.IDLE:
			if anim_player: anim_player.play("Idle_001", 0.2)
		State.CHASE:
			if anim_player: anim_player.play("Walk", 0.2)
		State.ATTACK:
			_perform_attack()
		State.DEATH:
			if anim_player: anim_player.play("Death", 0.1)

func _perform_attack():
	var attacks = ["Attack_001", "Attack_002", "Attack_003"]
	var chosen_attack = attacks[randi() % attacks.size()]
	
	var attack_index = 1
	match chosen_attack:
		"Attack_001": attack_index = 1
		"Attack_002": attack_index = 2
		"Attack_003": attack_index = 3
	
	if anim_player:
		anim_player.play(chosen_attack, 0.2)
		var anim_len = anim_player.current_animation_length
		var hit_delay = max(0.1, anim_len * 0.3)
		var hit_duration = max(0.2, anim_len * 0.35)
		
		get_tree().create_timer(hit_delay).timeout.connect(func():
			if current_state == State.ATTACK:
				enable_hitbox(attack_index)
		)
		get_tree().create_timer(hit_delay + hit_duration).timeout.connect(func():
			disable_hitbox()
		)
		
		await anim_player.animation_finished
	else:
		enable_hitbox(attack_index)
		await get_tree().create_timer(0.4).timeout
		disable_hitbox()
		await get_tree().create_timer(0.6).timeout
		
	disable_hitbox()
	_current_attack_cooldown = attack_cooldown
		
	if current_state == State.ATTACK:
		_set_state(State.IDLE)

# ---------------------------------------------------------
# SISTEMA DE MORTE (Acionado quando o Spawner é destruído)
# ---------------------------------------------------------

func die():
	if current_state == State.DEATH:
		return
		
	_set_state(State.DEATH)
	
	# Desativa as hitboxes e remove colisão com o jogador
	disable_hitbox()
	collision_layer = 0
	
	# Zera velocidade horizontal
	velocity.x = 0
	velocity.z = 0
	
	# Prepara os materiais com o shader de dissolução em todas as superfícies das malhas
	_setup_dissolve_materials()
	
	# Dispara as partículas escuras subindo
	if death_particles:
		death_particles.restart()
		death_particles.emitting = true
	
	# Anima a dissolução com Tween após um leve delay para sincronizar com a queda
	var tween = create_tween()
	if dissolve_delay > 0:
		tween.tween_interval(dissolve_delay)
		
	tween.tween_method(func(val: float):
		for mat in _dissolve_materials:
			if is_instance_valid(mat):
				mat.set_shader_parameter("dissolve_amount", val)
	, 0.0, 1.0, dissolve_duration)
	
	# Aguarda a dissolução completar
	await tween.finished
	
	# Desliga emissão de novas partículas e dá tempo para as existentes no ar desaparecerem
	if death_particles and death_particles.lifetime > 0:
		death_particles.emitting = false
		await get_tree().create_timer(min(0.8, death_particles.lifetime)).timeout
		
	queue_free()

func _setup_dissolve_materials():
	_dissolve_materials.clear()
	
	if not has_node("trash_monster"):
		return
		
	var meshes = _get_all_mesh_instances($trash_monster)
	for mesh_inst in meshes:
		if not mesh_inst.mesh:
			continue
			
		for s in range(mesh_inst.mesh.get_surface_count()):
			var original_mat = mesh_inst.get_active_material(s)
			var shader_mat = ShaderMaterial.new()
			shader_mat.shader = DISSOLVE_SHADER
			
			# Configurações do ruído e borda brilhante
			shader_mat.set_shader_parameter("noise_texture", dissolve_noise_texture)
			shader_mat.set_shader_parameter("noise_scale", dissolve_noise_scale)
			shader_mat.set_shader_parameter("edge_color", dissolve_edge_color)
			shader_mat.set_shader_parameter("edge_emission_intensity", dissolve_edge_emission)
			shader_mat.set_shader_parameter("edge_width", dissolve_edge_width)
			shader_mat.set_shader_parameter("dissolve_amount", 0.0)
			
			# Copia texturas e atributos do material original da GLB
			if original_mat is BaseMaterial3D:
				if original_mat.albedo_texture:
					shader_mat.set_shader_parameter("albedo_texture", original_mat.albedo_texture)
				shader_mat.set_shader_parameter("albedo_color", original_mat.albedo_color)
				if original_mat.normal_enabled and original_mat.normal_texture:
					shader_mat.set_shader_parameter("normal_texture", original_mat.normal_texture)
					shader_mat.set_shader_parameter("use_normal_texture", true)
				shader_mat.set_shader_parameter("roughness", original_mat.roughness)
				shader_mat.set_shader_parameter("metallic", original_mat.metallic)
			
			mesh_inst.set_surface_override_material(s, shader_mat)
			_dissolve_materials.append(shader_mat)

func _get_all_mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var result : Array[MeshInstance3D] = []
	for child in node.get_children():
		if child is MeshInstance3D:
			result.append(child)
		result.append_array(_get_all_mesh_instances(child))
	return result

# ---------------------------------------------------------
# SISTEMA DE HITBOX (Ataques)
# ---------------------------------------------------------

func enable_hitbox(attack_index: int = 1):
	disable_hitbox()
	
	var shape_path = "AttackHitbox/Shape" + str(attack_index)
	if has_node(shape_path):
		get_node(shape_path).disabled = false
		get_tree().create_timer(0.05).timeout.connect(_check_hitbox_overlap, CONNECT_ONE_SHOT)

func _check_hitbox_overlap():
	if not has_node("AttackHitbox"):
		return
	for body in $AttackHitbox.get_overlapping_bodies():
		_on_attack_hitbox_body_entered(body)

func disable_hitbox():
	if has_node("AttackHitbox"):
		for child in $AttackHitbox.get_children():
			if child is CollisionShape3D:
				child.disabled = true

func _on_attack_hitbox_body_entered(body: Node3D):
	if body.name == "Player" or body.is_in_group("player"):
		if body.has_method("take_damage"):
			var knockback_dir = (body.global_position - global_position).normalized()
			knockback_dir.y = 0
			knockback_dir = knockback_dir.normalized()
			if knockback_dir == Vector3.ZERO:
				knockback_dir = Vector3.BACK
			body.take_damage(15.0, knockback_dir)
		elif body.has_method("_lose_life"):
			body._lose_life()
			
		disable_hitbox()
