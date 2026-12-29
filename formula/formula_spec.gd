class_name FormulaSpec
extends VehicleSpec
## Formula GP open-wheel single-seater: 798 kg with driver, 850 hp screaming 13,500 rpm V10,
## 8-speed seamless paddle shift, carbon-ceramic brakes, stiff pushrod suspension, wide slick tyres
## and real aerodynamic wings + Venturi floor producing >1.5 tonnes of downforce at top speed.


func _init() -> void:
	mass = 798.0
	front_weight = 0.455
	cg_height = 0.275
	inertia = Vector3(1180.0, 1450.0, 290.0)
	drag_area = 0.89
	lift_area_front = 1.38
	lift_area_rear = 1.96

	# Matches formula/formula_dims.json
	wheelbase = 3.40
	track_front = 1.66
	track_rear = 1.62
	radius_front = 0.360
	radius_rear = 0.360
	length = 5.12
	width = 2.00
	height = 0.98
	ground_clearance = 0.095

	# Stiff pushrod suspension (~3.7 Hz) with free travel left under full 335 km/h aero load
	spring_front = 148000.0
	spring_rear = 182000.0
	damp_bump_front = 5400.0
	damp_bump_rear = 6200.0
	damp_rebound_front = 8200.0
	damp_rebound_rear = 9400.0
	damp_knee = 0.22
	damp_high_ratio = 0.32
	arb_front = 48000.0
	arb_rear = 26000.0
	bump_travel = 0.054
	droop_travel = 0.055
	bump_stop = 360000.0
	max_load = 55000.0

	# Hot racing slicks: huge asphalt grip & low load sensitivity; sharp drop-off in gravel traps & grass
	mu_long = 1.64
	mu_lat = 1.76
	rear_grip = 1.06
	load_sensitivity = 0.045
	shape_c = 1.48
	peak_slip_long = 0.085
	peak_slip_lat_front = 0.095
	peak_slip_lat_rear = 0.088
	relax_long = 0.14
	relax_lat = 0.24
	wheel_inertia_front = 0.45
	wheel_inertia_rear = 0.55
	# ASPHALT, KERB, GRAVEL, GRASS, SAND, BARRIER
	surface_grip = PackedFloat64Array([1.0, 0.95, 0.40, 0.32, 0.28, 0.70])
	surface_roll = PackedFloat64Array([0.013, 0.017, 0.110, 0.090, 0.190, 0.02])
	surface_peak = PackedFloat64Array([1.0, 1.05, 2.2, 1.9, 2.4, 1.0])
	surface_bump = PackedFloat64Array([0.0, 0.005, 0.008, 0.009, 0.010, 0.0])

	# Screaming 3.0L V10: N m every 500 rpm from 0 to 14,500 rpm.
	# Peaks at 505 N m @ 11,000 rpm and 634 kW (850 hp) @ 12,500 rpm!
	torque_curve = PackedFloat64Array([
		0.0, 140.0, 190.0, 230.0, 265.0, 295.0, 325.0, 350.0, 372.0, 392.0,
		410.0, 426.0, 442.0, 456.0, 468.0, 478.0, 487.0, 494.0, 500.0, 503.0,
		505.0, 505.0, 504.0, 498.0, 490.0, 484.0, 468.0, 438.0, 390.0, 320.0])
	engine_inertia = 0.038
	engine_friction = 14.0
	engine_friction_rpm = 0.0028
	idle_rpm = 3000.0
	redline_rpm = 13500.0
	throttle_lag = 0.024
	limiter_band = 180.0
	idle_torque = 210.0

	# 8-speed seamless-shift F1 paddle gearbox (shifts into 8th around 335 km/h, 365+ km/h with ERS/DRS)
	gears = PackedFloat64Array([3.55, 2.66, 2.12, 1.76, 1.50, 1.31, 1.17, 1.06])
	reverse_ratio = 3.20
	final_drive = 4.44
	efficiency = 0.92
	clutch_max = 640.0
	clutch_slope = 8.5
	launch_rpm = 4200.0
	shift_time_up = 0.035
	shift_time_down = 0.050
	shift_up_calm = 5800.0
	shift_margin = 260.0
	shift_down_calm = 3800.0
	shift_down_full = 9600.0
	shift_down_brake = 4200.0
	lsd_preload = 110.0
	lsd_power = 0.42
	lsd_coast = 0.30

	# ERS / DRS push-to-pass boost
	nitro_torque = 1.24
	nitro_thrust = 2400.0
	nitro_fade_speed = 99.0
	nitro_burn = 4.2
	nitro_refill_clean = 34.0
	nitro_refill_slide = 10.0

	# Carbon-ceramic discs (~4.5 G braking from 320 km/h with aero load)
	brake_front = 4600.0
	brake_rear = 2450.0
	handbrake_torque = 2600.0
	abs_slip = 0.085
	abs_gain = 1300.0
	tc_slip = 0.078
	tc_gain = 2800.0
	esc_gain = 11000.0
	esc_max = 2600.0
	esc_lat = 32.0

	# Direct open-wheel steering capable of 3+ G high-speed cornering
	steer_max = 0.46
	steer_grip_angle = 0.095
	steer_lat = 28.0
	steer_slew = 4.2
	steer_rate = 6.2
	steer_rate_fast = 4.2
	ackermann = 0.65
	countersteer = 0.55
