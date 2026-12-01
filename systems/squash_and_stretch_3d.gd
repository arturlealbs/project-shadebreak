class_name SquashAndStretch3D
extends Node

## Componente modular de Squash and Stretch para qualquer objeto 3D no Godot 4.
## Pode ser adicionado como nó filho a qualquer cena e configurado via Inspetor ou código.

enum Axis { Y_VERTICAL, X_HORIZONTAL, Z_HORIZONTAL }

@export_group("Target")
## Lista de nós visuais (MeshInstance3D, Node3D Pivot, etc.) que receberão o efeito.
## Se deixado vazio, usará automaticamente o nó pai.
@export var target_nodes : Array[Node3D] = []

@export_group("Animation Settings")
## Intensidade padrão de compressão/alongamento (0.0 a 1.0)
@export_range(0.0, 1.0, 0.01) var default_intensity : float = 0.15
## Duração total do ciclo (squash -> stretch -> retorno) em segundos.
## Valores baixos (ex: 0.10s a 0.14s) dão sensação de agilidade e resposta imediata.
@export_range(0.04, 1.0, 0.01) var default_duration : float = 0.12
## Intervalo mínimo entre disparos automáticos em segundos.
@export_range(0.0, 0.5, 0.01) var cooldown : float = 0.06
## Se true, novos impactos podem interromper a animação em andamento para responder imediatamente.
@export var can_interrupt : bool = true
## Eixo principal de compressão
@export var squash_axis : Axis = Axis.Y_VERTICAL

var _base_scales : Dictionary = {}
var _last_trigger_time : float = -999.0
var _current_tween : Tween = null
var _current_factor : Vector3 = Vector3.ONE

func _ready():
	if target_nodes.is_empty():
		var parent = get_parent()
		if parent is Node3D:
			target_nodes.append(parent)
			
	refresh_base_scales()

## Registra as escalas originais de cada nó alvo
func refresh_base_scales():
	_base_scales.clear()
	for node in target_nodes:
		if is_instance_valid(node):
			_base_scales[node] = node.scale

## Adiciona ou altera nós alvos em tempo de execução
func set_targets(nodes: Array[Node3D]):
	target_nodes = nodes
	refresh_base_scales()

## Dispara o efeito de Squash and Stretch.
## Retorna o Tween gerado ou null se bloqueado pelo cooldown.
func play(intensity: float = -1.0, duration: float = -1.0, force: bool = false, custom_cooldown: float = -1.0) -> Tween:
	var now = Time.get_ticks_msec() / 1000.0
	var effective_cooldown = custom_cooldown if custom_cooldown >= 0.0 else cooldown
	
	# Controle de frequência
	if not force:
		if (now - _last_trigger_time) < effective_cooldown:
			return null
	_last_trigger_time = now

	var int_val = intensity if intensity >= 0.0 else default_intensity
	var dur_val = duration if duration >= 0.0 else default_duration

	# Ponto de partida: se puder interromper, parte da deformação atual sem solavancos
	var start_factor = Vector3.ONE
	if _current_tween and _current_tween.is_valid():
		if can_interrupt or force:
			_current_tween.kill()
			start_factor = _current_factor
		else:
			return _current_tween

	# Calcula fatores mantendo volume visual
	var squash_factor : Vector3
	var stretch_factor : Vector3

	match squash_axis:
		Axis.Y_VERTICAL:
			squash_factor = Vector3(1.0 + int_val * 0.75, 1.0 - int_val, 1.0 + int_val * 0.75)
			stretch_factor = Vector3(1.0 - int_val * 0.4, 1.0 + int_val * 0.6, 1.0 - int_val * 0.4)
		Axis.X_HORIZONTAL:
			squash_factor = Vector3(1.0 - int_val, 1.0 + int_val * 0.75, 1.0 + int_val * 0.75)
			stretch_factor = Vector3(1.0 + int_val * 0.6, 1.0 - int_val * 0.4, 1.0 - int_val * 0.4)
		Axis.Z_HORIZONTAL:
			squash_factor = Vector3(1.0 + int_val * 0.75, 1.0 + int_val * 0.75, 1.0 - int_val)
			stretch_factor = Vector3(1.0 - int_val * 0.4, 1.0 - int_val * 0.4, 1.0 + int_val * 0.6)

	_current_tween = create_tween()
	
	# 1. Squash rápido
	var t1 = max(0.02, dur_val * 0.28)
	_current_tween.tween_method(_apply_factor, start_factor, squash_factor, t1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	
	# 2. Stretch elástico para cima
	var t2 = max(0.02, dur_val * 0.36)
	_current_tween.tween_method(_apply_factor, squash_factor, stretch_factor, t2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	
	# 3. Retorno elástico à escala base
	var t3 = max(0.02, dur_val * 0.36)
	_current_tween.tween_method(_apply_factor, stretch_factor, Vector3.ONE, t3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_current_tween.finished.connect(func():
		_current_factor = Vector3.ONE
	)

	return _current_tween

func _apply_factor(factor: Vector3):
	_current_factor = factor
	for node in target_nodes:
		if is_instance_valid(node):
			var base = _base_scales.get(node, node.scale)
			node.scale = base * factor

## Restaura imediatamente as escalas normais de todos os nós
func reset_scale():
	_current_factor = Vector3.ONE
	for node in target_nodes:
		if is_instance_valid(node):
			if _base_scales.has(node):
				node.scale = _base_scales[node]
