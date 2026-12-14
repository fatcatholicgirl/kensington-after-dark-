// KAD t106u: Philly overcast night sky, PS2 style. Orange sodium city glow low on the horizon fading to blue-violet overhead,
// low slow clouds lit from below by the glow, a faint moon that only shows through thin cloud, a few stars in the gaps.
// Everything is posterised + Bayer-dithered (banded, low-res feel). No textures, no radiance use; one fullscreen pass drawn only
// where nothing else covers the sky (early-z), so it costs almost nothing on the Intel HD 630.
shader_type sky;

uniform vec3 moon_dir = vec3(0.496, 0.5, 0.709);
uniform vec2 city_dir = vec2(-0.815, 0.579);        // world XZ direction of Center City (the glow is strongest that way)
uniform vec3 glow_col : source_color = vec3(1.0, 0.58, 0.26);
uniform vec3 horizon_col : source_color = vec3(0.30, 0.2, 0.18);
uniform vec3 mid_col : source_color = vec3(0.12, 0.1, 0.19);
uniform vec3 zenith_col : source_color = vec3(0.05, 0.055, 0.12);
uniform float cover = 0.36;           // cloud threshold: higher = more gaps
uniform float drift = 1.0;
uniform float levels = 22.0;          // colour levels per channel (banding)
uniform float star_amount = 1.0;

float h21(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 3; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return s / 0.875;
}
float bayer4(vec2 fc) {
	ivec2 q = ivec2(mod(fc, 4.0));
	int idx = q.x + q.y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float e = max(d.y, 0.0);

	// ---- sky gradient: sodium glow at the horizon -> violet -> blue-black overhead (stronger toward Center City)
	vec2 hz = normalize(d.xz + vec2(0.0001));
	float cdir = 0.72 + 0.28 * dot(hz, normalize(city_dir));
	float gband = pow(1.0 - smoothstep(0.0, 0.42, e), 2.0);          // glow height profile
	vec3 col = mix(mid_col, zenith_col, smoothstep(0.12, 0.85, e));
	col = mix(col, horizon_col, smoothstep(0.30, 0.0, e) * 0.85);
	col += glow_col * gband * 0.27 * cdir;

	// ---- stars: sparse points, only in the high gaps
	float el = asin(clamp(d.y, -1.0, 1.0));
	float az = atan(d.z, d.x);
	vec2 sc = vec2(az * 46.0, el * 46.0);
	vec2 cell = floor(sc);
	float sr = h21(cell + 7.0);
	vec2 sp = fract(sc) - (0.25 + 0.5 * vec2(h21(cell + 1.3), h21(cell + 4.1)));
	float star = step(0.972, sr) * smoothstep(0.1, 0.0, length(sp)) * smoothstep(0.22, 0.5, e) * (0.35 + 0.65 * h21(cell + 9.0));

	// ---- clouds: a flat low deck seen in perspective, drifting slowly
	float inv = 1.0 / (e + 0.17);
	vec2 uv = d.xz * inv * 2.1 + vec2(TIME * 0.0065, TIME * 0.0025) * drift;
	float dens = fbm(uv + 3.0 * fbm(uv * 0.5));
	float cl = smoothstep(cover, cover + 0.30, dens);
	float mang = acos(clamp(dot(d, normalize(moon_dir)), -1.0, 1.0));
	cl *= 0.35 + 0.65 * smoothstep(0.05, 0.30, mang);                       // a thin spot in the deck around the moon
	float b = bayer4(FRAGCOORD.xy);
	cl = floor(cl * 5.0 + b) / 5.0;                                         // posterised cloud tones
	cl *= smoothstep(0.0, 0.05, e);                                     // melt into the glow at the horizon
	float lowk = 1.0 - smoothstep(0.0, 0.95, e);                         // lower deck catches more city light
	float thin = 1.0 - cl;
	vec3 cdark = vec3(0.10, 0.085, 0.14);
	vec3 clit = vec3(0.52, 0.30, 0.20);
	vec3 ccol = mix(cdark, clit, clamp(lowk * (0.35 + 0.65 * thin) * cdir * 1.1, 0.0, 1.0));
	ccol += glow_col * 0.07 * lowk * (1.0 - dens) * cdir;                 // lit rims where the cloud thins

	// ---- moon: disc + halo, seen only through thin cloud
	float ang = mang;
	float disc = 1.0 - smoothstep(0.026, 0.031, ang);
	float halo = exp(-ang * 11.0) * 0.22;
	float vis = 1.0 - smoothstep(0.15, 0.85, cl);
	vec3 moon = vec3(0.52, 0.58, 0.76) * disc * (0.25 + 0.75 * vis) * (0.25 + 0.75 * vis) + vec3(0.30, 0.34, 0.55) * halo * (0.35 + 0.65 * vis);
	moon += vec3(0.45, 0.47, 0.6) * exp(-ang * 7.0) * 0.12 * cl;               // moonglow inside the cloud deck

	vec3 c = col + vec3(0.8, 0.85, 1.0) * star * star_amount * thin * thin + moon * (1.0 - 0.5 * cl * (1.0 - disc));
	c = mix(c, ccol, cl * 0.88);
	c += moon * disc * vis * 0.6;

	// ---- PS2 banding + ordered dither
	c = floor(c * levels + b) / levels;
	COLOR = max(c, vec3(0.0));
}
