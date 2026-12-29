// Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
// GoDNA Lite's hair cards, edge pass (next pass of hair_lite.gdshader): blends the strands' soft edges over the solid
// cores. Writes no depth and casts no shadow. See hair_lite.gdshaderinc.
shader_type spatial;
render_mode depth_draw_never, cull_disabled;

#define HAIR_EDGES
#include "res://addons/godna/shaders/hair_lite.gdshaderinc"
