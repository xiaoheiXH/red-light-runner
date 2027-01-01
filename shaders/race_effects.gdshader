shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 origin;
uniform int power;
uniform float elapsed;
uniform float remaining;
uniform int weather;
uniform float clock_time;
uniform bool blackout;
uniform vec3 spots[4];

float noise(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}

float streak(vec2 p, float t, float strength) {
	p.x += p.y * strength;
	vec2 grid = p * vec2(130.,8.);
	grid.y -= t * 13.;
	float seed = noise(floor(grid));
	vec2 d = abs(fract(grid)-vec2(.13 + .74 * seed,.5));
	return smoothstep(.58,1.,seed) * (1.-smoothstep(.01,.095,d.x)) * (1.-smoothstep(.03,.21,d.y));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 scale = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x,1.);
	vec2 p = uv * scale;
	float edge = smoothstep(.12,.74,length((uv-.5)*vec2(.96,.94)));
	vec3 c = texture(scene,uv).rgb;
	if (weather == 1) {
		c *= vec3(.72,.81,.96) - edge*.16;
		c += vec3(.57,.79,1.) * (.83*streak(p,clock_time,.27) + .57*streak(p*1.47,clock_time*1.26,.23));
	} else if (weather == 2) {
		vec2 sun = uv - vec2(.735,.136);
		c = mix(c, c*vec3(1.08,1.01,.92)+vec3(.38,.24,.08)*exp(-4.*length(sun)),.8);
	} else if (weather == 3) {
		vec2 gust = p;
		gust.x += .08*sin(p.y*7.+clock_time*3.);
		c *= vec3(.74,.9,.9) - edge*.13;
		c += vec3(.66,.91,.97)*.67*streak(gust*vec2(.62,.31),clock_time*.72,.40);
	}
	if (power != 0) {
		vec2 from = (uv-origin)*scale;
		float d = max(.004,length(from));
		float reach = length(max(origin,1.-origin)*scale);
		float radius = (reach+.09)*smoothstep(0.,.85,elapsed);
		float band = exp(-145.*abs(d-radius));
		float amount = (1.-smoothstep(radius-.032,radius+.032,d))*smoothstep(0.,.26,remaining);
		if (power == 1) {
			float y = dot(c,vec3(.299,.587,.114));
			c = mix(c,vec3(y*1.09-.035),amount) + vec3(.89,.97,1.)*band;
		} else {
			float a = atan(from.y,from.x);
			float rot = a + elapsed*.34 + 1.9*d;
			float ray = pow(max(0.,sin(rot*8. + sin(rot*13.))),6.);
			vec2 stars = vec2(a*25.,log(d)*32. - elapsed*12.);
			float sparkle = step(.924,noise(floor(stars))) *
				(1.-smoothstep(.012,.18,length((fract(stars)-.5)*vec2(1.9,.58))));
			float wave = pow(.5+.5*cos(37.*d-elapsed*4.+sin(rot*4.)),10.);
			vec3 space = mix(c*vec3(.52,.58,.86),vec3(.038,.025,.2),edge*.78)
				+ vec3(.22,.09,.7)*(ray*.32 + wave*.32 + edge*.26)
				+ vec3(.59,.93,1.)*sparkle*.92;
			c = mix(c,space,amount)+vec3(.44,.94,1.)*band;
		}
	}
	if (blackout) {
		float lit = 0.;
		for (int i=0; i<4; i++) {
			vec3 spot = spots[i];
			float radial = length((uv - spot.xy)*scale)/max(.001,spot.z);
			lit = max(lit,1.-smoothstep(.55,1.,radial));
		}
		c = mix(vec3(.006,.009,.034)+c*.018,c,lit);
	}
	COLOR = vec4(c,1.);
}
