extends SubViewport
## One world in a room of its own: own physics space, sky and lights. The player's screen shows whichever room it is given, so the
## next world can be built, lit and tried out at its true coordinates while the car still drives in the present one.
## The room itself draws nothing, except its sky once.

## Stands in for the player's camera inside this room: worlds choose their detail by the camera of the viewport they are in.
var eye := Camera3D.new()

func _init() -> void:
	size = Vector2i(2, 2)
	world_3d = World3D.new()
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	handle_input_locally = false
	gui_disable_input = true
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(eye)

func _ready() -> void:
	eye.make_current()

## The screen `on` shows this room from now on, and everything in it that is not in a room of its own moves in.
func show_on(on: Viewport) -> void:
	# The engine still looks at the room it leaves, so that one must not go away in between.
	var before := on.find_world_3d()
	on.world_3d = world_3d
	before = null

## Leaves the screen with an empty room, for when the last world goes away.
static func show_nothing(on: Viewport) -> void:
	var before := on.find_world_3d()
	on.world_3d = World3D.new()
	before = null
