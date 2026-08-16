extends StaticBody3D

@export var max_health : float = 100.0
@export var monster_scene : PackedScene = preload("res://entities/enemies/monster.tscn")
@export var max_monsters : int = 5
@export var spawn_interval : float = 5.0
@export var score_value : int = 100

var current_health : float
var spawned_monsters : Array[Node] = []
var timer : Timer

func _ready():
	current_health = max_health
	
	timer = Timer.new()
	timer.wait_time = spawn_interval
	timer.autostart = true
	timer.timeout.connect(_on_timer_timeout)
	add_child(timer)

func _on_timer_timeout():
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

func take_damage(amount: float):
	current_health -= amount
	
	# Efeito visual temporário para feedback de dano
	if $MeshInstance3D and $MeshInstance3D.material_override:
		$MeshInstance3D.material_override.albedo_color = Color.RED
		get_tree().create_timer(0.1).timeout.connect(func():
			if is_instance_valid(self) and $MeshInstance3D:
				$MeshInstance3D.material_override.albedo_color = Color(0.2, 0, 0)
		)

	if current_health <= 0:
		_die()

func _die():
	_clean_monster_list()
	for m in spawned_monsters:
		if is_instance_valid(m):
			m.queue_free()
			
	var player = get_tree().get_first_node_in_group("player")
	if not player:
		# Fallback se não estiver no grupo
		var root = get_tree().current_scene
		player = root.find_child("Player", true, false)
		
	if player and player.has_method("add_score"):
		player.add_score(score_value)
		
	queue_free()
