// macOS/Cocoa backend.
#+build darwin

package wind

import "base:intrinsics"
import "base:runtime"
import "core:c"
import "core:math"
import "core:os"
import objc "core:sys/darwin/Foundation"
import "core:unicode/utf8"

when ODIN_PLATFORM_SUBTARGET == .Default {

// ---------------------------------------------------------------------------
// System framework declarations
// ---------------------------------------------------------------------------

foreign import libsystem "system:System"
foreign import core_foundation "system:CoreFoundation.framework"
foreign import carbon "system:Carbon.framework"
foreign import core_graphics "system:CoreGraphics.framework"
foreign import gamecontroller "system:GameController.framework"
foreign import core_haptics "system:CoreHaptics.framework"

@(default_calling_convention = "c")
foreign libsystem {
	dlsym :: proc(handle: rawptr, symbol: cstring) -> rawptr ---
	dlopen :: proc(path: cstring, mode: c.int) -> rawptr ---
}

@(default_calling_convention = "c")
foreign core_haptics {
	CHHapticEventTypeHapticContinuous:             rawptr
	CHHapticEventParameterIDHapticIntensity:       rawptr
	CHHapticEventParameterIDHapticSharpness:       rawptr
	CHHapticDynamicParameterIDHapticIntensityControl: rawptr
}

@(default_calling_convention = "c")
foreign gamecontroller {
	GCHapticsLocalityDefault:      rawptr
	GCHapticsLocalityAll:          rawptr
	GCHapticsLocalityHandles:      rawptr
	GCHapticsLocalityLeftHandle:   rawptr
	GCHapticsLocalityRightHandle:  rawptr
}

@(private = "file")
RTLD_DEFAULT :: rawptr(~uintptr(1))
@(private = "file")
RTLD_NOW :: c.int(2)

@(default_calling_convention = "c")
foreign core_foundation {
	CFArrayGetCount :: proc(array: rawptr) -> c.long ---
	CFArrayGetValueAtIndex :: proc(array: rawptr, index: c.long) -> rawptr ---
	CFRelease :: proc(obj: rawptr) ---
	CFDataGetBytePtr :: proc(data: rawptr) -> [^]u8 ---
	CFRunLoopGetMain :: proc() -> rawptr ---
	CFRunLoopRunInMode :: proc(mode: rawptr, seconds: f64, return_after_sources: bool) -> i32 ---
	kCFRunLoopDefaultMode: rawptr
}

@(default_calling_convention = "c", link_prefix = "CG")
foreign core_graphics {
	MainDisplayID :: proc() -> c.uint32_t ---
	GetActiveDisplayList :: proc(max_displays: c.uint32_t, displays: [^]c.uint32_t, count: ^c.uint32_t) -> c.int32_t ---
	DisplayBounds :: proc(display: c.uint32_t) -> objc.Rect ---
	DisplayScreenSize :: proc(display: c.uint32_t) -> objc.Size ---
	DisplayCopyDisplayMode :: proc(display: c.uint32_t) -> rawptr ---
	DisplayCopyAllDisplayModes :: proc(display: c.uint32_t, options: rawptr) -> rawptr ---
	DisplayModeGetWidth :: proc(mode: rawptr) -> c.size_t ---
	DisplayModeGetHeight :: proc(mode: rawptr) -> c.size_t ---
	DisplayModeGetRefreshRate :: proc(mode: rawptr) -> f64 ---
	DisplaySetDisplayMode :: proc(display: c.uint32_t, mode: rawptr, options: rawptr) -> c.int32_t ---
	DisplayGammaTableCapacity :: proc(display: c.uint32_t) -> c.uint32_t ---
	GetDisplayTransferByTable :: proc(display: c.uint32_t, capacity: c.uint32_t, red: [^]f32, green: [^]f32, blue: [^]f32, sample_count: ^c.uint32_t) -> c.int32_t ---
	SetDisplayTransferByTable :: proc(display: c.uint32_t, table_size: c.uint32_t, red: [^]f32, green: [^]f32, blue: [^]f32) -> c.int32_t ---
	WarpMouseCursorPosition :: proc(point: objc.Point) -> c.int32_t ---
	AssociateMouseAndMouseCursorPosition :: proc(connected: c.uint32_t) -> c.int32_t ---
	DisplayHideCursor :: proc(display: c.uint32_t) -> c.int32_t ---
	DisplayShowCursor :: proc(display: c.uint32_t) -> c.int32_t ---
}

@(default_calling_convention = "c")
foreign carbon {
	TISCopyCurrentKeyboardLayoutInputSource :: proc() -> rawptr ---
	TISGetInputSourceProperty :: proc(source: rawptr, property: rawptr) -> rawptr ---
	LMGetKbdType :: proc() -> u8 ---
	UCKeyTranslate :: proc(layout: rawptr, virtual_key: u16, key_action: u16, modifier_state: u32, keyboard_type: u32, options: u32, dead_key_state: ^u32, max_length: uint, actual_length: ^uint, unicode_string: [^]u16) -> i32 ---
}

// ---------------------------------------------------------------------------
// Platform types
// ---------------------------------------------------------------------------

Platform_Info :: struct {
	app:                ^objc.Application,
	app_delegate:       ^objc.Object,
	app_delegate_class: objc.Class,
	view_class:         objc.Class,
	window_class:       objc.Class,
	delegate_class:     objc.Class,
	gl_handle:          rawptr,
	flash:              objc.Integer,
	stop_flag:          bool,
	dnd_build:          bool,
	dnd_root:           ^Drop_Data,
	dnd_cur:            ^Drop_Data,
	primary:            ^Monitor_Node,
	next_touch_id:      u32,
	next_pen_id:        u32,
}

Window_Src :: struct {
	window:        ^objc.Window,
	view:          ^objc.View,
	delegate:      ^objc.Object,
	tracking_area: ^objc.Object,
	gl_context:    ^GL_Context,
	x, y, w, h:    i32,
	metal_layer:   ^MetalLayer,
	touches:       [dynamic]Mac_Touch_Track,
	pens:          [dynamic]Mac_Pen_Track,
}

Mac_Touch_Track :: struct {
	id:       u32,
	identity: objc.id,
	x, y:     i32,
}

Mac_Pen_Track :: struct {
	id:       u32,
	device:   u64,
	unique:   u64,
	x, y:     i32,
	pressure: f32,
	down:     bool,
	tool:     Pen_Tool,
}

Native_Image :: struct {
	rep:    ^objc.BitmapImageRep,
	buffer: [^]u8,
	format: Format,
}

Surface :: struct {
	data:         []u8,
	w, h:         i32,
	format:       Format,
	convert_func: Image_Convert_Func,
	native:       Native_Image,
}

// ---------------------------------------------------------------------------
// Objective-C types not (yet) provided by the Foundation package
// ---------------------------------------------------------------------------

@(objc_class = "NSTrackingArea")
TrackingArea :: struct {
	using _: objc.Object,
}

@(objc_class = "CAMetalLayer")
MetalLayer :: struct {
	using _: objc.Object,
}

@(objc_class = "NSOpenGLPixelFormat")
OpenGLPixelFormat :: struct {
	using _: objc.Object,
}

@(objc_class = "NSOpenGLContext")
OpenGLContext :: struct {
	using _: objc.Object,
}

@(objc_class = "NSTouch")
Ns_Touch :: struct {
	using _: objc.Object,
}

@(private = "file")
NS_TOUCH_PHASE_BEGAN :: objc.UInteger(1 << 0)
@(private = "file")
NS_TOUCH_PHASE_MOVED :: objc.UInteger(1 << 1)
@(private = "file")
NS_TOUCH_PHASE_STATIONARY :: objc.UInteger(1 << 2)
@(private = "file")
NS_TOUCH_PHASE_ENDED :: objc.UInteger(1 << 3)
@(private = "file")
NS_TOUCH_PHASE_CANCELLED :: objc.UInteger(1 << 4)

@(private = "file")
NS_TOUCH_TYPE_MASK_INDIRECT :: objc.UInteger(1 << 1)

// NX_SUBTYPE_TABLET_POINT / NX_TABLET_BUTTON_PENTIPMASK (IOLLEvent.h).
@(private = "file")
NS_TABLET_POINT_SUBTYPE :: i16(1)
@(private = "file")
NS_PEN_TIP_MASK :: objc.UInteger(1 << 0)

GL_Context_Kind :: enum u8 {
	OpenGL,
	EGL,
}

GL_Context :: struct {
	kind:        GL_Context_Kind,
	ctx:         rawptr,
	format:      rawptr,
	egl_context: rawptr,
}

// ---------------------------------------------------------------------------
// Objective-C helpers
// ---------------------------------------------------------------------------

@(private = "file")
ns_send :: intrinsics.objc_send

@(private = "file")
add_method :: proc(
	cls: objc.Class,
	selector: cstring,
	implementation: $T,
	encoding: cstring,
) where intrinsics.type_is_proc(T) {
	objc.class_addMethod(cls, objc.sel_registerName(selector), auto_cast implementation, encoding)
}

@(private = "file")
add_pointer_ivar :: proc(cls: objc.Class, name: cstring) {
	objc.class_addIvar(cls, name, c.size_t(size_of(rawptr)), 3, "^v")
}

@(private = "file")
set_window_ivar :: proc(o: objc.id, win: ^Window) {
	objc.object_setInstanceVariable(o, "wind_window", rawptr(win))
}

@(private = "file")
get_window_ivar :: proc(o: objc.id) -> ^Window {
	p: rawptr
	objc.object_getInstanceVariable(o, "wind_window", &p)
	return (^Window)(p)
}

@(private = "file")
autorelease_pool :: proc() -> ^objc.AutoreleasePool {
	return objc.AutoreleasePool_init(objc.AutoreleasePool_alloc())
}

@(private = "file")
ns_string :: proc(s: string) -> ^objc.String {
	return objc.String_initWithOdinString(objc.String_alloc(), s)
}

@(private = "file")
main_screen_height :: proc() -> f64 {
	main := objc.Screen_mainScreen()
	if main == nil {return 0}
	frame := objc.Screen_frame(main)
	return f64(frame.size.height)
}

@(private = "file")
cocoa_y_transform :: proc(y: f64) -> f64 {
	return main_screen_height() - y - 1.0
}

// ---------------------------------------------------------------------------
// Keycodes (macOS virtual keycodes)
// ---------------------------------------------------------------------------

@(private = "file")
key_table := [?]struct {
	code: u8,
	key:  Key,
} {
	{0x1D, .Num_0},
	{0x12, .Num_1},
	{0x13, .Num_2},
	{0x14, .Num_3},
	{0x15, .Num_4},
	{0x17, .Num_5},
	{0x16, .Num_6},
	{0x1A, .Num_7},
	{0x1C, .Num_8},
	{0x19, .Num_9},
	{0x00, .A},
	{0x0B, .B},
	{0x08, .C},
	{0x02, .D},
	{0x0E, .E},
	{0x03, .F},
	{0x05, .G},
	{0x04, .H},
	{0x22, .I},
	{0x26, .J},
	{0x28, .K},
	{0x25, .L},
	{0x2E, .M},
	{0x2D, .N},
	{0x1F, .O},
	{0x23, .P},
	{0x0C, .Q},
	{0x0F, .R},
	{0x01, .S},
	{0x11, .T},
	{0x20, .U},
	{0x09, .V},
	{0x0D, .W},
	{0x07, .X},
	{0x10, .Y},
	{0x06, .Z},
	{0x27, .Apostrophe},
	{0x2A, .BackSlash},
	{0x2B, .Comma},
	{0x18, .Equal},
	{0x32, .Backtick},
	{0x21, .Bracket},
	{0x1B, .Minus},
	{0x2F, .Period},
	{0x1E, .CloseBracket},
	{0x29, .Semicolon},
	{0x2C, .Slash},
	{0x0A, .World1},
	{0x33, .BackSpace},
	{0x39, .CapsLock},
	{0x75, .Delete},
	{0x7D, .Down},
	{0x77, .End},
	{0x24, .Return},
	{0x35, .Escape},
	{0x7A, .F1},
	{0x78, .F2},
	{0x63, .F3},
	{0x76, .F4},
	{0x60, .F5},
	{0x61, .F6},
	{0x62, .F7},
	{0x64, .F8},
	{0x65, .F9},
	{0x6D, .F10},
	{0x67, .F11},
	{0x6F, .F12},
	{0x69, .F13},
	{0x6B, .F14},
	{0x71, .F15},
	{0x6A, .F16},
	{0x40, .F17},
	{0x4F, .F18},
	{0x50, .F19},
	{0x5A, .F20},
	{0x73, .Home},
	{0x72, .Insert},
	{0x7B, .Left},
	{0x3A, .AltL},
	{0x3B, .ControlL},
	{0x38, .ShiftL},
	{0x37, .SuperL},
	{0x6E, .Menu},
	{0x47, .NumLock},
	{0x79, .PageDown},
	{0x74, .PageUp},
	{0x7C, .Right},
	{0x3D, .AltR},
	{0x3E, .ControlR},
	{0x3C, .ShiftR},
	{0x36, .SuperR},
	{0x31, .Space},
	{0x30, .Tab},
	{0x7E, .Up},
	{0x52, .Pad0},
	{0x53, .Pad1},
	{0x54, .Pad2},
	{0x55, .Pad3},
	{0x56, .Pad4},
	{0x57, .Pad5},
	{0x58, .Pad6},
	{0x59, .Pad7},
	{0x5B, .Pad8},
	{0x5C, .Pad9},
	{0x45, .PadPlus},
	{0x41, .PadPeriod},
	{0x4B, .PadSlash},
	{0x4C, .PadReturn},
	{0x51, .PadEqual},
	{0x43, .PadMultiply},
	{0x4E, .PadMinus},
}

platform_init_keycodes :: proc() {
	for i in 0 ..< 256 {info.keycodes[i] = .None}
	for entry in key_table {info.keycodes[entry.code] = entry.key}

	for i in int(Key.Space) ..< int(Key.Count) {
		for y in 0 ..< 256 {
			if info.keycodes[y] == Key(i) {
				info.api_keycodes[i] = u32(y)
				break
			}
		}
	}
	reset_key()
}

// ---------------------------------------------------------------------------
// Init / deinit
// ---------------------------------------------------------------------------

@(private = "file")
tracking_area_options :: u64(
	0x01 | 0x02 | 0x04 | 0x10 | 0x20 | 0x40 | 0x80 | 0x100 | 0x200 | 0x400,
)

@(private = "file")
register_view_class :: proc() -> objc.Class {
	cls := objc.objc_lookUpClass("WindView")
	if cls != nil {return cls}
	cls = objc.objc_allocateClassPair(objc.objc_lookUpClass("NSView"), "WindView", 0)
	if cls == nil {return nil}

	add_pointer_ivar(cls, "wind_window")
	add_pointer_ivar(cls, "tracking_area")

	add_method(cls, "drawRect:", view_draw_rect, "v@:{CGRect={CGPoint=dd}{CGSize=dd}}")
	add_method(cls, "wantsUpdateLayer", view_wants_update_layer, "B@:")
	add_method(cls, "updateLayer", view_update_layer, "v@:")
	add_method(cls, "viewDidChangeBackingProperties", view_did_change_backing_properties, "v@:")
	add_method(cls, "updateTrackingAreas", view_update_tracking_areas, "v@:")
	add_method(cls, "acceptsFirstResponder", view_accepts_first_responder, "B@:")
	add_method(cls, "acceptsFirstMouse:", view_accepts_first_mouse, "B@:@")
	add_method(cls, "performKeyEquivalent:", view_perform_key_equivalent, "B@:@")

	add_method(cls, "mouseDown:", view_mouse_down, "v@:@")
	add_method(cls, "rightMouseDown:", view_mouse_down, "v@:@")
	add_method(cls, "otherMouseDown:", view_mouse_down, "v@:@")
	add_method(cls, "mouseUp:", view_mouse_up, "v@:@")
	add_method(cls, "rightMouseUp:", view_mouse_up, "v@:@")
	add_method(cls, "otherMouseUp:", view_mouse_up, "v@:@")
	add_method(cls, "mouseMoved:", view_mouse_moved, "v@:@")
	add_method(cls, "mouseDragged:", view_mouse_moved, "v@:@")
	add_method(cls, "rightMouseDragged:", view_mouse_moved, "v@:@")
	add_method(cls, "otherMouseDragged:", view_mouse_moved, "v@:@")
	add_method(cls, "scrollWheel:", view_scroll_wheel, "v@:@")
	add_method(cls, "mouseEntered:", view_mouse_entered, "v@:@")
	add_method(cls, "mouseExited:", view_mouse_exited, "v@:@")
	add_method(cls, "touchesBeganWithEvent:", view_touches_began, "v@:@")
	add_method(cls, "touchesMovedWithEvent:", view_touches_moved, "v@:@")
	add_method(cls, "touchesEndedWithEvent:", view_touches_ended, "v@:@")
	add_method(cls, "touchesCancelledWithEvent:", view_touches_cancelled, "v@:@")
	add_method(cls, "tabletPoint:", view_tablet_point, "v@:@")
	add_method(cls, "tabletProximity:", view_tablet_proximity, "v@:@")
	add_method(cls, "keyDown:", view_key_down, "v@:@")
	add_method(cls, "keyUp:", view_key_up, "v@:@")
	add_method(cls, "flagsChanged:", view_flags_changed, "v@:@")

	add_method(cls, "draggingEntered:", view_dragging_entered, "Q@:@")
	add_method(cls, "draggingUpdated:", view_dragging_updated, "Q@:@")
	add_method(cls, "draggingExited:", view_dragging_exited, "v@:@")
	add_method(cls, "draggingEnded:", view_dragging_exited, "v@:@")
	add_method(cls, "prepareForDragOperation:", view_prepare_for_drag_operation, "B@:@")
	add_method(cls, "performDragOperation:", view_perform_drag_operation, "B@:@")

	objc.objc_registerClassPair(cls)
	return cls
}

@(private = "file")
register_window_class :: proc() -> objc.Class {
	cls := objc.objc_lookUpClass("WindWindow")
	if cls != nil {return cls}
	cls = objc.objc_allocateClassPair(objc.objc_lookUpClass("NSWindow"), "WindWindow", 0)
	if cls == nil {return nil}

	add_pointer_ivar(cls, "wind_window")
	add_method(cls, "canBecomeKeyWindow", window_can_become_key, "B@:")
	add_method(cls, "canBecomeMainWindow", window_can_become_main, "B@:")

	objc.objc_registerClassPair(cls)
	return cls
}

@(private = "file")
register_delegate_class :: proc() -> objc.Class {
	cls := objc.objc_lookUpClass("WindWindowDelegate")
	if cls != nil {return cls}
	cls = objc.objc_allocateClassPair(objc.objc_lookUpClass("NSObject"), "WindWindowDelegate", 0)
	if cls == nil {return nil}

	add_pointer_ivar(cls, "wind_window")
	add_method(cls, "windowDidResize:", delegate_window_did_resize, "v@:@")
	add_method(cls, "windowDidMove:", delegate_window_did_move, "v@:@")
	add_method(cls, "windowDidMiniaturize:", delegate_window_did_miniaturize, "v@:@")
	add_method(cls, "windowDidDeminiaturize:", delegate_window_did_deminiaturize, "v@:@")
	add_method(cls, "windowDidBecomeKey:", delegate_window_did_become_key, "v@:@")
	add_method(cls, "windowDidResignKey:", delegate_window_did_resign_key, "v@:@")
	add_method(cls, "windowShouldClose:", delegate_window_should_close, "B@:@")

	objc.objc_registerClassPair(cls)
	return cls
}

@(private = "file")
register_app_delegate_class :: proc() -> objc.Class {
	cls := objc.objc_lookUpClass("WindAppDelegate")
	if cls != nil {return cls}
	cls = objc.objc_allocateClassPair(objc.objc_lookUpClass("NSObject"), "WindAppDelegate", 0)
	if cls == nil {return nil}

	add_method(
		cls,
		"applicationDidChangeScreenParameters:",
		app_did_change_screen_parameters,
		"v@:@",
	)
	add_method(cls, "applicationShouldTerminate:", app_should_terminate, "Q@:@")

	objc.objc_registerClassPair(cls)
	return cls
}

platform_init :: proc(class_name: string, flags: Init_Flags) -> i32 {
	_ = class_name
	p := &info.platform

	pool := autorelease_pool()
	defer if pool != nil {ns_send(nil, pool, "drain")}

	p.app = objc.Application_sharedApplication()
	if p.app == nil {return -1}
	objc.Application_setActivationPolicy(p.app, .Regular)

	p.view_class = register_view_class()
	p.window_class = register_window_class()
	p.delegate_class = register_delegate_class()
	p.app_delegate_class = register_app_delegate_class()
	if p.view_class == nil ||
	   p.window_class == nil ||
	   p.delegate_class == nil ||
	   p.app_delegate_class == nil {
		debug_report(.Error, .ObjC_Runtime, "failed to register Objective-C classes")
		return -1
	}

	p.app_delegate = (^objc.Object)(objc.class_createInstance(p.app_delegate_class, 0))
	if p.app_delegate == nil {return -1}
	p.app_delegate = objc.init(p.app_delegate)
	ns_send(nil, p.app, "setDelegate:", p.app_delegate)
	objc.Application_finishLaunching(p.app)

	if .OpenGL in flags {
		p.gl_handle = dlopen("/System/Library/Frameworks/OpenGL.framework/OpenGL", RTLD_NOW)
	}

	return 0
}

platform_deinit :: proc() {
	p := &info.platform

	if p.app != nil {
		ns_send(nil, p.app, "setDelegate:", objc.id(nil))
		ns_send(nil, p.app, "stop:", objc.id(nil))
		p.app = nil
	}
	if p.app_delegate != nil {
		ns_send(nil, p.app_delegate, "release")
		p.app_delegate = nil
	}
	if p.gl_handle != nil {
		// The framework stays loaded for the lifetime of the process.
		p.gl_handle = nil
	}

	if info.root == nil {
		if p.view_class != nil {objc.objc_disposeClassPair(p.view_class); p.view_class = nil}
		if p.window_class != nil {objc.objc_disposeClassPair(p.window_class); p.window_class = nil}
		if p.delegate_class !=
		   nil {objc.objc_disposeClassPair(p.delegate_class); p.delegate_class = nil}
		if p.app_delegate_class !=
		   nil {objc.objc_disposeClassPair(p.app_delegate_class); p.app_delegate_class = nil}
	}

	pool := autorelease_pool()
	if pool != nil {ns_send(nil, pool, "drain")}
}

// ---------------------------------------------------------------------------
// Window lifecycle
// ---------------------------------------------------------------------------

platform_create_window :: proc(name: string, flags: Window_Flags, win: ^Window) -> ^Window {
	p := &info.platform
	if p.app == nil ||
	   p.window_class == nil ||
	   p.view_class == nil ||
	   p.delegate_class == nil {return nil}

	pool := autorelease_pool()
	defer if pool != nil {ns_send(nil, pool, "drain")}

	content_h := f64(win.h)
	rect := objc.Rect {
		origin = objc.Point {
			x = objc.Float(f64(win.x)),
			y = objc.Float(cocoa_y_transform(f64(win.y) + content_h - 1.0)),
		},
		size = objc.Size{width = objc.Float(f64(win.w)), height = objc.Float(content_h)},
	}

	mask := objc.WindowStyleMask{.Closable, .Miniaturizable}
	if .NoResize not_in flags {mask += {.Resizable}}
	if .NoBorder not_in flags {mask += {.Titled}}

	window := (^objc.Window)(objc.class_createInstance(p.window_class, 0))
	if window == nil {return nil}
	window = ns_send(
		^objc.Window,
		window,
		"initWithContentRect:styleMask:backing:defer:",
		rect,
		mask,
		objc.BackingStoreType.Buffered,
		objc.BOOL(false),
	)
	if window == nil {return nil}
	win.src.window = window
	set_window_ivar(window, win)
	ns_send(nil, window, "setReleasedWhenClosed:", objc.BOOL(false))

	title := ns_string(name)
	if title != nil {
		objc.Window_setTitle(window, title)
		ns_send(nil, title, "release")
	}

	delegate := (^objc.Object)(objc.class_createInstance(p.delegate_class, 0))
	if delegate == nil {return nil}
	delegate = objc.init(delegate)
	win.src.delegate = delegate
	set_window_ivar(delegate, win)
	ns_send(nil, window, "setDelegate:", delegate)

	ns_send(nil, window, "setAcceptsMouseMovedEvents:", objc.BOOL(true))

	if .Translucent in flags {
		ns_send(nil, window, "setOpaque:", objc.BOOL(false))
		ns_send(nil, window, "setBackgroundColor:", objc.Color_colorWithSRGBRed(0, 0, 0, 0))
	}

	if info.root == nil {
		ns_send(nil, window, "makeMainWindow")
	}

	view := (^objc.View)(objc.class_createInstance(p.view_class, 0))
	if view == nil {return nil}
	view = objc.View_initWithFrame(
		view,
		objc.Rect {
			origin = objc.Point{0, 0},
			size = objc.Size{width = objc.Float(f64(win.w)), height = objc.Float(content_h)},
		},
	)
	win.src.view = view
	set_window_ivar(view, win)

	view_update_tracking_areas(view, objc.sel_registerName("updateTrackingAreas"))
	if .Allow_DND in flags {
		register_dragged_types(view)
	}

	objc.Window_setContentView(window, view)
	objc.View_setWantsLayer(view, true)
	mac_enable_touches(view)
	ns_send(nil, window, "makeFirstResponder:", view)

	platform_window_fetch_size(win)
	win.src.x, win.src.y, win.src.w, win.src.h = win.x, win.y, win.w, win.h
	return win
}

@(private = "file")
register_dragged_types :: proc(view: ^objc.View) {
	types := [3]^objc.Object {
		objc.AT("public.url"),
		objc.AT("public.file-url"),
		objc.AT("public.utf8-plain-text"),
	}
	arr := objc.Array_initWithObjects(objc.Array_alloc(), &types[0], objc.UInteger(len(types)))
	if arr == nil {return}
	ns_send(nil, view, "registerForDraggedTypes:", arr)
	ns_send(nil, arr, "release")
}

platform_window_close :: proc(win: ^Window) {
	if win == nil {return}
	// Claim fields into locals first: callbacks may destroy win re-entrantly.
	gl_context := win.src.gl_context
	win.src.gl_context = nil
	tracking_area := win.src.tracking_area
	win.src.tracking_area = nil
	window := win.src.window
	win.src.window = nil
	view := win.src.view
	win.src.view = nil
	delegate := win.src.delegate
	win.src.delegate = nil
	metal_layer := win.src.metal_layer
	win.src.metal_layer = nil
	tracks := win.src.touches
	win.src.touches = nil
	pen_tracks := win.src.pens
	win.src.pens = nil

	mac_touch_cancel_tracks(win, tracks)
	mac_pen_cancel_tracks(win, pen_tracks)

	alive := mac_window_alive(win)
	if gl_context != nil {
		platform_delete_context_opengl(gl_context)
	}
	if tracking_area != nil {
		ns_send(nil, tracking_area, "release")
	}
	if window != nil {
		ns_send(nil, window, "orderOut:", objc.id(nil))
		ns_send(nil, window, "setDelegate:", objc.id(nil))
		if delegate != nil {
			ns_send(nil, delegate, "release")
		}
		if metal_layer != nil {
			ns_send(nil, metal_layer, "release")
		}
		if view != nil {
			ns_send(nil, view, "release")
		}
		ns_send(nil, window, "close")
		ns_send(nil, window, "release")
	}

	if alive {platform_poll_events()}
}

platform_window_show :: proc(win: ^Window) {
	window := win.src.window
	if window == nil {return}
	if .FocusOnShow in win.internal.flags {
		ns_send(nil, window, "makeKeyAndOrderFront:", objc.id(nil))
	}
	ns_send(nil, window, "orderFront:", objc.id(nil))
	ns_send(nil, window, "setIsVisible:", objc.BOOL(true))
	platform_window_fetch_size(win)
}

platform_window_hide :: proc(win: ^Window) {
	if win.src.window == nil {return}
	ns_send(nil, win.src.window, "setIsVisible:", objc.BOOL(false))
}

platform_window_move :: proc(win: ^Window, x, y: i32) {
	window := win.src.window
	if window == nil || win.src.view == nil {return}
	frame := ns_send(objc.Rect, win.src.view, "frame")
	content := objc.Rect {
		origin = objc.Point {
			x = objc.Float(f64(x)),
			y = objc.Float(cocoa_y_transform(f64(y) + f64(frame.size.height) - 1.0)),
		},
		size = frame.size,
	}
	frame = ns_send(objc.Rect, window, "frameRectForContentRect:", content)
	ns_send(nil, window, "setFrameOrigin:", objc.Point{x = frame.origin.x, y = frame.origin.y})
	platform_window_fetch_size(win)
}

platform_window_resize :: proc(win: ^Window, w, h: i32) {
	window := win.src.window
	if window == nil {return}
	frame := ns_send(objc.Rect, window, "frame")
	content := ns_send(objc.Rect, window, "contentRectForFrameRect:", frame)
	content.origin.y += content.size.height - objc.Float(f64(h))
	content.size = objc.Size {
		width  = objc.Float(f64(w)),
		height = objc.Float(f64(h)),
	}
	frame = ns_send(objc.Rect, window, "frameRectForContentRect:", content)
	ns_send(nil, window, "setFrame:display:", frame, objc.BOOL(true))
	if win.src.gl_context != nil && win.src.gl_context.ctx != nil {
		ns_send(nil, (^OpenGLContext)(win.src.gl_context.ctx), "update")
	}
	platform_window_fetch_size(win)
	update_metal_layer(win)
}

platform_window_set_aspect_ratio :: proc(win: ^Window, w, h: i32) {
	if win.src.window == nil {return}
	rw, rh := w, h
	if rw == 0 && rh == 0 {rw, rh = 1, 1}
	ns_send(
		nil,
		win.src.window,
		"setContentAspectRatio:",
		objc.Size{width = objc.Float(f64(rw)), height = objc.Float(f64(rh))},
	)
}

platform_window_set_min_size :: proc(win: ^Window, w, h: i32) {
	if win.src.window == nil {return}
	ns_send(
		nil,
		win.src.window,
		"setMinSize:",
		objc.Size{width = objc.Float(f64(w)), height = objc.Float(f64(h))},
	)
}

platform_window_set_max_size :: proc(win: ^Window, w, h: i32) {
	if win.src.window == nil {return}
	mw, mh := w, h
	if mw == 0 && mh == 0 {
		mon := platform_window_get_monitor(win)
		if mon != nil {
			mw, mh = mon.mode.w, mon.mode.h
		}
	}
	ns_send(
		nil,
		win.src.window,
		"setMaxSize:",
		objc.Size{width = objc.Float(f64(mw)), height = objc.Float(f64(mh))},
	)
}

platform_window_maximize :: proc(win: ^Window) {
	if win.src.window == nil || platform_window_is_maximized(win) {return}
	ns_send(nil, win.src.window, "zoom:", objc.id(nil))
}

platform_window_minimize :: proc(win: ^Window) {
	if win.src.window == nil {return}
	ns_send(nil, win.src.window, "miniaturize:", objc.id(nil))
}

platform_window_restore :: proc(win: ^Window) {
	if win.src.window == nil {return}
	if platform_window_is_maximized(win) {
		ns_send(nil, win.src.window, "zoom:", objc.id(nil))
	}
	ns_send(nil, win.src.window, "deminiaturize:", objc.id(nil))
	platform_window_show(win)
}

platform_window_focus :: proc(win: ^Window) {
	p := &info.platform
	if p.app == nil || win.src.window == nil {return}
	objc.Application_activateIgnoringOtherApps(p.app, true)
	ns_send(nil, win.src.window, "makeKeyWindow")
}

platform_window_raise :: proc(win: ^Window) {
	if win.src.window == nil {return}
	ns_send(nil, win.src.window, "orderFront:", objc.id(nil))
}

platform_window_set_fullscreen :: proc(win: ^Window, fullscreen: bool) {
	window := win.src.window
	if window == nil {return}

	if fullscreen {
		ns_send(nil, window, "orderFront:", objc.id(nil))
		ns_send(nil, window, "setLevel:", objc.WindowLevel.Status)
	} else {
		ns_send(nil, window, "setLevel:", objc.WindowLevel.Normal)
	}

	mask := ns_send(objc.UInteger, window, "styleMask")
	is_fullscreen := (uint(mask) & (1 << u32(objc.WindowStyleFlag.FullScreen))) != 0
	if is_fullscreen != fullscreen {
		ns_send(nil, window, "toggleFullScreen:", objc.id(nil))
	}
}

platform_window_set_floating :: proc(win: ^Window, floating: bool) {
	if win.src.window == nil {return}
	ns_send(
		nil,
		win.src.window,
		"setLevel:",
		floating ? objc.WindowLevel.Floating : objc.WindowLevel.Normal,
	)
}

platform_window_set_opacity :: proc(win: ^Window, opacity: u8) {
	window := win.src.window
	if window == nil {return}
	alpha := f64(opacity) / 255.0
	ns_send(nil, window, "setAlphaValue:", objc.Float(alpha))
	ns_send(nil, window, "setOpaque:", objc.BOOL(opacity < 255))
	if opacity > 0 {
		ns_send(
			nil,
			window,
			"setBackgroundColor:",
			objc.Color_colorWithSRGBRed(0, 0, 0, objc.Float(alpha)),
		)
	}
}

platform_window_set_border :: proc(win: ^Window, border: bool) {
	window := win.src.window
	if window == nil {return}

	mask := uint(ns_send(objc.UInteger, window, "styleMask"))
	if border {
		mask |= (1 << 0) | (1 << 1)
		mask &= ~(uint(1) << 8)
	} else {
		mask &= ~((uint(1) << 0) | (uint(1) << 1))
	}
	ns_send(nil, window, "setStyleMask:", objc.UInteger(mask))
	ns_send(nil, window, "makeFirstResponder:", win.src.view)
	platform_window_move(win, win.x, win.y)
}

platform_window_set_title :: proc(win: ^Window, name: string) {
	if win.src.window == nil {return}
	str := ns_string(name)
	if str != nil {
		objc.Window_setTitle(win.src.window, str)
		ns_send(nil, str, "release")
	}
}

platform_window_set_dnd :: proc(win: ^Window, allow: bool) {
	if win.src.view == nil {return}
	if allow {
		register_dragged_types(win.src.view)
	} else {
		ns_send(nil, win.src.view, "unregisterDraggedTypes")
	}
}

platform_window_set_mouse_passthrough :: proc(win: ^Window, passthrough: bool) {
	if win.src.window == nil {return}
	ns_send(nil, win.src.window, "setIgnoresMouseEvents:", passthrough)
}

platform_window_set_icon_ex :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	type: Icon_Flags,
) -> bool {
	_ = type
	p := &info.platform
	if p.app == nil {return false}

	if data == nil {
		ns_send(nil, p.app, "setApplicationIconImage:", objc.id(nil))
		return true
	}
	if w <= 0 || h <= 0 {return false}

	pool := autorelease_pool()
	defer if pool != nil {ns_send(nil, pool, "drain")}

	rep := objc.BitmapImageRep_initWithBitmapDataPlanes_bitmapFormat(
		objc.BitmapImageRep_alloc(),
		nil,
		objc.Integer(w),
		objc.Integer(h),
		8,
		4,
		true,
		false,
		objc.AT("NSCalibratedRGBColorSpace"),
		{.AlphaNonpremultiplied},
		objc.Integer(w * 4),
		32,
	)
	if rep == nil {return false}
	mac_copy_pixels(
		objc_bitmap_data_ptr(rep),
		int(w),
		data,
		int(w),
		int(w),
		int(h),
		.RGBA8,
		format,
		nil,
	)

	image := ns_send(
		^objc.Image,
		objc.Image_alloc(),
		"initWithSize:",
		objc.Size{width = objc.Float(f64(w)), height = objc.Float(f64(h))},
	)
	if image != nil {
		ns_send(nil, image, "addRepresentation:", rep)
		ns_send(nil, p.app, "setApplicationIconImage:", image)
		ns_send(nil, image, "release")
	}
	ns_send(nil, rep, "release")
	return true
}

@(private = "file")
objc_bitmap_data_ptr :: proc(rep: ^objc.BitmapImageRep) -> [^]u8 {
	return ([^]u8)(objc.BitmapImageRep_bitmapData(rep))
}

platform_window_fetch_size :: proc(win: ^Window) {
	if win.src.view == nil {return}
	frame := ns_send(objc.Rect, win.src.view, "frame")
	win.w = i32(frame.size.width)
	win.h = i32(frame.size.height)
}

platform_window_mouse :: proc(win: ^Window, x, y: ^i32) -> bool {
	if win.src.window == nil {return false}
	p := ns_send(objc.Point, objc.Event, "mouseLocation")
	wp := ns_send(objc.Point, win.src.window, "convertPointFromScreen:", p)
	if x != nil {x^ = i32(wp.x)}
	if y != nil {y^ = i32(f64(win.h) - f64(wp.y))}
	return true
}

platform_get_global_mouse :: proc(x, y: ^i32) -> bool {
	p := ns_send(objc.Point, objc.Event, "mouseLocation")
	if x != nil {x^ = i32(p.x)}
	if y != nil {y^ = i32(main_screen_height() - f64(p.y))}
	return true
}

platform_window_capture_mouse :: proc(win: ^Window, state: bool) {
	_ = win
	AssociateMouseAndMouseCursorPosition(state ? c.uint32_t(0) : c.uint32_t(1))
}

platform_set_raw_mouse_mode :: proc(win: ^Window, state: bool) {
	// macOS delivers relative motion through NSEvent deltas; there is no
	// separate raw input path to switch to.
	_ = win
	_ = state
}

platform_window_is_hidden :: proc(win: ^Window) -> bool {
	if win.src.window == nil {return true}
	visible := ns_send(objc.BOOL, win.src.window, "isVisible")
	return !visible && !platform_window_is_minimized(win)
}

platform_window_is_minimized :: proc(win: ^Window) -> bool {
	if win.src.window == nil {return false}
	return ns_send(objc.BOOL, win.src.window, "isMiniaturized")
}

platform_window_is_maximized :: proc(win: ^Window) -> bool {
	if win.src.window == nil {return false}
	return ns_send(objc.BOOL, win.src.window, "isZoomed")
}

platform_window_is_floating :: proc(win: ^Window) -> bool {
	if win.src.window == nil {return false}
	return int(ns_send(objc.Integer, win.src.window, "level")) > 0
}

platform_window_get_monitor :: proc(win: ^Window) -> ^Monitor {
	center_x := win.x + win.w / 2
	center_y := win.y + win.h / 2
	main_h := main_screen_height()
	for node := info.monitors.list.head; node != nil; node = node.next {
		if node.disconnected {continue}
		m := &node.mon
		mx, my, mw, mh := m.x, m.y, m.mode.w, m.mode.h
		if node.platform_id2 != 0 {
			screen := (^objc.Screen)(rawptr(uintptr(node.platform_id2)))
			frame := objc.Screen_frame(screen)
			mx = i32(frame.origin.x)
			my = i32(main_h - (f64(frame.origin.y) + f64(frame.size.height)))
			mw = i32(frame.size.width)
			mh = i32(frame.size.height)
		}
		if center_x >= mx && center_x < mx + mw && center_y >= my && center_y < my + mh {
			return m
		}
	}
	return primary_monitor()
}

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

@(private = "file")
update_mods :: proc(win: ^Window, flags: objc.UInteger) {
	f := uint(flags)
	win.internal.mod = {}
	if f & (1 << 16) != 0 {win.internal.mod += {.CapsLock}}
	if f & (1 << 17) != 0 {win.internal.mod += {.Shift}}
	if f & (1 << 18) != 0 {win.internal.mod += {.Control}}
	if f & (1 << 19) != 0 {win.internal.mod += {.Alt}}
	if f & (1 << 20) != 0 {win.internal.mod += {.Super}}
	if f & (1 << 21) != 0 {win.internal.mod += {.NumLock}}
}

@(private = "file")
modifier_bit :: proc(key: Key) -> uint {
	#partial switch key {
	case .CapsLock:
		return 1 << 16
	case .ShiftL, .ShiftR:
		return 1 << 17
	case .ControlL, .ControlR:
		return 1 << 18
	case .AltL, .AltR:
		return 1 << 19
	case .SuperL, .SuperR:
		return 1 << 20
	case:
		return 0
	}
}

@(private = "file")
mouse_button_from_number :: proc(n: uint) -> Mouse_Button {
	switch n {
	case 0:
		return .Left
	case 1:
		return .Right
	case 2:
		return .Middle
	case:
		return Mouse_Button(u8(Mouse_Button.Misc1) + u8(min(n - 3, 4)))
	}
}

// ---------------------------------------------------------------------------
// NSView callbacks
// ---------------------------------------------------------------------------

view_draw_rect :: proc "c" (self: objc.id, cmd: objc.SEL, rect: objc.Rect) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}
	x := i32(rect.origin.x)
	y := i32(f64(win.h) - f64(rect.origin.y) - f64(rect.size.height))
	window_refresh_callback(win, x, y, i32(rect.size.width), i32(rect.size.height))
}

view_wants_update_layer :: proc "c" (self: objc.id, cmd: objc.SEL) -> objc.BOOL {
	context = runtime.default_context()
	_ = self
	_ = cmd
	return true
}

view_update_layer :: proc "c" (self: objc.id, cmd: objc.SEL) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}
	window_refresh_callback(win, 0, 0, win.w, win.h)
}

view_did_change_backing_properties :: proc "c" (self: objc.id, cmd: objc.SEL) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}
	mon := platform_window_get_monitor(win)
	if mon != nil {
		scale_updated_callback(win, mon.scale_x, mon.scale_y)
	}
}

view_update_tracking_areas :: proc "c" (self: objc.id, cmd: objc.SEL) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}

	old: rawptr
	objc.object_getInstanceVariable(self, "tracking_area", &old)
	if old != nil {
		ns_send(nil, (^objc.Object)(self), "removeTrackingArea:", (^objc.Object)(old))
		ns_send(nil, (^objc.Object)(old), "release")
		objc.object_setInstanceVariable(self, "tracking_area", nil)
		win.src.tracking_area = nil
	}

	bounds := ns_send(objc.Rect, (^objc.Object)(self), "bounds")
	area := ns_send(^TrackingArea, TrackingArea, "alloc")
	area = ns_send(
		^TrackingArea,
		area,
		"initWithRect:options:owner:userInfo:",
		bounds,
		objc.UInteger(tracking_area_options),
		self,
		objc.id(nil),
	)
	if area != nil {
		ns_send(nil, (^objc.Object)(self), "addTrackingArea:", area)
		objc.object_setInstanceVariable(self, "tracking_area", rawptr(area))
		win.src.tracking_area = (^objc.Object)(area)
	}
}

view_accepts_first_responder :: proc "c" (self: objc.id, cmd: objc.SEL) -> objc.BOOL {
	context = runtime.default_context()
	_ = self
	_ = cmd
	return true
}

view_accepts_first_mouse :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) -> objc.BOOL {
	context = runtime.default_context()
	_ = self
	_ = cmd
	_ = event
	return true
}

view_perform_key_equivalent :: proc "c" (
	self: objc.id,
	cmd: objc.SEL,
	event: objc.id,
) -> objc.BOOL {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return false}

	update_mods(win, ns_send(objc.UInteger, (^objc.Event)(event), "modifierFlags"))
	key := key_from_api(u32(ns_send(c.uint16_t, (^objc.Event)(event), "keyCode")))
	repeat := is_key_down(key)

	if .Control in win.internal.mod && (key == .Tab || key == .Escape) {
		key_callback(win, key, win.internal.mod, repeat, true)
		return true
	}
	if .Super in win.internal.mod && key == .Period {
		key_callback(win, key, win.internal.mod, repeat, true)
		return true
	}
	return false
}

view_mouse_down :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}
	button := ns_send(objc.UInteger, (^objc.Event)(event), "buttonNumber")
	mouse_button_callback(win, mouse_button_from_number(uint(button)), true)
	if mac_window_alive(win) {mac_handle_pen(win, event, .Down, true)}
}

view_mouse_up :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}
	button := ns_send(objc.UInteger, (^objc.Event)(event), "buttonNumber")
	mouse_button_callback(win, mouse_button_from_number(uint(button)), false)
	if mac_window_alive(win) {mac_handle_pen(win, event, .Up, true)}
}

view_mouse_moved :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}
	p := ns_send(objc.Point, (^objc.Event)(event), "locationInWindow")
	dx := ns_send(objc.Float, (^objc.Event)(event), "deltaX")
	dy := ns_send(objc.Float, (^objc.Event)(event), "deltaY")
	mouse_motion_callback(win, i32(p.x), i32(f64(win.h) - f64(p.y)))
	raw_motion_callback(win, f32(dx), f32(dy))
	if mac_window_alive(win) {mac_handle_pen(win, event, .Move, true)}
}

view_scroll_wheel :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}
	dx := ns_send(objc.Float, (^objc.Event)(event), "scrollingDeltaX")
	dy := ns_send(objc.Float, (^objc.Event)(event), "scrollingDeltaY")
	if ns_send(objc.BOOL, (^objc.Event)(event), "hasPreciseScrollingDeltas") {
		dx *= 0.1
		dy *= 0.1
	}
	mouse_scroll_callback(win, f32(dx), f32(dy))
}

view_mouse_entered :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}
	p := ns_send(objc.Point, (^objc.Event)(event), "locationInWindow")
	mouse_notify_callback(win, i32(p.x), i32(f64(win.h) - f64(p.y)), true)
}

view_mouse_exited :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) {
	context = runtime.default_context()
	_ = cmd
	_ = event
	win := get_window_ivar(self)
	if win == nil {return}
	mouse_notify_callback(win, win.internal.last_mouse_x, win.internal.last_mouse_y, false)
}

// ---------------------------------------------------------------------------
// Trackpad touch (NSTouch via NSResponder touches*WithEvent:)
// ---------------------------------------------------------------------------
// A trackpad tap also generates mouseDown; intentionally not suppressed.

@(private = "file")
mac_enable_touches :: proc(view: ^objc.View) {
	// AppKit delivers touches* only to views that opt in via allowedTouchTypes.
	if ns_send(
		objc.BOOL,
		view,
		"respondsToSelector:",
		objc.sel_registerName("setAllowedTouchTypes:"),
	) {
		cur := ns_send(objc.UInteger, view, "allowedTouchTypes")
		ns_send(nil, view, "setAllowedTouchTypes:", cur | NS_TOUCH_TYPE_MASK_INDIRECT)
	} else if ns_send(
		objc.BOOL,
		view,
		"respondsToSelector:",
		objc.sel_registerName("setAcceptsTouchEvents:"),
	) {
		ns_send(nil, view, "setAcceptsTouchEvents:", objc.BOOL(true))
	}
}

@(private = "file")
mac_touch_identity_equal :: proc(a, b: objc.id) -> bool {
	// Identity must compare via isEqual:, not pointer equality.
	if a == nil || b == nil {return a == b}
	if a == b {return true}
	return ns_send(objc.BOOL, (^objc.Object)(a), "isEqual:", b)
}

@(private = "file")
mac_touch_identity_retain :: proc(identity: objc.id) {
	if identity != nil {ns_send(nil, (^objc.Object)(identity), "retain")}
}

@(private = "file")
mac_touch_identity_release :: proc(identity: objc.id) {
	if identity != nil {ns_send(nil, (^objc.Object)(identity), "release")}
}

@(private = "file")
mac_touch_find :: proc(win: ^Window, identity: objc.id) -> int {
	for t, i in win.src.touches {
		if mac_touch_identity_equal(t.identity, identity) {return i}
	}
	return -1
}

@(private = "file")
mac_touch_alloc_id :: proc() -> u32 {
	p := &info.platform
	id := p.next_touch_id
	if id == 0 {id = 1}
	p.next_touch_id = id + 1
	if p.next_touch_id == 0 {p.next_touch_id = 1}
	return id
}

@(private = "file")
mac_window_alive :: proc(win: ^Window) -> bool {
	if win == nil {return false}
	for w := info.root; w != nil; {
		if w == win {return true}
		w = w.next
	}
	return false
}

@(private = "file")
mac_touch_cancel_tracks :: proc(win: ^Window, tracks: [dynamic]Mac_Touch_Track) {
	for t in tracks {
		touch_callback(win, t.id, t.x, t.y, 0, .Cancel)
		if !mac_window_alive(win) {
			for tr in tracks {mac_touch_identity_release(tr.identity)}
			delete(tracks)
			return
		}
	}
	for t in tracks {mac_touch_identity_release(t.identity)}
	if tracks != nil {delete(tracks)}
}

@(private = "file")
mac_touch_cancel_all :: proc(win: ^Window) {
	if win == nil || len(win.src.touches) == 0 {return}
	tracks := win.src.touches
	win.src.touches = nil
	mac_touch_cancel_tracks(win, tracks)
}

@(private = "file")
mac_touch_point :: proc(win: ^Window, touch: ^Ns_Touch) -> (x, y: i32) {
	// normalizedPosition is trackpad-device-relative, not view-relative.
	np := ns_send(objc.Point, touch, "normalizedPosition")
	x = i32(f64(np.x) * f64(win.w))
	y = i32((1.0 - f64(np.y)) * f64(win.h))
	x = clamp(x, 0, max(win.w - 1, 0))
	y = clamp(y, 0, max(win.h - 1, 0))
	return
}

@(private = "file")
mac_handle_touches :: proc(
	self: objc.id,
	event: objc.id,
	phase: objc.UInteger,
	action: Touch_Action,
) {
	win := get_window_ivar(self)
	if win == nil || event == nil {return}
	set := ns_send(
		^objc.Object,
		(^objc.Event)(event),
		"touchesMatchingPhase:inView:",
		phase,
		self,
	)
	touches: ^objc.Object
	if set != nil {touches = ns_send(^objc.Object, set, "allObjects")}
	if touches == nil {
		if action == .Cancel {mac_touch_cancel_all(win)}
		return
	}
	count := ns_send(objc.UInteger, touches, "count")
	if action == .Cancel && count == 0 {
		mac_touch_cancel_all(win)
		return
	}
	for i in 0 ..< int(count) {
		touch_obj := ns_send(^objc.Object, touches, "objectAtIndex:", objc.UInteger(i))
		if touch_obj == nil {continue}
		touch := (^Ns_Touch)(touch_obj)
		identity := ns_send(objc.id, touch, "identity")
		if identity == nil {continue}
		x, y := mac_touch_point(win, touch)
		idx := mac_touch_find(win, identity)
		switch action {
		case .Down:
			if win.src.window == nil {continue}
			if idx >= 0 {
				win.src.touches[idx].x, win.src.touches[idx].y = x, y
			} else {
				mac_touch_identity_retain(identity)
				append(
					&win.src.touches,
					Mac_Touch_Track {
						id = mac_touch_alloc_id(),
						identity = identity,
						x = x,
						y = y,
					},
				)
				idx = len(win.src.touches) - 1
			}
			id := win.src.touches[idx].id
			touch_callback(win, id, x, y, 1, .Down)
			if !mac_window_alive(win) {return}
		case .Move:
			if idx < 0 {
				if win.src.window == nil {continue}
				mac_touch_identity_retain(identity)
				append(
					&win.src.touches,
					Mac_Touch_Track {
						id = mac_touch_alloc_id(),
						identity = identity,
						x = x,
						y = y,
					},
				)
				id := win.src.touches[len(win.src.touches) - 1].id
				touch_callback(win, id, x, y, 1, .Down)
				if !mac_window_alive(win) {return}
				continue
			}
			if win.src.touches[idx].x == x && win.src.touches[idx].y == y {continue}
			win.src.touches[idx].x, win.src.touches[idx].y = x, y
			id := win.src.touches[idx].id
			touch_callback(win, id, x, y, 1, .Move)
			if !mac_window_alive(win) {return}
		case .Up, .Cancel:
			if idx < 0 {continue}
			t := win.src.touches[idx]
			ordered_remove(&win.src.touches, idx)
			mac_touch_identity_release(t.identity)
			touch_callback(win, t.id, x, y, 0, action)
			if !mac_window_alive(win) {return}
		}
	}
}

view_touches_began :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) {
	context = runtime.default_context()
	_ = cmd
	mac_handle_touches(self, event, NS_TOUCH_PHASE_BEGAN, .Down)
}

view_touches_moved :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) {
	context = runtime.default_context()
	_ = cmd
	mac_handle_touches(
		self,
		event,
		NS_TOUCH_PHASE_MOVED | NS_TOUCH_PHASE_STATIONARY,
		.Move,
	)
}

view_touches_ended :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) {
	context = runtime.default_context()
	_ = cmd
	mac_handle_touches(self, event, NS_TOUCH_PHASE_ENDED, .Up)
}

view_touches_cancelled :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) {
	context = runtime.default_context()
	_ = cmd
	mac_handle_touches(self, event, NS_TOUCH_PHASE_CANCELLED, .Cancel)
}

// ---------------------------------------------------------------------------
// Tablet pen (mouse events with NSTabletPointEventSubtype + tabletPoint:/tabletProximity:)
// ---------------------------------------------------------------------------

@(private = "file")
mac_pen_find :: proc(win: ^Window, device: u64) -> int {
	for t, i in win.src.pens {
		if t.device == device {return i}
	}
	return -1
}

@(private = "file")
mac_pen_alloc_id :: proc() -> u32 {
	p := &info.platform
	id := p.next_pen_id
	if id == 0 {id = 1}
	p.next_pen_id = id + 1
	if p.next_pen_id == 0 {p.next_pen_id = 1}
	return id
}

@(private = "file")
mac_pen_cancel_tracks :: proc(win: ^Window, tracks: [dynamic]Mac_Pen_Track) {
	for t in tracks {
		if t.down {
			pen_callback(win, t.id, t.x, t.y, 0, 0, 0, 0, t.tool, false, .Cancel)
			if !mac_window_alive(win) {
				delete(tracks)
				return
			}
		}
		pen_callback(win, t.id, t.x, t.y, 0, 0, 0, 0, t.tool, false, .Proximity_Out)
		if !mac_window_alive(win) {
			delete(tracks)
			return
		}
	}
	if tracks != nil {delete(tracks)}
}

@(private = "file")
mac_handle_pen :: proc(win: ^Window, event: objc.id, kind: Pen_Action, check_subtype: bool) {
	if win == nil || event == nil {return}
	ev := (^objc.Event)(event)
	if check_subtype && ns_send(i16, ev, "subtype") != NS_TABLET_POINT_SUBTYPE {return}

	device := u64(ns_send(objc.UInteger, ev, "deviceID"))
	p := ns_send(objc.Point, ev, "locationInWindow")
	x := i32(p.x)
	y := i32(f64(win.h) - f64(p.y))
	pressure := clamp(ns_send(f32, ev, "pressure"), 0, 1)
	contact := (ns_send(objc.UInteger, ev, "buttonMask") & NS_PEN_TIP_MASK) != 0 || pressure > 0
	tilt := ns_send(objc.Point, ev, "tilt")
	tilt_x := clamp(f32(tilt.x) * 90, -90, 90)
	tilt_y := clamp(f32(tilt.y) * -90, -90, 90) // Linear tangent->degrees
	rotation := ns_send(f32, ev, "rotation")

	idx := mac_pen_find(win, device)
	if idx < 0 {
		if win.src.window == nil {return}
		append(
			&win.src.pens,
			Mac_Pen_Track{id = mac_pen_alloc_id(), device = device, x = x, y = y, tool = .Pen},
		)
		id := win.src.pens[len(win.src.pens) - 1].id
		pen_callback(win, id, x, y, 0, tilt_x, tilt_y, rotation, .Pen, false, .Proximity_In)
		if !mac_window_alive(win) {return}
		idx = mac_pen_find(win, device)
		if idx < 0 {return}
	}

	t := &win.src.pens[idx]
	new_down := contact
	act: Pen_Action
	switch {
	case kind == .Up && (t.down || contact):
		act = .Up
		new_down = false
	case kind == .Up:
		t.x, t.y, t.pressure = x, y, pressure
		return
	case !t.down && contact:
		act = .Down
	case t.down && !contact:
		act = .Up
	case:
		act = .Move
	}
	t.x, t.y, t.pressure, t.down = x, y, pressure, new_down
	pen_callback(win, t.id, x, y, act == .Up ? 0 : pressure, tilt_x, tilt_y, rotation, t.tool, new_down, act)
}

view_tablet_point :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}
	if mac_window_alive(win) {mac_handle_pen(win, event, .Move, false)}
}

view_tablet_proximity :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil || event == nil {return}
	ev := (^objc.Event)(event)
	device := u64(ns_send(objc.UInteger, ev, "deviceID"))
	unique := ns_send(u64, ev, "uniqueID")
	tool: Pen_Tool
	switch ns_send(objc.UInteger, ev, "pointingDeviceType") {
	case 3:
		tool = .Eraser
	case 2:
		tool = .Mouse
	case:
		tool = .Pen
	}
	p := ns_send(objc.Point, ev, "locationInWindow")
	x := i32(p.x)
	y := i32(f64(win.h) - f64(p.y))
	idx := mac_pen_find(win, device)
	if ns_send(objc.BOOL, ev, "isEnteringProximity") {
		if idx < 0 {
			if win.src.window == nil {return}
			append(
				&win.src.pens,
				Mac_Pen_Track {
					id = mac_pen_alloc_id(),
					device = device,
					unique = unique,
					x = x,
					y = y,
					tool = tool,
				},
			)
			id := win.src.pens[len(win.src.pens) - 1].id
			pen_callback(win, id, x, y, 0, 0, 0, 0, tool, false, .Proximity_In)
			return
		}
		win.src.pens[idx].tool = tool
		win.src.pens[idx].unique = unique
		return
	}
	if idx < 0 {return}
	t := win.src.pens[idx]
	ordered_remove(&win.src.pens, idx)
	if t.down {pen_callback(win, t.id, x, y, 0, 0, 0, 0, t.tool, false, .Cancel)}
	if !mac_window_alive(win) {return}
	pen_callback(win, t.id, x, y, 0, 0, 0, 0, t.tool, false, .Proximity_Out)
}

view_key_down :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}

	update_mods(win, ns_send(objc.UInteger, (^objc.Event)(event), "modifierFlags"))
	key := key_from_api(u32(ns_send(c.uint16_t, (^objc.Event)(event), "keyCode")))
	repeat := is_key_down(key)
	key_callback(win, key, win.internal.mod, repeat, true)

	chars := ns_send(^objc.String, (^objc.Event)(event), "charactersIgnoringModifiers")
	if chars == nil {return}
	str := ns_send(cstring, chars, "UTF8String")
	if str == nil {return}
	bytes := string(str)
	for len(bytes) > 0 {
		r, size := utf8.decode_rune(bytes)
		key_char_callback(win, u32(r))
		bytes = bytes[size:]
	}
}

view_key_up :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}

	update_mods(win, ns_send(objc.UInteger, (^objc.Event)(event), "modifierFlags"))
	key := key_from_api(u32(ns_send(c.uint16_t, (^objc.Event)(event), "keyCode")))
	key_callback(win, key, win.internal.mod, false, false)
}

view_flags_changed :: proc "c" (self: objc.id, cmd: objc.SEL, event: objc.id) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}

	flags := ns_send(objc.UInteger, (^objc.Event)(event), "modifierFlags")
	update_mods(win, flags)

	key := key_from_api(u32(ns_send(c.uint16_t, (^objc.Event)(event), "keyCode")))
	if key == .None {return}
	bit := modifier_bit(key)
	pressed := bit != 0 && !is_key_down(key)
	repeat := false
	key_callback(win, key, win.internal.mod, repeat, pressed)
}

// ---------------------------------------------------------------------------
// Drag and drop
// ---------------------------------------------------------------------------

@(private = "file")
drag_point :: proc(win: ^Window, sender: objc.id) -> (x, y: i32) {
	p := ns_send(objc.Point, (^objc.Object)(sender), "draggingLocation")
	return i32(p.x), i32(f64(win.h) - f64(p.y))
}

view_dragging_entered :: proc "c" (
	self: objc.id,
	cmd: objc.SEL,
	sender: objc.id,
) -> objc.UInteger {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return 0}
	x, y := drag_point(win, sender)
	data_drag_callback(win, .File, .Enter, x, y)
	return 1 // NSDragOperationCopy
}

view_dragging_updated :: proc "c" (
	self: objc.id,
	cmd: objc.SEL,
	sender: objc.id,
) -> objc.UInteger {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return 0}
	x, y := drag_point(win, sender)
	data_drag_callback(win, .File, .Move, x, y)
	return 1
}

view_dragging_exited :: proc "c" (self: objc.id, cmd: objc.SEL, sender: objc.id) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}
	x, y := drag_point(win, sender)
	data_drag_callback(win, .File, .Exit, x, y)
}

view_prepare_for_drag_operation :: proc "c" (
	self: objc.id,
	cmd: objc.SEL,
	sender: objc.id,
) -> objc.BOOL {
	context = runtime.default_context()
	_ = cmd
	_ = sender
	win := get_window_ivar(self)
	if win == nil {return false}
	return .Allow_DND in win.internal.flags
}

view_perform_drag_operation :: proc "c" (
	self: objc.id,
	cmd: objc.SEL,
	sender: objc.id,
) -> objc.BOOL {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return false}

	pb := ns_send(^objc.Object, (^objc.Object)(sender), "draggingPasteboard")
	if pb == nil {return false}
	handled := false

	types := ns_send(^objc.Object, pb, "types")
	file_type := objc.AT("NSFilenamesPboardType")
	if types != nil && ns_send(objc.BOOL, types, "containsObject:", file_type) {
		plist := ns_send(^objc.Object, pb, "propertyListForType:", file_type)
		if plist != nil {
			if ns_send(objc.BOOL, plist, "isKindOfClass:", objc.objc_lookUpClass("NSString")) {
				path := ns_send(cstring, plist, "UTF8String")
				length := ns_send(objc.UInteger, plist, "length")
				if path != nil {
					data_drop_callback(win, path, uint(length) + 1, .File)
					handled = true
				}
			} else if ns_send(
				objc.BOOL,
				plist,
				"isKindOfClass:",
				objc.objc_lookUpClass("NSArray"),
			) {
				count := ns_send(objc.UInteger, plist, "count")
				for i in 0 ..< int(count) {
					item := ns_send(^objc.Object, plist, "objectAtIndex:", objc.UInteger(i))
					if item == nil {continue}
					path := ns_send(cstring, item, "UTF8String")
					length := ns_send(objc.UInteger, item, "length")
					if path != nil {
						data_drop_callback(win, path, uint(length) + 1, .File)
						handled = true
					}
				}
			}
		}
	}

	text := ns_send(^objc.String, pb, "stringForType:", objc.AT("public.utf8-plain-text"))
	if text != nil {
		str := ns_send(cstring, text, "UTF8String")
		length := ns_send(
			objc.UInteger,
			text,
			"lengthOfBytesUsingEncoding:",
			objc.UInteger(objc.StringEncoding.UTF8),
		)
		if str != nil {
			data_drop_callback(win, str, uint(length), .Text)
			handled = true
		}
	}
	return handled
}

// ---------------------------------------------------------------------------
// NSWindow callbacks
// ---------------------------------------------------------------------------

window_can_become_key :: proc "c" (self: objc.id, cmd: objc.SEL) -> objc.BOOL {
	context = runtime.default_context()
	_ = self
	_ = cmd
	return true
}

window_can_become_main :: proc "c" (self: objc.id, cmd: objc.SEL) -> objc.BOOL {
	context = runtime.default_context()
	_ = self
	_ = cmd
	return true
}

// ---------------------------------------------------------------------------
// NSWindowDelegate callbacks
// ---------------------------------------------------------------------------

delegate_window_did_resize :: proc "c" (self: objc.id, cmd: objc.SEL, notification: objc.id) {
	context = runtime.default_context()
	_ = cmd
	_ = notification
	win := get_window_ivar(self)
	if win == nil || win.src.view == nil {return}

	frame := ns_send(objc.Rect, win.src.view, "frame")
	if frame.size.width == 0 || frame.size.height == 0 {return}
	win.w = i32(frame.size.width)
	win.h = i32(frame.size.height)
	update_metal_layer(win)

	if platform_window_is_maximized(win) {
		window_maximized_callback(win, win.x, win.y, win.w, win.h)
	} else if .Maximize in win.internal.flags {
		window_restored_callback(win, win.x, win.y, win.w, win.h)
	}
	window_resized_callback(win, win.w, win.h)
}

delegate_window_did_move :: proc "c" (self: objc.id, cmd: objc.SEL, notification: objc.id) {
	context = runtime.default_context()
	_ = cmd
	_ = notification
	win := get_window_ivar(self)
	if win == nil || win.src.window == nil {return}

	frame := ns_send(objc.Rect, win.src.window, "frame")
	content := ns_send(objc.Rect, win.src.window, "contentRectForFrameRect:", frame)
	y := cocoa_y_transform(f64(content.origin.y) + f64(content.size.height) - 1.0)
	window_moved_callback(win, i32(content.origin.x), i32(y))
}

delegate_window_did_miniaturize :: proc "c" (self: objc.id, cmd: objc.SEL, notification: objc.id) {
	context = runtime.default_context()
	_ = cmd
	_ = notification
	win := get_window_ivar(self)
	if win == nil {return}
	window_minimized_callback(win)
}

delegate_window_did_deminiaturize :: proc "c" (
	self: objc.id,
	cmd: objc.SEL,
	notification: objc.id,
) {
	context = runtime.default_context()
	_ = cmd
	_ = notification
	win := get_window_ivar(self)
	if win == nil {return}
	window_restored_callback(win, win.x, win.y, win.w, win.h)
}

delegate_window_did_become_key :: proc "c" (self: objc.id, cmd: objc.SEL, notification: objc.id) {
	context = runtime.default_context()
	_ = cmd
	_ = notification
	win := get_window_ivar(self)
	if win == nil {return}
	window_focus_callback(win, true)
}

delegate_window_did_resign_key :: proc "c" (self: objc.id, cmd: objc.SEL, notification: objc.id) {
	context = runtime.default_context()
	_ = cmd
	_ = notification
	win := get_window_ivar(self)
	if win == nil {return}
	window_focus_callback(win, false)
}

delegate_window_should_close :: proc "c" (
	self: objc.id,
	cmd: objc.SEL,
	sender: objc.id,
) -> objc.BOOL {
	context = runtime.default_context()
	_ = cmd
	_ = sender
	win := get_window_ivar(self)
	if win == nil {return true}
	window_close_callback(win)
	return false
}

// ---------------------------------------------------------------------------
// NSApplicationDelegate callbacks
// ---------------------------------------------------------------------------

app_did_change_screen_parameters :: proc "c" (
	self: objc.id,
	cmd: objc.SEL,
	notification: objc.id,
) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	_ = notification
	platform_poll_monitors()
}

app_should_terminate :: proc "c" (
	self: objc.id,
	cmd: objc.SEL,
	sender: objc.id,
) -> objc.ApplicationTerminateReply {
	context = runtime.default_context()
	_ = self
	_ = cmd
	_ = sender
	for win := info.root; win != nil; win = win.next {
		window_close_callback(win)
	}
	return .TerminateCancel
}

// ---------------------------------------------------------------------------
// Event loop
// ---------------------------------------------------------------------------

@(private = "file")
is_stop_event :: proc(e: ^objc.Event) -> bool {
	if e == nil {return false}
	t := ns_send(objc.UInteger, e, "type")
	if uint(t) != uint(objc.EventType.ApplicationDefined) {return false}
	return ns_send(i16, e, "subtype") == 1
}

platform_poll_events :: proc() {
	reset_prev_state()
	p := &info.platform
	if p.app == nil {return}

	pool := autorelease_pool()
	defer if pool != nil {ns_send(nil, pool, "drain")}

	for {
		e := objc.Application_nextEventMatchingMask(
			p.app,
			objc.EventMaskAny,
			nil,
			objc.DefaultRunLoopMode,
			true,
		)
		if e == nil {break}
		if is_stop_event(e) {
			p.stop_flag = false
			continue
		}
		objc.Application_sendEvent(p.app, e)
	}
	macos_poll_low_memory()
	poll_gamepad_events()
}

platform_wait_for_event :: proc(wait_ms: i32) {
	p := &info.platform
	if p.app == nil {return}

	if wait_ms == 0 {return}
	pool := autorelease_pool()
	defer if pool != nil {ns_send(nil, pool, "drain")}

	expiration: ^objc.Date
	if wait_ms < 0 {
		expiration = objc.Date_distantFuture()
	} else {
		expiration = objc.Date_dateWithTimeIntervalSinceNow(
			objc.TimeInterval(f64(wait_ms) / 1000.0),
		)
	}

	e := objc.Application_nextEventMatchingMask(
		p.app,
		objc.EventMaskAny,
		expiration,
		objc.DefaultRunLoopMode,
		true,
	)
	if e == nil {return}
	if is_stop_event(e) {
		p.stop_flag = false
		return
	}

	objc.Application_postEvent(p.app, e, true)
	flags := ns_send(objc.UInteger, e, "modifierFlags")
	if uint(flags) & (1 << 20) != 0 {
		key_window := objc.Application_keyWindow(p.app)
		if key_window != nil {
			ns_send(nil, key_window, "sendEvent:", e)
		}
	}
}

platform_stop_check_events :: proc() {
	p := &info.platform
	p.stop_flag = true
	if p.app == nil {return}

	e := ns_send(
		^objc.Event,
		objc.Event,
		"otherEventWithType:location:modifierFlags:timestamp:windowNumber:context:subtype:data1:data2:",
		objc.UInteger(objc.EventType.ApplicationDefined),
		objc.Point{0, 0},
		objc.UInteger(0),
		f64(0),
		objc.Integer(0),
		objc.id(nil),
		i16(1),
		objc.Integer(0),
		objc.Integer(0),
	)
	if e != nil {
		objc.Application_postEvent(p.app, e, true)
	}
}

// ---------------------------------------------------------------------------
// Clipboard
// ---------------------------------------------------------------------------

platform_write_clipboard :: proc(data: Transfer_Data) -> bool {
	if len(data.data) == 0 {return false}

	pool := autorelease_pool()
	defer if pool != nil {ns_send(nil, pool, "drain")}

	pb := ns_send(^objc.Pasteboard, objc.Pasteboard, "generalPasteboard")
	if pb == nil {return false}

	types := [1]^objc.Object{objc.AT("public.utf8-plain-text")}
	arr := objc.Array_initWithObjects(objc.Array_alloc(), &types[0], objc.UInteger(len(types)))
	if arr == nil {return false}
	defer ns_send(nil, arr, "release")
	ns_send(nil, pb, "declareTypes:owner:", arr, objc.id(nil))

	length := len(data.data)
	if length > 0 && data.data[length - 1] == 0 {length -= 1}
	str := ns_send(
		^objc.String,
		objc.String_alloc(),
		"initWithBytes:length:encoding:",
		rawptr(raw_data(data.data)),
		objc.UInteger(length),
		objc.StringEncoding.UTF8,
	)
	if str == nil {return false}
	defer ns_send(nil, str, "release")

	return ns_send(objc.BOOL, pb, "setString:forType:", str, objc.AT("public.utf8-plain-text"))
}

platform_read_clipboard :: proc(requested: Transfer_Type) -> (Transfer_Data, bool) {
	_ = requested

	pb := ns_send(^objc.Pasteboard, objc.Pasteboard, "generalPasteboard")
	if pb == nil {return {}, false}
	str := ns_send(^objc.String, pb, "stringForType:", objc.AT("public.utf8-plain-text"))
	if str == nil {return {}, false}

	length := uint(
		ns_send(
			objc.UInteger,
			str,
			"lengthOfBytesUsingEncoding:",
			objc.UInteger(objc.StringEncoding.UTF8),
		),
	)
	ptr := ns_send(cstring, str, "UTF8String")
	if ptr == nil {return {}, false}

	out := Transfer_Data {
		type = .Text,
		data = make([]u8, int(length)),
	}
	for i in 0 ..< int(length) {out.data[i] = ([^]u8)(ptr)[i]}
	return out, true
}

// ---------------------------------------------------------------------------
// Image conversion helpers
// ---------------------------------------------------------------------------

@(private = "file")
mac_read_pixel :: proc(data: [^]u8, i: int, format: Format, out: ^[4]u8) {
	switch format {
	case .RGB8:
		out[0], out[1], out[2], out[3] = data[i * 3], data[i * 3 + 1], data[i * 3 + 2], 255
	case .BGR8:
		out[0], out[1], out[2], out[3] = data[i * 3 + 2], data[i * 3 + 1], data[i * 3], 255
	case .RGBA8:
		out[0], out[1], out[2], out[3] =
			data[i * 4], data[i * 4 + 1], data[i * 4 + 2], data[i * 4 + 3]
	case .ARGB8:
		out[0], out[1], out[2], out[3] =
			data[i * 4 + 1], data[i * 4 + 2], data[i * 4 + 3], data[i * 4]
	case .BGRA8:
		out[0], out[1], out[2], out[3] =
			data[i * 4 + 2], data[i * 4 + 1], data[i * 4], data[i * 4 + 3]
	case .ABGR8:
		out[0], out[1], out[2], out[3] =
			data[i * 4 + 3], data[i * 4 + 2], data[i * 4 + 1], data[i * 4]
	case .Count:
		out^ = {0, 0, 0, 0}
	}
}

@(private = "file")
mac_write_pixel :: proc(dest: [^]u8, i: int, format: Format, px: [4]u8) {
	switch format {
	case .RGB8:
		dest[i * 3], dest[i * 3 + 1], dest[i * 3 + 2] = px[0], px[1], px[2]
	case .BGR8:
		dest[i * 3], dest[i * 3 + 1], dest[i * 3 + 2] = px[2], px[1], px[0]
	case .RGBA8:
		dest[i * 4], dest[i * 4 + 1], dest[i * 4 + 2], dest[i * 4 + 3] = px[0], px[1], px[2], px[3]
	case .ARGB8:
		dest[i * 4], dest[i * 4 + 1], dest[i * 4 + 2], dest[i * 4 + 3] = px[3], px[0], px[1], px[2]
	case .BGRA8:
		dest[i * 4], dest[i * 4 + 1], dest[i * 4 + 2], dest[i * 4 + 3] = px[2], px[1], px[0], px[3]
	case .ABGR8:
		dest[i * 4], dest[i * 4 + 1], dest[i * 4 + 2], dest[i * 4 + 3] = px[3], px[2], px[1], px[0]
	case .Count:
	}
}

@(private = "file")
mac_layout :: proc(f: Format) -> Color_Layout {
	switch f {
	case .RGB8:
		return {0, 1, 2, -1, 3}
	case .BGR8:
		return {2, 1, 0, -1, 3}
	case .RGBA8:
		return {0, 1, 2, 3, 4}
	case .ARGB8:
		return {1, 2, 3, 0, 4}
	case .BGRA8:
		return {2, 1, 0, 3, 4}
	case .ABGR8:
		return {3, 2, 1, 0, 4}
	case .Count:
		return {0, 0, 0, 0, 0}
	}
	return {0, 0, 0, 0, 0}
}

@(private = "file")
mac_copy_pixels :: proc(
	dest: [^]u8,
	dest_stride: int,
	src: []u8,
	src_stride: int,
	w, h: int,
	dest_format, src_format: Format,
	convert: Image_Convert_Func,
) {
	if dest == nil || len(src) == 0 || w <= 0 || h <= 0 {return}

	if convert != nil && dest_stride == w && src_stride == w {
		sl := mac_layout(src_format)
		dl := mac_layout(dest_format)
		convert(
			dest[:uint(w * h) * uint(dl.channels)],
			src[:uint(w * h) * uint(sl.channels)],
			sl,
			dl,
			uint(w * h),
		)
		return
	}

	for row in 0 ..< h {
		for col in 0 ..< w {
			px: [4]u8
			mac_read_pixel(raw_data(src), row * src_stride + col, src_format, &px)
			mac_write_pixel(dest, row * dest_stride + col, dest_format, px)
		}
	}
}

// ---------------------------------------------------------------------------
// Surfaces
// ---------------------------------------------------------------------------

platform_native_format :: proc() -> Format {return .RGBA8}

platform_window_create_surface_ptr :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	_ = win
	if surface == nil || w <= 0 || h <= 0 {return false}
	surface.data = data
	surface.w, surface.h = w, h
	surface.format = format
	surface.native.buffer = _alloc_bytes(uint(w * h * 4))
	if surface.native.buffer == nil {return false}
	surface.native.format = .RGBA8
	return true
}

platform_create_surface_ptr :: proc(
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	return platform_window_create_surface_ptr(info.root, data, w, h, format, surface)
}

platform_window_blit_surface :: proc(win: ^Window, surface: ^Surface) {
	if win == nil || surface == nil || win.src.view == nil {return}

	min_w := min(win.w, surface.w)
	min_h := min(win.h, surface.h)
	if min_w <= 0 || min_h <= 0 {return}

	scale := f32(1)
	mon := platform_window_get_monitor(win)
	if mon != nil {scale = mon.pixel_ratio}

	px_w := min(i32(f32(min_w) * scale), surface.w)
	px_h := min(i32(f32(min_h) * scale), surface.h)
	if px_w <= 0 || px_h <= 0 {return}

	pool := autorelease_pool()
	defer if pool != nil {ns_send(nil, pool, "drain")}

	rep := objc.BitmapImageRep_initWithBitmapDataPlanes_bitmapFormat(
		objc.BitmapImageRep_alloc(),
		nil,
		objc.Integer(px_w),
		objc.Integer(px_h),
		8,
		4,
		true,
		false,
		objc.AT("NSDeviceRGBColorSpace"),
		{.AlphaNonpremultiplied},
		objc.Integer(px_w * 4),
		32,
	)
	if rep == nil {return}
	defer ns_send(nil, rep, "release")

	mac_copy_pixels(
		objc_bitmap_data_ptr(rep),
		int(px_w),
		surface.data,
		int(surface.w),
		int(px_w),
		int(px_h),
		.RGBA8,
		surface.format,
		surface.convert_func,
	)

	image := ns_send(
		^objc.Image,
		objc.Image_alloc(),
		"initWithSize:",
		objc.Size{width = objc.Float(f64(px_w)), height = objc.Float(f64(px_h))},
	)
	if image == nil {return}
	defer ns_send(nil, image, "release")
	ns_send(nil, image, "addRepresentation:", rep)

	layer := objc.View_layer(win.src.view)
	if layer != nil {
		objc.Layer_setContents(layer, rawptr(image))
		objc.Layer_setContentsScale(layer, objc.Float(scale))
	}
}

platform_surface_free_ptr :: proc(surface: ^Surface) {
	if surface == nil {return}
	if surface.native.buffer != nil {
		free(surface.native.buffer)
		surface.native.buffer = nil
	}
	if surface.native.rep != nil {
		ns_send(nil, surface.native.rep, "release")
		surface.native.rep = nil
	}
}

// ---------------------------------------------------------------------------
// Cursor cursors
// ---------------------------------------------------------------------------

@(private = "file")
standard_cursor :: proc(icon: Cursor_Shape) -> ^objc.Cursor {
	switch icon {
	case .Normal, .Arrow, .Wait, .Progress, .Count:
		return ns_send(^objc.Cursor, objc.Cursor, "arrowCursor")
	case .Ibeam:
		return ns_send(^objc.Cursor, objc.Cursor, "IBeamCursor")
	case .Crosshair:
		return ns_send(^objc.Cursor, objc.Cursor, "crosshairCursor")
	case .PointingHand:
		return ns_send(^objc.Cursor, objc.Cursor, "pointingHandCursor")
	case .ResizeEW, .ResizeE, .ResizeW:
		return ns_send(^objc.Cursor, objc.Cursor, "resizeLeftRightCursor")
	case .ResizeNS, .ResizeN, .ResizeS:
		return ns_send(^objc.Cursor, objc.Cursor, "resizeUpDownCursor")
	case .ResizeNWSE, .ResizeNW, .ResizeSE:
		if ns_send(
			objc.BOOL,
			objc.Cursor,
			"respondsToSelector:",
			objc.sel_registerName("_windowResizeNorthWestSouthEastCursor"),
		) {
			return ns_send(^objc.Cursor, objc.Cursor, "_windowResizeNorthWestSouthEastCursor")
		}
		return ns_send(^objc.Cursor, objc.Cursor, "crosshairCursor")
	case .ResizeNESW, .ResizeNE, .ResizeSW:
		if ns_send(
			objc.BOOL,
			objc.Cursor,
			"respondsToSelector:",
			objc.sel_registerName("_windowResizeNorthEastSouthWestCursor"),
		) {
			return ns_send(^objc.Cursor, objc.Cursor, "_windowResizeNorthEastSouthWestCursor")
		}
		return ns_send(^objc.Cursor, objc.Cursor, "crosshairCursor")
	case .ResizeAll:
		return ns_send(^objc.Cursor, objc.Cursor, "openHandCursor")
	case .NotAllowed:
		return ns_send(^objc.Cursor, objc.Cursor, "operationNotAllowedCursor")
	}
	return ns_send(^objc.Cursor, objc.Cursor, "arrowCursor")
}

platform_create_cursor_standard :: proc(icon: Cursor_Shape) -> ^Cursor {
	cursor := standard_cursor(icon)
	if cursor == nil {return nil}
	ns_send(nil, cursor, "retain")
	m := new(Cursor)
	m^ = Cursor(uintptr(cursor))
	return m
}

platform_create_cursor :: proc(data: []u8, w, h: i32, format: Format) -> ^Cursor {
	if data == nil || w <= 0 || h <= 0 {return nil}

	pool := autorelease_pool()
	defer if pool != nil {ns_send(nil, pool, "drain")}

	rep := objc.BitmapImageRep_initWithBitmapDataPlanes_bitmapFormat(
		objc.BitmapImageRep_alloc(),
		nil,
		objc.Integer(w),
		objc.Integer(h),
		8,
		4,
		true,
		false,
		objc.AT("NSCalibratedRGBColorSpace"),
		{.AlphaNonpremultiplied},
		objc.Integer(w * 4),
		32,
	)
	if rep == nil {return nil}
	defer ns_send(nil, rep, "release")
	mac_copy_pixels(
		objc_bitmap_data_ptr(rep),
		int(w),
		data,
		int(w),
		int(w),
		int(h),
		.RGBA8,
		format,
		nil,
	)

	image := ns_send(
		^objc.Image,
		objc.Image_alloc(),
		"initWithSize:",
		objc.Size{width = objc.Float(f64(w)), height = objc.Float(f64(h))},
	)
	if image == nil {return nil}
	defer ns_send(nil, image, "release")
	ns_send(nil, image, "addRepresentation:", rep)

	cursor := ns_send(
		^objc.Cursor,
		objc.Cursor_alloc(),
		"initWithImage:hotSpot:",
		image,
		objc.Point{0, 0},
	)
	if cursor == nil {return nil}

	m := new(Cursor)
	m^ = Cursor(uintptr(cursor))
	return m
}

platform_free_cursor :: proc(mouse: ^Cursor) {
	if mouse == nil || mouse^ == 0 {return}
	ns_send(nil, (^objc.Cursor)(uintptr(mouse^)), "release")
	mouse^ = 0
}

platform_window_set_cursor :: proc(win: ^Window, mouse: ^Cursor) -> bool {
	if win == nil || mouse == nil || mouse^ == 0 {return false}
	DisplayShowCursor(MainDisplayID())
	ns_send(nil, (^objc.Cursor)(uintptr(mouse^)), "set")
	win.internal.mouse = mouse
	return true
}

platform_window_move_cursor :: proc(win: ^Window, x, y: i32) {
	if win == nil {return}
	WarpMouseCursorPosition(
		objc.Point{x = objc.Float(f64(win.x + x)), y = objc.Float(f64(win.y + y))},
	)
	win.internal.last_mouse_x = x
	win.internal.last_mouse_y = y
}

platform_window_set_cursor_visible :: proc(win: ^Window, show: bool) {
	_ = win
	display := MainDisplayID()
	if show {
		DisplayShowCursor(display)
	} else {
		DisplayHideCursor(display)
	}
}

platform_window_flash :: proc(win: ^Window, request: Flash_Request) {
	p := &info.platform
	if p.app == nil {return}
	if window_is_in_focus(win) && request != .Cancel {return}

	pool := autorelease_pool()
	defer if pool != nil {ns_send(nil, pool, "drain")}

	if p.flash != 0 {
		ns_send(nil, p.app, "cancelUserAttentionRequest:", p.flash)
		p.flash = 0
	}
	switch request {
	case .Cancel:
	case .Briefly:
		p.flash = ns_send(objc.Integer, p.app, "requestUserAttention:", objc.Integer(10))
	case .UntilFocused:
		p.flash = ns_send(objc.Integer, p.app, "requestUserAttention:", objc.Integer(0))
	}
}

// ---------------------------------------------------------------------------
// Monitors
// ---------------------------------------------------------------------------

@(private = "file")
display_for_screen :: proc(screen: ^objc.Screen) -> c.uint32_t {
	if screen == nil {return 0}
	desc := ns_send(^objc.Object, screen, "deviceDescription")
	if desc == nil {return 0}
	num := ns_send(^objc.Object, desc, "objectForKey:", objc.AT("NSScreenNumber"))
	if num == nil {return 0}
	return ns_send(c.uint32_t, num, "unsignedIntValue")
}

@(private = "file")
screen_for_display :: proc(display: c.uint32_t) -> ^objc.Screen {
	screens := objc.Screen_screens()
	if screens == nil {return nil}
	count := ns_send(objc.UInteger, screens, "count")
	for i in 0 ..< int(count) {
		screen := ns_send(^objc.Screen, screens, "objectAtIndex:", objc.UInteger(i))
		if display_for_screen(screen) == display {return screen}
	}
	return nil
}

@(private = "file")
mode_refresh_rate :: proc(mode: rawptr) -> f32 {
	rate := DisplayModeGetRefreshRate(mode)
	if rate > 0 {return f32(rate)}
	return 60
}

platform_poll_monitors :: proc() {
	count: c.uint32_t
	if GetActiveDisplayList(0, nil, &count) != 0 || count == 0 {return}

	displays := make([]c.uint32_t, count)
	defer delete(displays)
	if GetActiveDisplayList(count, raw_data(displays), &count) != 0 {return}

	for node := info.monitors.list.head; node != nil; node = node.next {
		node.disconnected = true
	}

	primary := MainDisplayID()
	main_h := main_screen_height()

	for i in 0 ..< int(count) {
		display := displays[i]
		node: ^Monitor_Node
		for n := info.monitors.list.head; n != nil; n = n.next {
			if n.platform_id == u64(display) {node = n; break}
		}
		is_new := false
		if node == nil {
			node = find_or_create_monitor_node()
			node.platform_id = u64(display)
			is_new = true
		}
		node.disconnected = false

		m := &node.mon
		m.node = node
		screen := screen_for_display(display)
		node.platform_id2 = screen != nil ? u64(uintptr(rawptr(screen))) : 0

		name := "MacOS"
		n := min(len(name), len(m.name) - 1)
		for j in 0 ..< n {m.name[j] = name[j]}
		m.name[n] = 0

		frame: objc.Rect
		if screen != nil {
			frame = objc.Screen_frame(screen)
		} else {
			frame = DisplayBounds(display)
		}
		m.x = i32(frame.origin.x)
		m.y = i32(main_h - (f64(frame.origin.y) + f64(frame.size.height)))

		mode := DisplayCopyDisplayMode(display)
		if mode != nil {
			m.mode.w = i32(DisplayModeGetWidth(mode))
			m.mode.h = i32(DisplayModeGetHeight(mode))
			m.mode.refresh_rate = mode_refresh_rate(mode)
			CFRelease(mode)
		} else {
			m.mode.w = i32(frame.size.width)
			m.mode.h = i32(frame.size.height)
			m.mode.refresh_rate = 60
		}
		m.mode.red, m.mode.green, m.mode.blue = 8, 8, 8

		scale := f32(1)
		if screen != nil {scale = f32(objc.Screen_backingScaleFactor(screen))}
		m.scale_x, m.scale_y, m.pixel_ratio = scale, scale, scale

		phys := DisplayScreenSize(display)
		m.phys_w = f32(phys.width) / 25.4
		m.phys_h = f32(phys.height) / 25.4

		if display == primary {
			info.monitors.primary = node
			info.platform.primary = node
		}
		if is_new && info.root != nil {
			monitor_callback(info.root, &node.mon, true)
		}
	}
	for node := info.monitors.list.head; node != nil; node = node.next {
		if !node.disconnected || node.platform_id == 0 {continue}
		if info.root != nil {
			monitor_callback(info.root, &node.mon, false)
		}
		node.platform_id = 0
		node.platform_id2 = 0
	}
}

platform_destroy_monitors :: proc() {
	node := info.monitors.list.head
	for node != nil {
		next := node.next
		if node.modes != nil {delete(node.modes[:node.mode_count])}
		free(node)
		node = next
	}
	info.monitors = {}
	info.platform.primary = nil
}

platform_monitor_workarea :: proc(mon: ^Monitor, x, y, width, height: ^i32) -> bool {
	if mon == nil || mon.node == nil {return false}
	screen := (^objc.Screen)(rawptr(uintptr(mon.node.platform_id2)))
	if screen == nil {
		if x != nil {x^ = mon.x}
		if y != nil {y^ = mon.y}
		if width != nil {width^ = mon.mode.w}
		if height != nil {height^ = mon.mode.h}
		return true
	}

	rect := objc.Screen_visibleFrame(screen)
	if x != nil {x^ = i32(rect.origin.x)}
	if y != nil {y^ = i32(main_screen_height() - (f64(rect.origin.y) + f64(rect.size.height)))}
	if width != nil {width^ = i32(rect.size.width)}
	if height != nil {height^ = i32(rect.size.height)}
	return true
}

platform_monitor_get_modes :: proc(mon: ^Monitor, count: ^int) -> [^]Monitor_Mode {
	if count != nil {count^ = 0}
	if mon == nil || mon.node == nil {return nil}

	display := c.uint32_t(mon.node.platform_id)
	all := DisplayCopyAllDisplayModes(display, nil)
	if all == nil {return nil}
	defer CFRelease(all)

	n := int(CFArrayGetCount(all))
	if n <= 0 {return nil}
	modes := make([]Monitor_Mode, n)
	for i in 0 ..< n {
		mode := CFArrayGetValueAtIndex(all, c.long(i))
		modes[i].w = i32(DisplayModeGetWidth(mode))
		modes[i].h = i32(DisplayModeGetHeight(mode))
		modes[i].refresh_rate = mode_refresh_rate(mode)
		modes[i].red, modes[i].green, modes[i].blue = 8, 8, 8
		modes[i].src = rawptr(uintptr(i + 1))
	}
	if count != nil {count^ = n}
	return raw_data(modes)
}

platform_monitor_request_mode :: proc(
	mon: ^Monitor,
	mode: ^Monitor_Mode,
	request: Mode_Requests,
) -> bool {
	if mon == nil || mon.node == nil || mode == nil {return false}
	display := c.uint32_t(mon.node.platform_id)
	all := DisplayCopyAllDisplayModes(display, nil)
	if all == nil {return false}
	defer CFRelease(all)

	n := int(CFArrayGetCount(all))
	for i in 0 ..< n {
		native := CFArrayGetValueAtIndex(all, c.long(i))
		found := Monitor_Mode {
			w            = i32(DisplayModeGetWidth(native)),
			h            = i32(DisplayModeGetHeight(native)),
			refresh_rate = mode_refresh_rate(native),
			red          = 8,
			green        = 8,
			blue         = 8,
			src          = rawptr(uintptr(i + 1)),
		}
		if !monitor_mode_matches(mode^, found, request) {continue}
		if DisplaySetDisplayMode(display, native, nil) == 0 {
			mon.mode = found
			return true
		}
	}
	return false
}

platform_monitor_set_mode :: proc(mon: ^Monitor, mode: ^Monitor_Mode) -> bool {
	if mon == nil || mon.node == nil || mode == nil {return false}
	if mode.src == nil {return platform_monitor_request_mode(mon, mode, {.All})}

	display := c.uint32_t(mon.node.platform_id)
	all := DisplayCopyAllDisplayModes(display, nil)
	if all == nil {return false}
	defer CFRelease(all)

	index := int(uintptr(mode.src)) - 1
	if index < 0 || index >= int(CFArrayGetCount(all)) {return false}
	native := CFArrayGetValueAtIndex(all, c.long(index))
	if DisplaySetDisplayMode(display, native, nil) != 0 {return false}
	mon.mode = mode^
	return true
}

platform_monitor_get_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	if mon == nil || mon.node == nil || ramp == nil {return false}
	display := c.uint32_t(mon.node.platform_id)
	size := int(DisplayGammaTableCapacity(display))
	if size <= 0 {return false}

	values := make([]f32, size * 3)
	defer delete(values)
	sample_count := c.uint32_t(size)
	if GetDisplayTransferByTable(
		   display,
		   c.uint32_t(size),
		   &values[0],
		   &values[size],
		   &values[size * 2],
		   &sample_count,
	   ) !=
	   0 {return false}

	n := int(sample_count)
	red := make([]u16, n)
	green := make([]u16, n)
	blue := make([]u16, n)
	for i in 0 ..< n {
		red[i] = u16(values[i] * 65535 + 0.5)
		green[i] = u16(values[i + n] * 65535 + 0.5)
		blue[i] = u16(values[i + n * 2] * 65535 + 0.5)
	}
	ramp.red = red
	ramp.green = green
	ramp.blue = blue
	return true
}

platform_monitor_set_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	if mon == nil || mon.node == nil || ramp == nil || len(ramp.red) == 0 {return false}
	display := c.uint32_t(mon.node.platform_id)
	n := len(ramp.red)
	values := make([]f32, n * 3)
	defer delete(values)
	for i in 0 ..< n {
		values[i] = f32(ramp.red[i]) / 65535.0
		values[i + n] = f32(ramp.green[i]) / 65535.0
		values[i + n * 2] = f32(ramp.blue[i]) / 65535.0
	}
	return(
		SetDisplayTransferByTable(
			display,
			c.uint32_t(n),
			&values[0],
			&values[n],
			&values[n * 2],
		) ==
		0 \
	)
}

platform_monitor_set_gamma :: proc(mon: ^Monitor, gamma: f32) -> bool {
	if mon == nil || mon.node == nil {return false}
	display := c.uint32_t(mon.node.platform_id)
	n := int(DisplayGammaTableCapacity(display))
	if n <= 1 {return false}

	values := make([]f32, n * 3)
	defer delete(values)
	inv := 1.0 / max(gamma, 0.01)
	for i in 0 ..< n {
		v := f32(math.pow(f32(i) / f32(n - 1), inv))
		values[i], values[i + n], values[i + n * 2] = v, v, v
	}
	return(
		SetDisplayTransferByTable(
			display,
			c.uint32_t(n),
			&values[0],
			&values[n],
			&values[n * 2],
		) ==
		0 \
	)
}

// ---------------------------------------------------------------------------
// Native accessors and platform-agnostic entry points (macOS)
// ---------------------------------------------------------------------------

is_wayland :: proc() -> bool {return false}

display_x11 :: proc() -> rawptr {return nil}
display_wayland :: proc() -> rawptr {return nil}

layer_osx :: proc() -> rawptr {
	return rawptr(ns_send(^MetalLayer, MetalLayer, "layer"))
}

/// Returns the window's CAMetalLayer, creating and attaching it to the view on
/// first use. Shared by the WebGPU and Vulkan (MoltenVK) surface code.
@(private)
window_metal_layer :: proc(win: ^Window) -> ^MetalLayer {
	if win == nil || win.src.view == nil {return nil}
	if win.src.metal_layer != nil {
		update_metal_layer(win)
		return win.src.metal_layer
	}

	layer := ns_send(^MetalLayer, MetalLayer, "layer")
	if layer == nil {return nil}
	ns_send(nil, layer, "retain")
	ns_send(nil, win.src.view, "setLayer:", layer)
	win.src.metal_layer = layer
	update_metal_layer(win)
	return layer
}

@(private = "file")
update_metal_layer :: proc(win: ^Window) {
	layer := win.src.metal_layer
	if layer == nil || win.src.view == nil {return}

	bounds := ns_send(objc.Rect, win.src.view, "bounds")
	ns_send(nil, layer, "setFrame:", bounds)
	ns_send(nil, layer, "setBounds:", bounds)

	scale := f64(1)
	if mon := platform_window_get_monitor(win); mon != nil && mon.pixel_ratio > 0 {
		scale = f64(mon.pixel_ratio)
	}
	ns_send(nil, layer, "setContentsScale:", objc.Float(scale))
	ns_send(
		nil,
		layer,
		"setDrawableSize:",
		objc.Size{width = objc.Float(f64(win.w) * scale), height = objc.Float(f64(win.h) * scale)},
	)
}

macos_move_to_resource_dir :: proc() {
	bundle := objc.Bundle_mainBundle()
	if bundle == nil {return}
	path := ns_send(^objc.String, bundle, "resourcePath")
	if path == nil {return}
	cstr := ns_send(cstring, path, "UTF8String")
	if cstr == nil {return}
	_ = os.chdir(string(cstr))
}

window_x11 :: proc(win: ^Window) -> u64 {
	_ = win
	return 0
}
window_hwnd :: proc(win: ^Window) -> rawptr {
	_ = win
	return nil
}
window_hdc :: proc(win: ^Window) -> rawptr {
	_ = win
	return nil
}
window_view_osx :: proc(win: ^Window) -> rawptr {return rawptr(win.src.view)}
window_get_window_osx :: proc(win: ^Window) -> rawptr {return rawptr(win.src.window)}
window_set_layer_osx :: proc(win: ^Window, layer: rawptr) {
	if win.src.view == nil {return}
	ns_send(nil, win.src.view, "setLayer:", layer)
}
window_wayland :: proc(win: ^Window) -> rawptr {
	_ = win
	return nil
}

@(private = "file")
keycode_for_key :: proc(key: Key) -> (u16, bool) {
	for entry in key_table {
		if entry.key == key {return u16(entry.code), true}
	}
	return 0, false
}

key_map_phys :: proc(key: Key) -> Key {
	if key == .None || key >= .Delete {return key}
	keycode, found := keycode_for_key(key)
	if !found {return key}

	source := TISCopyCurrentKeyboardLayoutInputSource()
	if source == nil {return key}
	defer CFRelease(source)

	symbol := dlsym(RTLD_DEFAULT, "kTISPropertyUnicodeKeyLayoutData")
	if symbol == nil {return key}
	property := (^rawptr)(symbol)^
	layout_data := TISGetInputSourceProperty(source, property)
	if layout_data == nil {return key}

	dead_key: u32
	chars: [4]u16
	length: uint
	status := UCKeyTranslate(
		CFDataGetBytePtr(layout_data),
		keycode,
		0, // kUCKeyActionDown
		0,
		u32(LMGetKbdType()),
		0,
		&dead_key,
		4,
		&length,
		&chars[0],
	)
	if status == 0 && length == 1 && chars[0] < 256 {
		if chars[0] == u16('\r') {return .Return}
		return Key(chars[0])
	}
	return key
}

// ---------------------------------------------------------------------------
// OpenGL (NSOpenGLContext)
// ---------------------------------------------------------------------------

NSOpenGLPFAColorSize :: u32(8)
NSOpenGLPFAAlphaSize :: u32(11)
NSOpenGLPFADepthSize :: u32(12)
NSOpenGLPFAStencilSize :: u32(13)
NSOpenGLPFAAccumSize :: u32(14)
NSOpenGLPFAAuxBuffers :: u32(7)
NSOpenGLPFADoubleBuffer :: u32(5)
NSOpenGLPFASampleBuffers :: u32(55)
NSOpenGLPFASamples :: u32(56)
NSOpenGLPFAClosestPolicy :: u32(74)
NSOpenGLPFAAccelerated :: u32(73)
NSOpenGLPFARendererID :: u32(70)
NSOpenGLPFAOpenGLProfile :: u32(99)
NSOpenGLProfileVersionLegacy :: u32(0x1000)
NSOpenGLProfileVersion3_2Core :: u32(0x3200)
NSOpenGLProfileVersion4_1Core :: u32(0x4100)
NSOpenGLContextParameterSwapInterval :: objc.Integer(222)
kCGLRendererGenericFloatID :: u32(0x00020400)

@(private = "file")
push_attrib :: proc(attribs: []u32, count: ^int, value: u32) {
	if count^ >= len(attribs) {return}
	attribs[count^] = value
	count^ += 1
}

platform_create_context_opengl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	h := hints
	if h == nil {
		d := DEFAULT_GL_HINTS
		h = &d
	}

	attribs: [64]u32
	n := 0
	color_bits := u32((h.red + h.green + h.blue + h.alpha) / 4)

	push_attrib(attribs[:], &n, NSOpenGLPFAColorSize)
	push_attrib(attribs[:], &n, color_bits)
	push_attrib(attribs[:], &n, NSOpenGLPFAAlphaSize)
	push_attrib(attribs[:], &n, u32(max(h.alpha, 0)))
	push_attrib(attribs[:], &n, NSOpenGLPFADepthSize)
	push_attrib(attribs[:], &n, u32(max(h.depth, 0)))
	push_attrib(attribs[:], &n, NSOpenGLPFAStencilSize)
	push_attrib(attribs[:], &n, u32(max(h.stencil, 0)))
	push_attrib(attribs[:], &n, NSOpenGLPFAAuxBuffers)
	push_attrib(attribs[:], &n, u32(max(h.aux_buffers, 0)))
	push_attrib(attribs[:], &n, NSOpenGLPFAClosestPolicy)

	if h.samples > 0 {
		push_attrib(attribs[:], &n, NSOpenGLPFASampleBuffers)
		push_attrib(attribs[:], &n, 1)
		push_attrib(attribs[:], &n, NSOpenGLPFASamples)
		push_attrib(attribs[:], &n, u32(h.samples))
	} else {
		push_attrib(attribs[:], &n, NSOpenGLPFASampleBuffers)
		push_attrib(attribs[:], &n, 0)
	}

	if h.double_buffer != 0 {
		push_attrib(attribs[:], &n, NSOpenGLPFADoubleBuffer)
	}

	push_attrib(attribs[:], &n, NSOpenGLPFAOpenGLProfile)
	profile := NSOpenGLProfileVersionLegacy
	if h.major >=
	   4 {profile = NSOpenGLProfileVersion4_1Core} else if h.major >= 3 {profile = NSOpenGLProfileVersion3_2Core}
	push_attrib(attribs[:], &n, profile)

	if h.major <= 2 {
		push_attrib(attribs[:], &n, NSOpenGLPFAAccumSize)
		push_attrib(
			attribs[:],
			&n,
			u32(max((h.accum_red + h.accum_green + h.accum_blue + h.accum_alpha) / 4, 0)),
		)
	}

	if h.renderer == .Software {
		push_attrib(attribs[:], &n, NSOpenGLPFARendererID)
		push_attrib(attribs[:], &n, kCGLRendererGenericFloatID)
	} else {
		push_attrib(attribs[:], &n, NSOpenGLPFAAccelerated)
	}
	push_attrib(attribs[:], &n, 0)

	format := ns_send(^OpenGLPixelFormat, OpenGLPixelFormat, "alloc")
	format = ns_send(^OpenGLPixelFormat, format, "initWithAttributes:", &attribs[0])
	if format == nil {
		debug_report(.Error, .OpenGL, "failed to create NSOpenGLPixelFormat")
		return nil
	}

	share: ^OpenGLContext = nil
	if h.share != nil {share = (^OpenGLContext)(h.share.ctx)}

	ctx := ns_send(^OpenGLContext, OpenGLContext, "alloc")
	ctx = ns_send(^OpenGLContext, ctx, "initWithFormat:shareContext:", format, share)
	if ctx == nil {
		ns_send(nil, format, "release")
		debug_report(.Error, .OpenGL, "failed to create NSOpenGLContext")
		return nil
	}

	out := new(GL_Context)
	out.kind = .OpenGL
	out.ctx = rawptr(ctx)
	out.format = rawptr(format)
	return out
}

platform_delete_context_opengl :: proc(ctx: ^GL_Context) {
	if ctx == nil {return}
	if ctx.ctx != nil {
		ns_send(nil, (^OpenGLContext)(ctx.ctx), "release")
		ctx.ctx = nil
	}
	if ctx.format != nil {
		ns_send(nil, (^OpenGLPixelFormat)(ctx.format), "release")
		ctx.format = nil
	}
	free(ctx)
}

platform_window_set_context_opengl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if win == nil {return false}
	if ctx == nil {
		if win.src.gl_context != nil && win.src.gl_context.ctx != nil {
			ns_send(nil, (^OpenGLContext)(win.src.gl_context.ctx), "clearDrawable")
		}
		win.src.gl_context = nil
		return true
	}
	if win.src.view != nil {
		ns_send(nil, (^OpenGLContext)(ctx.ctx), "setView:", win.src.view)
	}
	win.src.gl_context = ctx
	ns_send(nil, (^OpenGLContext)(ctx.ctx), "makeCurrentContext")
	return true
}

platform_window_get_context_opengl :: proc(win: ^Window) -> ^GL_Context {return win.src.gl_context}

platform_window_make_current_context_opengl :: proc(win: ^Window) {
	if win == nil || win.src.gl_context == nil || win.src.gl_context.ctx == nil {
		ns_send(nil, OpenGLContext, "clearCurrentContext")
		return
	}
	ns_send(nil, (^OpenGLContext)(win.src.gl_context.ctx), "makeCurrentContext")
}

platform_window_swap_buffers_opengl :: proc(win: ^Window) {
	if win == nil || win.src.gl_context == nil || win.src.gl_context.ctx == nil {return}
	ns_send(nil, (^OpenGLContext)(win.src.gl_context.ctx), "flushBuffer")
}

platform_get_current_context_opengl :: proc() -> rawptr {
	return rawptr(ns_send(^OpenGLContext, OpenGLContext, "currentContext"))
}

platform_get_current_surface_opengl :: proc() -> rawptr {
	ctx := ns_send(^OpenGLContext, OpenGLContext, "currentContext")
	if ctx == nil {return nil}
	return rawptr(ns_send(^objc.View, ctx, "view"))
}

platform_window_swap_interval_opengl :: proc(win: ^Window, interval: i32) {
	if win == nil || win.src.gl_context == nil || win.src.gl_context.ctx == nil {return}
	value := interval
	ns_send(
		nil,
		(^OpenGLContext)(win.src.gl_context.ctx),
		"setValues:forParameter:",
		&value,
		NSOpenGLContextParameterSwapInterval,
	)
}

platform_get_proc_address_opengl :: proc(name: cstring) -> rawptr {
	handle := info.platform.gl_handle
	if handle == nil {handle = RTLD_DEFAULT}
	return dlsym(handle, name)
}

platform_extension_supported_opengl :: proc(ext: string) -> bool {
	// macOS OpenGL does not expose an extension string through this API.
	_ = ext
	return false
}

// ---------------------------------------------------------------------------
// EGL (not available on macOS)
// ---------------------------------------------------------------------------

platform_create_context_egl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	_ = hints
	return nil
}

platform_delete_context_egl :: proc(ctx: ^GL_Context) {
	_ = ctx
}

platform_window_set_context_egl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if win == nil {return false}
	if ctx == nil {
		win.src.gl_context = nil
		return true
	}
	return false
}

platform_window_get_context_egl :: proc(win: ^Window) -> ^GL_Context {return win.src.gl_context}

platform_window_make_current_context_egl :: proc(win: ^Window) {
	_ = win
}

platform_window_swap_buffers_egl :: proc(win: ^Window) {
	_ = win
}

platform_window_swap_interval_egl :: proc(win: ^Window, interval: i32) {
	_ = win
	_ = interval
}

platform_get_display_egl :: proc() -> rawptr {return nil}
platform_get_current_context_egl :: proc() -> rawptr {return nil}
platform_get_current_surface_egl :: proc() -> rawptr {return nil}
platform_get_proc_address_egl :: proc(name: cstring) -> rawptr {
	_ = name
	return nil
}
platform_extension_supported_egl :: proc(ext: string) -> bool {
	_ = ext
	return false
}

platform_egl_context_get_source_context :: proc(ctx: ^GL_Context) -> rawptr {
	if ctx == nil {return nil}
	return ctx.egl_context
}

platform_egl_context_get_surface :: proc(ctx: ^GL_Context) -> rawptr {
	_ = ctx
	return nil
}
// ---------------------------------------------------------------------------
// Gamepads (GameController + CoreHaptics)
// ---------------------------------------------------------------------------

@(private = "file")
Mac_Haptic_Player :: struct {
	locality: ^objc.Object, // retained NSString locality
	engine:   ^objc.Object,
	player:   ^objc.Object,
}

@(private = "file")
Mac_Haptic_Cache :: struct {
	controller: ^objc.Object,
	players:    [3]Mac_Haptic_Player, // 0=leftHandle, 1=rightHandle, 2=single handles
}

@(private = "file")
mac_haptic_cache: [16]Mac_Haptic_Cache

@(private = "file")
mac_gc_msg_send_ptr: rawptr

@(private = "file")
mac_gc_msg_send :: proc() -> rawptr {
	if mac_gc_msg_send_ptr == nil {
		mac_gc_msg_send_ptr = dlsym(RTLD_DEFAULT, "objc_msgSend")
	}
	return mac_gc_msg_send_ptr
}

@(private = "file")
mac_gc_responds :: proc(obj: ^objc.Object, sel: cstring) -> bool {
	if obj == nil {return false}
	return bool(objc.respondsToSelector(obj, objc.sel_registerName(sel)))
}

@(private = "file")
mac_gc_child :: proc(obj: ^objc.Object, sel: cstring) -> ^objc.Object {
	if obj == nil || !mac_gc_responds(obj, sel) {return nil}
	ptr := mac_gc_msg_send()
	if ptr == nil {return nil}
	f := (proc "c" (recv: ^objc.Object, sel: objc.SEL) -> ^objc.Object)(ptr)
	return f(obj, objc.sel_registerName(sel))
}

@(private = "file")
mac_gc_release :: proc(obj: ^objc.Object) {
	if obj != nil {ns_send(nil, (^objc.Object)(obj), "release")}
}

@(private = "file")
mac_gc_retain :: proc(obj: ^objc.Object) -> ^objc.Object {
	if obj == nil {return nil}
	return ns_send(^objc.Object, obj, "retain")
}

@(private = "file")
mac_gc_profile :: proc(controller: ^objc.Object) -> ^objc.Object {
	if controller == nil {return nil}
	if mac_gc_responds(controller, "dualSenseGamepad") {
		profile := mac_gc_child(controller, "dualSenseGamepad")
		if profile != nil {return profile}
	}
	return mac_gc_child(controller, "extendedGamepad")
}

@(private = "file")
mac_gc_controllers :: proc() -> ^objc.Object {
	cls := objc.objc_lookUpClass("GCController")
	if cls == nil {return nil}
	if !bool(ns_send(objc.BOOL, (^objc.Object)(rawptr(cls)), "respondsToSelector:", objc.sel_registerName("controllers"))) {
		return nil
	}
	return ns_send(^objc.Object, (^objc.Object)(rawptr(cls)), "controllers")
}

@(private = "file")
mac_gc_controller_at :: proc(index: int) -> (controller: ^objc.Object, profile: ^objc.Object) {
	controllers := mac_gc_controllers()
	if controllers == nil {return nil, nil}
	count := int(ns_send(objc.UInteger, controllers, "count"))
	seen := 0
	for i in 0 ..< count {
		c := ns_send(^objc.Object, controllers, "objectAtIndex:", objc.UInteger(i))
		if c == nil {continue}
		p := mac_gc_profile(c)
		if p == nil {continue}
		if seen == index {return c, p}
		seen += 1
	}
	return nil, nil
}

@(private = "file")
mac_gc_count :: proc() -> int {
	controllers := mac_gc_controllers()
	if controllers == nil {return 0}
	count := int(ns_send(objc.UInteger, controllers, "count"))
	n := 0
	for i in 0 ..< count {
		c := ns_send(^objc.Object, controllers, "objectAtIndex:", objc.UInteger(i))
		if c != nil && mac_gc_profile(c) != nil {n += 1}
	}
	return n
}

@(private = "file")
mac_gc_pressed :: proc(profile: ^objc.Object, sel: cstring) -> bool {
	el := mac_gc_child(profile, sel)
	if el == nil || !mac_gc_responds(el, "isPressed") {return false}
	return bool(ns_send(objc.BOOL, el, "isPressed"))
}

@(private = "file")
mac_gc_axis_value :: proc(el: ^objc.Object) -> f32 {
	if el == nil || !mac_gc_responds(el, "value") {return 0}
	return f32(ns_send(f32, el, "value"))
}

@(private = "file")
mac_gc_read :: proc(profile: ^objc.Object) -> Gamepad_State {
	st: Gamepad_State
	st.connected = true
	set_btn :: proc(st: ^Gamepad_State, profile: ^objc.Object, sel: cstring, btn: Gamepad_Button) {
		if mac_gc_pressed(profile, sel) {st.buttons += {btn}}
	}
	set_btn(&st, profile, "buttonA", .A)
	set_btn(&st, profile, "buttonB", .B)
	set_btn(&st, profile, "buttonX", .X)
	set_btn(&st, profile, "buttonY", .Y)
	set_btn(&st, profile, "leftShoulder", .Left_Shoulder)
	set_btn(&st, profile, "rightShoulder", .Right_Shoulder)
	set_btn(&st, profile, "leftThumbstickButton", .Left_Thumb)
	set_btn(&st, profile, "rightThumbstickButton", .Right_Thumb)
	set_btn(&st, profile, "buttonMenu", .Start)
	set_btn(&st, profile, "buttonOptions", .Back)
	st.left_trigger = clamp(mac_gc_axis_value(mac_gc_child(profile, "leftTrigger")), 0, 1)
	st.right_trigger = clamp(mac_gc_axis_value(mac_gc_child(profile, "rightTrigger")), 0, 1)

	read_stick :: proc(profile: ^objc.Object, sel: cstring) -> (x, y: f32) {
		stick := mac_gc_child(profile, sel)
		if stick == nil {return 0, 0}
		x = clamp(mac_gc_axis_value(mac_gc_child(stick, "xAxis")), -1, 1)
		y = clamp(-mac_gc_axis_value(mac_gc_child(stick, "yAxis")), -1, 1)
		return
	}
	st.left_x, st.left_y = read_stick(profile, "leftThumbstick")
	st.right_x, st.right_y = read_stick(profile, "rightThumbstick")

	dpad := mac_gc_child(profile, "dpad")
	if dpad != nil {
		set_btn(&st, dpad, "up", .DPad_Up)
		set_btn(&st, dpad, "down", .DPad_Down)
		set_btn(&st, dpad, "left", .DPad_Left)
		set_btn(&st, dpad, "right", .DPad_Right)
	}
	return st
}

@(private = "file")
mac_gc_locality :: proc(haptics: ^objc.Object, want_const: rawptr, want_name: string) -> ^objc.Object {
	localities := mac_gc_child(haptics, "supportedLocalities")
	if localities == nil || !mac_gc_responds(localities, "objectEnumerator") {return nil}
	enumerator := ns_send(^objc.Object, localities, "objectEnumerator")
	for {
		el := ns_send(^objc.Object, enumerator, "nextObject")
		if el == nil {break}
		if want_const != nil {
			if rawptr(el) == want_const {return el}
			if mac_gc_responds(el, "isEqual:") &&
			   ns_send(objc.BOOL, el, "isEqual:", (^objc.Object)(want_const)) {
				return el
			}
		}
		name := string(ns_send(cstring, el, "UTF8String"))
		equal_ci :: proc(a: string, b: string) -> bool {
			if len(a) != len(b) {return false}
			for i in 0 ..< len(a) {
				ca, cb := a[i], b[i]
				if ca >= 'A' && ca <= 'Z' {ca += 'a' - 'A'}
				if cb >= 'A' && cb <= 'Z' {cb += 'a' - 'A'}
				if ca != cb {return false}
			}
			return true
		}
		if equal_ci(name, want_name) {return el}
	}
	return nil
}

@(private = "file")
mac_gc_supports :: proc(index: int) -> bool {
	controller, _ := mac_gc_controller_at(index)
	if controller == nil {return false}
	haptics := mac_gc_child(controller, "haptics")
	if haptics == nil {return false}
	for pair in ([?]struct{ c: rawptr, n: string }{
		{GCHapticsLocalityLeftHandle, "leftHandle"},
		{GCHapticsLocalityRightHandle, "rightHandle"},
		{GCHapticsLocalityHandles, "handles"},
		{GCHapticsLocalityDefault, "default"},
		{GCHapticsLocalityAll, "all"},
	}) {
		if mac_gc_locality(haptics, pair.c, pair.n) != nil {return true}
	}
	return false
}

@(private = "file")
mac_gc_send_intensity :: proc(player: ^objc.Object, intensity: f32) -> bool {
	cls := objc.objc_lookUpClass("CHHapticDynamicParameter")
	arr_cls := objc.objc_lookUpClass("NSMutableArray")
	if cls == nil || arr_cls == nil || !mac_gc_responds(player, "sendParameters:atTime:error:") {
		return false
	}
	param := ns_send(^objc.Object, (^objc.Object)(rawptr(cls)), "alloc")
	param = ns_send(
		^objc.Object,
		param,
		"initWithParameterID:value:relativeTime:",
		(^objc.Object)(CHHapticDynamicParameterIDHapticIntensityControl),
		intensity,
		f64(0),
	)
	if param == nil {return false}
	arr := ns_send(^objc.Object, (^objc.Object)(rawptr(arr_cls)), "alloc")
	arr = ns_send(^objc.Object, arr, "init")
	if arr == nil {
		mac_gc_release(param)
		return false
	}
	ns_send(nil, arr, "addObject:", param)
	mac_gc_release(param)
	err: rawptr
	ok := ns_send(objc.BOOL, player, "sendParameters:atTime:error:", arr, f64(0), &err)
	mac_gc_release(arr)
	return bool(ok)
}

@(private = "file")
mac_gc_make_pattern :: proc(intensity: f32) -> ^objc.Object {
	event_cls := objc.objc_lookUpClass("CHHapticEvent")
	param_cls := objc.objc_lookUpClass("CHHapticEventParameter")
	pattern_cls := objc.objc_lookUpClass("CHHapticPattern")
	arr_cls := objc.objc_lookUpClass("NSMutableArray")
	if event_cls == nil || param_cls == nil || pattern_cls == nil || arr_cls == nil {return nil}

	make_param :: proc(cls: objc.Class, id_const: rawptr, value: f32) -> ^objc.Object {
		param := ns_send(^objc.Object, (^objc.Object)(rawptr(cls)), "alloc")
		param = ns_send(
			^objc.Object,
			param,
			"initWithParameterID:value:",
			(^objc.Object)(id_const),
			value,
		)
		return param
	}
	make_array :: proc(cls: objc.Class) -> ^objc.Object {
		arr := ns_send(^objc.Object, (^objc.Object)(rawptr(cls)), "alloc")
		return ns_send(^objc.Object, arr, "init")
	}

	params := make_array(arr_cls)
	intensity_param := make_param(param_cls, CHHapticEventParameterIDHapticIntensity, intensity)
	sharpness_param := make_param(param_cls, CHHapticEventParameterIDHapticSharpness, f32(0.5))
	if intensity_param != nil {ns_send(nil, params, "addObject:", intensity_param)}
	if sharpness_param != nil {ns_send(nil, params, "addObject:", sharpness_param)}
	mac_gc_release(intensity_param)
	mac_gc_release(sharpness_param)
	if params == nil {return nil}

	event := ns_send(^objc.Object, (^objc.Object)(rawptr(event_cls)), "alloc")
	event = ns_send(
		^objc.Object,
		event,
		"initWithEventType:parameters:relativeTime:duration:",
		(^objc.Object)(CHHapticEventTypeHapticContinuous),
		params,
		f64(0),
		f64(86400),
	)
	mac_gc_release(params)
	if event == nil {return nil}

	events := make_array(arr_cls)
	empty := make_array(arr_cls)
	if events == nil || empty == nil {
		mac_gc_release(event)
		mac_gc_release(events)
		mac_gc_release(empty)
		return nil
	}
	ns_send(nil, events, "addObject:", event)
	mac_gc_release(event)

	err: rawptr
	pattern := ns_send(^objc.Object, (^objc.Object)(rawptr(pattern_cls)), "alloc")
	pattern = ns_send(^objc.Object, pattern, "initWithEvents:parameters:error:", events, empty, &err)
	mac_gc_release(events)
	mac_gc_release(empty)
	return pattern
}

@(private = "file")
mac_gc_apply_slot :: proc(
	slot: ^Mac_Haptic_Player,
	haptics: ^objc.Object,
	locality: ^objc.Object,
	intensity: f32,
	stop: bool,
) -> bool {
	if stop {
		if slot.player == nil {return true}
		return mac_gc_send_intensity(slot.player, 0)
	}
	if slot.player != nil {
		return mac_gc_send_intensity(slot.player, clamp(intensity, 0, 1))
	}
	if !mac_gc_responds(haptics, "createEngineWithLocality:") {return false}
	engine := ns_send(^objc.Object, haptics, "createEngineWithLocality:", locality)
	if engine == nil {return false}
	engine = mac_gc_retain(engine)

	err: rawptr
	started := false
	if mac_gc_responds(engine, "startAndReturnError:") {
		started = bool(ns_send(objc.BOOL, engine, "startAndReturnError:", &err))
	} else if mac_gc_responds(engine, "startWithCompletionHandler:") {
		ns_send(nil, engine, "startWithCompletionHandler:", rawptr(nil))
		started = true
	}
	if !started {
		mac_gc_release(engine)
		return false
	}

	pattern := mac_gc_make_pattern(clamp(intensity, 0, 1))
	if pattern == nil {
		mac_gc_release(engine)
		return false
	}
	player: ^objc.Object
	if mac_gc_responds(engine, "createPlayerWithPattern:error:") {
		player = ns_send(^objc.Object, engine, "createPlayerWithPattern:error:", pattern, &err)
	} else if mac_gc_responds(engine, "makePlayerWithPattern:error:") {
		player = ns_send(^objc.Object, engine, "makePlayerWithPattern:error:", pattern, &err)
	}
	mac_gc_release(pattern)
	if player == nil {
		mac_gc_release(engine)
		return false
	}
	player = mac_gc_retain(player)
	player_started := false
	if mac_gc_responds(player, "startAtTime:error:") {
		player_started = bool(ns_send(objc.BOOL, player, "startAtTime:error:", f64(0), &err))
	}
	if !player_started {
		mac_gc_release(player)
		mac_gc_release(engine)
		return false
	}
	slot.locality = mac_gc_retain(locality)
	slot.engine = engine
	slot.player = player
	return true
}

@(private = "file")
mac_gc_clear_cache :: proc(cache: ^Mac_Haptic_Cache) {
	for i in 0 ..< len(cache.players) {
		mac_gc_release(cache.players[i].player)
		mac_gc_release(cache.players[i].engine)
		mac_gc_release(cache.players[i].locality)
		cache.players[i] = {}
	}
	cache.controller = nil
}

@(private = "file")
mac_gc_apply_vibration :: proc(index: int, low, high: f32, stop: bool) -> bool {
	controller, _ := mac_gc_controller_at(index)
	if controller == nil || index < 0 || index >= len(mac_haptic_cache) {return false}
	haptics := mac_gc_child(controller, "haptics")
	if haptics == nil {return false}
	cache := &mac_haptic_cache[index]
	if cache.controller != controller {
		mac_gc_clear_cache(cache)
		cache.controller = controller
	}
	left_loc := mac_gc_locality(haptics, GCHapticsLocalityLeftHandle, "leftHandle")
	right_loc := mac_gc_locality(haptics, GCHapticsLocalityRightHandle, "rightHandle")
	if left_loc != nil && right_loc != nil {
		ok_left := mac_gc_apply_slot(&cache.players[0], haptics, left_loc, low, stop)
		ok_right := mac_gc_apply_slot(&cache.players[1], haptics, right_loc, high, stop)
		return ok_left || ok_right
	}
	for pair in ([?]struct{ c: rawptr, n: string }{
		{GCHapticsLocalityHandles, "handles"},
		{GCHapticsLocalityDefault, "default"},
		{GCHapticsLocalityAll, "all"},
	}) {
		loc := mac_gc_locality(haptics, pair.c, pair.n)
		if loc != nil {
			return mac_gc_apply_slot(&cache.players[2], haptics, loc, max(low, high), stop)
		}
	}
	return false
}

platform_gamepad_count :: proc() -> int {
	pool := autorelease_pool()
	defer if pool != nil {ns_send(nil, pool, "drain")}
	return mac_gc_count()
}

platform_gamepad_state :: proc(index: int) -> (state: Gamepad_State, ok: bool) {
	pool := autorelease_pool()
	defer if pool != nil {ns_send(nil, pool, "drain")}
	_, profile := mac_gc_controller_at(index)
	if profile == nil {return {}, false}
	return mac_gc_read(profile), true
}

platform_gamepad_supports_vibration :: proc(index: int) -> bool {
	pool := autorelease_pool()
	defer if pool != nil {ns_send(nil, pool, "drain")}
	return mac_gc_supports(index)
}

platform_gamepad_set_vibration :: proc(index: int, low, high: f32, duration_ms: u32) -> bool {
	_ = duration_ms // pattern runs until the core layer stops us
	pool := autorelease_pool()
	defer if pool != nil {ns_send(nil, pool, "drain")}
	return mac_gc_apply_vibration(index, low, high, false)
}

platform_gamepad_stop_vibration :: proc(index: int) -> bool {
	pool := autorelease_pool()
	defer if pool != nil {ns_send(nil, pool, "drain")}
	if !mac_gc_supports(index) {return false}
	return mac_gc_apply_vibration(index, 0, 0, true)
}

platform_vibrate :: proc(duration_ms: u32, strength: f32) -> bool {
	_ = duration_ms
	_ = strength
	return false
}

platform_stop_vibration :: proc() -> bool {
	return false
}

@(private = "file")
mac_low_source: rawptr
@(private = "file")
mac_low_level: u64
@(private = "file")
mac_low_active: bool
@(private = "file")
mac_low_tried: bool
@(private = "file")
mac_dispatch_source_get_data: proc "c" (source: rawptr) -> u64

@(private = "file")
macos_low_memory_handler :: proc "c" (ctx: rawptr) {
	if mac_dispatch_source_get_data != nil {
		mac_low_level = mac_dispatch_source_get_data(ctx)
	}
}

@(private = "file")
macos_poll_low_memory :: proc() {
	if !mac_low_tried {
		mac_low_tried = true
		create_src := (proc "c" (
				type: rawptr,
				handle: uintptr,
				mask: u64,
				queue: rawptr,
			) -> rawptr)(
			dlsym(RTLD_DEFAULT, "dispatch_source_create"),
		)
		set_handler := (proc "c" (source: rawptr, handler: proc "c" (ctx: rawptr), ctx: rawptr))(
			dlsym(RTLD_DEFAULT, "dispatch_source_set_event_handler_f"),
		)
		mac_dispatch_source_get_data = (proc "c" (source: rawptr) -> u64)(
			dlsym(RTLD_DEFAULT, "dispatch_source_get_data"),
		)
		resume_src := (proc "c" (object: rawptr))(dlsym(RTLD_DEFAULT, "dispatch_resume"))
		get_main_queue := (proc "c" () -> rawptr)(dlsym(RTLD_DEFAULT, "dispatch_get_main_queue"))
		type_var := dlsym(RTLD_DEFAULT, "dispatch_source_type_memory_pressure")
		if create_src == nil ||
		   set_handler == nil ||
		   mac_dispatch_source_get_data == nil ||
		   resume_src == nil ||
		   get_main_queue == nil ||
		   type_var == nil {
			return
		}
		// DISPATCH_MEMORYPRESSURE_CRITICAL (0x1) | WARN (0x2)
		src := create_src((^rawptr)(type_var)^, 0, 0x3, get_main_queue())
		if src == nil {return}
		mac_low_source = src
		set_handler(src, macos_low_memory_handler, src)
		resume_src(src)
	}
	if mac_low_source == nil {return}
	if mac_low_level & 0x3 != 0 {
		if !mac_low_active {
			mac_low_active = true
			low_memory_callback()
		}
	} else {
		mac_low_active = false
	}
}

} // ODIN_PLATFORM_SUBTARGET == .Default
