shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

varying vec2 world;
uniform vec4 lamp : source_color;
uniform int district = 0;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xz;
}

void fragment() {
	float lane = floor((world.x+6.4)/3.2);
	vec3 tint = lane < 1. ? vec3(.14,1.,.61) : (lane < 2. ? vec3(1.,.77,.16) : (lane < 3. ? vec3(.19,.73,1.) : vec3(1.,.34,.22)));
	float x = abs(mod(world.x+6.4,3.2)-1.6);
	float z = mod(world.y+1.,5.);
	float groove = smoothstep(1.52,1.56,x);
	float dash = 1. - smoothstep(.038,.06,abs(x-1.46));
	float arrow = abs(z-x*.54-2.);
	float arrows = (1.-smoothstep(.10,.135,min(arrow,abs(arrow-.46)))) * (1.-smoothstep(.57,.60,x));
	float dash_light = smoothstep(3.95,4.,z);
	float tick = (1.-smoothstep(.035,.055,abs(z-1.))) * smoothstep(.83,.87,x) * (1.-smoothstep(1.21,1.26,x));
	vec3 paving = district == 1 ? vec3(.07,.22,.19) : (district == 2 ? vec3(.29,.15,.17) : vec3(.14,.13,.26));
	ALBEDO = mix(paving,tint,.066) * (1.-.6*groove);
	EMISSION = vec3(.042,.056,.127) + tint*(.07+(.34+.46*dash_light)*dash+.17*tick)
		+ lamp.rgb * (.26*arrows + .032*(1.-smoothstep(0.,1.,arrow)));
	ROUGHNESS = .7;
	if (district == 3) {
		// Rubber athletics track with painted lane lines and colour-coded ticks.
		float edge = smoothstep(1.53,1.57,x);
		float grain = fract(sin(dot(floor(world*23.),vec2(12.9898,78.233)))*43758.545);
		vec3 rubber = mix(vec3(.55,.16,.12),vec3(.68,.21,.14),mod(lane,2.)*.48+grain*.25);
		ALBEDO = mix(rubber,vec3(.98,.91,.78),edge);
		EMISSION = vec3(.065,.024,.018) + tint*(.055+.32*tick+.38*dash*dash_light)
			+ lamp.rgb*.37*arrows + vec3(.22)*edge;
	}
}
