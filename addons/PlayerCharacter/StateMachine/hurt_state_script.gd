extends State

class_name HurtState

var state_name : String = "Hurt"
var cR : CharacterBody3D
var timer : float = 0.0
var duration : float = 0.5

func enter(char_ref : CharacterBody3D):
	cR = char_ref
	verifications()
	
func verifications():
	cR.godot_plush_skin.set_state("Hurt")
	timer = 0.0
	
func update(delta : float):
	timer += delta
	if timer >= duration:
		transitioned.emit(self, "IdleState")
	
func physics_update(delta : float):
	# Apply gravity and knockback friction
	cR.gravity_apply(delta)
	
	if cR.is_on_floor():
		cR.velocity.x = lerp(cR.velocity.x, 0.0, cR.move_deccel * delta)
		cR.velocity.z = lerp(cR.velocity.z, 0.0, cR.move_deccel * delta)
