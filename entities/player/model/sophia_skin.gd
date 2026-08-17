class_name SophiaSkin extends Node3D

signal footstep(intensity: float)

@onready var animation_tree = %AnimationTree
@onready var state_machine : AnimationNodeStateMachinePlayback = animation_tree.get("parameters/StateMachine/playback")
@onready var move_tilt_path : String = "parameters/StateMachine/Move/tilt/add_amount"
@onready var move_speed_path : String = "parameters/StateMachine/Move/speed/blend_amount"

var run_tilt = 0.0 : set = _set_run_tilt
var run_speed = 0.0 : set = _set_run_speed
var ragdoll : bool = false
var squash_and_stretch : float = 1.0 : set = _set_sas

@export var blink = true : set = set_blink

var base_scale : Vector3 = Vector3.ONE

func _ready():
	base_scale = scale

func set_blink(val):
	blink = val

func _set_run_tilt(val: float):
	run_tilt = val
	if animation_tree:
		animation_tree.set(move_tilt_path, run_tilt)

func _set_run_speed(value: float):
	animation_tree.set(move_speed_path, value)

func idle():
	state_machine.travel("Idle")

func move():
	state_machine.travel("Move")

func fall():
	state_machine.travel("Fall")

func jump():
	state_machine.travel("Jump")

func edge_grab():
	state_machine.travel("EdgeGrab")

func wall_slide():
	state_machine.travel("WallSlide")

func _set_sas(val: float):
	squash_and_stretch = val
	scale = base_scale * Vector3(1.0 / val, val, 1.0 / val)

func set_state(state_name: String):
	state_name = state_name.to_lower()
	if state_name == "idle": idle()
	elif state_name == "walk" or state_name == "run": move()
	elif state_name == "jump": jump()
	elif state_name == "inair": fall()
	elif state_name == "hurt": state_machine.travel("Hurt")
	elif state_name == "ragdoll": ragdoll = true

func set_shoot_r_blend(val: float):
	animation_tree.set("parameters/Blend_Shoot_R/blend_amount", val)

func set_shoot_l_blend(val: float):
	animation_tree.set("parameters/Blend_Shoot_L/blend_amount", val)
