extends Node3D
## CameraPivot — Node3D filho direto do Player.
## Responsavel pelo offset do ombro ao mirar.
## Filho: SpringArm3D (camera_arm), que faz rotacao e zoom.
## Neto: Camera3D em posicao (0,0,0).

@export_group("Camera variables")
@export_range(0.0, 0.1, 0.0001) var mouse_sens : float = 0.004
@export_range(-90.0, 90.0, 0.1, "radians") var min_limit_x : float = -1.39626
@export_range(-90.0, 90.0, 0.1, "radians") var max_limit_x : float = 0.174533
@export_range(0.0, 20.0, 0.01) var pan_rotation_val : float = 2.6

@export_group("Zoom variables")
@export var zoom_val : float = 8.0
@export var max_zoom_val : float = 30.0
@export var min_zoom_val : float = 3.0
@export var zoom_speed : float = 30.0

@export_group("Aim & Offset variables")
## Offset base do pivô quando não estiver mirando (ajuste o Y para centralizar o personagem na tela)
@export var base_pivot_offset : Vector3 = Vector3(0.0, 1.3, 0.0)
## Offset adicional aplicado ao pivô quando estiver mirando (X: direita, Y: cima)
@export var aim_pivot_offset : Vector3 = Vector3(1.2, 0.5, 0.0)
@export var aim_lerp_speed : float = 10.0

@export_group("Keybinding variables")
@export var mouse_mode_action : String = "mouse_mode"
@export var cam_zoom_in_action : String = "zoom_in"
@export var cam_zoom_out_action : String = "zoom_out"

var cam_aimed : bool = false
var active : bool = true : set = set_active
var aim_progress : float = 0.0

@onready var camera_arm : SpringArm3D = $SpringArm3D
@onready var cam : Camera3D = $SpringArm3D/Camera3D

func _ready():
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Input.set_use_accumulated_input(false)
	set_active(active)
	position = base_pivot_offset

func set_active(state : bool):
	active = state
	set_process_input(active)
	set_process(active)

func _input(event):
	if event.is_action_pressed(mouse_mode_action):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var vp_transform : Transform2D = get_tree().root.get_final_transform()
		var mouse_motion = event.xformed_by(vp_transform).relative
		_rotate_arm(mouse_motion * mouse_sens)

func _process(delta):
	var joy_dir = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	cam_aimed = Input.is_action_pressed("left_click") or Input.is_action_pressed("right_click")

	# Interpolação suave do estado de mira (0.0 = livre, 1.0 = mirando)
	var target_progress = 1.0 if cam_aimed else 0.0
	aim_progress = move_toward(aim_progress, target_progress, aim_lerp_speed * delta)

	# Calcula o vetor para a DIREITA da rotação horizontal da câmera
	var right_vec = Vector3.RIGHT.rotated(Vector3.UP, camera_arm.rotation.y)
	
	# Desloca a câmera para a direita do seu próprio campo de visão (+right_vec),
	# garantindo que o personagem fique SEMPRE do lado ESQUERDO da tela em qualquer ângulo.
	var shoulder_offset = (right_vec * abs(aim_pivot_offset.x) + Vector3.UP * aim_pivot_offset.y) * aim_progress
	position = base_pivot_offset + shoulder_offset

	_rotate_arm(joy_dir * Vector2(1.0, 0.5) * pan_rotation_val * delta)
	_zoom_handling(delta)

func _rotate_arm(vector : Vector2):
	if vector.length() == 0:
		return
	camera_arm.rotation.y -= vector.x
	camera_arm.rotation.x -= vector.y
	camera_arm.rotation.x = clamp(camera_arm.rotation.x, min_limit_x, max_limit_x)

func _zoom_handling(delta : float):
	zoom_val += Input.get_axis(cam_zoom_in_action, cam_zoom_out_action) * zoom_speed * delta
	zoom_val = clamp(zoom_val, min_zoom_val, max_zoom_val)
	camera_arm.spring_length = zoom_val

## Retorna a rotacao horizontal global do brao de camera.
## Usado pelos estados de movimento para alinhar o modelo com a camera.
func get_arm_global_rotation_y() -> float:
	return camera_arm.global_rotation.y
