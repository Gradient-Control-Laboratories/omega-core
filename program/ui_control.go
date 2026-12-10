package program

// AnnotationName returns the GSL annotation name (without '@') for k,
// or empty string for UI_CONTROL_UNSPECIFIED.
func (k UIControlKind) AnnotationName() string {
	switch k {
	case UIControlKind_UI_CONTROL_POINT:
		return "point"
	case UIControlKind_UI_CONTROL_TRANSFORM:
		return "transform"
	case UIControlKind_UI_CONTROL_DIRECTION:
		return "direction"
	case UIControlKind_UI_CONTROL_SPLINE:
		return "spline"
	case UIControlKind_UI_CONTROL_COLOR:
		return "color"
	case UIControlKind_UI_CONTROL_FRAME:
		return "frame"
	default:
		return ""
	}
}
