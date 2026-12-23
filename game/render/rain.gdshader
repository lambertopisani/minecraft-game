shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

// Raindrops or snowflakes around the player. The graphics card moves them, so they
// cost the old laptop next to nothing. VERTEX is a place in a box from 0 to 1, UV
// the corner of the drop, and UV2.x a number from 0 to 1: a drop is there if that
// is below `amount`.

uniform sampler2D heights : filter_nearest, repeat_disable;  // see RainMap
uniform vec2 island = vec2(256.0);
uniform vec3 eye;
uniform float amount = 0.0;
uniform float clock = 0.0;
uniform float speed = 17.0;
uniform float sway = 0.0;
uniform vec2 size = vec2(0.03, 0.6);
uniform vec4 colour = vec4(1.0);

const vec3 BOX = vec3(34.0, 20.0, 34.0);

void vertex() {
	vec3 p = VERTEX * BOX;
	p.y -= clock * speed * (0.85 + 0.3 * UV2.y);
	p.x += sin(clock * 0.9 + UV2.y * 40.0) * sway;
	p.z += cos(clock * 0.7 + UV2.x * 40.0) * sway;
	p = eye + mod(p - eye, BOX) - BOX * 0.5;
	float ground = texture(heights, (floor(p.xz) + 0.5) / island).r * 255.0;
	bool there = UV2.x < amount && p.y > ground && distance(p, eye) > 1.5;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = sway > 0.0 ? INV_VIEW_MATRIX[1].xyz : vec3(0.0, 1.0, 0.0);
	VERTEX = there ? p + right * UV.x * size.x + up * UV.y * size.y : eye;
}

void fragment() {
	ALBEDO = colour.rgb;
	ALPHA = colour.a;
}
