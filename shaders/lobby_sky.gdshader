shader_type sky;
render_mode disable_fog;
uniform int district = 0;

// A layered paper-cut horizon for the low lobby camera.
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float mist(vec2 p) {
	vec2 q = floor(p);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(q),hash(q+vec2(1,0)),f.x),
		mix(hash(q+vec2(0,1)),hash(q+1.),f.x),f.y);
}

float ridge(float x) {
	return sin(x) * .4 + sin(2.7*x) * .15 + sin(x * .7) * .35 + sin(5.0*x) * .1;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec2 p = vec2(atan(dir.x, -dir.z), dir.y);
	vec3 dusk = mix(vec3(1.0, .54, .46), vec3(.45, .30, .69), smoothstep(-.095, .05, p.y));
	vec3 color = mix(dusk, vec3(.055, .10, .35), smoothstep(.005, .21, p.y));

	vec2 moon = p - vec2(.408, .055);
	moon = vec2(moon.x * 1.10, moon.y + .135*moon.x);
	float r = length(moon);
	color += vec3(.71,.38,.19) * exp(-14.0*r);
	color += vec3(.07,.046,.04) * (1. - smoothstep(.063,.064,r));
	color = mix(color, mix(vec3(1., .81, .56), vec3(1., .97, .79), smoothstep(-.05,.032,moon.y)), 1.-smoothstep(.050, .051, r));

	vec2 cloud = p*vec2(6.,42.) + vec2(.009*TIME,1.);
	float veil = mist(cloud) * .71 + mist(cloud*2.3) * .29;
	color = mix(color, vec3(.99,.68,.71),.38*smoothstep(.46,.88,veil)*(1.-smoothstep(-.02,.12,p.y)));
	vec2 cell = p*33.;
	vec2 id = floor(cell);
	float seed = hash(id);
	vec2 uv = fract(cell)-.18-.64*vec2(hash(id+4.),hash(id-6.));
	float star = 1. - smoothstep(.0,.055, length(uv));
	if (seed>.89) {
		star += (1.-smoothstep(.0,.24, length(uv))) * (1.-smoothstep(.0,.025,min(abs(uv.x),abs(uv.y))));
	}
	color += smoothstep(.051,.053,r) * star * (.6+.4*sin(2.*TIME+seed*45.)) * smoothstep(-.03, .09, p.y);

	float far_hill = -.042 + ridge(p.x*13.+.4) * .059;
	float near_hill = -.073 + ridge(p.x*24.-1.) * .045;
	color = mix(color, vec3(.49, .32, .60), 1.-smoothstep(far_hill-.001,far_hill+.001,p.y));
	color = mix(color, mix(vec3(.24,.21,.47), vec3(.37,.31,.54),smoothstep(.03,.22,-p.y)), 1.-smoothstep(near_hill-.001,near_hill+.001,p.y));
	float water = mist(p*vec2(47.,620.)+vec2(.06*TIME,.18*TIME));
	vec3 lake = mix(vec3(.39,.36,.63), vec3(.09,.11,.28),smoothstep(.15,.48,-p.y));
	lake += vec3(.16,.14,.18)*(water-.5);
	lake += vec3(.56,.39,.24)*exp(-abs(p.x-.408)*24.)*smoothstep(.55,.9,water);
	COLOR = mix(color,lake,smoothstep(.151,.154,-p.y));
	if (district != 0) {
		bool green = district == 1 || district == 3;
		vec3 upper = green ? vec3(.16,.59,.87) : vec3(.3,.39,.83);
		vec3 lower = green ? vec3(.92,.98,.93) : vec3(1.,.66,.47);
		vec3 sky = mix(lower,upper,smoothstep(-.09,.22,p.y));
		sky = mix(sky,vec3(1.,.95,.89),.59*smoothstep(.46,.87,veil));
		sky += vec3(.44,.22,.09)*exp(-10.*r);
		sky = mix(sky,vec3(1.,.98,.79),1.-smoothstep(.042,.043,r));
		vec3 distant = green ? vec3(.52,.77,.76) : vec3(.63,.51,.69);
		vec3 slope = green ? vec3(.21,.55,.54) : vec3(.34,.4,.62);
		float lift = district == 1 ? .085 : 0.;
		sky = mix(sky,distant,1.-smoothstep(far_hill+lift,far_hill+lift+.003,p.y));
		sky = mix(sky,slope,1.-smoothstep(near_hill+lift*.73,near_hill+lift*.73+.002,p.y));
		COLOR = mix(sky,green ? vec3(.65,.87,.8) : lake, smoothstep(.15,.18,-p.y));
	}
}
