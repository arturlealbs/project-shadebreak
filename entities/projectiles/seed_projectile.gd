extends RigidBody3D

@export var tree_scene : PackedScene = preload("res://entities/trees/tree.tscn")

var can_plant : bool = true

func _ready():
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node):
	if can_plant:
		can_plant = false
		plant_tree()

func plant_tree():
	if tree_scene:
		var tree_instance = tree_scene.instantiate()
		# Como a árvore será adicionada à cena atual (que é o mundo e não tem offset), 
		# usar 'position' funciona perfeitamente e não exige que o nó já esteja na árvore.
		tree_instance.position = self.global_position
		get_tree().current_scene.add_child.call_deferred(tree_instance)
	queue_free()
