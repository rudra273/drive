class_name BikeSpec
extends Resource
## Every tunable of the motorcycle. Defaults: road-legal sport twin, 200 kg + 75 kg rider, about 118 hp, road tyres.

@export_group("Body")
@export var mass := 275.0 ## rider included
@export var front_weight := 0.50
@export var cg_height := 0.62
## kg m2 about the CG, rider included: x = pitch, y = yaw, z = roll.
@export var inertia := Vector3(44.0, 38.0, 24.0)
@export var drag_area := 0.35 ## Cd * A, m2, rider half tucked

@export_group("Geometry")
@export var wheelbase := 1.42
@export var radius_front := 0.300
@export var radius_rear := 0.315
@export var tyre_round_front := 0.060 ## radius of the tyre's round cross-section
@export var tyre_round_rear := 0.090

@export_group("Suspension")
@export var spring_front := 20000.0 ## N/m
@export var spring_rear := 22000.0
@export var damp_bump_front := 1250.0 ## N s/m at low piston speed
@export var damp_bump_rear := 1350.0
@export var damp_rebound_front := 1900.0
@export var damp_rebound_rear := 2100.0
@export var damp_knee := 0.25 ## m/s, above it the damper slope falls to damp_high_ratio
@export var damp_high_ratio := 0.35
@export var bump_travel := 0.075
@export var droop_travel := 0.070
@export var bump_stop := 90000.0
@export var climb_rate := 4.5 ## m/s: fastest suspension compression over a step; the tyre swallows the rest

@export_group("Tyres")
@export var mu_long := 1.13
@export var mu_lat := 1.28
@export var rear_grip := 1.04 ## wider rear tyre
@export var load_sensitivity := 0.09
@export var shape_c := 1.42
@export var peak_slip_long := 0.10
@export var peak_slip_lat := 0.105
@export var relax_long := 0.18
@export var relax_lat := 0.26
@export var wheel_inertia_front := 0.42
@export var wheel_inertia_rear := 0.62
## Indexed by surface: ASPHALT, KERB, GRAVEL, GRASS, SAND, BARRIER
@export var surface_grip := PackedFloat64Array([1.0, 0.92, 0.62, 0.52, 0.50, 0.70])
@export var surface_roll := PackedFloat64Array([0.015, 0.018, 0.070, 0.060, 0.140, 0.02])
@export var surface_peak := PackedFloat64Array([1.0, 1.05, 2.0, 1.7, 2.2, 1.0])
@export var surface_bump := PackedFloat64Array([0.0, 0.003, 0.004, 0.005, 0.005, 0.0])

@export_group("Engine")
## N m at 0, 500, 1000 ... 10000 rpm.
@export var torque_curve := PackedFloat64Array([
	0.0, 25.0, 45.0, 56.0, 64.0, 70.0, 75.0, 79.0, 83.0, 87.0, 90.0,
	93.0, 96.0, 98.0, 99.0, 98.5, 97.0, 95.5, 93.0, 86.0, 76.0])
@export var engine_inertia := 0.016
@export var engine_friction := 4.0
@export var engine_friction_rpm := 0.0021
@export var idle_rpm := 1200.0
@export var redline_rpm := 9800.0
@export var throttle_lag := 0.06

@export_group("Transmission")
@export var gears := PackedFloat64Array([2.52, 1.93, 1.58, 1.34, 1.15, 1.0])
@export var reverse_ratio := 2.52
@export var reverse_speed := 1.8 ## m/s, the rider pushing the bike back
@export var final_drive := 4.40
@export var efficiency := 0.93
@export var clutch_max := 230.0
@export var clutch_slope := 0.9 ## launch: N m per rad/s above the bite point
@export var launch_rpm := 4200.0 ## bite point rise at full throttle
@export var shift_time_up := 0.07 ## quickshifter
@export var shift_time_down := 0.11

@export_group("Nitro")
@export var nitro_torque := 1.25 ## engine torque factor while it burns
@export var nitro_thrust := 420.0 ## N straight ahead at the centre of mass, so it does not lift the front
@export var nitro_fade_speed := 76.0
@export var nitro_burn := 3.6
@export var nitro_refill_clean := 40.0
@export var nitro_refill_slide := 9.0
@export var nitro_min := 0.08

@export_group("Brakes and assists")
@export var brake_front := 960.0 ## N m at full pedal
@export var brake_rear := 300.0
@export var handbrake_torque := 520.0 ## rear wheel
@export var abs_slip := 0.085
@export var tc_slip := 0.080
@export var auto_hold := true
@export var wheelie_free := 0.60 ## rad, wheelie the rider still catches on the throttle with tc_on off
@export var stoppie_free := 0.35 ## rad, the same on the front brake with abs_on off

@export_group("Steering and balance")
@export var steer_max := 0.50 ## rad on the ground, at walking pace
@export var steer_rate := 4.5 ## full input per second at low speed
@export var steer_rate_fast := 3.0 ## the same at 60 m/s
@export var steer_soft := 0.35 ## 0 = linear, higher = calmer around the centre
@export var lean_use := 0.76 ## share of the lateral grip a full steering input asks for
@export var lean_use_loose := 0.70 ## the same on gravel, grass and sand
@export var brake_stand := 0.45 ## share of the lean given up under full braking
@export var lean_limit := 0.85 ## rad, never leaned further by the rider
@export var yaw_gain := 14.0 ## 1/s, how firmly the front wheel corrects the turn rate
@export var lean_rate := 1.9 ## rad/s, roll speed up to about 80 km/h
@export var lean_rate_fast := 1.15 ## rad/s at 60 m/s, where the wheels' gyro effect resists
@export var lean_accel := 11.0 ## rad/s2
@export var lean_gain := 4.2 ## 1/s
@export var lean_damp := 15.0 ## 1/s
@export var balance_max := 2600.0 ## N m the rider and steering can use to keep it up
@export var slide_help := 420.0 ## N m of turning help that keeps the nose in line, only with esc_on
@export var balance_air := 1400.0 ## the same in the air, where it brings the bike upright and in line for the landing
@export var turn_air := 1100.0 ## N m that turns the nose to where it flies
@export var air_level := 20.0 ## 1/s2, how firmly the rider brings the bike level in the air
@export var air_damp := 9.0 ## 1/s
@export var air_pitch := 26.0 ## rad/s2, the most of both
@export var nose_free := 0.14 ## rad nose-down on the front wheel alone before the rider hangs back

@export_group("Falling")
## rad/s: a kerb, a bank or a hard landing never throws the bike round faster than this, so that the rider can catch it.
@export var kick_max := 2.6
@export var fall_lean := 1.20 ## rad
@export var fall_pitch := 1.25 ## rad, looped or over the bars
@export var fall_slide := 1.30 ## rad, sideways at speed
@export var fall_impact := 10.0 ## m/s of speed lost at once in a sideways or head-on hit
