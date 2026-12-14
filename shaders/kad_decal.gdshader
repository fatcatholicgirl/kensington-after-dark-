// KAD 1A.3 grime decals: one MultiMesh per chunk for all decal kinds; the atlas cell rides in an unused instance scale axis
// (ground decals: scale y = cell + 1, the quad is flat; wall tags: scale z = cell + 1, the quad is at z = 0). Alpha-cut, matte.
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;
uniform vec2 grid = vec2(4.0, 2.0);
uniform int axis = 1;
uniform float k = 0.85;
varying float cell;
void vertex() {
	float sc = axis == 1 ? length(MODEL_MATRIX[1].xyz) : length(MODEL_MATRIX[2].xyz);
	cell = floor(sc + 0.5) - 1.0;
}
void fragment() {
	vec2 c = vec2(mod(cell, grid.x), floor(cell / grid.x));
	vec4 t = texture(atlas, (c + clamp(UV, vec2(0.01), vec2(0.99))) / grid);
	if (t.a < 0.45) discard;
	ALBEDO = t.rgb * k;
	ROUGHNESS = 0.95;
}
