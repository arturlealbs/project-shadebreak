extends StaticBody3D

@export var water_points : float = 0.0

@export_group("Evolution Thresholds")
@export var level_2_threshold : float = 20.0
@export var level_3_threshold : float = 50.0
@export var level_4_threshold : float = 100.0

@onready var mesh_seed = $seed
@onready var mesh_bud = $bud
@onready var mesh_sappling = $sappling
@onready var mesh_tree = $tree

@onready var col_seed = $CollisionSeed
@onready var col_bud = $CollisionBud
@onready var col_sappling = $CollisionSappling
@onready var col_tree_trunk = $CollisionTreeTrunk
@onready var col_tree_canopy = $CollisionTreeCanopy

var current_level : int = 1

func _ready():
	add_to_group("trees")
	update_visuals()

func receive_water(points: float):
	water_points += points
	check_evolution()

func check_evolution():
	print("entrou")
	# Usando "if" sequencial permite que a árvore evolua vários níveis 
	# de uma vez caso receba muita água de uma só vez
	if current_level == 1 and water_points >= level_2_threshold:
		current_level = 2
		update_visuals()
	if current_level == 2 and water_points >= level_3_threshold:
		current_level = 3
		update_visuals()
	if current_level == 3 and water_points >= level_4_threshold:
		current_level = 4
		update_visuals()

func update_visuals():
	mesh_seed.visible = (current_level == 1)
	mesh_bud.visible = (current_level == 2)
	mesh_sappling.visible = (current_level == 3)
	mesh_tree.visible = (current_level == 4)
	
	col_seed.set_deferred("disabled", current_level != 1)
	col_bud.set_deferred("disabled", current_level != 2)
	col_sappling.set_deferred("disabled", current_level != 3)
	col_tree_trunk.set_deferred("disabled", current_level != 4)
	col_tree_canopy.set_deferred("disabled", current_level != 4)
	print("esto no nivel: ", current_level)
