shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 beam_color : source_color = vec4(1.0, 0.15, 0.12, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.95, 0.85, 1.0);
uniform float core_sharpness : hint_range(0.5, 6.0) = 2.8;
uniform float beam_energy : hint_range(0.5, 10.0) = 3.5;
uniform float core_energy : hint_range(1.0, 20.0) = 7.0;
uniform float scroll_speed : hint_range(0.0, 60.0) = 28.0;
uniform float pulse_speed : hint_range(0.0, 60.0) = 35.0;

void vertex() {
	// Leve vibração / oscilação de alta frequência no raio (hum de energia)
	float jitter = sin(TIME * pulse_speed + VERTEX.y * 12.0) * 0.05;
	VERTEX.xz += NORMAL.xz * jitter;
}

void fragment() {
	// Ângulo de visão em relação à normal cilíndrica (1.0 no centro voltado à câmera, 0.0 nas bordas)
	float ndotv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	
	// Núcleo hiper-brilhante no centro do feixe
	float core_mask = pow(ndotv, core_sharpness);
	
	// Ondas dinâmicas de plasma correndo ao longo do feixe
	float wave1 = sin(UV.y * 50.0 - TIME * scroll_speed);
	float wave2 = cos(UV.y * 110.0 - TIME * (scroll_speed * 1.4));
	float energy_wave = clamp(0.85 + (wave1 * 0.1 + wave2 * 0.05), 0.0, 1.2);
	
	// Transição suave entre a cor externa de plasma e o núcleo incandescente
	vec3 col = mix(beam_color.rgb * beam_energy, core_color.rgb * core_energy, core_mask);
	col *= energy_wave;
	
	// Suavização das bordas para o raio não parecer um cano sólido de polígonos
	float alpha = clamp(pow(ndotv, 1.3) * 1.15, 0.0, 1.0);
	
	ALBEDO = col * alpha;
}
