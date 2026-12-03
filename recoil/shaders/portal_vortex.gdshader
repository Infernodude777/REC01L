shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 core_color : source_color = vec4(1.0, 0.96, 1.0, 1.0);
uniform vec4 mid_color : source_color = vec4(1.0, 0.34, 0.92, 1.0);
uniform vec4 edge_color : source_color = vec4(0.36, 0.86, 1.0, 1.0);
uniform float radius = 0.67;
uniform float arms = 3.0;
uniform float twist = 6.0;
uniform float spin_speed = 1.4;
uniform float brightness : hint_range(0.0, 3.0) = 1.0;
uniform float rim_glow : hint_range(0.0, 4.0) = 1.4;

varying vec3 local_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec2 p = local_pos.xy / radius;
	float r = clamp(length(p), 0.001, 1.6);
	float a = atan(p.y, p.x);

	float swirl = a * arms + log(r) * twist - TIME * spin_speed * 3.0;
	float filaments = smoothstep(0.02, 0.95, sin(swirl) * 0.5 + 0.5);
	float fine = sin(swirl * 3.0 + TIME * 2.0) * 0.5 + 0.5;
	float grain = vnoise(p * 3.5 + vec2(TIME * 0.4, -TIME * 0.3));

	float body = 1.0 - smoothstep(0.2, 1.0, r);
	float rim = smoothstep(0.7, 0.95, r) * (1.0 - smoothstep(0.95, 1.02, r));
	float core = 1.0 - smoothstep(0.0, 0.45, r);

	vec3 color = mix(edge_color.rgb, mid_color.rgb, body);
	color = mix(color, core_color.rgb, clamp(core * 0.9, 0.0, 1.0));

	float energy = (filaments * 0.8 + fine * 0.22 + grain * 0.18) * body;
	energy += rim * rim_glow + core * 1.5;

	ALBEDO = color;
	ALPHA = clamp(energy * brightness, 0.0, 1.0) * 0.9;
}
