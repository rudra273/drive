uniform float through = 0.5; // light shining through leaves towards the eye
void light() {
	float d = clamp(dot(NORMAL, LIGHT) * 0.62 + 0.38, 0.0, 1.0); d *= d; float b = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 4.0) * through;
	DIFFUSE_LIGHT += (d + b * vec3(1.1, 1.15, 0.45)) * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0) * LIGHT_COLOR / PI;
}
