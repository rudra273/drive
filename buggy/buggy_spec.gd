class_name BuggySpec
extends VehicleSpec
## Desert buggy on Vehicle's physics: 1100 kg, 300 hp V8 in front, rear-drive with a tight limited-slip differential (Vehicle has no
## driven front axle). Long soft suspension, knobbly tyres that give up little grip on gravel and sand but squirm on asphalt.
## It slides before it tips. Only what differs from the car; dimensions come from buggy/buggy_dims.json. Checked by tests/buggy_drive_test.gd.


func _init() -> void:
	mass = 1100.0
	front_weight = 0.47
	cg_height = 0.58
	inertia = Vector3(2100.0, 2150.0, 560.0)
	drag_area = 2.10
	lift_area_front = 0.05
	lift_area_rear = 0.10
	# same numbers as buggy/buggy_dims.json
	wheelbase = 2.80
	track_front = 1.84
	track_rear = 1.92
	radius_front = 0.46
	radius_rear = 0.46
	length = 4.90
	width = 2.26
	height = 1.80
	ground_clearance = 0.42
	# about 1.5 Hz, 17 cm up and 18 cm down
	spring_front = 24000.0
	spring_rear = 27500.0
	damp_bump_front = 3200.0
	damp_bump_rear = 3500.0
	damp_rebound_front = 3300.0
	damp_rebound_rear = 3700.0
	damp_knee = 0.45
	damp_high_ratio = 1.0
	arb_front = 9000.0
	arb_rear = 5000.0
	bump_travel = 0.17
	droop_travel = 0.18
	bump_stop = 70000.0
	max_load = 30000.0
	mu_long = 1.08
	mu_lat = 1.00
	rear_grip = 1.06
	load_sensitivity = 0.09
	shape_c = 1.34
	peak_slip_long = 0.13
	peak_slip_lat_front = 0.16
	peak_slip_lat_rear = 0.14
	relax_lat = 0.45
	wheel_inertia_front = 2.3
	wheel_inertia_rear = 2.6
	# ASPHALT, KERB, GRAVEL, GRASS, SAND, BARRIER
	surface_grip = PackedFloat64Array([0.96, 0.92, 0.84, 0.76, 0.78, 0.70])
	surface_roll = PackedFloat64Array([0.018, 0.020, 0.034, 0.040, 0.060, 0.02])
	surface_peak = PackedFloat64Array([1.0, 1.05, 1.5, 1.4, 1.6, 1.0])
	surface_bump = PackedFloat64Array([0.0, 0.005, 0.005, 0.006, 0.006, 0.0])
	# N m at 0, 500 ... 6500 rpm: 224 kW (300 hp) at 5200
	torque_curve = PackedFloat64Array([0.0, 190.0, 290.0, 370.0, 415.0, 440.0, 452.0, 456.0, 455.0, 446.0, 427.0, 388.0, 340.0, 280.0])
	engine_inertia = 0.17
	engine_friction = 20.0
	idle_rpm = 800.0
	redline_rpm = 6100.0
	throttle_lag = 0.06
	launch_rpm = 1500.0
	gears = PackedFloat64Array([3.90, 2.45, 1.75, 1.36, 1.12])
	reverse_ratio = 3.6
	final_drive = 4.10
	shift_time_up = 0.12
	shift_time_down = 0.15
	shift_up_calm = 2500.0
	shift_down_calm = 1400.0
	shift_down_full = 3700.0
	shift_down_brake = 1700.0
	lsd_preload = 130.0
	lsd_power = 0.55
	lsd_coast = 0.30
	nitro_thrust = 3000.0
	nitro_fade_speed = 66.0
	brake_front = 2600.0
	brake_rear = 1250.0
	handbrake_torque = 2900.0
	tc_slip = 0.13
	esc_gain = 7000.0
	esc_max = 1900.0
	esc_lat = 9.6
	steer_max = 0.62
	steer_grip_angle = 0.135
	steer_lat = 9.0
	steer_slew = 2.6
	steer_rate_fast = 2.8
	countersteer = 0.70
