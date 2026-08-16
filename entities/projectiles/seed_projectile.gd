extends RigidBody3D

@export var tree_scene : PackedScene = preload("res://entities/trees/tree.tscn")
@export var min_tree_distance : float = 6.0 # Distância mínima entre árvores em metros

var can_plant : bool = true

func _ready():
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node):
	if not can_plant:
		return
	can_plant = false
	
	var impact_pos = self.global_position
	
	# Verifica se está muito próximo de outra árvore no grupo "trees"
	var nearest_tree = get_nearest_tree(impact_pos)
	if nearest_tree != null and impact_pos.distance_to(nearest_tree.global_position) < min_tree_distance:
		print("Plantio bloqueado: muito próximo de outra árvore (distância: %.2fm < %.2fm)" % [impact_pos.distance_to(nearest_tree.global_position), min_tree_distance])
		_spawn_fail_feedback(impact_pos)
		queue_free()
		return
	
	plant_tree(impact_pos)

func get_nearest_tree(pos: Vector3) -> Node3D:
	var trees = get_tree().get_nodes_in_group("trees")
	var nearest: Node3D = null
	var min_dist: float = INF
	
	for t in trees:
		if t is Node3D and t != self:
			var dist = pos.distance_to(t.global_position)
			if dist < min_dist:
				min_dist = dist
				nearest = t
	return nearest

func plant_tree(spawn_pos: Vector3):
	if tree_scene:
		var tree_instance = tree_scene.instantiate()
		tree_instance.position = spawn_pos
		get_tree().current_scene.add_child.call_deferred(tree_instance)
	queue_free()

func _spawn_fail_feedback(impact_pos: Vector3):
	var particles = GPUParticles3D.new()
	
	# Material de falha/rejeição (efeito de fumaça e faíscas alaranjadas)
	var mat = StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.35, 0.2, 0.9)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.25, 0.1)
	
	var mesh = SphereMesh.new()
	mesh.radius = 0.08
	mesh.height = 0.16
	mesh.material = mat
	
	var pmat = ParticleProcessMaterial.new()
	pmat.direction = Vector3(0, 1, 0)
	pmat.spread = 180.0
	pmat.initial_velocity_min = 2.0
	pmat.initial_velocity_max = 5.0
	pmat.gravity = Vector3(0, -6.0, 0)
	
	var scale_curve = Curve.new()
	scale_curve.add_point(Vector2(0.0, 1.0))
	scale_curve.add_point(Vector2(1.0, 0.0))
	var scale_tex = CurveTexture.new()
	scale_tex.curve = scale_curve
	pmat.scale_curve = scale_tex
	
	particles.process_material = pmat
	particles.draw_pass_1 = mesh
	particles.amount = 25
	particles.lifetime = 0.5
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.emitting = true
	particles.global_position = impact_pos
	
	get_tree().current_scene.add_child(particles)
	get_tree().create_timer(0.6).timeout.connect(particles.queue_free)
