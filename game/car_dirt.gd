extends RefCounted
## How dirty a vehicle is, 0..1. Counts the wheels on loose ground, whatever their number; the visuals do the rest.

## s of steady driving at REF_SPEED with every wheel on loose ground, from spotless to filthy.
const FULL := 170.0
const REF_SPEED := 22.0
## How well each surface sticks: asphalt, kerb, gravel, grass, sand, barrier.
const STICK: Array[float] = [0.0, 0.0, 1.0, 0.75, 1.0, 0.0]
## Seen on the car, so a little darker than the dust in the air.
const BROWN := Color(0.44, 0.36, 0.27)
const RED := Color(0.60, 0.43, 0.31)
const SNOW := Color(0.86, 0.89, 0.94)

var value := 0.0

## kind: the `dust` field of the world's registry entry.
static func color_of(kind: String) -> Color:
	return RED if kind == "red" else SNOW if kind == "snow" else BROWN

func clean() -> void:
	value = 0.0

## Water takes some of it away.
func rinse(amount: float) -> void:
	value = maxf(0.0, value - amount)

func step(car: RigidBody3D, dt: float) -> void:
	var speed: float = car.speed
	if speed < 1.5:
		return
	var sum := 0.0
	var n: int = car.wheels.size()
	for i in n:
		var w: RefCounted = car.wheels[i]
		if w.grounded:
			sum += STICK[w.surface] * (1.0 + minf(w.slip_intensity, 1.0))
	if sum > 0.0:
		value = minf(1.0, value + sum / n * pow(speed / REF_SPEED, 1.3) * dt / FULL)
