// Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
// GoDNA Lite's hair cards: a light version of hair_cards.gdshaderinc, and the one shader Lite ships. Shared by two
// passes like the full one: hair_lite.gdshader draws the solid strand cores with alpha scissor so they write depth,
// and its next pass, hair_lite_edges.gdshader, blends the soft edges on top (every pixel lands in exactly one pass).
//
// Kept from the full shader: coverage and the per-strand value from the card atlas (R and B), the melanin colour
// varied per strand and per card, the baked self-shadowing and the darkening near the skin (CUSTOM0, set by the
// importer), the opacity boost for distant strands, facial hair lit as a plain surface with faded roots, and other
// characters' hair from a colour texture with a root-to-tip colour, and UE's hair BSDF along the strand direction in the
// mesh tangents, cut down to the white highlight (R), the coloured one (TRT) and the body colour (multiple
// scattering), with ambient light through the same BSDF. Left out: light through the hair from behind (TT), the
// tangent atlas, dyes and grey strands.
//
// Uniform names match the full shader's, so the importer fills both from the same values.

uniform sampler2D attribute_texture : hint_default_white, filter_linear_mipmap_anisotropic;
uniform bool use_atlas = true;
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D coverage_texture : hint_default_white, filter_linear_mipmap_anisotropic;
uniform int coverage_channel = 3;
uniform bool use_albedo = false; // colour and coverage from albedo_texture and coverage_texture (other characters)
uniform bool use_strand_colors = false; // hair_color at the roots, tip_color at the tips, along root_texture
uniform sampler2D root_texture : hint_default_black, filter_linear_mipmap_anisotropic;
uniform float albedo_strength : hint_range(0.0, 1.0) = 1.0;
uniform vec4 tip_color : source_color = vec4(1.0);
uniform bool invert_root = false;
uniform bool strand_tangents = false; // the mesh tangents run along the strands (set by the importer)
uniform vec4 hair_color : source_color = vec4(0.014, 0.004, 0.0003, 1.0); // UE hair colour, from melanin
uniform float melanin_variation_fine : hint_range(0.0, 1.0) = 0.5; // per strand
uniform float melanin_variation_rough : hint_range(0.0, 1.0) = 0.15; // per card
uniform float roughness : hint_range(0.0, 1.0) = 0.35; // UE hair roughness: the width of the highlights
uniform float roughness_variation : hint_range(0.0, 1.0) = 0.25; // per strand
uniform float specular : hint_range(0.0, 1.0) = 0.3; // UE Specular: the white highlight; varies per strand
uniform float scatter : hint_range(0.0, 1.0) = 0.85; // multiple scattering, the hair's body colour
uniform float volume_shadow : hint_range(0.0, 1.0) = 0.8; // how much light the far side of the hair volume loses
uniform float self_shadow : hint_range(0.0, 1.0) = 0.5; // how much of the baked occlusion is applied
uniform bool facial_hair = false; // lit as a plain surface, with no highlights
uniform float root_fade : hint_range(0.0, 1.0) = 1.0; // facial hair: opacity at the roots
uniform float opacity : hint_range(0.0, 4.0) = 2.0;
uniform float opacity_power : hint_range(0.1, 2.0) = 1.2;
uniform float solid_threshold : hint_range(0.0, 1.0) = 0.55; // alpha from which a pixel is drawn solid
uniform float boost_near_mip = 0.5; // at this atlas mip and closer, coverage is used as is
uniform float boost_far_mip = 3.0; // from this mip on, the full opacity / opacity_power curve
uniform float depth_darkening : hint_range(0.0, 1.0) = 0.3; // how much darker the cards at the skin are
uniform float depth_range : hint_range(0.001, 0.1) = 0.06; // metres from the skin over which the darkening fades out
uniform float volume_normals : hint_range(0.0, 1.0) = 1.0; // 1: shaded as one smooth volume, 0: card by card

varying float card_depth;
varying float card_occlusion;
varying float card_seed;
varying vec3 strand_dir; // view space, along the strand
varying vec3 volume_normal; // view space, towards the outside of the hair
varying vec3 base_color;
varying float strand_specular;
varying float strand_roughness;
varying float shade;

void vertex() {
	card_depth = CUSTOM0.r;
	card_occlusion = CUSTOM0.g;
	card_seed = CUSTOM0.b;
}

float lite_g(float b, float theta) {
	return exp(-0.5 * theta * theta / (b * b)) / (sqrt(2.0 * PI) * b);
}

float lite_f(float cos_theta) {
	const float F0 = 0.04652; // ((1 - n) / (1 + n))^2, n = 1.55
	return F0 + (1.0 - F0) * pow(1.0 - cos_theta, 5.0);
}

// hair_cards.gdshaderinc's hair_shading (UE's HairShading) without TT: R, TRT and the multiple scattering. t is the
// strand direction; area widens the lobes (ambient light).
vec3 lite_hair_shading(vec3 base, float spec, float rough, vec3 l, vec3 v, vec3 t, float area) {
	base = max(base, vec3(1e-5));
	float r2 = pow(clamp(rough, 1.0 / 255.0, 1.0), 2.0);
	float vol = dot(v, l);
	float sin_l = clamp(dot(t, l), -1.0, 1.0);
	float sin_v = clamp(dot(t, v), -1.0, 1.0);
	float cos_d = cos(0.5 * abs(asin(sin_v) - asin(sin_l)));
	vec3 lp = l - sin_l * t;
	vec3 vp = v - sin_v * t;
	float cos_phi = dot(lp, vp) * inversesqrt(dot(lp, lp) * dot(vp, vp) + 1e-4);
	float cos_half_phi = sqrt(clamp(0.5 + 0.5 * cos_phi, 0.0, 1.0));
	const float SHIFT = 0.035;
	vec3 s = vec3(0.0);
	// R: reflection off the surface, white, shifted towards the root.
	float sa = sin(-2.0 * SHIFT);
	float ca = cos(-2.0 * SHIFT);
	float shift = 2.0 * sa * (ca * cos_half_phi * sqrt(1.0 - sin_v * sin_v) + sa * sin_v);
	float mp = lite_g(max((area + r2) * sqrt(2.0) * cos_half_phi, 1e-3), sin_l + sin_v - shift);
	s += vec3(mp * 0.25 * cos_half_phi * lite_f(sqrt(clamp(0.5 + 0.5 * vol, 0.0, 1.0))) * spec * 2.0);
	// TRT: off the back of the strand, in the hair's colour, shifted towards the tip.
	mp = lite_g(area + r2 * 2.0, sin_l + sin_v - 4.0 * SHIFT);
	float f = lite_f(cos_d * 0.5);
	s += mp * exp(17.0 * cos_phi - 16.78) * (1.0 - f) * (1.0 - f) * f * pow(base, vec3(0.8 / cos_d));
	// Multiple scattering through the hair volume: the body colour.
	float kajiya = 1.0 - abs(sin_l);
	vec3 fake_normal = normalize(v - t * sin_v);
	float nol = clamp((dot(fake_normal, l) + 1.0) / 4.0, 0.0, 1.0);
	s += base * (1.0 / PI) * mix(nol, kajiya, 0.33) * scatter;
	return s;
}

float lite_channel(vec4 c, int channel) {
	return channel == 0 ? c.r : channel == 1 ? c.g : channel == 2 ? c.b : c.a;
}

void fragment() {
	// Godot flips NORMAL on back faces of double-sided materials; the volume normal shouldn't depend on the side.
	vec3 volume = FRONT_FACING ? NORMAL : -NORMAL;
	vec3 dp1 = dFdx(VERTEX);
	vec3 dp2 = dFdy(VERTEX);
	vec3 face = cross(dp1, dp2);
	vec3 card = normalize(face);
	card = dot(card, volume) < 0.0 ? -card : card;
	NORMAL = normalize(mix(card, volume, volume_normals));
	volume_normal = volume;
	if (strand_tangents) {
		strand_dir = normalize(TANGENT + vec3(0.0, 1e-12, 0.0));
	} else {
		// Older imports: atlas V across the triangle (flat per triangle).
		vec3 along = cross(dp2, face) * dFdx(UV.y) + cross(face, dp1) * dFdy(UV.y);
		strand_dir = normalize(along + vec3(0.0, 1e-12, 0.0));
	}

	float coverage = 1.0;
	float seed = 0.5;
	vec3 tint = vec3(1.0);
	if (use_albedo) {
		vec3 c = texture(albedo_texture, UV).rgb;
		vec3 average = textureLod(albedo_texture, UV, 14.0).rgb;
		const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
		tint = c;
		seed = clamp(0.5 + (dot(c, LUMA) - dot(average, LUMA)) / max(2.0 * dot(average, LUMA), 1e-3), 0.0, 1.0);
		coverage = lite_channel(texture(coverage_texture, UV), coverage_channel);
	} else if (use_atlas) {
		vec4 a = texture(attribute_texture, UV);
		coverage = a.r;
		seed = a.b;
	}
	vec3 color = hair_color.rgb * tint;
	if (use_albedo && use_strand_colors) {
		float root = texture(root_texture, UV).r;
		float along = invert_root ? 1.0 - root : root;
		color = mix(vec3(1.0), tint, albedo_strength) * mix(hair_color.rgb, tip_color.rgb, along);
	}
	// Scaling the absorption by s is pow(colour, sqrt(s)): darker and lighter strands and cards of the same colour.
	float absorption = max(0.05, (1.0 + melanin_variation_fine * (seed - 0.5) * 2.0)
			* (1.0 + melanin_variation_rough * (card_seed - 0.5) * 2.0));
	color = pow(max(color, vec3(1e-5)), vec3(sqrt(absorption)));
	base_color = color;
	shade = (1.0 - depth_darkening * (1.0 - smoothstep(0.0, depth_range, card_depth)))
			* (1.0 - self_shadow * clamp(card_occlusion, 0.0, 1.0));
	strand_specular = specular * (0.5 + seed);
	strand_roughness = clamp(roughness * (1.0 + roughness_variation * (seed - 0.5) * 2.0), 0.02, 1.0);
	if (facial_hair) {
		ALBEDO = base_color * shade;
	} else {
		// Ambient light, as UE's EvaluateEnvHair: the BSDF lit along the view, with wide lobes.
		vec3 v = normalize(VIEW);
		vec3 along_view = normalize(v - strand_dir * dot(v, strand_dir) + vec3(0.0, 1e-12, 0.0));
		ALBEDO = PI * lite_hair_shading(base_color, strand_specular, strand_roughness, along_view, v, strand_dir, 0.2)
				* shade;
	}
	SPECULAR = 0.0; // the highlights come from light()
	ROUGHNESS = 1.0;

	float boost = use_albedo ? smoothstep(boost_near_mip, boost_far_mip, textureQueryLod(coverage_texture, UV).y)
			: use_atlas ? smoothstep(boost_near_mip, boost_far_mip, textureQueryLod(attribute_texture, UV).y) : 1.0;
	float alpha = clamp(pow(coverage, mix(1.0, opacity_power, boost)) * mix(1.0, opacity, boost), 0.0, 1.0);
	if (facial_hair && use_atlas && !use_albedo) {
		alpha *= mix(root_fade, 1.0, texture(attribute_texture, UV).g); // G runs from the root (0) to the tip
	}
#ifdef HAIR_EDGES
	if (alpha >= solid_threshold) {
		discard; // drawn by the solid pass
	}
	ALPHA = alpha;
#else
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = solid_threshold;
#endif
}

void light() {
	float facing = mix(1.0, smoothstep(-0.3, 0.3, dot(volume_normal, LIGHT)), volume_shadow);
	if (facial_hair) {
		// UE's facial hair is lit as a plain surface (Lambert); ALBEDO holds the shade.
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI * facing;
	} else {
		SPECULAR_LIGHT += lite_hair_shading(base_color, strand_specular * min(SPECULAR_AMOUNT, 1.0), strand_roughness,
				LIGHT, VIEW, strand_dir, 0.0) * LIGHT_COLOR * ATTENUATION * shade * facing;
	}
}
