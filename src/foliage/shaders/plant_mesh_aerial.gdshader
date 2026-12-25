shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, diffuse_lambert_wrap, specular_disabled;
// Blue Ridge: the same plant inside the mountain haze.
#define AERIAL
#include "res://src/worlds/blue_ridge/kit/mountain.gdshaderinc"
#include "plant_mesh.gdshaderinc"
