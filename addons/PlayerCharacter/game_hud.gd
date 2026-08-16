extends CanvasLayer

@onready var lives_label = %LivesLabel
@onready var insolation_bar = %InsolationBar
@onready var ammo_icon = %AmmoIcon
@onready var ammo_label = %AmmoLabel
@onready var score_label = %ScoreLabel

func _ready():
	# Configure default bar colors
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.4, 0.0) # Orange for insolation
	insolation_bar.add_theme_stylebox_override("fill", sb)

func update_lives(count: int):
	lives_label.text = "Vidas: " + str(count)

func update_insolation(value: float, max_value: float):
	insolation_bar.max_value = max_value
	insolation_bar.value = value

func update_ammo(ammo_type: int):
	# 0 = SEED, 1 = WATER (Baseado no enum AmmoType em weapon_system.gd)
	if ammo_type == 0:
		ammo_icon.color = Color(0.2, 0.8, 0.2) # Green for seed
		ammo_label.text = "SEMENTE"
	else:
		ammo_icon.color = Color(0.2, 0.5, 1.0) # Blue for water
		ammo_label.text = "ÁGUA"

func update_score(score: int):
	if score_label:
		score_label.text = "Pontos: " + str(score)
