// iOS (UIKit) backend
#+build darwin

package wind

import "base:intrinsics"
import "base:runtime"
import "core:c"
import "core:math"
import "core:os"
import "core:sync"
import "core:thread"
import "core:time"
import "core:unicode/utf8"
import objc "core:sys/darwin/Foundation"

when ODIN_PLATFORM_SUBTARGET == .iPhone || ODIN_PLATFORM_SUBTARGET == .iPhoneSimulator {

// ---------------------------------------------------------------------------
// Framework declarations
// ---------------------------------------------------------------------------

foreign import libobjc "system:objc"
foreign import libsystem "system:System"
foreign import uikit "system:UIKit.framework"
foreign import gamecontroller "system:GameController.framework"
foreign import core_haptics "system:CoreHaptics.framework"
foreign import coregraphics "system:CoreGraphics.framework"
foreign import corefoundation "system:CoreFoundation.framework"
foreign import opengles "system:OpenGLES.framework"

@(private = "file")
ios_fn_lookUpClass: proc "c" (name: cstring) -> rawptr
@(private = "file")
ios_fn_selRegister: proc "c" (name: cstring) -> rawptr
@(private = "file")
ios_fn_msgSend: rawptr
@(private = "file")
ios_fn_allocateClassPair: proc "c" (superclass: rawptr, name: cstring, extra_bytes: uint) -> rawptr
@(private = "file")
ios_fn_registerClassPair: proc "c" (cls: rawptr)
@(private = "file")
ios_fn_classAddMethod: proc "c" (cls: rawptr, sel: rawptr, imp: rawptr, types: cstring) -> bool
@(private = "file")
ios_fn_classAddIvar: proc "c" (cls: rawptr, name: cstring, size: uint, alignment: u8, types: cstring) -> bool
@(private = "file")
ios_fn_getIvar: proc "c" (obj: rawptr, name: cstring, out_value: ^rawptr)
@(private = "file")
ios_fn_setIvar: proc "c" (obj: rawptr, name: cstring, value: rawptr)

@(private = "file")
ios_resolve_libobjc :: proc() {
	if ios_fn_msgSend != nil {return}
	ios_fn_lookUpClass = (proc "c" (name: cstring) -> rawptr)(dlsym(RTLD_DEFAULT_IOS, "objc_lookUpClass"))
	ios_fn_selRegister = (proc "c" (name: cstring) -> rawptr)(dlsym(RTLD_DEFAULT_IOS, "sel_registerName"))
	ios_fn_msgSend = dlsym(RTLD_DEFAULT_IOS, "objc_msgSend")
	ios_fn_allocateClassPair = (proc "c" (superclass: rawptr, name: cstring, extra_bytes: uint) -> rawptr)(dlsym(RTLD_DEFAULT_IOS, "objc_allocateClassPair"))
	ios_fn_registerClassPair = (proc "c" (cls: rawptr))(dlsym(RTLD_DEFAULT_IOS, "objc_registerClassPair"))
	ios_fn_classAddMethod = (proc "c" (cls: rawptr, sel: rawptr, imp: rawptr, types: cstring) -> bool)(dlsym(RTLD_DEFAULT_IOS, "class_addMethod"))
	ios_fn_classAddIvar = (proc "c" (cls: rawptr, name: cstring, size: uint, alignment: u8, types: cstring) -> bool)(dlsym(RTLD_DEFAULT_IOS, "class_addIvar"))
	ios_fn_getIvar = (proc "c" (obj: rawptr, name: cstring, out_value: ^rawptr))(dlsym(RTLD_DEFAULT_IOS, "object_getInstanceVariable"))
	ios_fn_setIvar = (proc "c" (obj: rawptr, name: cstring, value: rawptr))(dlsym(RTLD_DEFAULT_IOS, "object_setInstanceVariable"))
}

@(private = "file")
ios_msg_send_ptr :: proc() -> rawptr {
	ios_resolve_libobjc()
	return ios_fn_msgSend
}

@(default_calling_convention = "c")
foreign libsystem {
	dlsym  :: proc(handle: rawptr, symbol: cstring) -> rawptr ---
	dlopen :: proc(path: cstring, mode: c.int) -> rawptr ---
	exit   :: proc(code: c.int) ---
}

@(private = "file")
RTLD_DEFAULT_IOS :: rawptr(~uintptr(1))
@(private = "file")
RTLD_NOW_IOS :: c.int(2)

@(default_calling_convention = "c")
foreign uikit {
	UIApplicationMain :: proc(argc: c.int, argv: [^]cstring, principal_class_name: rawptr, delegate_class_name: rawptr) -> c.int ---
}

@(default_calling_convention = "c")
foreign core_haptics {
	CHHapticEventTypeHapticContinuous:                rawptr
	CHHapticEventParameterIDHapticIntensity:          rawptr
	CHHapticEventParameterIDHapticSharpness:          rawptr
	CHHapticDynamicParameterIDHapticIntensityControl: rawptr
}

@(default_calling_convention = "c")
foreign gamecontroller {
	GCHapticsLocalityDefault:     rawptr
	GCHapticsLocalityAll:         rawptr
	GCHapticsLocalityHandles:     rawptr
	GCHapticsLocalityLeftHandle:  rawptr
	GCHapticsLocalityRightHandle: rawptr
}

@(default_calling_convention = "c")
foreign corefoundation {
	CFDataCreate :: proc(arena: rawptr, bytes: [^]u8, length: c.long) -> rawptr ---
	CFRelease    :: proc(obj: rawptr) ---
}

@(default_calling_convention = "c")
foreign coregraphics {
	CGColorSpaceCreateDeviceRGB :: proc() -> rawptr ---
	CGColorSpaceRelease         :: proc(space: rawptr) ---
	CGDataProviderCreateWithCFData :: proc(data: rawptr) -> rawptr ---
	CGDataProviderRelease       :: proc(provider: rawptr) ---
	CGImageCreate               :: proc(width, height, bits_per_component, bits_per_pixel: c.size_t, bytes_per_row: c.size_t, space: rawptr, bitmap_info: u32, provider: rawptr, decode: rawptr, should_interpolate: i32, intent: c.int) -> rawptr ---
	CGImageRelease              :: proc(image: rawptr) ---
}

@(default_calling_convention = "c")
foreign opengles {
	glBindFramebuffer        :: proc(target: u32, framebuffer: u32) ---
	glBindRenderbuffer       :: proc(target: u32, renderbuffer: u32) ---
	glCheckFramebufferStatus :: proc(target: u32) -> u32 ---
	glDeleteFramebuffers     :: proc(count: c.int, framebuffers: [^]u32) ---
	glDeleteRenderbuffers    :: proc(count: c.int, renderbuffers: [^]u32) ---
	glFramebufferRenderbuffer :: proc(target: u32, attachment: u32, renderbuffer_target: u32, renderbuffer: u32) ---
	glGenFramebuffers        :: proc(count: c.int, framebuffers: [^]u32) ---
	glGenRenderbuffers       :: proc(count: c.int, renderbuffers: [^]u32) ---
	glRenderbufferStorage    :: proc(target: u32, internal_format: u32, width, height: c.size_t) ---
}

@(private = "file")
GL_FRAMEBUFFER :: u32(0x8D40)
@(private = "file")
GL_RENDERBUFFER :: u32(0x8D41)
@(private = "file")
GL_RGBA8 :: u32(0x8058)
@(private = "file")
GL_DEPTH_COMPONENT16 :: u32(0x81A5)
@(private = "file")
GL_COLOR_ATTACHMENT0 :: u32(0x8CE0)
@(private = "file")
GL_DEPTH_ATTACHMENT :: u32(0x8D20)
@(private = "file")
GL_FRAMEBUFFER_COMPLETE :: u32(0x8CD5)

// ---------------------------------------------------------------------------
// Objective-C send helpers
// ---------------------------------------------------------------------------

@(private = "file")
ios_selector :: proc(name: cstring) -> rawptr {
	ios_resolve_libobjc()
	return ios_fn_selRegister(name)
}

@(private = "file")
ios_class :: proc(name: cstring) -> rawptr {
	ios_resolve_libobjc()
	return ios_fn_lookUpClass(name)
}

@(private = "file")
ios_send :: proc(recv: rawptr, sel: cstring) -> rawptr {
	f := (proc "c" (recv: rawptr, sel: rawptr) -> rawptr)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel))
}

@(private = "file")
ios_send1 :: proc(recv: rawptr, sel: cstring, a: $A) -> rawptr {
	f := (proc "c" (recv: rawptr, sel: rawptr, a: A) -> rawptr)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel), a)
}

@(private = "file")
ios_send2 :: proc(recv: rawptr, sel: cstring, a: $A, b: $B) -> rawptr {
	f := (proc "c" (recv: rawptr, sel: rawptr, a: A, b: B) -> rawptr)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel), a, b)
}

@(private = "file")
ios_send3 :: proc(recv: rawptr, sel: cstring, a: $A, b: $B, c_: $C) -> rawptr {
	f := (proc "c" (recv: rawptr, sel: rawptr, a: A, b: B, c: C) -> rawptr)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel), a, b, c_)
}

@(private = "file")
ios_send_bool :: proc(recv: rawptr, sel: cstring) -> bool {
	f := (proc "c" (recv: rawptr, sel: rawptr) -> bool)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel))
}

@(private = "file")
ios_send_uint :: proc(recv: rawptr, sel: cstring) -> uint {
	f := (proc "c" (recv: rawptr, sel: rawptr) -> uint)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel))
}

@(private = "file")
ios_send_uint1 :: proc(recv: rawptr, sel: cstring, a: $A) -> uint {
	f := (proc "c" (recv: rawptr, sel: rawptr, a: A) -> uint)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel), a)
}

@(private = "file")
ios_send_int :: proc(recv: rawptr, sel: cstring) -> int {
	f := (proc "c" (recv: rawptr, sel: rawptr) -> int)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel))
}

@(private = "file")
ios_send_f64 :: proc(recv: rawptr, sel: cstring) -> f64 {
	f := (proc "c" (recv: rawptr, sel: rawptr) -> f64)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel))
}

@(private = "file")
ios_send4 :: proc(recv: rawptr, sel: cstring, a: $A, b: $B, c_: $C, d: $D) -> rawptr {
	f := (proc "c" (recv: rawptr, sel: rawptr, a: A, b: B, c: C, d: D) -> rawptr)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel), a, b, c_, d)
}

@(private = "file")
ios_send_bool1 :: proc(recv: rawptr, sel: cstring, a: $A) -> bool {
	f := (proc "c" (recv: rawptr, sel: rawptr, a: A) -> bool)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel), a)
}

@(private = "file")
ios_send_bool2 :: proc(recv: rawptr, sel: cstring, a: $A, b: $B) -> bool {
	f := (proc "c" (recv: rawptr, sel: rawptr, a: A, b: B) -> bool)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel), a, b)
}

@(private = "file")
ios_send_f32 :: proc(recv: rawptr, sel: cstring) -> f32 {
	f := (proc "c" (recv: rawptr, sel: rawptr) -> f32)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel))
}

@(private = "file")
ios_send_bool3 :: proc(recv: rawptr, sel: cstring, a: $A, b: $B, c_: $C) -> bool {
	f := (proc "c" (recv: rawptr, sel: rawptr, a: A, b: B, c: C) -> bool)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel), a, b, c_)
}

@(private = "file")
ios_responds :: proc(recv: rawptr, sel: cstring) -> bool {
	if recv == nil {return false}
	return ios_send_bool1(recv, "respondsToSelector:", ios_selector(sel))
}

@(private = "file")
ios_send_rect :: proc(recv: rawptr, sel: cstring) -> objc.Rect {
	f := (proc "c" (recv: rawptr, sel: rawptr) -> objc.Rect)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel))
}

@(private = "file")
ios_send_point :: proc(recv: rawptr, sel: cstring) -> objc.Point {
	f := (proc "c" (recv: rawptr, sel: rawptr) -> objc.Point)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel))
}

@(private = "file")
ios_send_point1 :: proc(recv: rawptr, sel: cstring, a: objc.Point) -> objc.Point {
	f := (proc "c" (recv: rawptr, sel: rawptr, a: objc.Point) -> objc.Point)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel), a)
}

@(private = "file")
ios_send_location :: proc(recv: rawptr, view: rawptr) -> objc.Point {
	f := (proc "c" (recv: rawptr, sel: rawptr, view: rawptr) -> objc.Point)(ios_msg_send_ptr())
	return f(recv, ios_selector("locationInView:"), view)
}

@(private = "file")
ios_send_f64_view :: proc(recv: rawptr, sel: cstring, view: rawptr) -> f64 {
	f := (proc "c" (recv: rawptr, sel: rawptr, view: rawptr) -> f64)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel), view)
}

@(private = "file")
ios_send_size :: proc(recv: rawptr, sel: cstring) -> objc.Size {
	f := (proc "c" (recv: rawptr, sel: rawptr) -> objc.Size)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel))
}

Edge_Inset :: struct {
	top, left, bottom, right: f64,
}

@(private = "file")
ios_send_insets :: proc(recv: rawptr, sel: cstring) -> Edge_Inset {
	f := (proc "c" (recv: rawptr, sel: rawptr) -> Edge_Inset)(ios_msg_send_ptr())
	return f(recv, ios_selector(sel))
}

@(private = "file")
ios_string :: proc(s: string) -> rawptr {
	cls := ios_class("NSString")
	if cls == nil {return nil}
	obj := ios_send(cls, "alloc")
	if obj == nil {return nil}
	return ios_send3(obj, "initWithBytes:length:encoding:", rawptr(raw_data(s)), uint(len(s)), uint(4))
}

@(private = "file")
ios_utf8 :: proc(obj: rawptr) -> cstring {
	if obj == nil {return nil}
	return (cstring)(ios_send(obj, "UTF8String"))
}

@(private = "file")
ios_pool_push :: proc() -> rawptr {
	cls := ios_class("NSAutoreleasePool")
	if cls == nil {return nil}
	obj := ios_send(cls, "alloc")
	if obj == nil {return nil}
	return ios_send(obj, "init")
}

@(private = "file")
ios_pool_drain :: proc(pool: rawptr) {
	if pool != nil {ios_send(pool, "drain")}
}

@(private = "file")
ios_add_method :: proc(
	cls: rawptr,
	selector: cstring,
	implementation: $T,
	encoding: cstring,
) where intrinsics.type_is_proc(T) {
	ios_fn_classAddMethod(cls, ios_selector(selector), auto_cast implementation, encoding)
}

@(private = "file")
ios_add_pointer_ivar :: proc(cls: rawptr, name: cstring) {
	ios_fn_classAddIvar(cls, name, c.size_t(size_of(rawptr)), 3, "^v")
}

@(private = "file")
set_window_ivar :: proc(o: rawptr, win: ^Window) {
	ios_fn_setIvar(o, "wind_window", rawptr(win))
}

@(private = "file")
get_window_ivar :: proc(o: rawptr) -> ^Window {
	p: rawptr
	ios_fn_getIvar(o, "wind_window", &p)
	return (^Window)(p)
}

// ---------------------------------------------------------------------------
// Platform types
// ---------------------------------------------------------------------------

Platform_Info :: struct {
	app_delegate:  rawptr,
	view_class:    rawptr,
	vc_class:      rawptr,
	delegate_class: rawptr,
	stop_flag:     bool,
	dnd_build:     bool,
	dnd_root:      ^Drop_Data,
	dnd_cur:       ^Drop_Data,
	events:        [dynamic]Ios_Event,
	events_mu:     sync.Mutex,
	create_mu:     sync.Mutex,
	create_cond:   sync.Cond,
	create_ready:  bool,
	create_failed: bool,
	launched:      bool,
	run_active:    bool,
}

Window_Src :: struct {
	window:          rawptr, // UIWindow*
	view:            rawptr, // WindView (UIView subclass)*
	view_controller: rawptr,
	gl_context:      ^GL_Context,
	metal_layer:     rawptr, // CAMetalLayer*
	eagl_layer:      rawptr, // CAEAGLLayer*
	hidden:          bool,
	minimized:       bool,
	maximized:       bool,
	floating:        bool,
	fullscreen:      bool,
	passthrough:     bool,
	opacity:         u8,
	min_w, min_h:    i32,
	max_w, max_h:    i32,
	pending_title:   string,
	pending_surface: ^Surface,
	cursor_shape:    Cursor_Shape,
	x, y, w, h:      i32,
}

Native_Image :: struct {
	buffer:  [^]u8,
	image:   rawptr,
	cgimage: rawptr,
	format:  Format,
}

Surface :: struct {
	data:         []u8,
	w, h:         i32,
	format:       Format,
	convert_func: Image_Convert_Func,
	native:       Native_Image,
}

@(objc_class = "CAMetalLayer")
MetalLayer :: struct {
	using _: objc.Object,
}

GL_Context_Kind :: enum u8 {
	OpenGL,
	EGL,
}

GL_Context :: struct {
	kind:              GL_Context_Kind,
	ctx:               rawptr, // EAGLContext*
	format:            rawptr,
	egl_context:       rawptr,
	eagl_layer:        rawptr,
	framebuffer:       u32,
	renderbuffer:      u32,
	depth_renderbuffer: u32,
	fb_w, fb_h:        i32,
}

// ---------------------------------------------------------------------------
// Event queue (main thread -> worker thread)
// ---------------------------------------------------------------------------

Ios_Event_Kind :: enum u8 {
	Touch,
	Pen,
	Mouse_Button,
	Mouse_Motion,
	Key,
	Key_Char,
	Focus,
	Resized,
	Refresh,
	Minimized,
	Restored,
	Low_Memory,
	Close,
	Scale,
	Monitor_Changed,
}

Ios_Event :: struct {
	kind:     Ios_Event_Kind,
	win:      ^Window,
	id:       u32,
	x, y:     i32,
	w, h:     i32,
	pressure: f32,
	tilt_x:   f32,
	tilt_y:   f32,
	rotation: f32,
	button:   Mouse_Button,
	pressed:  bool,
	action:   Touch_Action,
	pen_tool: Pen_Tool,
	pen_down: bool,
	pen_action: Pen_Action,
	key:      Key,
	mods:     Key_Modifiers,
	repeat:   bool,
	char:     u32,
	scale_x:  f32,
	scale_y:  f32,
}

@(private = "file")
ios_win: ^Window
@(private = "file")
ios_destroy_win_g: ^Window
@(private = "file")
ios_app_delegate_obj: rawptr
@(private = "file")
ios_view_class_g: rawptr
@(private = "file")
ios_vc_class_g: rawptr
@(private = "file")
ios_delegate_class_g: rawptr
@(private = "file")
ios_user_main_fn: proc()
@(private = "file")
ios_run_active_g := false
@(private = "file")
ios_status_hidden_g := false
@(private = "file")
ios_lowmem_active_g := false
@(private = "file")
ios_last_scale_g: f32 = 1
@(private = "file")
ios_insets_g: Edge_Inset
@(private = "file")
ios_mouse_x_g, ios_mouse_y_g: i32
@(private = "file")
ios_mouse_valid_g := false
@(private = "file")
ios_gl_handle_g: rawptr
@(private = "file")
ios_touch_ptrs: [16]rawptr
@(private = "file")
ios_touch_ids: [16]u32
@(private = "file")
ios_touch_pen: [16]bool
@(private = "file")
ios_touch_pen_x: [16]i32
@(private = "file")
ios_touch_pen_y: [16]i32
@(private = "file")
ios_touch_pen_tilt_x: [16]f32
@(private = "file")
ios_touch_pen_tilt_y: [16]f32
@(private = "file")
ios_touch_next_id: u32 = 1

@(private = "file")
ios_enqueue :: proc(ev: Ios_Event) {
	if info == nil {return}
	p := &info.platform
	sync.mutex_lock(&p.events_mu)
	append(&p.events, ev)
	sync.mutex_unlock(&p.events_mu)
}

@(private = "file")
ios_perform_main :: proc(selector: cstring) {
	if ios_app_delegate_obj == nil {return}
	ios_send3(
		ios_app_delegate_obj,
		"performSelectorOnMainThread:withObject:waitUntilDone:",
		ios_selector(selector),
		rawptr(nil),
		false,
	)
}

// ---------------------------------------------------------------------------
// Class registration
// ---------------------------------------------------------------------------

@(private = "file")
Ios_Range :: struct {
	location, length: uint,
}

@(private = "file")
register_ios_view_class :: proc() -> rawptr {
	if ios_view_class_g != nil {return ios_view_class_g}
	cls := ios_fn_lookUpClass("WindView")
	if cls != nil {
		ios_view_class_g = cls
		return cls
	}
	superclass := ios_class("UIView")
	if superclass == nil {return nil}
	cls = ios_fn_allocateClassPair(superclass, "WindView", 0)
	if cls == nil {return nil}

	ios_add_pointer_ivar(cls, "wind_window")

	ios_add_method(cls, "touchesBegan:withEvent:", view_touches_began, "v@:@@")
	ios_add_method(cls, "touchesMoved:withEvent:", view_touches_moved, "v@:@@")
	ios_add_method(cls, "touchesEnded:withEvent:", view_touches_ended, "v@:@@")
	ios_add_method(cls, "touchesCancelled:withEvent:", view_touches_cancelled, "v@:@@")

	ios_add_method(cls, "pressesBegan:withEvent:", view_presses_began, "v@:@@")
	ios_add_method(cls, "pressesChanged:withEvent:", view_presses_changed, "v@:@@")
	ios_add_method(cls, "pressesEnded:withEvent:", view_presses_ended, "v@:@@")
	ios_add_method(cls, "pressesCancelled:withEvent:", view_presses_ended, "v@:@@")

	ios_add_method(cls, "drawRect:", view_draw_rect, "v@:{CGRect={CGPoint=dd}{CGSize=dd}}")
	ios_add_method(cls, "layoutSubviews", view_layout_subviews, "v@:")
	ios_add_method(cls, "canBecomeFirstResponder", view_can_become_first_responder, "B@:")

	ios_add_method(cls, "insertText:", view_insert_text, "v@:@")
	ios_add_method(cls, "deleteBackward:", view_delete_backward, "v@:")
	ios_add_method(cls, "hasText", view_has_text, "B@:")
	ios_add_method(cls, "selectedTextRange", view_selected_text_range, "@@:")
	ios_add_method(cls, "markedTextRange", view_marked_text_range, "@@:")
	ios_add_method(cls, "setMarkedText:selectedRange:", view_set_marked_text, "v@:@{NSRange=QQ}")
	ios_add_method(cls, "unmarkText:", view_unmark_text, "v@:")
	ios_add_method(cls, "textInRange:withReplacement:", view_text_in_range, "B@:@@@")

	ios_add_method(cls, "layerClass", view_layer_class, "#@:")

	ios_fn_registerClassPair(cls)
	ios_view_class_g = cls
	return cls
}

@(private = "file")
register_ios_vc_class :: proc() -> rawptr {
	if ios_vc_class_g != nil {return ios_vc_class_g}
	cls := ios_fn_lookUpClass("WindViewController")
	if cls != nil {
		ios_vc_class_g = cls
		return cls
	}
	superclass := ios_class("UIViewController")
	if superclass == nil {return nil}
	cls = ios_fn_allocateClassPair(superclass, "WindViewController", 0)
	if cls == nil {return nil}
	ios_add_method(cls, "viewDidLayoutSubviews", vc_view_did_layout, "v@:")
	ios_add_method(cls, "prefersStatusBarHidden", vc_prefers_status_bar_hidden, "B@:")
	ios_add_method(cls, "prefersHomeIndicatorAutoHidden", vc_prefers_home_indicator_hidden, "B@:")
	ios_fn_registerClassPair(cls)
	ios_vc_class_g = cls
	return cls
}

@(private = "file")
register_ios_app_delegate_class :: proc() -> rawptr {
	if ios_delegate_class_g != nil {return ios_delegate_class_g}
	cls := ios_fn_lookUpClass("WindAppDelegate")
	if cls != nil {
		ios_delegate_class_g = cls
		return cls
	}
	superclass := ios_class("NSObject")
	if superclass == nil {return nil}
	cls = ios_fn_allocateClassPair(superclass, "WindAppDelegate", 0)
	if cls == nil {return nil}
	ios_add_pointer_ivar(cls, "wind_window")
	ios_add_method(cls, "application:didFinishLaunchingWithOptions:", app_did_finish_launching, "B@:@@")
	ios_add_method(cls, "applicationDidBecomeActive:", app_did_become_active, "v@:@@")
	ios_add_method(cls, "applicationWillResignActive:", app_will_resign_active, "v@:@@")
	ios_add_method(cls, "applicationDidEnterBackground:", app_did_enter_background, "v@:@@")
	ios_add_method(cls, "applicationWillEnterForeground:", app_will_enter_foreground, "v@:@@")
	ios_add_method(cls, "applicationDidReceiveMemoryWarning:", app_did_receive_memory_warning, "v@:@@")
	ios_add_method(cls, "applicationWillTerminate:", app_will_terminate, "v@:@@")
	ios_add_method(cls, "applicationDidChangeStatusBarOrientation:", app_did_change_status_bar_orientation, "v@:@@")
	ios_add_method(cls, "application:supportedInterfaceOrientationsForWindow:", app_supported_orientations, "Q@:@@")
	ios_add_method(cls, "windCreateWindow", app_wind_create_window, "v@:")
	ios_add_method(cls, "windDestroyWindow", app_wind_destroy_window, "v@:")
	ios_add_method(cls, "windShowWindow", app_wind_show_window, "v@:")
	ios_add_method(cls, "windHideWindow", app_wind_hide_window, "v@:")
	ios_add_method(cls, "windRaiseWindow", app_wind_raise_window, "v@:")
	ios_add_method(cls, "windApplyTitle", app_wind_apply_title, "v@:")
	ios_add_method(cls, "windApplyFullscreen", app_wind_apply_fullscreen, "v@:")
	ios_add_method(cls, "windApplyOpacity", app_wind_apply_opacity, "v@:")
	ios_add_method(cls, "windApplyPassthrough", app_wind_apply_passthrough, "v@:")
	ios_add_method(cls, "windApplyBlit", app_wind_apply_blit, "v@:")
	ios_fn_registerClassPair(cls)
	ios_delegate_class_g = cls
	return cls
}

@(private = "file")
register_ios_classes :: proc() -> bool {
	if register_ios_view_class() == nil {return false}
	if register_ios_vc_class() == nil {return false}
	if register_ios_app_delegate_class() == nil {return false}
	return true
}

@(private = "file")
ensure_ios_app_delegate :: proc() -> rawptr {
	if ios_app_delegate_obj != nil {return ios_app_delegate_obj}
	cls := register_ios_app_delegate_class()
	if cls == nil {return nil}
	obj := ios_send(cls, "alloc")
	if obj == nil {return nil}
	obj = ios_send(obj, "init")
	ios_app_delegate_obj = obj
	if info != nil {
		info.platform.app_delegate = obj
		info.platform.delegate_class = cls
		info.platform.view_class = ios_view_class_g
		info.platform.vc_class = ios_vc_class_g
	}
	return obj
}

// ---------------------------------------------------------------------------
// Layout (main thread)
// ---------------------------------------------------------------------------

@(private = "file")
ios_view_layout :: proc(win: ^Window, view: rawptr) {
	if win == nil || view == nil {return}
	bounds := ios_send_rect(view, "bounds")
	w := i32(bounds.size.width + 0.5)
	h := i32(bounds.size.height + 0.5)
	if w <= 0 || h <= 0 {return}

	ios_insets_g = ios_send_insets(view, "safeAreaInsets")

	scale: f32 = 1
	traits := ios_send(view, "traitCollection")
	if traits != nil {
		s := ios_send_f64(traits, "displayScale")
		if s > 0 {scale = f32(s)}
	}
	if scale != ios_last_scale_g {
		ios_last_scale_g = scale
		ios_enqueue(Ios_Event{kind = .Scale, win = win, scale_x = scale, scale_y = scale})
	}

	ios_update_metal_layer(win, bounds)

	if win.src.eagl_layer != nil {
		ios_send1(win.src.eagl_layer, "setFrame:", bounds)
	}

	if w != win.w || h != win.h {
		win.w, win.h = w, h
		win.src.w, win.src.h = w, h
		ios_enqueue(Ios_Event{kind = .Resized, win = win, w = w, h = h})
	}
}

@(private = "file")
ios_update_metal_layer :: proc(win: ^Window, bounds: objc.Rect) {
	layer := win.src.metal_layer
	if layer == nil {return}
	scale := f64(ios_last_scale_g)
	if scale <= 0 {scale = 1}
	ios_send1(layer, "setFrame:", bounds)
	ios_send1(layer, "setContentsScale:", scale)
	draw_size := objc.Size {
		width  = objc.Float(f64(win.w) * scale),
		height = objc.Float(f64(win.h) * scale),
	}
	ios_send1(layer, "setDrawableSize:", draw_size)
}

// ---------------------------------------------------------------------------
// WindView callbacks (UIResponder / UITextInput)
// ---------------------------------------------------------------------------

@(private = "file")
view_layer_class :: proc "c" (self: rawptr, cmd: rawptr) -> rawptr {
	context = runtime.default_context()
	_ = self
	_ = cmd
	return ios_class("CAMetalLayer")
}

@(private = "file")
view_can_become_first_responder :: proc "c" (self: rawptr, cmd: rawptr) -> bool {
	context = runtime.default_context()
	_ = self
	_ = cmd
	return true
}

@(private = "file")
view_draw_rect :: proc "c" (self: rawptr, cmd: rawptr, rect: objc.Rect) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}
	ios_enqueue(
		Ios_Event {
			kind = .Refresh,
			win = win,
			x = i32(rect.origin.x),
			y = i32(rect.origin.y),
			w = i32(rect.size.width),
			h = i32(rect.size.height),
		},
	)
}

@(private = "file")
view_layout_subviews :: proc "c" (self: rawptr, cmd: rawptr) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	ios_view_layout(win, self)
}

@(private = "file")
ios_touch_id_for :: proc(touch: rawptr) -> u32 {
	for ptr, i in ios_touch_ptrs {
		if ptr == touch {return ios_touch_ids[i]}
	}
	for ptr, i in ios_touch_ptrs {
		if ptr == nil {
			ios_touch_ptrs[i] = touch
			ios_touch_ids[i] = ios_touch_next_id
			ios_touch_next_id += 1
			if ios_touch_next_id == 0 {ios_touch_next_id = 1}
			return ios_touch_ids[i]
		}
	}
	return 0
}

@(private = "file")
ios_touch_clear_slot :: proc(i: int) {
	ios_touch_ptrs[i] = nil
	ios_touch_ids[i] = 0
	ios_touch_pen[i] = false
	ios_touch_pen_x[i] = 0
	ios_touch_pen_y[i] = 0
	ios_touch_pen_tilt_x[i] = 0
	ios_touch_pen_tilt_y[i] = 0
}

@(private = "file")
ios_touch_release :: proc(touch: rawptr) {
	for ptr, i in ios_touch_ptrs {
		if ptr == touch {
			ios_touch_clear_slot(i)
			return
		}
	}
}

@(private = "file")
ios_touch_clear_all :: proc() {
	ios_touch_ptrs = {}
	ios_touch_ids = {}
	ios_touch_pen = {}
	ios_touch_pen_x = {}
	ios_touch_pen_y = {}
	ios_touch_pen_tilt_x = {}
	ios_touch_pen_tilt_y = {}
}

@(private = "file")
ios_pen_track :: proc(touch: rawptr, x, y: i32, tilt_x, tilt_y: f32) {
	for ptr, i in ios_touch_ptrs {
		if ptr == touch {
			ios_touch_pen[i] = true
			ios_touch_pen_x[i] = x
			ios_touch_pen_y[i] = y
			ios_touch_pen_tilt_x[i] = tilt_x
			ios_touch_pen_tilt_y[i] = tilt_y
			return
		}
	}
}

@(private = "file")
Ios_Pen_Snapshot :: struct {
	id:         u32,
	x, y:       i32,
	tilt_x:     f32,
	tilt_y:     f32,
}

@(private = "file")
ios_window_alive :: proc(win: ^Window) -> bool {
	if win == nil {return false}
	if info == nil {return false}
	for w := info.root; w != nil; w = w.next {
		if w == win {return true}
	}
	return false
}

@(private = "file")
ios_pen_cancel_all :: proc(win: ^Window) {
	if win == nil {return}
	snap: [16]Ios_Pen_Snapshot
	n := 0
	for ptr, i in ios_touch_ptrs {
		if ptr == nil || !ios_touch_pen[i] {continue}
		snap[n] = {
			id = ios_touch_ids[i],
			x = ios_touch_pen_x[i],
			y = ios_touch_pen_y[i],
			tilt_x = ios_touch_pen_tilt_x[i],
			tilt_y = ios_touch_pen_tilt_y[i],
		}
		n += 1
		ios_touch_clear_slot(i)
	}
	for i in 0 ..< n {
		pen_callback(
			win, snap[i].id, snap[i].x, snap[i].y, 0, snap[i].tilt_x, snap[i].tilt_y, 0, .Pencil, false,
			.Cancel,
		)
		if !ios_window_alive(win) {return}
	}
}

@(private = "file")
ios_handle_touches :: proc(self: rawptr, set: rawptr, action: Touch_Action) {
	win := get_window_ivar(self)
	if win == nil || set == nil {return}
	touches := ios_send(set, "allObjects")
	if touches == nil {return}
	count := ios_send_uint(touches, "count")
	for i in 0 ..< int(count) {
		touch := ios_send1(touches, "objectAtIndex:", uint(i))
		if touch == nil {continue}
		loc := ios_send_location(touch, self)
		x := i32(loc.x)
		y := i32(loc.y)
		// UITouchType: 0 direct, 1 indirectPointer (trackpad/mouse), 2 pencil.
		ttype := ios_send_uint(touch, "type")
		if ttype == 1 {
			switch action {
			case .Down:
				ios_enqueue(Ios_Event{kind = .Mouse_Motion, win = win, x = x, y = y})
				ios_enqueue(
					Ios_Event{kind = .Mouse_Button, win = win, button = .Left, pressed = true},
				)
			case .Move:
				ios_enqueue(Ios_Event{kind = .Mouse_Motion, win = win, x = x, y = y})
			case .Up, .Cancel:
				ios_enqueue(
					Ios_Event{kind = .Mouse_Button, win = win, button = .Left, pressed = false},
				)
			}
			continue
		}
		id := ios_touch_id_for(touch)
		if ttype == 2 {
			pen_action: Pen_Action
			pen_down := false
			switch action {
			case .Down:
				pen_action = .Down
				pen_down = true
			case .Move:
				pen_action = .Move
				pen_down = true
			case .Up:
				pen_action = .Up
			case .Cancel:
				pen_action = .Cancel
			}
			pressure: f32 = 1
			max_force := ios_send_f64(touch, "maximumPossibleForce")
			if max_force > 0 {
				pressure = clamp(f32(ios_send_f64(touch, "force") / max_force), 0, 1)
			}
			if !pen_down {pressure = 0}
			// Azimuth 0 along +x, clockwise toward +y (view y down)
			azimuth := ios_send_f64_view(touch, "azimuthAngleInView:", self)
			altitude := clamp(ios_send_f64(touch, "altitudeAngle"), 0, math.PI / 2)
			tan_alt := math.tan(altitude)
			tilt_x := f32(clamp(math.to_degrees(math.atan2(math.cos(azimuth), tan_alt)), -90, 90))
			tilt_y := f32(clamp(math.to_degrees(math.atan2(math.sin(azimuth), tan_alt)), -90, 90))
			if pen_down {ios_pen_track(touch, x, y, tilt_x, tilt_y)}
			ios_enqueue(
				Ios_Event {
					kind = .Pen,
					win = win,
					id = id,
					x = x,
					y = y,
					pressure = pressure,
					tilt_x = tilt_x,
					tilt_y = tilt_y,
					pen_tool = .Pencil,
					pen_down = pen_down,
					pen_action = pen_action,
				},
			)
			if !pen_down {ios_touch_release(touch)}
			continue
		}
		ios_enqueue(
			Ios_Event{kind = .Touch, win = win, id = id, x = x, y = y, pressure = 1, action = action},
		)
		if action == .Up || action == .Cancel {ios_touch_release(touch)}
	}
}

view_touches_began :: proc "c" (self: rawptr, cmd: rawptr, touches: rawptr, event: rawptr) {
	context = runtime.default_context()
	_ = cmd
	_ = event
	ios_handle_touches(self, touches, .Down)
}
view_touches_moved :: proc "c" (self: rawptr, cmd: rawptr, touches: rawptr, event: rawptr) {
	context = runtime.default_context()
	_ = cmd
	_ = event
	ios_handle_touches(self, touches, .Move)
}
view_touches_ended :: proc "c" (self: rawptr, cmd: rawptr, touches: rawptr, event: rawptr) {
	context = runtime.default_context()
	_ = cmd
	_ = event
	ios_handle_touches(self, touches, .Up)
}
view_touches_cancelled :: proc "c" (self: rawptr, cmd: rawptr, touches: rawptr, event: rawptr) {
	context = runtime.default_context()
	_ = cmd
	_ = event
	ios_handle_touches(self, touches, .Cancel)
}

@(private = "file")
ios_mods_from_flags :: proc(flags: uint) -> Key_Modifiers {
	// UIKeyModifierFlags: CapsLock 1<<0, Shift 1<<1, Control 1<<2,
	// Alternate 1<<3, Command 1<<4.
	mods: Key_Modifiers
	if flags & (1 << 0) != 0 {mods += {.CapsLock}}
	if flags & (1 << 1) != 0 {mods += {.Shift}}
	if flags & (1 << 2) != 0 {mods += {.Control}}
	if flags & (1 << 3) != 0 {mods += {.Alt}}
	if flags & (1 << 4) != 0 {mods += {.Super}}
	return mods
}

@(private = "file")
ios_handle_presses :: proc(self: rawptr, set: rawptr, down: bool) {
	win := get_window_ivar(self)
	if win == nil || set == nil {return}
	presses := ios_send(set, "allObjects")
	if presses == nil {return}
	count := ios_send_uint(presses, "count")
	for i in 0 ..< int(count) {
		key_obj := ios_send1(presses, "objectAtIndex:", uint(i))
		if key_obj == nil {continue}
		code := ios_send_uint(key_obj, "keyCode")
		key := key_from_api(u32(code))
		mods := ios_mods_from_flags(ios_send_uint(key_obj, "modifierFlags"))
		repeat := down && info != nil && is_key_down(key)
		ios_enqueue(Ios_Event{kind = .Key, win = win, key = key, mods = mods, pressed = down, repeat = repeat})
		if down {
			chars := ios_utf8(ios_send(key_obj, "characters"))
			if chars != nil {
				bytes := string(chars)
				for len(bytes) > 0 {
					r, size := utf8.decode_rune(bytes)
					if size <= 0 {break}
					ios_enqueue(Ios_Event{kind = .Key_Char, win = win, char = u32(r)})
					bytes = bytes[size:]
				}
			}
		}
	}
}

view_presses_began :: proc "c" (self: rawptr, cmd: rawptr, presses: rawptr, event: rawptr) {
	context = runtime.default_context()
	_ = cmd
	_ = event
	ios_handle_presses(self, presses, true)
}
view_presses_changed :: proc "c" (self: rawptr, cmd: rawptr, presses: rawptr, event: rawptr) {
	context = runtime.default_context()
	_ = cmd
	_ = event
	ios_handle_presses(self, presses, true)
}
view_presses_ended :: proc "c" (self: rawptr, cmd: rawptr, presses: rawptr, event: rawptr) {
	context = runtime.default_context()
	_ = cmd
	_ = event
	ios_handle_presses(self, presses, false)
}

view_insert_text :: proc "c" (self: rawptr, cmd: rawptr, text: rawptr) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}
	cstr := ios_utf8(text)
	if cstr == nil {return}
	bytes := string(cstr)
	for len(bytes) > 0 {
		r, size := utf8.decode_rune(bytes)
		if size <= 0 {break}
		ios_enqueue(Ios_Event{kind = .Key_Char, win = win, char = u32(r)})
		bytes = bytes[size:]
	}
}
view_delete_backward :: proc "c" (self: rawptr, cmd: rawptr) {
	context = runtime.default_context()
	_ = cmd
	win := get_window_ivar(self)
	if win == nil {return}
	ios_enqueue(Ios_Event{kind = .Key, win = win, key = .BackSpace, pressed = true})
	ios_enqueue(Ios_Event{kind = .Key, win = win, key = .BackSpace, pressed = false})
}
view_has_text :: proc "c" (self: rawptr, cmd: rawptr) -> bool {
	context = runtime.default_context()
	_ = self
	_ = cmd
	return false
}
view_selected_text_range :: proc "c" (self: rawptr, cmd: rawptr) -> rawptr {
	context = runtime.default_context()
	_ = self
	_ = cmd
	return nil
}
view_marked_text_range :: proc "c" (self: rawptr, cmd: rawptr) -> rawptr {
	context = runtime.default_context()
	_ = self
	_ = cmd
	return nil
}
view_set_marked_text :: proc "c" (self: rawptr, cmd: rawptr, text: rawptr, range: Ios_Range) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	_ = text
	_ = range
}
view_unmark_text :: proc "c" (self: rawptr, cmd: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
}
view_text_in_range :: proc "c" (self: rawptr, cmd: rawptr, range: rawptr, replacement: rawptr) -> bool {
	context = runtime.default_context()
	_ = self
	_ = cmd
	_ = range
	_ = replacement
	return false
}

// ---------------------------------------------------------------------------
// UIViewController callbacks
// ---------------------------------------------------------------------------

vc_view_did_layout :: proc "c" (self: rawptr, cmd: rawptr) {
	context = runtime.default_context()
	_ = cmd
	win := ios_win
	if win != nil && win.src.view != nil {
		ios_view_layout(win, win.src.view)
	}
	_ = self
}
vc_prefers_status_bar_hidden :: proc "c" (self: rawptr, cmd: rawptr) -> bool {
	context = runtime.default_context()
	_ = self
	_ = cmd
	return ios_status_hidden_g
}
vc_prefers_home_indicator_hidden :: proc "c" (self: rawptr, cmd: rawptr) -> bool {
	context = runtime.default_context()
	_ = self
	_ = cmd
	return true
}

// ---------------------------------------------------------------------------
// UIApplicationDelegate callbacks
// ---------------------------------------------------------------------------

app_did_finish_launching :: proc "c" (self: rawptr, cmd: rawptr, app: rawptr, opts: rawptr) -> bool {
	context = runtime.default_context()
	_ = self
	_ = cmd
	_ = app
	_ = opts
	if info != nil {
		info.platform.launched = true
	}
	ios_poll_monitors_impl()
	return true
}
app_did_become_active :: proc "c" (self: rawptr, cmd: rawptr, app: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	_ = app
	ios_lowmem_active_g = false
	if ios_win != nil {
		ios_enqueue(Ios_Event{kind = .Focus, win = ios_win, pressed = true})
	}
}
app_will_resign_active :: proc "c" (self: rawptr, cmd: rawptr, app: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	_ = app
	ios_touch_clear_all()
	if ios_win != nil {
		ios_enqueue(Ios_Event{kind = .Focus, win = ios_win, pressed = false})
	}
}
app_did_enter_background :: proc "c" (self: rawptr, cmd: rawptr, app: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	_ = app
	win := ios_win
	if win != nil && !win.src.minimized {
		win.src.minimized = true
		ios_enqueue(Ios_Event{kind = .Minimized, win = win})
	}
}
app_will_enter_foreground :: proc "c" (self: rawptr, cmd: rawptr, app: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	_ = app
	win := ios_win
	if win != nil && win.src.minimized {
		win.src.minimized = false
		ios_enqueue(Ios_Event{kind = .Restored, win = win})
	}
}
app_did_receive_memory_warning :: proc "c" (self: rawptr, cmd: rawptr, app: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	_ = app
	if !ios_lowmem_active_g {
		ios_lowmem_active_g = true
		ios_enqueue(Ios_Event{kind = .Low_Memory, win = ios_win})
	}
}
app_will_terminate :: proc "c" (self: rawptr, cmd: rawptr, app: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	_ = app
	if ios_win != nil {
		ios_enqueue(Ios_Event{kind = .Close, win = ios_win})
	}
	if info != nil {
		p := &info.platform
		sync.mutex_lock(&p.create_mu)
		p.create_failed = true
		sync.cond_broadcast(&p.create_cond)
		sync.mutex_unlock(&p.create_mu)
	}
}
app_did_change_status_bar_orientation :: proc "c" (self: rawptr, cmd: rawptr, notification: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	_ = notification
	win := ios_win
	if win != nil {
		ios_enqueue(Ios_Event{kind = .Refresh, win = win, w = win.w, h = win.h})
	}
}
app_supported_orientations :: proc "c" (self: rawptr, cmd: rawptr, app: rawptr, window: rawptr) -> uint {
	context = runtime.default_context()
	_ = self
	_ = cmd
	_ = app
	_ = window
	// UIInterfaceOrientationMaskAllButUpsideDown | PortraitUpsideDown = all.
	return uint(1 << 0 | 1 << 1 | 1 << 2 | 1 << 3)
}

// ---------------------------------------------------------------------------
// Work marshaled to the main thread
// ---------------------------------------------------------------------------

@(private = "file")
ios_signal_create :: proc(ok: bool) {
	if info == nil {return}
	p := &info.platform
	sync.mutex_lock(&p.create_mu)
	if ok {
		p.create_ready = true
	} else {
		p.create_failed = true
	}
	sync.cond_broadcast(&p.create_cond)
	sync.mutex_unlock(&p.create_mu)
}

app_wind_create_window :: proc "c" (self: rawptr, cmd: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	win := ios_win
	if win == nil {
		ios_signal_create(false)
		return
	}
	screen_cls := ios_class("UIScreen")
	screen := ios_send(screen_cls, "mainScreen")
	if screen == nil {
		ios_signal_create(false)
		return
	}
	bounds := ios_send_rect(screen, "bounds")
	ios_last_scale_g = f32(ios_send_f64(screen, "scale"))
	if ios_last_scale_g <= 0 {ios_last_scale_g = 1}

	window_cls := ios_class("UIWindow")
	window := ios_send(window_cls, "alloc")
	if window == nil {
		ios_signal_create(false)
		return
	}
	window = ios_send1(window, "initWithFrame:", bounds)
	if window == nil {
		ios_signal_create(false)
		return
	}

	vc := ios_send(ios_vc_class_g, "alloc")
	if vc == nil {
		ios_signal_create(false)
		return
	}
	vc = ios_send(vc, "init")
	if vc == nil {
		ios_signal_create(false)
		return
	}

	view := ios_send(ios_view_class_g, "alloc")
	if view == nil {
		ios_signal_create(false)
		return
	}
	view = ios_send1(view, "initWithFrame:", objc.Rect{origin = {0, 0}, size = bounds.size})
	if view == nil {
		ios_signal_create(false)
		return
	}
	set_window_ivar(view, win)
	win.src.window = window
	win.src.view = view
	win.src.view_controller = vc
	win.src.metal_layer = ios_send(view, "layer")

	black := ios_send(ios_class("UIColor"), "blackColor")
	if black != nil {
		ios_send1(window, "setBackgroundColor:", black)
		ios_send1(view, "setBackgroundColor:", black)
	}

	ios_send1(vc, "setView:", view)
	ios_send1(window, "setRootViewController:", vc)

	win.w = i32(bounds.size.width)
	win.h = i32(bounds.size.height)
	win.src.w, win.src.h = win.w, win.h
	win.x, win.y = 0, 0

	if win.src.hidden {
		ios_send1(window, "setHidden:", true)
	} else {
		ios_send(window, "makeKeyAndVisible")
	}
	ios_send(window, "setNeedsLayout")

	ios_enqueue(Ios_Event{kind = .Resized, win = win, w = win.w, h = win.h})
	ios_signal_create(true)
}

app_wind_destroy_window :: proc "c" (self: rawptr, cmd: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	win := ios_destroy_win_g
	ios_destroy_win_g = nil
	if win == nil {return}
	if win.src.window != nil {
		ios_send1(win.src.window, "setRootViewController:", rawptr(nil))
	}
	if win.src.view != nil {
		ios_send(win.src.view, "removeFromSuperview")
		ios_send(win.src.view, "release")
		win.src.view = nil
	}
	if win.src.view_controller != nil {
		ios_send(win.src.view_controller, "release")
		win.src.view_controller = nil
	}
	if win.src.window != nil {
		ios_send1(win.src.window, "setHidden:", true)
		ios_send(win.src.window, "release")
		win.src.window = nil
		if win.src.metal_layer != nil {
			win.src.metal_layer = nil
		}
	}
}

app_wind_show_window :: proc "c" (self: rawptr, cmd: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	win := ios_win
	if win == nil || win.src.window == nil {return}
	ios_send(win.src.window, "makeKeyAndVisible")
}
app_wind_hide_window :: proc "c" (self: rawptr, cmd: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	win := ios_win
	if win == nil || win.src.window == nil {return}
	ios_send1(win.src.window, "setHidden:", true)
}
app_wind_raise_window :: proc "c" (self: rawptr, cmd: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	win := ios_win
	if win == nil || win.src.window == nil {return}
	ios_send(win.src.window, "makeKeyWindow")
	if win.src.view != nil {
		ios_send(win.src.view, "becomeFirstResponder")
	}
}
app_wind_apply_title :: proc "c" (self: rawptr, cmd: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	win := ios_win
	if win == nil || win.src.view == nil {return}
	str := ios_string(win.src.pending_title)
	if str != nil {
		ios_send1(win.src.view, "setAccessibilityLabel:", str)
	}
}
app_wind_apply_fullscreen :: proc "c" (self: rawptr, cmd: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	win := ios_win
	if win == nil {return}
	if win.src.view_controller != nil {
		ios_send(win.src.view_controller, "setNeedsStatusBarAppearanceUpdate")
	}
	app := ios_send(ios_class("UIApplication"), "sharedApplication")
	if app != nil {
		ios_send1(app, "setIdleTimerDisabled:", win.src.fullscreen)
	}
}
app_wind_apply_opacity :: proc "c" (self: rawptr, cmd: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	win := ios_win
	if win == nil || win.src.view == nil {return}
	ios_send1(win.src.view, "setAlpha:", f64(win.src.opacity) / 255.0)
}
app_wind_apply_passthrough :: proc "c" (self: rawptr, cmd: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	win := ios_win
	if win == nil || win.src.view == nil {return}
	ios_send1(win.src.view, "setUserInteractionEnabled:", !win.src.passthrough)
}
app_wind_apply_blit :: proc "c" (self: rawptr, cmd: rawptr) {
	context = runtime.default_context()
	_ = self
	_ = cmd
	win := ios_win
	if win == nil || win.src.pending_surface == nil {return}
	surface := win.src.pending_surface
	win.src.pending_surface = nil
	if surface.native.cgimage == nil || win.src.metal_layer == nil {return}
	ios_send1(win.src.metal_layer, "setContents:", surface.native.cgimage)
	CGImageRelease(surface.native.cgimage)
	surface.native.cgimage = nil
}

// ---------------------------------------------------------------------------
// Entrypoint
// ---------------------------------------------------------------------------

@(private = "file")
ios_worker_entry :: proc() {
	if ios_user_main_fn != nil {
		ios_user_main_fn()
	}
}

ios_run :: proc(user_main: proc()) {
	if ios_run_active_g {return}
	if user_main == nil {return}
	if !register_ios_classes() {
		debug_report(.Error, .ObjC_Runtime, "failed to register iOS classes")
		return
	}
	if ensure_ios_app_delegate() == nil {
		debug_report(.Error, .ObjC_Runtime, "failed to create iOS app delegate")
		return
	}
	ios_run_active_g = true
	ios_user_main_fn = user_main

	t := thread.create_and_start(ios_worker_entry)
	if t == nil {
		ios_run_active_g = false
		debug_report(.Error, .Platform, "failed to start iOS worker thread")
		return
	}

	argv := make([]cstring, len(os.args))
	for arg, i in os.args {
		argv[i] = strings_clone_to_cstring(arg)
	}
	delegate_name := ios_string("WindAppDelegate")
	_ = UIApplicationMain(c.int(len(argv)), raw_data(argv), nil, delegate_name)

	if info != nil {
		ios_signal_create(false)
		info.platform.stop_flag = true
	}
	thread.join(t)
	ios_run_active_g = false
}

@(private = "file")
strings_clone_to_cstring :: proc(s: string) -> cstring {
	out := make([]u8, len(s) + 1)
	copy(out, s)
	out[len(s)] = 0
	return cstring(&out[0])
}

ios_finish :: proc() {
	exit(0)
}

ios_show_soft_keyboard :: proc(show: bool) {
	win := ios_win
	if win == nil || win.src.view == nil {return}
	if show {
		ios_send(win.src.view, "becomeFirstResponder")
	} else {
		ios_send(win.src.view, "resignFirstResponder")
	}
}

ios_safe_area_insets :: proc() -> Rect {
	win := ios_win
	if win == nil {return {}}
	if ios_insets_g.left == 0 && ios_insets_g.top == 0 &&
	   ios_insets_g.right == 0 && ios_insets_g.bottom == 0 {
		return Rect{x = 0, y = 0, w = win.w, h = win.h}
	}
	return Rect {
		x = i32(ios_insets_g.left),
		y = i32(ios_insets_g.top),
		w = win.w - i32(ios_insets_g.left + ios_insets_g.right),
		h = win.h - i32(ios_insets_g.top + ios_insets_g.bottom),
	}
}

/// Returns the window's UIView*.
window_view_ios :: proc(win: ^Window) -> rawptr {
	if win == nil {return nil}
	return win.src.view
}

/// Returns the window's UIWindow*.
window_uiwindow_ios :: proc(win: ^Window) -> rawptr {
	if win == nil {return nil}
	return win.src.window
}

// ---------------------------------------------------------------------------
// Keycodes
// ---------------------------------------------------------------------------

@(private = "file")
ios_key_table := [?]struct {
	code: u16,
	key:  Key,
} {
	{4, .A}, {5, .B}, {6, .C}, {7, .D}, {8, .E}, {9, .F}, {10, .G}, {11, .H},
	{12, .I}, {13, .J}, {14, .K}, {15, .L}, {16, .M}, {17, .N}, {18, .O}, {19, .P},
	{20, .Q}, {21, .R}, {22, .S}, {23, .T}, {24, .U}, {25, .V}, {26, .W}, {27, .X},
	{28, .Y}, {29, .Z},
	{30, .Num_1}, {31, .Num_2}, {32, .Num_3}, {33, .Num_4}, {34, .Num_5},
	{35, .Num_6}, {36, .Num_7}, {37, .Num_8}, {38, .Num_9}, {39, .Num_0},
	{40, .Return}, {41, .Escape}, {42, .BackSpace}, {43, .Tab}, {44, .Space},
	{45, .Minus}, {46, .Equal}, {47, .Bracket}, {48, .CloseBracket},
	{49, .BackSlash}, {51, .Semicolon}, {52, .Apostrophe}, {53, .Backtick},
	{54, .Comma}, {55, .Period}, {56, .Slash}, {57, .CapsLock},
	{58, .F1}, {59, .F2}, {60, .F3}, {61, .F4}, {62, .F5}, {63, .F6},
	{64, .F7}, {65, .F8}, {66, .F9}, {67, .F10}, {68, .F11}, {69, .F12},
	{70, .PrintScreen}, {71, .ScrollLock}, {72, .Pause}, {73, .Insert},
	{74, .Home}, {75, .PageUp}, {76, .Delete}, {77, .End}, {78, .PageDown},
	{79, .Right}, {80, .Left}, {81, .Down}, {82, .Up}, {83, .NumLock},
	{84, .PadSlash}, {85, .PadMultiply}, {86, .PadMinus}, {87, .PadPlus},
	{88, .PadReturn}, {89, .Pad1}, {90, .Pad2}, {91, .Pad3}, {92, .Pad4},
	{93, .Pad5}, {94, .Pad6}, {95, .Pad7}, {96, .Pad8}, {97, .Pad9},
	{98, .Pad0}, {99, .PadPeriod}, {101, .Menu}, {103, .PadEqual},
	{224, .ControlL}, {225, .ShiftL}, {226, .AltL}, {227, .SuperL},
	{228, .ControlR}, {229, .ShiftR}, {230, .AltR}, {231, .SuperR},
}

platform_init_keycodes :: proc() {
	for i in 0 ..< 256 {info.keycodes[i] = .None}
	for entry in ios_key_table {info.keycodes[entry.code] = entry.key}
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

platform_init :: proc(class_name: string, flags: Init_Flags) -> i32 {
	_ = class_name
	p := &info.platform
	if !register_ios_classes() {
		debug_report(.Error, .ObjC_Runtime, "failed to register iOS classes")
		return -1
	}
	if ensure_ios_app_delegate() == nil {
		debug_report(.Error, .ObjC_Runtime, "failed to create iOS app delegate")
		return -1
	}
	p.view_class = ios_view_class_g
	p.vc_class = ios_vc_class_g
	p.delegate_class = ios_delegate_class_g
	p.stop_flag = false
	p.create_ready = false
	p.create_failed = false
	p.launched = false
	p.run_active = ios_run_active_g
	delete(p.events)
	p.events = nil
	ios_win = nil
	ios_lowmem_active_g = false
	ios_status_hidden_g = false
	ios_touch_clear_all()
	ios_touch_next_id = 1

	if .OpenGL in flags {
		ios_gl_handle_g = dlopen("/System/Library/Frameworks/OpenGLES.framework/OpenGLES", RTLD_NOW_IOS)
	}
	return 0
}

platform_deinit :: proc() {
	p := &info.platform
	p.stop_flag = true
	sync.mutex_lock(&p.create_mu)
	p.create_failed = true
	sync.cond_broadcast(&p.create_cond)
	sync.mutex_unlock(&p.create_mu)
	ios_win = nil
	delete(p.events)
	p.events = nil
}

// ---------------------------------------------------------------------------
// Event drain (worker thread)
// ---------------------------------------------------------------------------

@(private = "file")
ios_drain_events :: proc() -> int {
	if info == nil {return 0}
	p := &info.platform
	sync.mutex_lock(&p.events_mu)
	n := len(p.events)
	if n == 0 {
		sync.mutex_unlock(&p.events_mu)
		return 0
	}
	items := make([]Ios_Event, n)
	copy(items, p.events[:])
	clear(&p.events)
	sync.mutex_unlock(&p.events_mu)
	defer delete(items)

	for ev in items {
		if ev.win != nil && !ios_window_alive(ev.win) {continue}
		win := ev.win
		if win == nil {win = ios_win}
		switch ev.kind {
		case .Touch:
			if win == nil {continue}
			ios_mouse_x_g, ios_mouse_y_g = ev.x, ev.y
			ios_mouse_valid_g = true
			touch_callback(win, ev.id, ev.x, ev.y, ev.pressure, ev.action)
		case .Pen:
			if win == nil {continue}
			ios_mouse_x_g, ios_mouse_y_g = ev.x, ev.y
			ios_mouse_valid_g = true
			pen_callback(
				win, ev.id, ev.x, ev.y, ev.pressure, ev.tilt_x, ev.tilt_y, ev.rotation, ev.pen_tool,
				ev.pen_down, ev.pen_action,
			)
		case .Mouse_Motion:
			if win == nil {continue}
			ios_mouse_x_g, ios_mouse_y_g = ev.x, ev.y
			ios_mouse_valid_g = true
			mouse_motion_callback(win, ev.x, ev.y)
		case .Mouse_Button:
			if win == nil {continue}
			mouse_button_callback(win, ev.button, ev.pressed)
		case .Key:
			if win == nil {continue}
			win.internal.mod = ev.mods
			key_callback(win, ev.key, ev.mods, ev.repeat, ev.pressed)
		case .Key_Char:
			if win == nil {continue}
			key_char_callback(win, ev.char)
		case .Focus:
			if win == nil {continue}
			window_focus_callback(win, ev.pressed)
		case .Resized:
			if win == nil {continue}
			window_resized_callback(win, ev.w, ev.h)
		case .Refresh:
			if win == nil {continue}
			window_refresh_callback(win, ev.x, ev.y, ev.w, ev.h)
		case .Minimized:
			if win == nil {continue}
			window_minimized_callback(win)
		case .Restored:
			if win == nil {continue}
			window_restored_callback(win, win.x, win.y, win.w, win.h)
		case .Low_Memory:
			low_memory_callback()
		case .Close:
			if win == nil {continue}
			window_close_callback(win)
		case .Scale:
			if win == nil {continue}
			scale_updated_callback(win, ev.scale_x, ev.scale_y)
		case .Monitor_Changed:
			ios_poll_monitors_impl()
		}
	}
	return n
}

// ---------------------------------------------------------------------------
// Window lifecycle
// ---------------------------------------------------------------------------

platform_create_window :: proc(name: string, flags: Window_Flags, win: ^Window) -> ^Window {
	if ios_win != nil {return nil}
	if !ios_run_active_g {
		debug_report(
			.Error,
			.Platform,
			"iOS windows require ios_run(); call wind.ios_run(user_main) from main",
		)
		return nil
	}
	p := &info.platform
	ios_win = win
	win.src.hidden = .Hide in flags
	win.src.opacity = 255
	win.src.pending_title = name
	win.src.cursor_shape = .Normal

	sync.mutex_lock(&p.create_mu)
	p.create_ready = false
	p.create_failed = false
	sync.mutex_unlock(&p.create_mu)

	ios_perform_main("windCreateWindow")

	sync.mutex_lock(&p.create_mu)
	for !p.create_ready && !p.create_failed {
		sync.cond_wait(&p.create_cond, &p.create_mu)
	}
	ok := p.create_ready
	sync.mutex_unlock(&p.create_mu)
	if !ok || win.src.window == nil {
		ios_win = nil
		return nil
	}
	return win
}

platform_window_close :: proc(win: ^Window) {
	if win == nil {return}
	gl_context := win.src.gl_context
	win.src.gl_context = nil
	ios_pen_cancel_all(win)
	if gl_context != nil {
		platform_delete_context_opengl(gl_context)
	}
	if !ios_window_alive(win) {return}
	if ios_win == win {
		ios_destroy_win_g = win
		ios_perform_main("windDestroyWindow")
		ios_win = nil
	}
	win.src.metal_layer = nil
	win.src.eagl_layer = nil
}

platform_poll_events :: proc() {
	reset_prev_state()
	ios_drain_events()
	poll_gamepad_events()
}

platform_wait_for_event :: proc(wait_ms: i32) {
	if info == nil {return}
	p := &info.platform
	if wait_ms == 0 {return}
	elapsed: i32 = 0
	for {
		if p.stop_flag {
			p.stop_flag = false
			return
		}
		if ios_drain_events() > 0 {return}
		step: i32 = 8
		if wait_ms > 0 {
			remaining := wait_ms - elapsed
			if remaining <= 0 {return}
			step = min(step, remaining)
		}
		time.sleep(time.Duration(step) * time.Millisecond)
		elapsed += step
	}
}

platform_stop_check_events :: proc() {
	if info == nil {return}
	info.platform.stop_flag = true
}

// ---------------------------------------------------------------------------
// Window ops
// ---------------------------------------------------------------------------

platform_window_show :: proc(win: ^Window) {
	if win == nil {return}
	win.src.hidden = false
	ios_perform_main("windShowWindow")
}

platform_window_hide :: proc(win: ^Window) {
	if win == nil {return}
	win.src.hidden = true
	ios_perform_main("windHideWindow")
}

platform_window_move :: proc(win: ^Window, x, y: i32) {
	_ = x
	_ = y
	if win == nil {return}
	win.x, win.y = 0, 0
}

platform_window_resize :: proc(win: ^Window, w, h: i32) {
	_ = w
	_ = h
	if win == nil {return}
	win.w, win.h = win.src.w, win.src.h
	if win.w <= 0 {win.w = w}
	if win.h <= 0 {win.h = h}
}

platform_window_set_aspect_ratio :: proc(win: ^Window, w, h: i32) {
	if win == nil {return}
	_ = w
	_ = h
}

platform_window_set_min_size :: proc(win: ^Window, w, h: i32) {
	if win == nil {return}
	win.src.min_w, win.src.min_h = max(w, 0), max(h, 0)
}

platform_window_set_max_size :: proc(win: ^Window, w, h: i32) {
	if win == nil {return}
	win.src.max_w, win.src.max_h = max(w, 0), max(h, 0)
}

platform_window_maximize :: proc(win: ^Window) {
	if win == nil || win.src.maximized {return}
	win.src.maximized = true
	window_maximized_callback(win, win.x, win.y, win.w, win.h)
}

platform_window_minimize :: proc(win: ^Window) {
	if win == nil || win.src.minimized {return}
	win.src.minimized = true
	win.internal.old_x, win.internal.old_y = win.x, win.y
	win.internal.old_w, win.internal.old_h = win.w, win.h
	window_minimized_callback(win)
}

platform_window_restore :: proc(win: ^Window) {
	if win == nil {return}
	was := win.src.maximized || win.src.minimized
	win.src.maximized = false
	win.src.minimized = false
	if was {window_restored_callback(win, win.x, win.y, win.w, win.h)}
}

platform_window_focus :: proc(win: ^Window) {
	if win == nil {return}
	ios_perform_main("windRaiseWindow")
}

platform_window_raise :: proc(win: ^Window) {
	if win == nil {return}
	ios_perform_main("windRaiseWindow")
}

platform_window_set_fullscreen :: proc(win: ^Window, fullscreen: bool) {
	if win == nil {return}
	win.src.fullscreen = fullscreen
	ios_status_hidden_g = fullscreen
	ios_perform_main("windApplyFullscreen")
}

platform_window_set_floating :: proc(win: ^Window, floating: bool) {
	if win == nil {return}
	win.src.floating = floating
}

platform_window_set_opacity :: proc(win: ^Window, opacity: u8) {
	if win == nil {return}
	win.src.opacity = opacity
	ios_perform_main("windApplyOpacity")
}

platform_window_set_border :: proc(win: ^Window, border: bool) {
	_ = win
	_ = border
}

platform_window_set_title :: proc(win: ^Window, name: string) {
	if win == nil {return}
	win.src.pending_title = name
	ios_perform_main("windApplyTitle")
}

platform_window_set_dnd :: proc(win: ^Window, allow: bool) {
	_ = win
	_ = allow
}

platform_window_set_mouse_passthrough :: proc(win: ^Window, passthrough: bool) {
	if win == nil {return}
	win.src.passthrough = passthrough
	ios_perform_main("windApplyPassthrough")
}

platform_window_set_icon_ex :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	type: Icon_Flags,
) -> bool {
	_ = win
	_ = data
	_ = w
	_ = h
	_ = format
	_ = type
	return false
}

platform_window_fetch_size :: proc(win: ^Window) {
	if win == nil {return}
	if win.src.w > 0 {win.w = win.src.w}
	if win.src.h > 0 {win.h = win.src.h}
}

platform_window_mouse :: proc(win: ^Window, x, y: ^i32) -> bool {
	_ = win
	if !ios_mouse_valid_g {return false}
	if x != nil {x^ = ios_mouse_x_g}
	if y != nil {y^ = ios_mouse_y_g}
	return true
}

platform_get_global_mouse :: proc(x, y: ^i32) -> bool {
	return platform_window_mouse(ios_win, x, y)
}

platform_window_capture_mouse :: proc(win: ^Window, state: bool) {
	_ = win
	_ = state
}

platform_set_raw_mouse_mode :: proc(win: ^Window, state: bool) {
	_ = win
	_ = state
}

platform_window_is_hidden :: proc(win: ^Window) -> bool {
	return win == nil || win.src.hidden
}

platform_window_is_minimized :: proc(win: ^Window) -> bool {
	return win != nil && win.src.minimized
}

platform_window_is_maximized :: proc(win: ^Window) -> bool {
	return win != nil && win.src.maximized
}

platform_window_is_floating :: proc(win: ^Window) -> bool {
	return win != nil && win.src.floating
}

platform_window_get_monitor :: proc(win: ^Window) -> ^Monitor {
	_ = win
	return primary_monitor()
}

// ---------------------------------------------------------------------------
// Clipboard (UIPasteboard)
// ---------------------------------------------------------------------------

platform_write_clipboard :: proc(data: Transfer_Data) -> bool {
	if len(data.data) == 0 {return false}
	pool := ios_pool_push()
	defer ios_pool_drain(pool)

	pb := ios_send(ios_class("UIPasteboard"), "generalPasteboard")
	if pb == nil {return false}
	length := len(data.data)
	if length > 0 && data.data[length - 1] == 0 {length -= 1}
	str := ios_string(string(data.data[:length]))
	if str == nil {return false}
	ios_send1(pb, "setString:", str)
	return true
}

platform_read_clipboard :: proc(requested: Transfer_Type) -> (Transfer_Data, bool) {
	_ = requested
	pool := ios_pool_push()
	defer ios_pool_drain(pool)

	pb := ios_send(ios_class("UIPasteboard"), "generalPasteboard")
	if pb == nil {return {}, false}
	str := ios_send(pb, "string")
	if str == nil {return {}, false}
	ptr := ios_utf8(str)
	if ptr == nil {return {}, false}
	length := ios_send_uint1(str, "lengthOfBytesUsingEncoding:", uint(4))
	out := Transfer_Data {
		type = .Text,
		data = make([]u8, int(length)),
	}
	for i in 0 ..< int(length) {out.data[i] = ([^]u8)(ptr)[i]}
	return out, true
}

// ---------------------------------------------------------------------------
// Image conversion: reuse image.odin's convert_image_data per row (the same
// pattern android.odin uses), which handles format conversion, clipping to
// a sub-rectangle, and user-supplied custom converters. Rows are flipped
// because CALayer contents drawn from a CGImage appear vertically flipped
// unless the source rows are reversed (unlike NSImage on macOS).
// ---------------------------------------------------------------------------

@(private = "file")
ios_copy_pixels_rgba :: proc(
	dest: [^]u8,
	src: []u8,
	src_w, w, h: int,
	src_format: Format,
	convert: Image_Convert_Func,
) {
	if dest == nil || len(src) == 0 || w <= 0 || h <= 0 || src_w < w {return}
	src_channels := int(layout(src_format).channels)
	if src_channels == 0 {return}
	src_stride := src_w * src_channels
	row_bytes := w * 4
	for row in 0 ..< h {
		drow := h - 1 - row
		s_off := row * src_stride
		if s_off + w * src_channels > len(src) {break}
		convert_image_data(
			dest[drow * row_bytes:][:row_bytes],
			i32(w),
			1,
			.RGBA8,
			src[s_off:][:w * src_channels],
			src_format,
			convert,
		)
	}
}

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
	return platform_window_create_surface_ptr(ios_win, data, w, h, format, surface)
}

platform_window_blit_surface :: proc(win: ^Window, surface: ^Surface) {
	if win == nil || surface == nil || surface.native.buffer == nil {return}
	if win.src.metal_layer == nil {return}

	min_w := min(win.w, surface.w)
	min_h := min(win.h, surface.h)
	if min_w <= 0 || min_h <= 0 {return}

	scale: f32 = 1
	if mon := platform_window_get_monitor(win); mon != nil && mon.pixel_ratio > 0 {
		scale = mon.pixel_ratio
	}
	px_w := min(i32(f32(min_w) * scale), surface.w)
	px_h := min(i32(f32(min_h) * scale), surface.h)
	if px_w <= 0 || px_h <= 0 {return}

	ios_copy_pixels_rgba(
		surface.native.buffer,
		surface.data,
		int(surface.w),
		int(px_w),
		int(px_h),
		surface.format,
		surface.convert_func,
	)

	// kCGBitmapByteOrder32Big | kCGImageAlphaLast: bytes are R,G,B,A.
	space := CGColorSpaceCreateDeviceRGB()
	if space == nil {return}
	defer CGColorSpaceRelease(space)
	cfdata := CFDataCreate(nil, surface.native.buffer, c.long(px_w * px_h * 4))
	if cfdata == nil {return}
	defer CFRelease(cfdata)
	provider := CGDataProviderCreateWithCFData(cfdata)
	if provider == nil {return}
	defer CGDataProviderRelease(provider)
	image := CGImageCreate(
		c.size_t(px_w),
		c.size_t(px_h),
		8,
		32,
		c.size_t(px_w * 4),
		space,
		u32(0x4000 | 3),
		provider,
		nil,
		0,
		0,
	)
	if image == nil {return}

	if surface.native.cgimage != nil {
		CGImageRelease(surface.native.cgimage)
	}
	surface.native.cgimage = image
	surface.native.image = image
	win.src.pending_surface = surface
	ios_perform_main("windApplyBlit")
}

platform_surface_free_ptr :: proc(surface: ^Surface) {
	if surface == nil {return}
	if surface.native.cgimage != nil {
		CGImageRelease(surface.native.cgimage)
		surface.native.cgimage = nil
		surface.native.image = nil
	}
	if surface.native.buffer != nil {
		free(surface.native.buffer)
		surface.native.buffer = nil
	}
}

// ---------------------------------------------------------------------------
// Cursors
// ---------------------------------------------------------------------------

@(private = "file")
Ios_Cursor :: struct {
	shape:  Cursor_Shape,
	custom: bool,
	data:   []u8,
	w, h:   i32,
	format: Format,
}

platform_create_cursor_standard :: proc(icon: Cursor_Shape) -> ^Cursor {
	cursor := new(Ios_Cursor)
	cursor.shape = icon
	mouse := new(Cursor)
	mouse^ = Cursor(uintptr(cursor))
	return mouse
}

platform_create_cursor :: proc(data: []u8, w, h: i32, format: Format) -> ^Cursor {
	if data == nil || w <= 0 || h <= 0 {return nil}
	cursor := new(Ios_Cursor)
	cursor.custom = true
	cursor.w, cursor.h = w, h
	cursor.format = format
	cursor.data = make([]u8, len(data))
	copy(cursor.data, data)
	mouse := new(Cursor)
	mouse^ = Cursor(uintptr(cursor))
	return mouse
}

platform_free_cursor :: proc(mouse: ^Cursor) {
	if mouse == nil || mouse^ == 0 {return}
	cursor := (^Ios_Cursor)(rawptr(mouse^))
	if cursor != nil {
		delete(cursor.data)
		free(cursor)
	}
	mouse^ = 0
}

platform_window_set_cursor :: proc(win: ^Window, mouse: ^Cursor) -> bool {
	if win == nil || mouse == nil || mouse^ == 0 {return false}
	cursor := (^Ios_Cursor)(rawptr(mouse^))
	if cursor == nil {return false}
	win.src.cursor_shape = cursor.shape
	return true
}

platform_window_move_cursor :: proc(win: ^Window, x, y: i32) {
	_ = win
	_ = x
	_ = y
}

platform_window_set_cursor_visible :: proc(win: ^Window, show: bool) {
	_ = win
	_ = show
}

platform_window_flash :: proc(win: ^Window, request: Flash_Request) {
	_ = win
	_ = request
}

// ---------------------------------------------------------------------------
// Monitors
// ---------------------------------------------------------------------------

ios_poll_monitors_impl :: proc() {
	if info == nil {return}
	pool := ios_pool_push()
	defer ios_pool_drain(pool)

	screen := ios_send(ios_class("UIScreen"), "mainScreen")
	node := info.monitors.primary
	is_new := false
	if node == nil {
		for n := info.monitors.list.head; n != nil; n = n.next {
			if !n.disconnected {
				node = n
				break
			}
		}
	}
	if node == nil {
		node = find_or_create_monitor_node()
		is_new = true
	}
	node.disconnected = false
	info.monitors.primary = node
	m := &node.mon
	m.node = node
	node.platform_id = 1

	if screen == nil {
		if m.mode.w <= 0 {
			m.mode.w, m.mode.h = 1, 1
			m.mode.refresh_rate = 60
		}
		m.scale_x, m.scale_y, m.pixel_ratio = 1, 1, 1
		ios_last_scale_g = 1
		return
	}

	bounds := ios_send_rect(screen, "bounds")
	scale := ios_send_f64(screen, "scale")
	if scale <= 0 {scale = 1}
	ios_last_scale_g = f32(scale)

	m.x, m.y = 0, 0
	m.mode.w = i32(bounds.size.width)
	m.mode.h = i32(bounds.size.height)
	m.mode.red, m.mode.green, m.mode.blue = 8, 8, 8
	fps := ios_send_int(screen, "maximumFramesPerSecond")
	m.mode.refresh_rate = fps > 0 ? f32(fps) : 60
	m.scale_x, m.scale_y, m.pixel_ratio = f32(scale), f32(scale), f32(scale)
	m.phys_w, m.phys_h = 0, 0

	name := "iOS"
	device := ios_send(ios_class("UIDevice"), "currentDevice")
	if device != nil {
		model := ios_utf8(ios_send(device, "model"))
		if model != nil && ([^]u8)(model)[0] != 0 {name = string(model)}
	}
	n := min(len(name), len(m.name) - 1)
	for j in 0 ..< n {m.name[j] = name[j]}
	m.name[n] = 0

	if is_new && info.root != nil {
		monitor_callback(info.root, m, true)
	}
}

platform_poll_monitors :: proc() {
	ios_poll_monitors_impl()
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
}

platform_monitor_workarea :: proc(mon: ^Monitor, x, y, width, height: ^i32) -> bool {
	if mon == nil {return false}
	win := ios_win
	w := mon.mode.w
	h := mon.mode.h
	if win != nil && win.w > 0 {
		w, h = win.w, win.h
	}
	rect := ios_safe_area_insets()
	if win == nil {
		rect = Rect{x = 0, y = 0, w = w, h = h}
	}
	if x != nil {x^ = rect.x}
	if y != nil {y^ = rect.y}
	if width != nil {width^ = rect.w}
	if height != nil {height^ = rect.h}
	return true
}

platform_monitor_get_modes :: proc(mon: ^Monitor, count: ^int) -> [^]Monitor_Mode {
	if count != nil {count^ = 0}
	if mon == nil {return nil}
	if mon.node != nil && mon.node.modes != nil && mon.node.mode_count > 0 {
		modes := make([]Monitor_Mode, mon.node.mode_count)
		copy(modes, mon.node.modes[:mon.node.mode_count])
		count^ = mon.node.mode_count
		return raw_data(modes)
	}
	modes := make([]Monitor_Mode, 1)
	modes[0] = mon.mode
	count^ = 1
	return raw_data(modes)
}

platform_monitor_get_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	_ = mon
	_ = ramp
	return false
}

platform_monitor_set_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	_ = mon
	_ = ramp
	return false
}

platform_monitor_set_gamma :: proc(mon: ^Monitor, gamma: f32) -> bool {
	_ = mon
	_ = gamma
	return false
}

platform_monitor_request_mode :: proc(
	mon: ^Monitor,
	mode: ^Monitor_Mode,
	request: Mode_Requests,
) -> bool {
	_ = mon
	_ = mode
	_ = request
	return false
}

platform_monitor_set_mode :: proc(mon: ^Monitor, mode: ^Monitor_Mode) -> bool {
	_ = mon
	_ = mode
	return false
}

// ---------------------------------------------------------------------------
// OpenGL ES (EAGLContext + CAEAGLLayer drawable)
// ---------------------------------------------------------------------------

@(private = "file")
ios_gl_new_context :: proc(sharegroup: rawptr) -> rawptr {
	cls := ios_class("EAGLContext")
	if cls == nil {return nil}
	// kEAGLRenderingAPI_OpenGLES3 = 3, kEAGLRenderingAPI_OpenGLES2 = 2.
	for api in ([2]uintptr{3, 2}) {
		obj := ios_send(cls, "alloc")
		if obj == nil {continue}
		ctx: rawptr = nil
		if sharegroup != nil {
			ctx = ios_send2(obj, "initWithAPI:sharegroup:", api, sharegroup)
		} else {
			ctx = ios_send1(obj, "initWithAPI:", api)
		}
		if ctx != nil {return ctx}
		ios_send(obj, "release")
	}
	return nil
}

@(private = "file")
ios_gl_attach_layer :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if win == nil || win.src.view == nil || ctx == nil {return false}
	if ctx.eagl_layer != nil {return true}
	layer := ios_send(ios_class("CAEAGLLayer"), "layer")
	if layer == nil {return false}
	ios_send1(layer, "setOpaque:", true)
	scale := f64(ios_last_scale_g)
	if scale <= 0 {scale = 1}
	ios_send1(layer, "setContentsScale:", scale)
	view_layer := ios_send(win.src.view, "layer")
	if view_layer == nil {return false}
	ios_send1(view_layer, "addSublayer:", layer)
	bounds := objc.Rect {
		origin = {0, 0},
		size = objc.Size{width = objc.Float(f64(win.w)), height = objc.Float(f64(win.h))},
	}
	ios_send1(layer, "setFrame:", bounds)
	ctx.eagl_layer = layer
	win.src.eagl_layer = layer
	return true
}

@(private = "file")
ios_gl_ensure_drawable :: proc(ctx: ^GL_Context, win: ^Window) {
	if ctx == nil || ctx.ctx == nil || ctx.eagl_layer == nil || win == nil {return}
	scale := ios_last_scale_g
	if scale <= 0 {scale = 1}
	dw := max(i32(f32(win.w) * scale), 1)
	dh := max(i32(f32(win.h) * scale), 1)

	if ctx.framebuffer == 0 {
		glGenFramebuffers(1, &ctx.framebuffer)
	}
	glBindFramebuffer(GL_FRAMEBUFFER, ctx.framebuffer)
	if ctx.renderbuffer == 0 {
		glGenRenderbuffers(1, &ctx.renderbuffer)
	}
	glBindRenderbuffer(GL_RENDERBUFFER, ctx.renderbuffer)
	if dw != ctx.fb_w || dh != ctx.fb_h {
		glRenderbufferStorage(GL_RENDERBUFFER, GL_RGBA8, c.size_t(dw), c.size_t(dh))
		if ctx.depth_renderbuffer == 0 {
			glGenRenderbuffers(1, &ctx.depth_renderbuffer)
		}
		glBindRenderbuffer(GL_RENDERBUFFER, ctx.depth_renderbuffer)
		glRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH_COMPONENT16, c.size_t(dw), c.size_t(dh))
		glFramebufferRenderbuffer(
			GL_FRAMEBUFFER,
			GL_DEPTH_ATTACHMENT,
			GL_RENDERBUFFER,
			ctx.depth_renderbuffer,
		)
		ctx.fb_w, ctx.fb_h = dw, dh
	}
	glBindRenderbuffer(GL_RENDERBUFFER, ctx.renderbuffer)
	glFramebufferRenderbuffer(
		GL_FRAMEBUFFER,
		GL_COLOR_ATTACHMENT0,
		GL_RENDERBUFFER,
		ctx.renderbuffer,
	)
	if glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE {
		debug_report(.Warning, .OpenGL, "iOS EAGL framebuffer is incomplete")
	}
}

platform_create_context_opengl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	h := hints
	if h == nil {
		d := DEFAULT_GL_HINTS
		h = &d
	}
	pool := ios_pool_push()
	defer ios_pool_drain(pool)

	sharegroup: rawptr
	if h.share != nil && h.share.ctx != nil {
		sharegroup = ios_send(h.share.ctx, "sharegroup")
	}
	ctx_obj := ios_gl_new_context(sharegroup)
	if ctx_obj == nil {
		debug_report(.Error, .OpenGL, "failed to create EAGLContext")
		return nil
	}
	out := new(GL_Context)
	out.kind = .OpenGL
	out.ctx = ctx_obj
	return out
}

platform_delete_context_opengl :: proc(ctx: ^GL_Context) {
	if ctx == nil {return}
	if ctx.ctx != nil {
		if platform_get_current_context_opengl() == ctx.ctx {
			ios_send1(ios_class("EAGLContext"), "setCurrentContext:", rawptr(nil))
		}
		if ctx.framebuffer != 0 {
			glDeleteFramebuffers(1, &ctx.framebuffer)
		}
		if ctx.renderbuffer != 0 {
			glDeleteRenderbuffers(1, &ctx.renderbuffer)
		}
		if ctx.depth_renderbuffer != 0 {
			glDeleteRenderbuffers(1, &ctx.depth_renderbuffer)
		}
		ios_send(ctx.ctx, "release")
		ctx.ctx = nil
	}
	free(ctx)
}

platform_window_set_context_opengl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if win == nil {return false}
	if ctx == nil {
		win.src.gl_context = nil
		win.src.eagl_layer = nil
		return true
	}
	win.src.gl_context = ctx
	if !ios_gl_attach_layer(win, ctx) {return false}
	platform_window_make_current_context_opengl(win)
	return true
}

platform_window_get_context_opengl :: proc(win: ^Window) -> ^GL_Context {
	if win == nil {return nil}
	return win.src.gl_context
}

platform_window_make_current_context_opengl :: proc(win: ^Window) {
	cls := ios_class("EAGLContext")
	if win == nil || win.src.gl_context == nil || win.src.gl_context.ctx == nil {
		ios_send1(cls, "setCurrentContext:", rawptr(nil))
		return
	}
	ios_send1(cls, "setCurrentContext:", win.src.gl_context.ctx)
	ios_gl_ensure_drawable(win.src.gl_context, win)
}

platform_window_swap_buffers_opengl :: proc(win: ^Window) {
	if win == nil || win.src.gl_context == nil || win.src.gl_context.ctx == nil {return}
	ios_gl_ensure_drawable(win.src.gl_context, win)
	ios_send1(win.src.gl_context.ctx, "presentRenderbuffer:", uintptr(GL_RENDERBUFFER))
}

platform_get_current_context_opengl :: proc() -> rawptr {
	return ios_send(ios_class("EAGLContext"), "currentContext")
}

platform_get_current_surface_opengl :: proc() -> rawptr {
	cur := platform_get_current_context_opengl()
	if cur == nil {return nil}
	for win := info.root; win != nil; win = win.next {
		ctx := win.src.gl_context
		if ctx != nil && ctx.ctx == cur {return ctx.eagl_layer}
	}
	return nil
}

platform_window_swap_interval_opengl :: proc(win: ^Window, interval: i32) {
	_ = win
	_ = interval
}

platform_get_proc_address_opengl :: proc(name: cstring) -> rawptr {
	ptr := dlsym(RTLD_DEFAULT_IOS, name)
	if ptr != nil {return ptr}
	if ios_gl_handle_g == nil {
		ios_gl_handle_g = dlopen(
			"/System/Library/Frameworks/OpenGLES.framework/OpenGLES",
			RTLD_NOW_IOS,
		)
	}
	if ios_gl_handle_g != nil {
		ptr = dlsym(ios_gl_handle_g, name)
	}
	return ptr
}

platform_extension_supported_opengl :: proc(ext: string) -> bool {
	_ = ext
	return false
}

// ---------------------------------------------------------------------------
// EGL (none)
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

platform_window_get_context_egl :: proc(win: ^Window) -> ^GL_Context {
	if win == nil {return nil}
	return win.src.gl_context
}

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
	if ctx == nil {return nil}
	return ctx.eagl_layer
}

// ---------------------------------------------------------------------------
// Gamepads (GameController + CoreHaptics)
// ---------------------------------------------------------------------------

@(private = "file")
Ios_Haptic_Player :: struct {
	locality: rawptr,
	engine:   rawptr,
	player:   rawptr,
}

@(private = "file")
Ios_Haptic_Cache :: struct {
	controller: rawptr,
	players:    [3]Ios_Haptic_Player, // 0=leftHandle, 1=rightHandle, 2=single handles
}

@(private = "file")
ios_haptic_cache: [16]Ios_Haptic_Cache

@(private = "file")
ios_gc_child :: proc(obj: rawptr, sel: cstring) -> rawptr {
	if obj == nil || !ios_responds(obj, sel) {return nil}
	return ios_send(obj, sel)
}

@(private = "file")
ios_gc_profile :: proc(controller: rawptr) -> rawptr {
	if controller == nil {return nil}
	if ios_responds(controller, "dualSenseGamepad") {
		profile := ios_gc_child(controller, "dualSenseGamepad")
		if profile != nil {return profile}
	}
	return ios_gc_child(controller, "extendedGamepad")
}

@(private = "file")
ios_gc_controllers :: proc() -> rawptr {
	cls := ios_class("GCController")
	if cls == nil {return nil}
	if !ios_responds(cls, "controllers") {return nil}
	return ios_send(cls, "controllers")
}

@(private = "file")
ios_gc_controller_at :: proc(index: int) -> (controller: rawptr, profile: rawptr) {
	controllers := ios_gc_controllers()
	if controllers == nil {return nil, nil}
	count := int(ios_send_uint(controllers, "count"))
	seen := 0
	for i in 0 ..< count {
		c := ios_send1(controllers, "objectAtIndex:", uint(i))
		if c == nil {continue}
		p := ios_gc_profile(c)
		if p == nil {continue}
		if seen == index {return c, p}
		seen += 1
	}
	return nil, nil
}

@(private = "file")
ios_gc_count :: proc() -> int {
	controllers := ios_gc_controllers()
	if controllers == nil {return 0}
	count := int(ios_send_uint(controllers, "count"))
	n := 0
	for i in 0 ..< count {
		c := ios_send1(controllers, "objectAtIndex:", uint(i))
		if c != nil && ios_gc_profile(c) != nil {n += 1}
	}
	return n
}

@(private = "file")
ios_gc_pressed :: proc(profile: rawptr, sel: cstring) -> bool {
	el := ios_gc_child(profile, sel)
	if el == nil || !ios_responds(el, "isPressed") {return false}
	return ios_send_bool(el, "isPressed")
}

@(private = "file")
ios_gc_element_value :: proc(el: rawptr) -> f32 {
	if el == nil || !ios_responds(el, "value") {return 0}
	return ios_send_f32(el, "value")
}

@(private = "file")
ios_gc_read :: proc(profile: rawptr) -> Gamepad_State {
	st: Gamepad_State
	st.connected = true
	set_btn :: proc(st: ^Gamepad_State, profile: rawptr, sel: cstring, btn: Gamepad_Button) {
		if ios_gc_pressed(profile, sel) {st.buttons += {btn}}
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
	st.left_trigger = clamp(ios_gc_element_value(ios_gc_child(profile, "leftTrigger")), 0, 1)
	st.right_trigger = clamp(ios_gc_element_value(ios_gc_child(profile, "rightTrigger")), 0, 1)

	read_stick :: proc(profile: rawptr, sel: cstring) -> (x, y: f32) {
		stick := ios_gc_child(profile, sel)
		if stick == nil {return 0, 0}
		x = clamp(ios_gc_element_value(ios_gc_child(stick, "xAxis")), -1, 1)
		y = clamp(-ios_gc_element_value(ios_gc_child(stick, "yAxis")), -1, 1)
		return
	}
	st.left_x, st.left_y = read_stick(profile, "leftThumbstick")
	st.right_x, st.right_y = read_stick(profile, "rightThumbstick")

	dpad := ios_gc_child(profile, "dpad")
	if dpad != nil {
		set_btn(&st, dpad, "up", .DPad_Up)
		set_btn(&st, dpad, "down", .DPad_Down)
		set_btn(&st, dpad, "left", .DPad_Left)
		set_btn(&st, dpad, "right", .DPad_Right)
	}
	return st
}

@(private = "file")
ios_gc_release :: proc(obj: rawptr) {
	if obj != nil {ios_send(obj, "release")}
}

@(private = "file")
ios_gc_retain :: proc(obj: rawptr) -> rawptr {
	if obj == nil {return nil}
	return ios_send(obj, "retain")
}

@(private = "file")
ios_gc_locality :: proc(haptics: rawptr, want_const: rawptr, want: string) -> rawptr {
	localities := ios_gc_child(haptics, "supportedLocalities")
	if localities == nil || !ios_responds(localities, "objectEnumerator") {return nil}
	enumerator := ios_send(localities, "objectEnumerator")
	for {
		el := ios_send(enumerator, "nextObject")
		if el == nil {break}
		if want_const != nil {
			if el == want_const {return el}
			if ios_responds(el, "isEqual:") && ios_send_bool1(el, "isEqual:", want_const) {
				return el
			}
		}
		name := string(ios_utf8(el))
		equal_ci :: proc(a: string, b: string) -> bool {
			if len(a) != len(b) {return false}
			for j in 0 ..< len(a) {
				ca, cb := a[j], b[j]
				if ca >= 'A' && ca <= 'Z' {ca += 'a' - 'A'}
				if cb >= 'A' && cb <= 'Z' {cb += 'a' - 'A'}
				if ca != cb {return false}
			}
			return true
		}
		if equal_ci(name, want) {return el}
	}
	return nil
}

@(private = "file")
ios_gc_supports :: proc(index: int) -> bool {
	controller, _ := ios_gc_controller_at(index)
	if controller == nil {return false}
	haptics := ios_gc_child(controller, "haptics")
	if haptics == nil {return false}
	for pair in ([?]struct{ c: rawptr, n: string }{
		{GCHapticsLocalityLeftHandle, "leftHandle"},
		{GCHapticsLocalityRightHandle, "rightHandle"},
		{GCHapticsLocalityHandles, "handles"},
		{GCHapticsLocalityDefault, "default"},
		{GCHapticsLocalityAll, "all"},
	}) {
		if ios_gc_locality(haptics, pair.c, pair.n) != nil {return true}
	}
	return false
}

@(private = "file")
ios_gc_make_array :: proc() -> rawptr {
	cls := ios_class("NSMutableArray")
	if cls == nil {return nil}
	arr := ios_send(cls, "alloc")
	if arr == nil {return nil}
	return ios_send(arr, "init")
}

@(private = "file")
ios_gc_send_intensity :: proc(player: rawptr, intensity: f32) -> bool {
	cls := ios_class("CHHapticDynamicParameter")
	if cls == nil || !ios_responds(player, "sendParameters:atTime:error:") {return false}
	param := ios_send(cls, "alloc")
	param = ios_send3(param, "initWithParameterID:value:relativeTime:", CHHapticDynamicParameterIDHapticIntensityControl, intensity, f64(0))
	if param == nil {return false}
	arr := ios_gc_make_array()
	if arr == nil {
		ios_gc_release(param)
		return false
	}
	ios_send1(arr, "addObject:", param)
	ios_gc_release(param)
	err: rawptr
	ok := ios_send_bool3(player, "sendParameters:atTime:error:", arr, f64(0), &err)
	ios_gc_release(arr)
	return ok
}

@(private = "file")
ios_gc_make_pattern :: proc(intensity: f32, duration_sec: f64 = 86400) -> rawptr {
	event_cls := ios_class("CHHapticEvent")
	param_cls := ios_class("CHHapticEventParameter")
	pattern_cls := ios_class("CHHapticPattern")
	if event_cls == nil || param_cls == nil || pattern_cls == nil {return nil}

	make_param :: proc(cls: rawptr, id_const: rawptr, value: f32) -> rawptr {
		param := ios_send(cls, "alloc")
		param = ios_send2(param, "initWithParameterID:value:", id_const, value)
		return param
	}

	params := ios_gc_make_array()
	intensity_param := make_param(param_cls, CHHapticEventParameterIDHapticIntensity, intensity)
	sharpness_param := make_param(param_cls, CHHapticEventParameterIDHapticSharpness, f32(0.5))
	if intensity_param != nil {ios_send1(params, "addObject:", intensity_param)}
	if sharpness_param != nil {ios_send1(params, "addObject:", sharpness_param)}
	ios_gc_release(intensity_param)
	ios_gc_release(sharpness_param)
	if params == nil {return nil}

	event := ios_send(event_cls, "alloc")
	event = ios_send4(event, "initWithEventType:parameters:relativeTime:duration:", CHHapticEventTypeHapticContinuous, params, f64(0), duration_sec)
	ios_gc_release(params)
	if event == nil {return nil}

	events := ios_gc_make_array()
	empty := ios_gc_make_array()
	if events == nil || empty == nil {
		ios_gc_release(event)
		ios_gc_release(events)
		ios_gc_release(empty)
		return nil
	}
	ios_send1(events, "addObject:", event)
	ios_gc_release(event)

	err: rawptr
	pattern := ios_send(pattern_cls, "alloc")
	pattern = ios_send3(pattern, "initWithEvents:parameters:error:", events, empty, &err)
	ios_gc_release(events)
	ios_gc_release(empty)
	return pattern
}

@(private = "file")
ios_gc_apply_slot :: proc(
	slot: ^Ios_Haptic_Player,
	haptics: rawptr,
	locality: rawptr,
	intensity: f32,
	stop: bool,
) -> bool {
	if stop {
		if slot.player == nil {return true}
		return ios_gc_send_intensity(slot.player, 0)
	}
	if slot.player != nil {
		return ios_gc_send_intensity(slot.player, clamp(intensity, 0, 1))
	}
	if !ios_responds(haptics, "createEngineWithLocality:") {return false}
	engine := ios_send1(haptics, "createEngineWithLocality:", locality)
	if engine == nil {return false}
	engine = ios_gc_retain(engine)

	err: rawptr
	started := false
	if ios_responds(engine, "startAndReturnError:") {
		started = ios_send_bool1(engine, "startAndReturnError:", &err)
	} else if ios_responds(engine, "startWithCompletionHandler:") {
		ios_send1(engine, "startWithCompletionHandler:", rawptr(nil))
		started = true
	}
	if !started {
		ios_gc_release(engine)
		return false
	}

	pattern := ios_gc_make_pattern(clamp(intensity, 0, 1))
	if pattern == nil {
		ios_gc_release(engine)
		return false
	}
	player: rawptr
	if ios_responds(engine, "createPlayerWithPattern:error:") {
		player = ios_send2(engine, "createPlayerWithPattern:error:", pattern, &err)
	} else if ios_responds(engine, "makePlayerWithPattern:error:") {
		player = ios_send2(engine, "makePlayerWithPattern:error:", pattern, &err)
	}
	ios_gc_release(pattern)
	if player == nil {
		ios_gc_release(engine)
		return false
	}
	player = ios_gc_retain(player)
	player_started := false
	if ios_responds(player, "startAtTime:error:") {
		player_started = ios_send_bool2(player, "startAtTime:error:", f64(0), &err)
	}
	if !player_started {
		ios_gc_release(player)
		ios_gc_release(engine)
		return false
	}
	slot.locality = ios_gc_retain(locality)
	slot.engine = engine
	slot.player = player
	return true
}

@(private = "file")
ios_gc_clear_cache :: proc(cache: ^Ios_Haptic_Cache) {
	for i in 0 ..< len(cache.players) {
		ios_gc_release(cache.players[i].player)
		ios_gc_release(cache.players[i].engine)
		ios_gc_release(cache.players[i].locality)
		cache.players[i] = {}
	}
	cache.controller = nil
}

@(private = "file")
ios_gc_apply_vibration :: proc(index: int, low, high: f32, stop: bool) -> bool {
	if index < 0 || index >= len(ios_haptic_cache) {return false}
	controller, _ := ios_gc_controller_at(index)
	if controller == nil {return false}
	haptics := ios_gc_child(controller, "haptics")
	if haptics == nil {return false}
	cache := &ios_haptic_cache[index]
	if cache.controller != controller {
		ios_gc_clear_cache(cache)
		cache.controller = controller
	}
	left_loc := ios_gc_locality(haptics, GCHapticsLocalityLeftHandle, "leftHandle")
	right_loc := ios_gc_locality(haptics, GCHapticsLocalityRightHandle, "rightHandle")
	if left_loc != nil && right_loc != nil {
		ok_left := ios_gc_apply_slot(&cache.players[0], haptics, left_loc, low, stop)
		ok_right := ios_gc_apply_slot(&cache.players[1], haptics, right_loc, high, stop)
		return ok_left || ok_right
	}
	for pair in ([?]struct{ c: rawptr, n: string }{
		{GCHapticsLocalityHandles, "handles"},
		{GCHapticsLocalityDefault, "default"},
		{GCHapticsLocalityAll, "all"},
	}) {
		loc := ios_gc_locality(haptics, pair.c, pair.n)
		if loc != nil {
			return ios_gc_apply_slot(&cache.players[2], haptics, loc, max(low, high), stop)
		}
	}
	return false
}

platform_gamepad_count :: proc() -> int {
	pool := ios_pool_push()
	defer ios_pool_drain(pool)
	return ios_gc_count()
}

platform_gamepad_state :: proc(index: int) -> (state: Gamepad_State, ok: bool) {
	pool := ios_pool_push()
	defer ios_pool_drain(pool)
	_, profile := ios_gc_controller_at(index)
	if profile == nil {return {}, false}
	return ios_gc_read(profile), true
}

platform_gamepad_supports_vibration :: proc(index: int) -> bool {
	pool := ios_pool_push()
	defer ios_pool_drain(pool)
	return ios_gc_supports(index)
}

platform_gamepad_set_vibration :: proc(index: int, low, high: f32, duration_ms: u32) -> bool {
	_ = duration_ms // pattern runs until the core layer stops us
	pool := ios_pool_push()
	defer ios_pool_drain(pool)
	return ios_gc_apply_vibration(index, low, high, false)
}

platform_gamepad_stop_vibration :: proc(index: int) -> bool {
	pool := ios_pool_push()
	defer ios_pool_drain(pool)
	if !ios_gc_supports(index) {return false}
	return ios_gc_apply_vibration(index, 0, 0, true)
}

@(private = "file")
ios_device_engine: rawptr
@(private = "file")
ios_device_player: rawptr

@(private = "file")
ios_device_haptics :: proc(duration_ms: u32, strength: f32, stop: bool) -> bool {
	if stop {
		if ios_device_player == nil {return ios_device_engine != nil}
		return ios_gc_send_intensity(ios_device_player, 0)
	}
	cls := ios_class("CHHapticEngine")
	if cls == nil {return false}
	caps := ios_send(cls, "capabilitiesForHardware")
	if caps != nil && ios_responds(caps, "supportsHaptics") {
		if !ios_send_bool(caps, "supportsHaptics") {return false}
	}
	err: rawptr
	if ios_device_engine == nil {
		engine := ios_send(cls, "alloc")
		if engine == nil {return false}
		if ios_responds(engine, "initAndReturnError:") {
			engine = ios_send1(engine, "initAndReturnError:", &err)
		} else if ios_responds(engine, "init") {
			engine = ios_send(engine, "init")
		}
		if engine == nil {return false}
		engine = ios_gc_retain(engine)
		started := false
		if ios_responds(engine, "startAndReturnError:") {
			started = ios_send_bool1(engine, "startAndReturnError:", &err)
		} else if ios_responds(engine, "startWithCompletionHandler:") {
			ios_send1(engine, "startWithCompletionHandler:", rawptr(nil))
			started = true
		}
		if !started {
			ios_gc_release(engine)
			return false
		}
		ios_device_engine = engine
	}
	pattern := ios_gc_make_pattern(clamp(strength, 0, 1), f64(duration_ms) / 1000.0)
	if pattern == nil {return false}
	if ios_device_player != nil {
		if ios_responds(ios_device_player, "stopAtTime:error:") {
			_ = ios_send_bool2(ios_device_player, "stopAtTime:error:", f64(0), &err)
		}
		ios_gc_release(ios_device_player)
		ios_device_player = nil
	}
	player: rawptr
	if ios_responds(ios_device_engine, "createPlayerWithPattern:error:") {
		player = ios_send2(ios_device_engine, "createPlayerWithPattern:error:", pattern, &err)
	} else if ios_responds(ios_device_engine, "makePlayerWithPattern:error:") {
		player = ios_send2(ios_device_engine, "makePlayerWithPattern:error:", pattern, &err)
	}
	ios_gc_release(pattern)
	if player == nil {return false}
	player = ios_gc_retain(player)
	player_started := false
	if ios_responds(player, "startAtTime:error:") {
		player_started = ios_send_bool2(player, "startAtTime:error:", f64(0), &err)
	}
	if !player_started {
		ios_gc_release(player)
		return false
	}
	ios_device_player = player
	return true
}

platform_vibrate :: proc(duration_ms: u32, strength: f32) -> bool {
	pool := ios_pool_push()
	defer ios_pool_drain(pool)
	return ios_device_haptics(duration_ms, strength, false)
}

platform_stop_vibration :: proc() -> bool {
	pool := ios_pool_push()
	defer ios_pool_drain(pool)
	return ios_device_haptics(0, 0, true)
}

// ---------------------------------------------------------------------------
// Native accessors
// ---------------------------------------------------------------------------

is_wayland :: proc() -> bool {return false}

display_x11 :: proc() -> rawptr {return nil}
display_wayland :: proc() -> rawptr {return nil}

layer_osx :: proc() -> rawptr {
	return rawptr(window_metal_layer(ios_win))
}

macos_move_to_resource_dir :: proc() {
	bundle := ios_send(ios_class("NSBundle"), "mainBundle")
	if bundle == nil {return}
	path := ios_utf8(ios_send(bundle, "resourcePath"))
	if path == nil {return}
	_ = os.chdir(string(path))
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
window_view_osx :: proc(win: ^Window) -> rawptr {
	if win == nil {return nil}
	return win.src.view
}
window_get_window_osx :: proc(win: ^Window) -> rawptr {
	if win == nil {return nil}
	return win.src.window
}
window_set_layer_osx :: proc(win: ^Window, layer: rawptr) {
	// UIView's layer is read-only (its class is fixed by layerClass);
	// swapping it after creation is not supported on iOS.
	_ = win
	_ = layer
}
window_wayland :: proc(win: ^Window) -> rawptr {
	_ = win
	return nil
}

@(private)
window_metal_layer :: proc(win: ^Window) -> ^MetalLayer {
	if win == nil || win.src.view == nil {return nil}
	if win.src.metal_layer == nil {
		win.src.metal_layer = ios_send(win.src.view, "layer")
	}
	if win.src.metal_layer == nil {return nil}
	bounds := objc.Rect {
		origin = {0, 0},
		size = objc.Size{width = objc.Float(f64(win.w)), height = objc.Float(f64(win.h))},
	}
	ios_update_metal_layer(win, bounds)
	return (^MetalLayer)(win.src.metal_layer)
}

key_map_phys :: proc(key: Key) -> Key {
	return key
}





} // ODIN_PLATFORM_SUBTARGET == .iPhone || .iPhoneSimulator
