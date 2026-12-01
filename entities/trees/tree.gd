extends StaticBody3D

@export var water_points : float = 0.0

@export_group("Evolution Thresholds")
@export var level_2_threshold : float = 20.0
@export var level_3_threshold : float = 50.0
@export var level_4_threshold : float = 100.0

@export_group("Squash & Stretch Feedback")
@export var water_squash_intensity : float = 0.14
@export var water_squash_duration : float = 0.12
@export var water_squash_cooldown : float = 0.06
@export var evolution_squash_intensity : float = 0.35
@export var evolution_squash_duration : float = 0.35
## Se false, a árvore no estado final (node 'tree') não sofre stretch & squash
@export var squash_final_tree_state : bool = false

@onready var mesh_seed = get_node_or_null("Pivot/seed") if has_node("Pivot/seed") else get_node_or_null("seed")
@onready var mesh_bud = get_node_or_null("Pivot/bud") if has_node("Pivot/bud") else get_node_or_null("bud")
@onready var mesh_sappling = get_node_or_null("Pivot/sappling") if has_node("Pivot/sappling") else get_node_or_null("sappling")
@onready var mesh_tree = get_node_or_null("Pivot/tree") if has_node("Pivot/tree") else get_node_or_null("tree")

@onready var col_seed = $CollisionSeed
@onready var col_bud = $CollisionBud
@onready var col_sappling = $CollisionSappling
@onready var col_tree_trunk = $CollisionTreeTrunk
@onready var col_tree_canopy = $CollisionTreeCanopy

@onready var squash_and_stretch : SquashAndStretch3D = get_node_or_null("SquashAndStretch3D")

var current_level : int = 1

func _ready():
	add_to_group("trees")
	update_visuals()

func receive_water(points: float):
	water_points += points
	
	# Só aplica o squash se ainda não estiver no estado final (ou se squash_final_tree_state for true)
	if (current_level < 4 or squash_final_tree_state) and squash_and_stretch:
		squash_and_stretch.play(water_squash_intensity, water_squash_duration, false, water_squash_cooldown)
		
	check_evolution()

func check_evolution():
	var previous_level = current_level
	
	# Usando "if" sequencial permite que a árvore evolua vários níveis 
	# de uma vez caso receba muita água de uma só vez
	if current_level == 1 and water_points >= level_2_threshold:
		current_level = 2
	if current_level == 2 and water_points >= level_3_threshold:
		current_level = 3
	if current_level == 3 and water_points >= level_4_threshold:
		current_level = 4
		
	if current_level != previous_level:
		update_visuals()
		if squash_and_stretch:
			if current_level < 4 or squash_final_tree_state:
				squash_and_stretch.play(evolution_squash_intensity, evolution_squash_duration, true)
			else:
				# Garante que ao atingir o estado final a árvore permaneça firme e estática na escala normal
				squash_and_stretch.reset_scale()
		print("Árvore evoluiu para o nível: ", current_level)

func update_visuals():
	if mesh_seed: mesh_seed.visible = (current_level == 1)
	if mesh_bud: mesh_bud.visible = (current_level == 2)
	if mesh_sappling: mesh_sappling.visible = (current_level == 3)
	if mesh_tree: mesh_tree.visible = (current_level == 4)
	
	col_seed.set_deferred("disabled", current_level != 1)
	col_bud.set_deferred("disabled", current_level != 2)
	col_sappling.set_deferred("disabled", current_level != 3)
	col_tree_trunk.set_deferred("disabled", current_level != 4)
	col_tree_canopy.set_deferred("disabled", current_level != 4)
