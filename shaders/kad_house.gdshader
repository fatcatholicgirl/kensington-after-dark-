// KAD 1A.2 rowhouse: one unit box per house (x -0.5..0.5, y 0..1, z -1..0, front face at z = 0 = local normal +z).
// t110u textures phase 1: facade atlas 8 x 12 (96 cells, 160 x 320 px, RGBA: alpha = "real brick here" mask), half-res emission,
// and a world-aligned brick relief tile (mortar lines + course shading) that is multiplied in where the mask is set, so close-up brick
// is crisp without the atlas carrying brick lines. The tile's brick size equals the painter's (0.21 m x 0.075 m, running bond, from the cornice).
// INSTANCE_CUSTOM: r = (variant + 0.5) / nvar, g = lit (0/1), b = tint. Front = facade atlas cell, sides = world brick, top = tar roof.
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D emis : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D bdetail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D roof : source_color, filter_nearest_mipmap, repeat_enable;
uniform float emis_k = 1.25;
uniform float nvar = 96.0;
uniform float rows = 12.0;      // t111u: atlas rows (8 x rows cells)
uniform float bd_k = 0.9;
uniform bool city_fronts = false;
varying vec3 cdat;
varying vec3 wpos;
varying vec3 wn;
varying float front;
varying vec2 csize;
void vertex() {
	cdat = INSTANCE_CUSTOM.rgb;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Custom alpha selects the shaded return or a window-only industrial bay.
	front = INSTANCE_CUSTOM.a > 0.5 ? -2.0 : NORMAL.z;
	if (INSTANCE_CUSTOM.a > 0.25 && INSTANCE_CUSTOM.a < 0.45) {
		UV.y = mix(0.113, 0.51, UV.y);
		front = -2.0;
	}
	// Ground-floor signs and glass now project out from the masonry.
	if (INSTANCE_CUSTOM.a > 0.08 && INSTANCE_CUSTOM.a < 0.22) {
		UV.y *= floor(cdat.r*nvar) >= 50.0 ? 0.66 : 0.52;
	}
	float w = length(MODEL_MATRIX[0].xyz);
	float h = length(MODEL_MATRIX[1].xyz);
	// nominal painted cell size in metres (the painter paints 4.8 m wide / 7.6 or 10.4 m tall, warehouses 9.6 x 9.0)
	csize = vec2(w > 7.0 ? 9.6 : 4.8, h < 8.4 ? 7.6 : (h < 9.7 ? 9.0 : 10.4));
}
void fragment() {
	float v = floor(cdat.r * nvar);
	float tint = cdat.b;
	vec3 col;
	vec3 em = vec3(0.0);
	if (front > 0.5) {
		vec2 cell = vec2(mod(v, 8.0), floor(v / 8.0));
		vec2 uv = (cell + clamp(UV, vec2(0.005), vec2(0.995))) / vec2(8.0, rows);
		vec4 a = texture(atlas, uv);
		col = a.rgb;
		if (a.a > 0.02) {
			vec2 bu = vec2(UV.x * csize.x / 0.84, UV.y * csize.y / 0.6);
			if (city_fronts) {
				// Use shared, metre-scale courses even on irregularly wide bays.
				bu = vec2(dot(wpos.xz,vec2(wn.z,-wn.x)) / 0.84,-wpos.y / 0.6);
				vec3 fired = texture(brick,bu*vec2(.125,.125)).rgb;
				col *= mix(vec3(1.0),vec3(.75)+.52*fired,a.a);
			}
			float d = texture(bdetail, bu).r * 2.0;
			col *= mix(1.0, d, a.a * bd_k);
		}
		col *= mix(0.78, 1.04, tint);
		if (city_fronts) {
			// Contact shade beneath projecting caps, at adjoining bays and at grade.
			float jamb = smoothstep(0.0, 0.035, min(UV.x, 1.0 - UV.x));
			float coping = smoothstep(0.012, 0.068, UV.y);
			float base = smoothstep(0.12, 1.15, wpos.y);
			float runoff = texture(bdetail,vec2(wpos.x+wpos.z*.57, wpos.y*.1)*.39).r;
			col *= mix(vec3(.82,.79,.75),vec3(1.05,1.03,.99),runoff);
			col *= (0.72 + 0.28 * jamb) * (0.57 + 0.43 * coping) * (0.54 + 0.38 * base);
		}
		em = texture(emis, uv).rgb * cdat.g * emis_k;
	} else if (front < -0.5) {
		// rear wall: the same row's windows (mirrored, no door light), darker - Philly rear walls have windows too
		vec2 cell = vec2(mod(v, 8.0), floor(v / 8.0));
		vec2 uv = (cell + clamp(front < -1.5 ? UV : vec2(1.0 - UV.x, UV.y), vec2(0.005), vec2(0.995))) / vec2(8.0, rows);
		col = texture(atlas, uv).rgb * mix(0.4, 0.55, tint);
		em = texture(emis, uv).rgb * cdat.g * emis_k * 0.35;
	} else if (abs(wn.y) > 0.5) {
		col = texture(roof, wpos.xz * 0.2).rgb * 0.35;
	} else {
		vec2 uv = vec2(abs(wn.x) > abs(wn.z) ? wpos.z : wpos.x, wpos.y) * 0.22;
		col = texture(brick, uv).rgb * mix(0.45, 0.8, tint);
	}
	ALBEDO = col;
	EMISSION = em;
	ROUGHNESS = 0.92;
}
