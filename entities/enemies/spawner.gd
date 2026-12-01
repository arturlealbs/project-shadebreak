extends StaticBody3D

@export var max_health : float = 100.0
@export var monster_scene : PackedScene = preload("res://entities/enemies/monster.tscn")
@export var max_monsters : int = 5
@export var spawn_interval : float = 5.0
@export var score_value : int = 100

@export_group("Squash & Stretch Feedback")
@export var hit_squash_intensity : float = 0.15
@export var hit_squash_duration : float = 0.18
@export var hit_squash_cooldown : float = 0.22
@export var death_squash_intensity : float = 0.45
@export var death_squash_duration : float = 0.40

var current_health : float
var spawned_monsters : Array[Node] = []
var timer : Timer
var meshes : Array[MeshInstance3D] = []
var flash_material : StandardMaterial3D
var flash_timer : Timer
var is_dying : bool = false

@onready var squash_and_stretch : SquashAndStretch3D = get_node_or_null("SquashAndStretch3D")
@onready var death_particles : GPUParticles3D = get_node_or_null("DeathParticles")

func _ready():
	current_health = max_health
	
	# Guarda a referência das meshes para piscar depois
	for child in get_children():
		if child is MeshInstance3D:
			meshes.append(child)
			
	# Cria o material vermelho de hit
	flash_material = StandardMaterial3D.new()
	flash_material.albedo_color = Color.RED
	
	# Cria o timer para gerenciar o piscar do laser
	flash_timer = Timer.new()
	flash_timer.wait_time = 0.1
	flash_timer.one_shot = true
	flash_timer.timeout.connect(_end_flash)
	add_child(flash_timer)
	
	timer = Timer.new()
	timer.wait_time = spawn_interval
	timer.autostart = true
	timer.timeout.connect(_on_timer_timeout)
	add_child(timer)

func _on_timer_timeout():
	if is_dying:
		return
	# Limpa monstros que já foram destruídos ou morreram da lista
	_clean_monster_list()
	
	if spawned_monsters.size() < max_monsters and monster_scene != null:
		_spawn_monster()

func _spawn_monster():
	var monster = monster_scene.instantiate()
	# Adiciona o monstro ao mundo (na mesma hierarquia do spawner para ele poder andar livremente)
	get_parent().add_child(monster)
	
	# Posição ligeiramente aleatória ao redor do spawner
	var rand_offset = Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
	monster.global_position = global_position + rand_offset
	
	spawned_monsters.append(monster)

func _clean_monster_list():
	var clean_list : Array[Node] = []
	for m in spawned_monsters:
		if is_instance_valid(m) and not m.is_queued_for_deletion():
			clean_list.append(m)
	spawned_monsters = clean_list

var can_flash : bool = true

func take_damage(amount: float):
	if is_dying:
		return
		
	current_health -= amount
	
	# Só pisca se não estiver no "cooldown" de piscar
	if can_flash:
		can_flash = false
		for mesh in meshes:
			if is_instance_valid(mesh):
				mesh.material_override = flash_material
		flash_timer.start()

	# Dispara o squash and stretch de impacto com frequência configurável
	if squash_and_stretch:
		squash_and_stretch.play(hit_squash_intensity, hit_squash_duration, false, hit_squash_cooldown)

	if current_health <= 0:
		_die()

func _end_flash():
	# Retira o material vermelho e volta pra textura original
	for mesh in meshes:
		if is_instance_valid(mesh):
			mesh.material_override = null
			
	# Pequeno cooldown (ex: 0.1s) antes de permitir que ele fique vermelho de novo.
	get_tree().create_timer(0.1).timeout.connect(func():
		can_flash = true
	)

func _die():
	if is_dying:
		return
	is_dying = true
	
	# Desliga colisão e timer de spawn
	if has_node("CollisionShape3D"):
		$CollisionShape3D.set_deferred("disabled", true)
	if timer:
		timer.stop()
		
	# Mata todos os monstros gerados
	_clean_monster_list()
	for m in spawned_monsters:
		if is_instance_valid(m):
			if m.has_method("die"):
				m.die()
			else:
				m.queue_free()
				
	# Dispara as partículas de explosão de detritos
	if death_particles:
		death_particles.restart()
		death_particles.emitting = true
		
	# Squash and stretch intenso de destruição (force = true)
	if squash_and_stretch:
		var death_tween = squash_and_stretch.play(death_squash_intensity, death_squash_duration, true)
		if death_tween:
			await death_tween.finished
			
	# Oculta as malhas após a destruição
	for mesh in meshes:
		if is_instance_valid(mesh):
			mesh.visible = false
			
	# Aguarda as partículas restantes no ar
	if death_particles and death_particles.lifetime > 0:
		await get_tree().create_timer(min(0.8, death_particles.lifetime)).timeout
			
	var player = get_tree().get_first_node_in_group("player")
	if not player:
		var root = get_tree().current_scene
		player = root.find_child("Player", true, false)
		
	if player and player.has_method("add_score"):
		player.add_score(score_value)
		
	queue_free()
