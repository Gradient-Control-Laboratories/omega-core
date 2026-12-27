package annotation

import "github.com/Gradient-Control-Laboratories/omega-core/program"

// Known annotation names in GSL.
const (
	Range     = "range"
	Values    = "values"
	Point     = "point"
	Transform = "transform"
	Spline    = "spline"
	Scene     = "scene"

	// Color and Direction are viewport annotations like Point: a vec3 that a
	// control edits, a colour chip and a direction arrow. On a parameter, any
	// of the control kinds declares what the argument is, so a tool writing a
	// call can give each argument its control.
	Color     = "color"
	Direction = "direction"

	// Frame is a parameter kind alone: the body's own frame, `[body.u,
	// body.v]`, which a tool writing the call reads off the body rather than
	// asks for, so there is no control to give a variable one.
	Frame = "frame"

	// Material, Finish, and Treatment are treatment catalog annotations attached
	// directly to the Function or Assignment they mark (Function.Treatment /
	// Assignment.Treatment). Nothing is lowered for them: the declaration
	// compiles identically to an unannotated one.
	Material  = "material"
	Finish    = "finish"
	Treatment = "treatment"

	// Deprecated marks one overload of a function that is to be removed
	// (Function.Deprecated), and carries what to use instead:
	// @deprecated("use transform.rotateZ"). A call to the overload from another
	// package is reported as a warning; nothing about what it compiles to
	// changes.
	Deprecated = "deprecated"
)

// Target represents the syntactic element an annotation is attached to.
type Target int

const (
	TargetAssignment Target = iota + 1
	TargetParameter
	TargetExpression

	// TargetFunction is a named function declaration. Only a recorded
	// annotation can mark one; the viewport annotations wrap an expression and
	// have nothing to wrap here.
	TargetFunction
)

// String returns a human-readable representation of the target.
func (t Target) String() string {
	switch t {
	case TargetAssignment:
		return "variable assignments"
	case TargetParameter:
		return "function parameters"
	case TargetExpression:
		return "expressions"
	case TargetFunction:
		return "function declarations"
	default:
		return "unsupported target"
	}
}

// IsSupported returns true if the given identifier is a recognized annotation.
func IsSupported(name string) bool {
	switch name {
	case Range, Values, Point, Transform, Spline, Scene, Material, Finish, Color, Direction, Frame, Treatment, Deprecated:
		return true
	default:
		return false
	}
}

// UIControlKind maps a UI control annotation name to its protobuf enum value.
func UIControlKind(name string) (program.UIControlKind, bool) {
	switch name {
	case Point:
		return program.UIControlKind_UI_CONTROL_POINT, true
	case Transform:
		return program.UIControlKind_UI_CONTROL_TRANSFORM, true
	case Direction:
		return program.UIControlKind_UI_CONTROL_DIRECTION, true
	case Spline:
		return program.UIControlKind_UI_CONTROL_SPLINE, true
	case Color:
		return program.UIControlKind_UI_CONTROL_COLOR, true
	case Frame:
		return program.UIControlKind_UI_CONTROL_FRAME, true
	default:
		return program.UIControlKind_UI_CONTROL_UNSPECIFIED, false
	}
}

// TreatmentKind maps a treatment catalog annotation name to its protobuf enum value.
func TreatmentKind(name string) (program.TreatmentKind, bool) {
	switch name {
	case Material:
		return program.TreatmentKind_TREATMENT_MATERIAL, true
	case Finish:
		return program.TreatmentKind_TREATMENT_FINISH, true
	case Treatment:
		return program.TreatmentKind_TREATMENT_PRESET, true
	default:
		return program.TreatmentKind_TREATMENT_UNSPECIFIED, false
	}
}

// RequiresElementPromotion returns true if decorating a list literal with this annotation
// should automatically promote child elements to UI_CONTROL_TRANSFORM.
func RequiresElementPromotion(name string) bool {
	return name == Spline
}
