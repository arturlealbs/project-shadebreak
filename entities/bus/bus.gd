extends Node3D

## Quantidade de pontos necessários para embarcar no ônibus e vencer.
@export var required_points: int = 100

## Referências aos nós de UI (usando unique names definidos na cena)
@onready var interaction_area: Area3D = $InteractionArea
@onready var prompt_panel = %PromptPanel
@onready var points_missing_label = %PointsMissingLabel
@onready var victory_screen = %VictoryScreen
@onready var victory_score_label = %VictoryScoreLabel
@onready var restart_button = %RestartButton
@onready var victory_audio = %VictoryAudio

var _player: Node = null
var _victory_shown: bool = false


func _ready() -> void:
	interaction_area.body_entered.connect(_on_body_entered)
	interaction_area.body_exited.connect(_on_body_exited)
	restart_button.pressed.connect(_on_restart_pressed)

	# Garante que as UIs comecem escondidas
	prompt_panel.visible = false
	victory_screen.visible = false


func _process(_delta: float) -> void:
	# Atualiza o prompt de pontos enquanto o player está na área
	# e a vitória ainda não foi exibida.
	if _player and not _victory_shown:
		_update_prompt()


# ---------------------------------------------------------------------------
# Callbacks da InteractionArea
# ---------------------------------------------------------------------------

func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player"):
		return
	_player = body
	_update_prompt()


func _on_body_exited(body: Node3D) -> void:
	if body != _player:
		return
	_player = null
	if not _victory_shown:
		prompt_panel.visible = false


# ---------------------------------------------------------------------------
# Lógica principal
# ---------------------------------------------------------------------------

func _update_prompt() -> void:
	var current: int = _get_player_score()
	var missing: int = required_points - current

	if missing <= 0:
		# Jogador tem pontos suficientes → vitória!
		_show_victory(current)
	else:
		# Mostra quantos pontos ainda faltam
		prompt_panel.visible = true
		points_missing_label.text = "Faltam %d pontos para embarcar!" % missing


func _show_victory(score: int) -> void:
	if _victory_shown:
		return
	_victory_shown = true

	prompt_panel.visible = false
	victory_score_label.text = "Pontos obtidos: %d / %d" % [score, required_points]
	victory_screen.visible = true

	# Libera o cursor para o jogador clicar no botão
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Toca o jingle de vitória
	if victory_audio:
		victory_audio.play()


# ---------------------------------------------------------------------------
# Utilitários
# ---------------------------------------------------------------------------

func _get_player_score() -> int:
	if _player and "current_score" in _player:
		return _player.current_score
	return 0


func _on_restart_pressed() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	get_tree().reload_current_scene()
