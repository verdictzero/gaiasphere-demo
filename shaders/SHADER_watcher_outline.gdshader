// THE WATCHER'S OUTLINE (SCRIPT_watcher.gd): one glowing line round the whole
// mass, not one round each cube (the user: "use combined outline shader on all
// shapes"). Every cube is drawn again a little bigger, inside out and flat
// bright, after the cubes proper, whose depth hides all of it but what stands
// out past the lot of them: which is the outline of the mass.
shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never;

#include "res://shaders/SHADER_watcher_cubes.gdshaderinc"

// The line's width, metres; its colour searching and seen.
uniform float width = 0.055;
uniform float behind = 1.0;
uniform vec3 line_color : source_color = vec3(0.75, 0.95, 1.0);
uniform vec3 seen_color : source_color = vec3(1.0, 0.1, 0.06);

void vertex() {
	// (Out from the cube by the same distance on every side, whatever its
	// size: a box's corners stay closed.)
	vec4 look;
	VERTEX = watcher_cube(VERTEX, INSTANCE_CUSTOM, width, look);
	// ONLY THE OUTERMOST LINE (the user: "the outer most outline only, not each
	// cube"): a cube that stands out of the mass would show its own line
	// against the cubes behind it. So the line is drawn where it is on the
	// screen but `behind` metres further from the eye: anywhere the mass covers
	// it is hidden, and it shows only past the edge of the lot.
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 clip = PROJECTION_MATRIX * seen;
	vec4 far = PROJECTION_MATRIX * vec4(seen.xyz + normalize(seen.xyz) * behind, 1.0);
	clip.z = far.z / far.w * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = mix(line_color, seen_color, fury) * 2.4;
	// (See-through in name only: that puts it AFTER the cubes, which read the
	// screen as it was before anything see-through, so the line is not in what
	// they bend; and their depth, already written, hides all of it but the rim.)
	ALPHA = 1.0;
}
