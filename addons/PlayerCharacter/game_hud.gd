extends CanvasLayer

@onready var lives_label = %LivesLabel
@onready var insolation_bar = %InsolationBar
@onready var ammo_icon = %AmmoIcon
@onready var ammo_label = %AmmoLabel
@onready var score_label = %ScoreLabel

var seed_tex = preload("res://scenes/menus/ui_elements/disperssador.png")
var water_tex = preload("res://scenes/menus/ui_elements/regador.png")

func _ready():
	# Configure default bar colors using a Gradient
	var gradient = Gradient.new()
	# Yellow on the left
	gradient.set_color(0, Color(1.0, 0.8, 0.0)) 
	# Red on the right
	gradient.set_color(1, Color(1.0, 0.1, 0.1)) 
	
	var grad_tex = GradientTexture1D.new()
	grad_tex.gradient = gradient
	
	var sb = StyleBoxTexture.new()
	sb.texture = grad_tex
	
	insolation_bar.add_theme_stylebox_override("fill", sb)

func update_lives(count: int):
	lives_label.text = str(count)

func update_insolation(value: float, max_value: float):
	insolation_bar.max_value = max_value
	insolation_bar.value = value

func update_ammo(ammo_type: int):
	# 0 = SEED, 1 = WATER (Baseado no enum AmmoType em weapon_system.gd)
	if ammo_type == 0:
		ammo_icon.texture = seed_tex
		ammo_label.text = "SEMENTE"
	else:
		ammo_icon.texture = water_tex
		ammo_label.text = "ÁGUA"

func update_score(score: int):
	if score_label:
		score_label.text = str(score)
