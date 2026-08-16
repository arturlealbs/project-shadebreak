extends CharacterBody3D

@export var speed : float = 4.0
@export var attack_range : float = 1.5
@export var attack_cooldown : float = 2.0

@onready var nav_agent : NavigationAgent3D = $NavigationAgent3D

var player : Node3D = null
var can_attack : bool = true
var gravity = ProjectSettings.get_setting("physics/3d/default_gravity")

func _ready():
	# Tenta encontrar o player na cena
	var root = get_tree().current_scene
	if root:
		_find_player(root)
	
	if $MeshInstance3D:
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color.PURPLE
		$MeshInstance3D.material_override = mat

func _find_player(node: Node):
	if node.name == "Player":
		player = node
		return
	for child in node.get_children():
		if not player:
			_find_player(child)

func _physics_process(delta: float):
	if not is_on_floor():
		velocity.y -= gravity * delta

	if not player:
		move_and_slide()
		return

	# Lógica de ataque
	var dist = global_position.distance_to(player.global_position)
	if dist <= attack_range:
		_attempt_attack()
		velocity.x = 0
		velocity.z = 0
		move_and_slide()
		return

	# Lógica de perseguição
	nav_agent.target_position = player.global_position
	
	if not nav_agent.is_navigation_finished():
		var next_pos = nav_agent.get_next_path_position()
		var dir = (next_pos - global_position).normalized()
		
		# Mantém a velocidade Y (gravidade)
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		
		# Vira o monstro para a direção que está andando
		if Vector2(velocity.x, velocity.z).length() > 0.1:
			var look_target = global_position + Vector3(dir.x, 0, dir.z)
			if global_position.distance_to(look_target) > 0.1:
				look_at(look_target, Vector3.UP)
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)

	move_and_slide()

func _attempt_attack():
	if not can_attack: return
	
	can_attack = false
	
	if player.has_method("_lose_life"):
		player._lose_life()
		print("Monstro atacou o jogador!")
		
	# Efeito visual de ataque
	if $MeshInstance3D:
		$MeshInstance3D.material_override.albedo_color = Color.YELLOW
		
	# Timer de recarga
	await get_tree().create_timer(attack_cooldown).timeout
	
	if $MeshInstance3D:
		$MeshInstance3D.material_override.albedo_color = Color.PURPLE
		
	can_attack = true
