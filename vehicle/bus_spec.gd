class_name BusSpec
extends VehicleSpec
## Single-deck coach on Vehicle's physics: 12.5 t, 360 hp diesel, rear engine and rear drive. Only what differs from the car.
## It slides before it tips: tyre grip (about 0.62 g in a corner) stays under the 0.7 g at which it would lift a wheel, and
## the steering asks for much less than that. Dimensions come from bus/bus_dims.json.


func _init() -> void:
	mass = 12500.0
	front_weight = 0.38
	cg_height = 1.10
	inertia = Vector3(118000.0, 122000.0, 15500.0)
	drag_area = 4.6
	lift_area_front = 0.0
	lift_area_rear = 0.0
	# same numbers as bus/bus_dims.json
	wheelbase = 5.6
	track_front = 2.08
	track_rear = 1.77
	radius_front = 0.5
	radius_rear = 0.5
	length = 10.5
	width = 2.5
	height = 3.2
	ground_clearance = 0.32
	boxy = true
	# about 1.35 Hz on both axles
	spring_front = 172000.0
	spring_rear = 280000.0
	damp_bump_front = 14000.0
	damp_bump_rear = 23000.0
	damp_rebound_front = 24000.0
	damp_rebound_rear = 38000.0
	arb_front = 120000.0
	arb_rear = 260000.0
	bump_travel = 0.10
	droop_travel = 0.13
	bump_stop = 1500000.0
	max_load = 160000.0
	mu_long = 0.76
	mu_lat = 0.74
	rear_grip = 1.08
	load_sensitivity = 0.10
	peak_slip_lat_front = 0.13
	peak_slip_lat_rear = 0.11
	relax_long = 0.30
	relax_lat = 0.55
	wheel_inertia_front = 11.0
	wheel_inertia_rear = 21.0
	surface_roll = PackedFloat64Array([0.008, 0.012, 0.045, 0.045, 0.090, 0.02])
	# big tyres roll over what shakes a car
	surface_bump = PackedFloat64Array([0.0, 0.006, 0.006, 0.008, 0.009, 0.0])
	# N m at 0, 500 ... 3000 rpm: 265 kW (360 hp) at 1900
	torque_curve = PackedFloat64Array([0.0, 800.0, 1450.0, 1500.0, 1290.0, 950.0, 500.0])
	engine_inertia = 2.2
	engine_friction = 70.0
	engine_friction_rpm = 0.10
	idle_rpm = 600.0
	redline_rpm = 2300.0
	throttle_lag = 0.16
	limiter_band = 60.0
	idle_torque = 700.0
	gears = PackedFloat64Array([5.6, 3.5, 2.3, 1.6, 1.2, 0.95])
	reverse_ratio = 5.2
	final_drive = 3.7
	clutch_max = 3200.0
	clutch_slope = 110.0
	launch_rpm = 150.0
	shift_time_up = 0.28
	shift_time_down = 0.28
	shift_up_calm = 1450.0
	shift_margin = 170.0
	shift_down_calm = 850.0
	shift_down_full = 1300.0
	shift_down_brake = 250.0
	lsd_preload = 300.0
	brake_front = 11200.0
	brake_rear = 9800.0
	handbrake_torque = 14000.0
	abs_gain = 9000.0
	tc_gain = 22000.0
	esc_gain = 60000.0
	esc_max = 14000.0
	esc_lat = 5.0
	steer_max = 0.78
	steer_grip_angle = 0.040
	steer_lat = 3.0
	steer_slew = 1.1
	steer_rate = 2.6
	steer_rate_fast = 1.5
	countersteer = 0.5
