class_name VehicleSpec
extends Resource
## Every tunable of the car. Defaults: 1450 kg, 380 hp, rear-drive coupe on sport road tyres.

@export_group("Body")
@export var mass := 1450.0
## Share of static weight on the front axle.
@export var front_weight := 0.44
@export var cg_height := 0.46
## kg m2 about the CG: x = pitch, y = yaw, z = roll.
@export var inertia := Vector3(1950.0, 2150.0, 520.0)
@export var drag_area := 0.70 ## Cd * A, m2
@export var lift_area_front := 0.12 ## -Cl * A, downforce
@export var lift_area_rear := 0.26

@export_group("Geometry (overridden by the dims file)")
@export var wheelbase := 2.70
@export var track_front := 1.64
@export var track_rear := 1.62
@export var radius_front := 0.355
@export var radius_rear := 0.355
@export var length := 4.50
@export var width := 1.90
@export var height := 1.29
@export var ground_clearance := 0.14
## Upright sides up to the roof (bus, van) instead of a car body with a cabin on top.
@export var boxy := false
@export var body_offset_z := 0.0 ## body centre relative to the axle midpoint, + = rearwards

@export_group("Suspension")
@export var spring_front := 44000.0 ## wheel rate, N/m
@export var spring_rear := 55000.0
@export var damp_bump_front := 2900.0 ## N s/m at low piston speed
@export var damp_bump_rear := 3300.0
@export var damp_rebound_front := 4600.0
@export var damp_rebound_rear := 5200.0
## Above this speed (m/s) the damper slope falls to damp_high_ratio, which swallows kerbs and seams.
@export var damp_knee := 0.22
@export var damp_high_ratio := 0.35
@export var arb_front := 19000.0
@export var arb_rear := 9000.0
@export var bump_travel := 0.060 ## m of free travel before the bump stop
@export var droop_travel := 0.095
@export var bump_stop := 260000.0
@export var max_load := 40000.0 ## N, the most one wheel can carry in a hard landing

@export_group("Tyres")
@export var mu_long := 1.15
@export var mu_lat := 1.20
@export var rear_grip := 1.02 ## wider rear tyres
@export var load_sensitivity := 0.11 ## mu lost per +100 % load
@export var shape_c := 1.42 ## Pacejka C: sets how much grip is left when sliding
@export var peak_slip_long := 0.10
@export var peak_slip_lat_front := 0.135
@export var peak_slip_lat_rear := 0.115
@export var relax_long := 0.20
@export var relax_lat := 0.36
@export var wheel_inertia_front := 1.15
@export var wheel_inertia_rear := 1.35
## Indexed by surface: ASPHALT, KERB, GRAVEL, GRASS, SAND, BARRIER
@export var surface_grip := PackedFloat64Array([1.0, 0.92, 0.62, 0.52, 0.50, 0.70])
@export var surface_roll := PackedFloat64Array([0.012, 0.016, 0.075, 0.060, 0.160, 0.02])
@export var surface_peak := PackedFloat64Array([1.0, 1.05, 2.0, 1.7, 2.2, 1.0])
@export var surface_bump := PackedFloat64Array([0.0, 0.006, 0.007, 0.008, 0.009, 0.0])

@export_group("Engine")
## N m at 0, 500, 1000 ... rpm. 283 kW (380 hp) at 6500 rpm.
@export var torque_curve := PackedFloat64Array([
	0.0, 170.0, 250.0, 340.0, 415.0, 445.0, 450.0, 450.0, 450.0, 450.0, 450.0,
	446.0, 438.0, 416.0, 386.0, 350.0, 300.0])
@export var engine_inertia := 0.15
@export var engine_friction := 18.0
@export var engine_friction_rpm := 0.0095 ## N m per rpm of closed-throttle drag
@export var idle_rpm := 850.0
@export var redline_rpm := 7400.0
@export var throttle_lag := 0.05
@export var limiter_band := 130.0 ## rpm the engine drops before the limiter lets go
@export var idle_torque := 160.0 ## N m the idle control can add

@export_group("Transmission")
@export var gears := PackedFloat64Array([3.91, 2.29, 1.65, 1.30, 1.08, 0.88, 0.62])
@export var reverse_ratio := 3.55
@export var final_drive := 3.44
@export var efficiency := 0.90
@export var clutch_max := 900.0
@export var clutch_slope := 6.0 ## launch: N m per rad/s above the bite point
@export var launch_rpm := 1900.0 ## bite point rise at full throttle
@export var shift_time_up := 0.09
@export var shift_time_down := 0.13
@export var shift_up_calm := 2700.0 ## rpm of the automatic's upshift with the throttle closed
@export var shift_margin := 220.0 ## rpm below the limiter for the upshift at full throttle
@export var shift_down_calm := 1500.0
@export var shift_down_full := 4600.0 ## kickdown below this at full throttle
@export var shift_down_brake := 2300.0 ## added to shift_down_calm by the brake
@export var lsd_preload := 70.0
@export var lsd_power := 0.32
@export var lsd_coast := 0.22

@export_group("Nitro")
@export var nitro_torque := 1.35 ## engine torque factor while it burns
@export var nitro_thrust := 2600.0 ## N straight ahead on top, which still helps where the tyres are at their limit
@export var nitro_fade_speed := 78.0 ## m/s at which that push has faded away
@export var nitro_burn := 3.6 ## s from full to empty
@export var nitro_refill_clean := 40.0 ## s from empty to full by driving without a crash
@export var nitro_refill_slide := 9.0 ## s from empty to full in one long slide
@export var nitro_min := 0.08 ## level needed to light it

@export_group("Brakes and assists")
@export var brake_front := 3100.0 ## N m per wheel at full pedal
@export var brake_rear := 1250.0
@export var handbrake_torque := 2800.0 ## per rear wheel
@export var abs_slip := 0.095
@export var abs_gain := 1000.0 ## N m per m/s of slip beyond the target
@export var tc_slip := 0.085
@export var tc_gain := 2500.0
@export var esc_gain := 9000.0 ## N m of brake per rad/s of yaw error
@export var esc_max := 2200.0
@export var esc_lat := 10.8 ## m/s2 of cornering the stability control allows on dry asphalt
@export var auto_hold := true ## holds the car at standstill with no pedal pressed

@export_group("Steering")
@export var steer_max := 0.60
@export var steer_grip_angle := 0.125 ## front slip angle reached at full input at speed
## m/s2 of cornering that full input asks for at speed, on top of steer_grip_angle.
@export var steer_lat := 10.5
@export var steer_slew := 2.6 ## rad/s, fastest movement of the road wheels
@export var steer_rate := 5.0 ## full input per second at low speed
@export var steer_rate_fast := 3.2 ## the same at 60 m/s
@export var ackermann := 0.8
@export var countersteer := 0.65 ## help with esc_on


## Applies measurements from a <vehicle>_dims.json when it exists.
func load_dims(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary:
		push_warning("Vehicle: %s is not a JSON object" % path)
		return
	for k: String in ["wheelbase", "track_front", "track_rear", "radius_front", "radius_rear", "length", "width", "height"]:
		var x: Variant = d.get(k)
		if (x is float or x is int) and float(x) > 0.1:
			set(k, float(x))
	if d.has("front_overhang_z") and d.has("rear_z"):
		body_offset_z = (float(d["front_overhang_z"]) + float(d["rear_z"])) * 0.5
