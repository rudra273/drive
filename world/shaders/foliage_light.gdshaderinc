// soft wrapped light with back translucency for leaf cards; v_sun = baked sun, trans = translucency
void light() {
	float nl = dot(NORMAL, LIGHT);
	float d = clamp(nl * 0.62 + 0.38, 0.0, 1.0); d *= d;
	float b = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 4.0) * trans;
	DIFFUSE_LIGHT += (d + b * vec3(1.1, 1.15, 0.45)) * ATTENUATION * v_sun * LIGHT_COLOR / PI;
}
