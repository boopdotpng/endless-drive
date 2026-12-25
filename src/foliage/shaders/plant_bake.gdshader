shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, unshaded, fog_disabled;
// Used by tests/foliage_bake.gd to paint the far cards from the near meshes.
#define BAKE
#include "plant_mesh.gdshaderinc"
