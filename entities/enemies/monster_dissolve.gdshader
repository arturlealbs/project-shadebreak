shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// Texturas e propriedades da malha original
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap;
uniform bool use_normal_texture = false;
uniform float roughness : hint_range(0.0, 1.0) = 0.8;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;

// Configuração da Dissolução
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform vec2 noise_scale = vec2(3.0, 3.0);
uniform float dissolve_amount : hint_range(0.0, 1.05) = 0.0;

// Borda Brilhante / Incandescente
uniform vec4 edge_color : source_color = vec4(1.0, 0.45, 0.05, 1.0);
uniform float edge_width : hint_range(0.001, 0.3) = 0.05;
uniform float edge_emission_intensity : hint_range(0.0, 20.0) = 6.0;

void fragment() {
	// Amostra do ruído
	float noise_val = texture(noise_texture, UV * noise_scale).r;

	// Normaliza o limiar de dissolução para cobrir a largura da borda
	float threshold = dissolve_amount * (1.0 + edge_width);

	// Se o ruído estiver além do limiar menos a borda, descarte o fragmento
	if (noise_val < threshold - edge_width) {
		discard;
	}

	// Cor original da textura multiplicada pela cor base
	vec4 base_tex = texture(albedo_texture, UV) * albedo_color;
	ALBEDO = base_tex.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;

	if (use_normal_texture) {
		NORMAL_MAP = texture(normal_texture, UV).rgb;
	}

	// Intensidade da borda brilhante
	float edge_factor = clamp((threshold - noise_val) / max(edge_width, 0.0001), 0.0, 1.0);

	if (edge_factor > 0.0) {
		// Mistura o albedo com a cor da borda no limiar
		ALBEDO = mix(ALBEDO, edge_color.rgb, edge_factor * 0.85);
		// Emissão HDR para acionar o Glow/Bloom da câmera
		EMISSION = edge_color.rgb * (edge_emission_intensity * edge_factor);
	}
}
