shader_type sky;
render_mode disable_fog;
uniform vec2 view_span = vec2(1.6018, .901);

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
	float t = TIME * .012;
	vec3 base = mix(vec3(.22,.30,.66),vec3(.98,.64,.62),smoothstep(-.05,.23,y));
	vec2 cloud = vec2(x*8.+t,y*34.);
	float vapor = noise(cloud)*.65+noise(cloud*2.6)*.27+noise(cloud*5.)*.08;
	base = mix(base, vec3(1.,.84,.76),smoothstep(.44,.80,vapor)*.58);
	vec2 sun = (uv-vec2(.735,.136))*vec2(view_span.x/view_span.y,1.);
	base += vec3(.59,.33,.16)*exp(-9.*length(sun));
	base = mix(base,vec3(1.,.95,.78),1.-smoothstep(.040,.042,length(sun)));
	float rip = noise(vec2(x*32.+t*3.,y*275.+t))*0.65+noise(vec2(x*72.-t,y*600.))*.35;
	float h = .365-abs(y-.365)+step(.365,y)*(rip-.5)*.043;
	float a = .204+hill(x+.3);
	float b = .245+hill(x*1.42);
	float c = .297+hill(x*1.26+.64)*.83;
	base = mix(base,vec3(.66,.51,.68),smoothstep(a,a+.002,h));
	base = mix(base,vec3(.40,.39,.61),smoothstep(b,b+.002,h));
	base = mix(base,vec3(.21,.28,.48)+vec3(.045,.045,.07)*smoothstep(.29,.365,h),smoothstep(c,c+.002,h));
	if (y > .365) {
		float depth = smoothstep(.365,1.,y);
		vec3 water = mix(vec3(.43,.53,.76),vec3(.084,.16,.35),sqrt(depth));
		base = mix(water, base, .35*(1.-smoothstep(.365,.59,y)));
		base += vec3(.20,.19,.21)*(rip-.38);
		float glint = exp(-abs(x-.735)*21.)*(1.-depth);
		base += glint*vec3(.97,.57,.33)*(.36 + smoothstep(.65,.76,rip)*.66);
		base += vec3(.19,.26,.36)*smoothstep(.74,.84,rip);
	}
	COLOR = base;
}
