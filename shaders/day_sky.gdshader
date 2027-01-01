shader_type sky;
render_mode disable_fog;
uniform vec2 view_span = vec2(1.6018, .901);
uniform int district = 0;
uniform float race_time = 0.0;

// The race camera looks down onto an island. Use a horizon fixed in screen
// space so the lake stays level and the sky never projects onto the ground.
float random2(vec2 p) {
	return fract(sin(dot(p, vec2(53.7, 181.41))) * 4917.364);
}
float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(random2(cell),random2(cell+vec2(1,0)),f.x),
		mix(random2(cell+vec2(0,1)),random2(cell+1.),f.x), f.y);
}
float hill(float x) {
	return .038*sin(x*21.) + .025*sin(x*39.+.8) + .032*noise(vec2(x*65.,.5)) + .008*noise(vec2(x*146.,.8));
}
void sky() {
	vec3 forward = normalize(vec3(0.,-33.,-35.35));
	vec3 up = vec3(0.,-forward.z,forward.y);
	float depth_axis = max(.1,dot(EYEDIR,forward));
	vec2 uv = .5 + vec2(EYEDIR.x,-dot(EYEDIR,up))/(depth_axis*view_span);
	float x = uv.x;
	float y = uv.y;
	float t = race_time * .012;
	bool street = district == 0;
	bool green = district == 1;
	vec3 zenith = street ? vec3(.09,.12,.36) : (green ? vec3(.18,.63,.85) : vec3(.34,.55,.90));
	vec3 horizon = street ? vec3(.99,.46,.44) : (green ? vec3(.87,.98,.89) : vec3(1.,.77,.56));
	bool campus = district == 3;
	if (campus) {
		zenith = vec3(.15,.64,.99);
		horizon = vec3(.86,.98,1.);
	}
	vec3 base = mix(zenith, horizon, smoothstep(-.018,.25,y));
	vec2 cloud = vec2(x*8.+t,y*34.);
	float vapor = noise(cloud)*.65+noise(cloud*2.6)*.27+noise(cloud*5.)*.08;
	base = mix(base, green || campus ? vec3(1.) : vec3(1.,.84,.76),smoothstep(.44,.80,vapor)*(street ? .22 : .58));
	if (street) {
		vec2 s = uv*vec2(104.,63.);
		float light = step(.975,random2(floor(s)));
		base += .67*light*(1.-smoothstep(.0,.12,length(fract(s)-.5)))*(1.-smoothstep(.03,.22,y));
	}
	vec2 sun = (uv-vec2(.735,.136))*vec2(view_span.x/view_span.y,1.);
	base += vec3(.59,.33,.16)*exp(-9.*length(sun))*(street ? .57 : 1.);
	base = mix(base,vec3(1.,.95,.78),1.-smoothstep(.040,.042,length(sun)));
	if (green) {
		for(int i=0; i<6; i++) {
			float n=float(i);
			float edge = .11 + n*.076 + hill(x*(.98+n*.08)+n*.6)*1.17;
			vec3 rock = mix(vec3(.55,.79,.78),vec3(.09,.39,.38),n*.2);
			float mist = smoothstep(0.,.155,y-edge+vapor*.035);
			base = mix(base, mix(rock,vec3(.94,1.,.97),.79*mist),smoothstep(edge,edge+.004,y));
		}
	}
	if (campus) {
		float ridge = .187+hill(x*.86)*.75;
		base = mix(base,vec3(.46,.75,.82),smoothstep(ridge,ridge+.003,y));
		float plot = x*35.;
		float height = .254-.086*random2(vec2(floor(plot),.87));
		vec3 tower = mix(vec3(.44,.67,.75),vec3(.67,.84,.87),step(.21,fract(plot)));
		tower += vec3(.1)*step(.78,fract(y*103.));
		base = mix(base,tower,smoothstep(height,height+.003,y));
		float grove = .27+hill(x*1.3)*.54;
		base = mix(base,vec3(.22,.59,.48),smoothstep(grove,grove+.009,y));
		base = mix(base,vec3(.18,.58,.63),smoothstep(.34,.37,y));
	}
	if (!green && !campus) {
		float rip = noise(vec2(x*32.+t*3.,y*275.+t))*0.65+noise(vec2(x*72.-t,y*600.))*.35;
		float h = .365-abs(y-.365)+step(.365,y)*(rip-.5)*.043;
		float a = .204+hill(x+.3);
		float b = .245+hill(x*1.42);
		float c = .297+hill(x*1.26+.64)*.83;
		base = mix(base,vec3(.66,.51,.68),smoothstep(a,a+.002,h));
		base = mix(base,vec3(.40,.39,.61),smoothstep(b,b+.002,h));
		base = mix(base,vec3(.21,.28,.48)+vec3(.045,.045,.07)*smoothstep(.29,.365,h),smoothstep(c,c+.002,h));
		// Reflected rooftops and lights along the far bank.
		float plot = x * (street ? 55. : 44.);
		float house = random2(vec2(floor(plot),.7));
		float roof = .349 - house * (street ? .017 : .043);
		if (street) {
			roof -= .009 * (1. - abs(2.*fract(plot)-1.));
		}
		float town = smoothstep(roof, roof+.002,h);
		vec3 bank = street ? vec3(.15,.14,.31) : vec3(.39,.44,.58);
		base = mix(base,bank*(.74+house*.33),town);
		if (street) {
			vec2 window = fract(vec2(plot*3.,h*150.));
			float bulb = step(.57,window.x)*step(.63,window.y)*step(.25,house);
			base += bulb*vec3(.73,.36,.16)*town;
		}
		if (y > .365) {
			float depth = smoothstep(.365,1.,y);
			vec3 water = street ? mix(vec3(.39,.31,.61),vec3(.065,.10,.26),sqrt(depth)) : mix(vec3(.54,.77,.88),vec3(.102,.38,.58),sqrt(depth));
			base = mix(water, base, .35*(1.-smoothstep(.365,.59,y)));
			base += vec3(.20,.19,.21)*(rip-.38);
			float glint = exp(-abs(x-.735)*21.)*(1.-depth);
			base += glint*vec3(.97,.57,.33)*(.36 + smoothstep(.65,.76,rip)*.66);
			base += vec3(.19,.26,.36)*smoothstep(.74,.84,rip);
		}
	}
	COLOR = base;
}
