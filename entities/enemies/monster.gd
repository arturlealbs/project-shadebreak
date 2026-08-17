extends CharacterBody3D

enum State { IDLE, CHASE, ATTACK, DEATH }
var current_state = State.IDLE

@export var speed : float = 4.0
@export var chase_distance : float = 15.0
@export var attack_range : float = 1.5
@export var attack_cooldown : float = 0.5
var _current_attack_cooldown : float = 0.0

@onready var nav_agent : NavigationAgent3D = $NavigationAgent3D
@onready var anim_player : AnimationPlayer = $trash_monster/AnimationPlayer

var player : Node3D = null
var gravity = ProjectSettings.get_setting("physics/3d/default_gravity")

func _ready():
	# Tenta encontrar o player na cena
	var root = get_tree().current_scene
	if root:
		_find_player(root)
	
	if anim_player:
		anim_player.play("Idle_001")
		
	# Conecta o sinal da Hitbox se você já tiver criado ela
	if has_node("AttackHitbox"):
		$AttackHitbox.monitoring = true
		if not $AttackHitbox.body_entered.is_connected(_on_attack_hitbox_body_entered):
			$AttackHitbox.body_entered.connect(_on_attack_hitbox_body_entered)
		# Desliga todas as hitboxes (Shape1, Shape2, Shape3) logo ao iniciar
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
	# Assim que tocar no chão, ele para de chamar move_and_slide e congela perfeitamente!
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
		
		# Vira o monstro para a direção que está andando
		if Vector2(velocity.x, velocity.z).length() > 0.1:
			# No Godot, o "Frente" (Forward) padrão de CharacterBody3D é o -Z (Z negativo).
			# Como o seu modelo 3D e hitboxes foram feitos apontando para o +Z (Z positivo),
			# nós invertemos o alvo para o qual ele "olha", subtraindo a direção em vez de somar!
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
	print("perfomou ataque")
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
		# Liga a hitbox na janela de impacto do ataque (aprox. no meio da animação)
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

func die():
	if current_state == State.DEATH:
		return
		
	_set_state(State.DEATH)
	
	# Garante que a hitbox desative se o monstro morrer no meio do ataque
	disable_hitbox()
	
	# Tiramos ele da camada de inimigos (layer 0) para o jogador não esbarrar.
	# IMPORTANTE: Não mexemos na collision_mask! Assim ele continua 
	# enxergando o chão perfeitamente com a máscara original dele.
	collision_layer = 0
	
	if anim_player:
		await anim_player.animation_finished
		
	queue_free()

# ---------------------------------------------------------
# SISTEMA DE HITBOX (Chamado pelas animações)
# ---------------------------------------------------------

func enable_hitbox(attack_index: int = 1):
	# Garante que tudo esteja desligado antes de ligar a certa
	disable_hitbox()
	print("ligou a hitbox")
	
	# Procura pelo formato específico (Shape1, Shape2, Shape3)
	var shape_path = "AttackHitbox/Shape" + str(attack_index)
	if has_node(shape_path):
		get_node(shape_path).disabled = false
		# Aguarda um frame físico para o Godot processar a sobreposição,
		# depois verifica manualmente se o jogador já está dentro da hitbox.
		# O sinal body_entered só dispara para corpos que ENTRAM na área —
		# se o jogador já estava dentro, o sinal nunca dispararia!
		get_tree().create_timer(0.05).timeout.connect(_check_hitbox_overlap, CONNECT_ONE_SHOT)
	else:
		print("Aviso: Hitbox ", shape_path, " não encontrada!")

func _check_hitbox_overlap():
	print("checou overlap")
	
	if not has_node("AttackHitbox"):
		return
	for body in $AttackHitbox.get_overlapping_bodies():
		_on_attack_hitbox_body_entered(body)

func disable_hitbox():
	# Desliga TODOS os CollisionShapes dentro do AttackHitbox
	if has_node("AttackHitbox"):
		for child in $AttackHitbox.get_children():
			if child is CollisionShape3D:
				child.disabled = true

func _on_attack_hitbox_body_entered(body: Node3D):
	# Quando a hitbox (estando ativada) encostar em algo, verificamos se é o Player
	if body.name == "Player" or body.is_in_group("player"):
		if body.has_method("take_damage"):
			var knockback_dir = (body.global_position - global_position).normalized()
			knockback_dir.y = 0
			knockback_dir = knockback_dir.normalized()
			if knockback_dir == Vector3.ZERO:
				knockback_dir = Vector3.BACK
			body.take_damage(15.0, knockback_dir)
			print("Monstro acertou o jogador com a hitbox!")
		elif body.has_method("_lose_life"):
			body._lose_life()
			
		# Opcional: Se quiser que o ataque acerte só uma vez por animação, 
		# você pode chamar disable_hitbox() aqui logo após o acerto.
		disable_hitbox()
