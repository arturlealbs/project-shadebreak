extends CharacterBody3D

#movement variables
var move_speed : float
var move_accel : float
var move_deccel : float
var move_dir : Vector2
var target_angle : float
var last_input_dir : Vector2
var last_frame_position : Vector3
var last_frame_velocity : Vector3
var was_on_floor : bool = false
var walk_or_run : String = "WalkState" #keep in memory if play char was walking or running before being in the air
var is_invincible : bool = false

@export_group("Walk variables")
@export var walk_speed : float
@export var walk_accel : float
@export var walk_deccel : float

@export_group("Run variables")
@export var run_speed : float
@export var run_accel : float
@export var run_deccel : float
@export var continious_run : bool = false #if true, doesn't need to keep run button on to run

@export_group("Jump variables")
@export var jump_height : float
@export var jump_time_to_peak : float
@export var jump_time_to_descent : float
@onready var jump_velocity : float = ((2.0 * jump_height) / jump_time_to_peak) * -1.0
var has_cut_jump : bool = false
@export var jump_cut_multiplier : float
@export var jump_cooldown : float
var jump_cooldown_ref : float 
@export var nb_jumps_in_air_allowed : int 
var nb_jumps_in_air_allowed_ref : int
var jump_buff_on : bool = false
var buffered_jump : bool = false
@export var coyote_jump_cooldown : float
var coyote_jump_cooldown_ref : float
var coyote_jump_on : bool = false
@export var auto_jump : bool = false
 
@export_group("In air variables")
@export var in_air_move_speed : Array[Curve]
@export var in_air_accel : Array[Curve]
@export var hit_wall_cut_velocity : bool = false

#gravity variables
@onready var jump_gravity : float = ((-2.0 * jump_height) / (jump_time_to_peak * jump_time_to_peak)) * -1.0
@onready var fall_gravity : float = ((-2.0 * jump_height) / (jump_time_to_descent * jump_time_to_descent)) * -1.0

@export_group("Keybinding variables")
@export var moveForwardAction : String = ""
@export var moveBackwardAction : String = ""
@export var moveLeftAction : String = ""
@export var moveRightAction : String = ""
@export var runAction : String = ""
@export var jumpAction : String = ""

@export_group("Model variables")
@export var model_rot_speed : float
@export var ragdoll_gravity : float
@export var ragdoll_on_floor_only : bool = false
@export var follow_cam_pos_when_aimed : bool = false

@export_group("Insolation & Lives")
@export var max_lives : int = 3
@export var max_insolation : float = 100.0
@export var insolation_increase_rate : float = 20.0
@export var insolation_decrease_rate : float = 40.0

var current_lives : int
var current_score : int = 0
var current_insolation : float = 0.0
var directional_light : DirectionalLight3D = null

#references variables
@onready var visual_root = %VisualRoot
@onready var godot_plush_skin = %GodotPlushSkin
@onready var particles_manager = %ParticlesManager
@onready var cam_holder = $CameraPivot
@onready var state_machine = $StateMachine
@onready var debug_hud = %DebugHUD
@onready var foot_step_audio = %FootStepAudio
@onready var impact_audio = %ImpactAudio
@onready var wave_audio = %WaveAudio
@onready var collision_shape_3d = %CollisionShape3D
@onready var floor_check : RayCast3D = %FloorRaycast
@onready var sun_shape_cast = $Raycasts/SunShapeCast
@onready var game_hud = $GameHUD
@onready var weapon_system = $WeaponSystem

#particles variables
@onready var movement_dust = %MovementDust
@onready var jump_particles = preload("res://addons/PlayerCharacter/Vfx/jump_particles.tscn")
@onready var land_particles = preload("res://addons/PlayerCharacter/Vfx/land_particles.tscn")

func _ready():
	#set move variables, and value references
	move_speed = walk_speed
	move_accel = walk_accel
	move_deccel = walk_deccel
	
	jump_cooldown_ref = jump_cooldown
	nb_jumps_in_air_allowed_ref = nb_jumps_in_air_allowed
	coyote_jump_cooldown_ref = coyote_jump_cooldown
	
	#set char model audios effects
	godot_plush_skin.footstep.connect(func(intensity : float = 1.0):
		foot_step_audio.volume_db = linear_to_db(intensity)
		foot_step_audio.play()
		)
		
	add_to_group("player")
	# Setup Insolation and HUD
	current_lives = max_lives
	game_hud.update_lives(current_lives)
	game_hud.update_insolation(current_insolation, max_insolation)
	if game_hud.has_method("update_score"): game_hud.update_score(current_score)
	weapon_system.ammo_changed.connect(game_hud.update_ammo)
	_find_sun()
	_setup_raycast_exceptions()

func _setup_raycast_exceptions():
	sun_shape_cast.collision_mask = 0xFFFFFFFF # Check ALL layers
	
	var rids = []
	_get_all_collision_rids(self, rids)
	for rid in rids:
		sun_shape_cast.add_exception_rid(rid)

func _get_all_collision_rids(node: Node, rids: Array):
	if node is CollisionObject3D:
		rids.append(node.get_rid())
	for child in node.get_children():
		_get_all_collision_rids(child, rids)

func _find_sun():
	var root = get_tree().current_scene
	if root:
		directional_light = _find_directional_light(root)

func _find_directional_light(node: Node) -> DirectionalLight3D:
	if node is DirectionalLight3D:
		return node
	for child in node.get_children():
		var result = _find_directional_light(child)
		if result: return result
	return null
		
func _process(delta: float):
	modify_model_orientation(delta)
	
	display_properties()

func _handle_insolation(delta: float):
	if directional_light:
		# Align shapecast with the sun
		var sun_dir = directional_light.global_transform.basis.z.normalized()
		sun_shape_cast.target_position = sun_shape_cast.to_local(sun_shape_cast.global_position + sun_dir * 100.0)
	
	# Check for sun exposure
	# force_shapecast_update can be used if we change target_position and need immediate results, 
	# but since it's in physics_process, the engine will update it correctly.
	var in_sun = !sun_shape_cast.is_colliding()
	
	if in_sun:
		current_insolation += insolation_increase_rate * delta
		if current_insolation >= max_insolation:
			_lose_life()
	else:
		current_insolation -= insolation_decrease_rate * delta
		if current_insolation < 0.0:
			current_insolation = 0.0
			
	game_hud.update_insolation(current_insolation, max_insolation)

func _lose_life():
	current_lives -= 1
	current_insolation = 0.0
	game_hud.update_lives(current_lives)
	if current_lives <= 0:
		print("GAME OVER")
		get_tree().call_deferred("reload_current_scene")
	game_hud.update_insolation(current_insolation, max_insolation)

func add_score(amount: int):
	current_score += amount
	if game_hud.has_method("update_score"):
		game_hud.update_score(current_score)
	
func _physics_process(delta : float):
	modify_physics_properties()
	_handle_insolation(delta)
	
	move_and_slide()
	
func display_properties():
	#display play char properties
	debug_hud.display_curr_state(state_machine.curr_state_name)
	debug_hud.display_velocity(velocity.length())
	debug_hud.display_nb_jumps_in_air_allowed(nb_jumps_in_air_allowed)
	debug_hud.display_jump_buffer(jump_buff_on)
	debug_hud.display_coyote_time(coyote_jump_cooldown)
	debug_hud.display_model_orientation(cam_holder.cam_aimed and follow_cam_pos_when_aimed)
	debug_hud.display_camera_mode(cam_holder.cam_aimed)
	
func modify_model_orientation(delta : float):
	#manage the model rotation depending on the camera mode + char parameters
	
	var dir_target_angle : float
	
	#follow mode (model must follow the camera rotation)
	#if the cam is in angled/aim mode
	if cam_holder.cam_aimed and follow_cam_pos_when_aimed and !godot_plush_skin.ragdoll:
		#get cam rotation on the y axis (+ PI to invert half circle, and be sure that the model is correctly oriented)
		dir_target_angle = cam_holder.get_arm_global_rotation_y() + PI
		#rotate the model on the y axis
		visual_root.rotation.y = rotate_toward(visual_root.rotation.y, dir_target_angle, model_rot_speed * delta)
	
	#free mode (the model orientation is independant to the camera one)
	if (!cam_holder.cam_aimed or !follow_cam_pos_when_aimed) and move_dir != Vector2.ZERO:
		#get char move direction
		dir_target_angle = -move_dir.orthogonal().angle()
		#rotate the model on the y axis
		visual_root.rotation.y = rotate_toward(visual_root.rotation.y, dir_target_angle, model_rot_speed * delta)
		
func modify_physics_properties():
	last_frame_position = position #get play char position every frame
	last_frame_velocity = velocity #get play char velocity every frame
	was_on_floor = !is_on_floor() #get if play char is on floor or not
	
func gravity_apply(delta : float):
	#if play char goes up, apply jump gravity
	#otherwise, apply fall gravity
	if velocity.y >= 0.0: velocity.y -= jump_gravity * delta
	elif velocity.y < 0.0: velocity.y -= fall_gravity * delta
	
func squash_and_strech(value : float, timing : float):
	#create a tween that simulate a compression of the model (squash and strech ones)
	#maily used to accentuate game feel/juice
	#call the squash_and_strech function of the model (it's this function that actually squash and strech the model)
	var sasTween : Tween = create_tween()
	sasTween.set_ease(Tween.EASE_OUT)
	sasTween.tween_property(godot_plush_skin, "squash_and_stretch", value, timing)
	sasTween.tween_property(godot_plush_skin, "squash_and_stretch", 1.0, timing * 1.8)

func take_damage(knockback_force: float, knockback_dir: Vector3):
	if is_invincible: return
	
	is_invincible = true
	_lose_life()
	
	# apply knockback
	velocity = knockback_dir * knockback_force
	velocity.y += knockback_force * 0.5 # vertical bump
	
	state_machine.curr_state.transitioned.emit(state_machine.curr_state, "HurtState")
	
	# invincibility frames
	godot_plush_skin.blink = true
	await get_tree().create_timer(1.0).timeout
	is_invincible = false
	godot_plush_skin.blink = false
	
	
