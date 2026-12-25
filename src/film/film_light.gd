extends CompositorEffect
## Small blurred pictures of the HDR frame for mist, glow and halation, made before upscaling at internal resolution.
## Much cheaper than a mip chain of the output, and halation sees how bright a lamp really is.
## near, far: rgb = light as it will roughly look on screen (linear), a = overexposure of the brightest channel, for glow and halation.
## glow, haze: the bright sources only, in their colour, at two widths.

const SRC := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0) uniform sampler2D src;
layout(rgba16f, set = 0, binding = 1) writeonly uniform image2D dst;
layout(push_constant, std430) uniform P { vec2 size; float exposure; float mode; } p;
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, ivec2(p.size)))) return;
	vec4 sum = vec4(0.0);
	float total = 0.0;
	for (int y = -2; y < 2; y++) for (int x = -2; x < 2; x++) {
		vec2 o = (vec2(x, y) + 0.5) * (p.mode < 0.5 ? 0.25 : 0.62);
		vec4 c = textureLod(src, (vec2(at) + 0.5 + o) / p.size, 0.0);
		if (p.mode < 0.5) {
			c.rgb = clamp(c.rgb * p.exposure, vec3(0.0), vec3(9.0));
			float e = max(c.r, max(c.g, c.b));
			c.a = e * e / (e + 1.2);
			c.rgb = 1.0 - exp(-c.rgb);
		} else if (p.mode > 1.5) {
			c.rgb *= c.rgb * c.a;
		}
		float w = p.mode < 0.5 ? 1.0 : exp(-dot(o, o));
		sum += c * w;
		total += w;
	}
	imageStore(dst, at, sum / total);
}"""
const NEAR_H := 180
const FAR_H := 45
const HAZE_H := 12

var near := Texture2DRD.new()
var far := Texture2DRD.new()
var glow := Texture2DRD.new()
var haze := Texture2DRD.new()
var exposure := 1.0
var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _sampler: RID
var _tex: Array[RID] = []
var _width := 0

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	RenderingServer.call_on_render_thread(_setup)

func _setup() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return
	var s := RDShaderSource.new()
	s.source_compute = SRC
	var spirv := _rd.shader_compile_spirv_from_source(s)
	if spirv.compile_error_compute != "":
		push_error(spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)
	var st := RDSamplerState.new()
	st.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	st.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_sampler = _rd.sampler_create(st)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		near.texture_rd_rid = RID()
		far.texture_rd_rid = RID()
		glow.texture_rd_rid = RID()
		haze.texture_rd_rid = RID()
		for r: RID in _tex + ([_sampler, _shader] as Array[RID]):   ## The pipeline goes with its shader.
			if r.is_valid():
				_rd.free_rid(r)

func _make(size: Vector2i) -> RID:
	var f := RDTextureFormat.new()
	f.width = size.x
	f.height = size.y
	f.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	return _rd.texture_create(f, RDTextureView.new())

func _render_callback(_type: int, data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if buffers == null or not _pipeline.is_valid():
		return
	var full := buffers.get_internal_size()
	if full.y == 0:
		return
	var w := roundi(float(full.x) / full.y * FAR_H) * 4
	if w != _width:
		_width = w
		var old := _tex
		_tex = [_make(Vector2i(w, NEAR_H)), _make(Vector2i(w / 4, FAR_H)), _make(Vector2i(w / 4, FAR_H)), _make(Vector2i(w / 16, HAZE_H))]
		near.texture_rd_rid = _tex[0]
		far.texture_rd_rid = _tex[1]
		glow.texture_rd_rid = _tex[2]
		haze.texture_rd_rid = _tex[3]
		for r in old:
			_rd.free_rid(r)
	_blur(buffers.get_color_layer(0), _tex[0], Vector2i(w, NEAR_H), 0.0)
	_blur(_tex[0], _tex[1], Vector2i(w / 4, FAR_H), 1.0)
	_blur(_tex[0], _tex[2], Vector2i(w / 4, FAR_H), 2.0)
	_blur(_tex[2], _tex[3], Vector2i(w / 16, HAZE_H), 1.0)

func _blur(src: RID, dst: RID, size: Vector2i, mode: float) -> void:
	var a := RDUniform.new()
	a.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	a.binding = 0
	a.add_id(_sampler)
	a.add_id(src)
	var b := RDUniform.new()
	b.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	b.binding = 1
	b.add_id(dst)
	var push := PackedFloat32Array([size.x, size.y, exposure, mode]).to_byte_array()
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, UniformSetCacheRD.get_cache(_shader, 0, [a, b]), 0)
	_rd.compute_list_set_push_constant(list, push, push.size())
	_rd.compute_list_dispatch(list, (size.x + 7) / 8, (size.y + 7) / 8, 1)
	_rd.compute_list_end()
