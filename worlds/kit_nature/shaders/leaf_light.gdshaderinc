// soft wrapped light with light shining through the leaves, same as world/shaders/foliage_light.gdshaderinc
void light() {
	float d = clamp(dot(NORMAL, LIGHT) * 0.62 + 0.38, 0.0, 1.0); d *= d;
	float b = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 4.0) * 0.5 * v_leaf;
	DIFFUSE_LIGHT += (d + b * vec3(1.1, 1.15, 0.45)) * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0) * LIGHT_COLOR / PI;
}
