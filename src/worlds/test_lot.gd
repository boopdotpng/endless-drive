extends DriveWorld
## Flat lot for tuning the car.
func _ready() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)
	add_child(body)
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4000, 4000)
	var sh := Shader.new()
	sh.code = """shader_type spatial;
varying vec3 wp;
global uniform float wetness;
void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment(){
	vec2 g = abs(fract(wp.xz/10.0 - 0.5) - 0.5) / fwidth(wp.xz/10.0);
	float l = 1.0 - min(min(g.x, g.y), 1.0);
	ALBEDO = vec3(0.045) + l * vec3(0.0, 0.25, 0.3);
	EMISSION = l * vec3(0.0, 0.25, 0.35);
	ROUGHNESS = mix(0.85, 0.12, wetness);
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	plane.material = mat
	mi.mesh = plane
	add_child(mi)
	for i in 24:
		var p := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1, 8, 1)
		var m := StandardMaterial3D.new()
		m.emission_enabled = true
		m.emission = Color.from_hsv(0.5 + 0.4 * float(i % 5) / 5.0, 0.9, 1.0)
		m.emission_energy_multiplier = 4.0
		box.material = m
		p.mesh = box
		p.position = Vector3(cos(i * TAU / 24.0) * 90.0, 4, sin(i * TAU / 24.0) * 90.0)
		add_child(p)
