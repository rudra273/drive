class_name WheelState
extends RefCounted
## Per-wheel telemetry, refreshed every physics tick by Vehicle. Read-only for everyone else.

## Hub centre in body space, suspension travel included.
var hub_local := Vector3.ZERO
## Road-wheel steering angle, rad, + = right (rotate the visual by -steer around +Y).
var steer := 0.0
## Accumulated rotation in rad, + = rolling forward, wrapped to +-1000 turns.
var spin := 0.0
var omega := 0.0
## Vertical tyre load, N.
var load := 0.0
## -1 = locked, 0 = free rolling, towards +1 = wheelspin.
var slip_ratio := 0.0
## rad, + = the contact patch drifts to the right of where the wheel points.
var slip_angle := 0.0
## 0 = gripping, ~0.15 = at the limit (squeal starts), 1 = full slide (smoke). May exceed 1.
var slip_intensity := 0.0
var grounded := false
## World space.
var contact := Vector3.ZERO
var normal := Vector3.UP
var surface := 0
