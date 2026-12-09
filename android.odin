// Android (NativeActivity + NDK native_app_glue) backend.
#+build linux

package wind

import "base:runtime"
import "core:dynlib"
import "core:fmt"
import "core:strconv"
import "core:strings"
import "core:sys/posix"
import "core:unicode/utf16"
import egl "vendor:egl"

when ODIN_PLATFORM_SUBTARGET == .Android {

// ---------------------------------------------------------------------------
// NDK ABI
// ---------------------------------------------------------------------------

ANativeWindow :: distinct rawptr
AInputQueue :: distinct rawptr
AInput_Event :: distinct rawptr
ALooper :: distinct rawptr
AConfiguration :: distinct rawptr
AAssetManager :: distinct rawptr

ARect :: struct {
	left, top, right, bottom: i32,
}

ANativeWindow_Buffer :: struct {
	width, height, stride, format: i32,
	bits:                          rawptr,
	reserved:                      [6]u32,
}

Android_App :: struct {
	userData:         rawptr,
	onAppCmd:         proc "c" (app: ^Android_App, cmd: i32),
	onInputEvent:     proc "c" (app: ^Android_App, event: ^AInput_Event) -> i32,
	activity:         ^Android_Activity,
	config:           ^AConfiguration,
	savedState:       rawptr,
	savedStateSize:   uint,
	looper:           ^ALooper,
	inputQueue:       ^AInputQueue,
	window:           ^ANativeWindow,
	contentRect:      ARect,
	activityState:    i32,
	destroyRequested: i32,
}

Android_Activity :: struct {
	callbacks:        rawptr,
	vm:               ^Java_VM,
	env:              ^JNI_Env,
	clazz:            JNI_Object,
	internalDataPath: cstring,
	externalDataPath: cstring,
	sdkVersion:       i32,
	instance:         rawptr,
	assetManager:     ^AAssetManager,
	obbPath:          cstring,
}

Android_Poll_Source :: struct {
	id:      i32,
	app:     ^Android_App,
	process: proc "c" (app: ^Android_App, source: ^Android_Poll_Source),
}

foreign import android "system:android"
@(default_calling_convention = "c")
foreign android {
	ANativeWindow_getWidth            :: proc(w: ^ANativeWindow) -> i32 ---
	ANativeWindow_getHeight           :: proc(w: ^ANativeWindow) -> i32 ---
	ANativeWindow_lock                :: proc(w: ^ANativeWindow, out_buffer: ^ANativeWindow_Buffer, dirty: rawptr) -> i32 ---
	ANativeWindow_unlockAndPost       :: proc(w: ^ANativeWindow) -> i32 ---
	ANativeWindow_setBuffersGeometry  :: proc(w: ^ANativeWindow, width, height, format: i32) -> i32 ---
	ANativeWindow_acquire             :: proc(w: ^ANativeWindow) ---
	ANativeWindow_release             :: proc(w: ^ANativeWindow) ---
	ALooper_pollOnce                  :: proc(timeout_ms: i32, out_fd: ^i32, out_events: ^i32, out_data: ^rawptr) -> i32 ---
	ALooper_addFd                     :: proc(looper: ^ALooper, fd: i32, ident: i32, events: i32, callback: rawptr, data: rawptr) -> i32 ---
	ALooper_removeFd                  :: proc(looper: ^ALooper, fd: i32) -> i32 ---
	AInputEvent_getType               :: proc(e: ^AInput_Event) -> i32 ---
	AInputEvent_getSource             :: proc(e: ^AInput_Event) -> i32 ---
	AKeyEvent_getAction               :: proc(e: ^AInput_Event) -> i32 ---
	AKeyEvent_getKeyCode              :: proc(e: ^AInput_Event) -> i32 ---
	AKeyEvent_getMetaState            :: proc(e: ^AInput_Event) -> i32 ---
	AKeyEvent_getRepeatCount          :: proc(e: ^AInput_Event) -> i32 ---
	AKeyEvent_getFlags                :: proc(e: ^AInput_Event) -> i32 ---
	AKeyEvent_getScanCode             :: proc(e: ^AInput_Event) -> i32 ---
	AMotionEvent_getAction            :: proc(e: ^AInput_Event) -> i32 ---
	AMotionEvent_getActionButton      :: proc(e: ^AInput_Event) -> i32 ---
	AMotionEvent_getButtonState       :: proc(e: ^AInput_Event) -> i32 ---
	AMotionEvent_getMetaState         :: proc(e: ^AInput_Event) -> i32 ---
	AMotionEvent_getPointerCount      :: proc(e: ^AInput_Event) -> uint ---
	AMotionEvent_getPointerId         :: proc(e: ^AInput_Event, index: uint) -> i32 ---
	AMotionEvent_getToolType          :: proc(e: ^AInput_Event, index: uint) -> i32 ---
	AMotionEvent_getX                 :: proc(e: ^AInput_Event, index: uint) -> f32 ---
	AMotionEvent_getY                 :: proc(e: ^AInput_Event, index: uint) -> f32 ---
	AMotionEvent_getPressure          :: proc(e: ^AInput_Event, index: uint) -> f32 ---
	AMotionEvent_getAxisValue         :: proc(e: ^AInput_Event, axis: i32, index: uint) -> f32 ---
	AMotionEvent_getHistorySize       :: proc(e: ^AInput_Event) -> uint ---
	AMotionEvent_getHistoricalX       :: proc(e: ^AInput_Event, index, history: uint) -> f32 ---
	AMotionEvent_getHistoricalY       :: proc(e: ^AInput_Event, index, history: uint) -> f32 ---
	AMotionEvent_getHistoricalPressure :: proc(e: ^AInput_Event, index, history: uint) -> f32 ---
	AConfiguration_getDensity         :: proc(c: ^AConfiguration) -> i32 ---
	AConfiguration_getScreenWidthDp   :: proc(c: ^AConfiguration) -> i32 ---
	AConfiguration_getScreenHeightDp  :: proc(c: ^AConfiguration) -> i32 ---
	ANativeActivity_showSoftInput     :: proc(a: ^Android_Activity, flags: u32) ---
	ANativeActivity_hideSoftInput     :: proc(a: ^Android_Activity, flags: u32) ---
	ANativeActivity_setWindowFlags   :: proc(a: ^Android_Activity, add_flags, remove_flags: u32) ---
	ANativeActivity_finish           :: proc(a: ^Android_Activity) ---
}

// ---------------------------------------------------------------------------
// JNI ABI
// ---------------------------------------------------------------------------

JNI_Object :: distinct rawptr
JNI_Method :: distinct rawptr
JNI_Field :: distinct rawptr

JNI_Value :: struct #raw_union {
	z: u8,
	b: i8,
	c: u16,
	s: i16,
	i: i32,
	j: i64,
	f: f32,
	d: f64,
	l: JNI_Object,
}

JNI_Env :: struct {
	functions: [^]rawptr,
}

JNI_Invoke_Interface :: struct {
	reserved0:                   rawptr,
	reserved1:                   rawptr,
	reserved2:                   rawptr,
	DestroyJavaVM:               proc "c" (vm: ^Java_VM) -> i32,
	AttachCurrentThread:         proc "c" (vm: ^Java_VM, env: ^^JNI_Env, args: rawptr) -> i32,
	DetachCurrentThread:         proc "c" (vm: ^Java_VM) -> i32,
	GetEnv:                      proc "c" (vm: ^Java_VM, env: ^^JNI_Env, version: i32) -> i32,
	AttachCurrentThreadAsDaemon: proc "c" (vm: ^Java_VM, env: ^^JNI_Env, args: rawptr) -> i32,
}

Java_VM :: struct {
	functions: ^JNI_Invoke_Interface,
}

@(private = "file")
JNI_FindClass :: 6
@(private = "file")
JNI_PushLocalFrame :: 19
@(private = "file")
JNI_PopLocalFrame :: 20
@(private = "file")
JNI_NewGlobalRef :: 21
@(private = "file")
JNI_DeleteGlobalRef :: 22
@(private = "file")
JNI_DeleteLocalRef :: 23
@(private = "file")
JNI_NewObject :: 28
@(private = "file")
JNI_GetObjectClass :: 31
@(private = "file")
JNI_GetMethodID :: 33
@(private = "file")
JNI_CallObjectMethod :: 34
@(private = "file")
JNI_CallBooleanMethod :: 37
@(private = "file")
JNI_CallIntMethod :: 49
@(private = "file")
JNI_CallFloatMethod :: 55
@(private = "file")
JNI_CallVoidMethod :: 61
@(private = "file")
JNI_GetFieldID :: 94
@(private = "file")
JNI_GetObjectField :: 95
@(private = "file")
JNI_GetIntField :: 100
@(private = "file")
JNI_GetFloatField :: 102
@(private = "file")
JNI_SetIntField :: 109
@(private = "file")
JNI_SetFloatField :: 111
@(private = "file")
JNI_GetStaticMethodID :: 113
@(private = "file")
JNI_CallStaticObjectMethod :: 114
@(private = "file")
JNI_CallStaticIntMethod :: 129
@(private = "file")
JNI_CallStaticLongMethod :: 132
@(private = "file")
JNI_CallStaticVoidMethodA :: 143
@(private = "file")
JNI_NewString :: 163
@(private = "file")
JNI_GetStringLength :: 164
@(private = "file")
JNI_GetStringChars :: 165
@(private = "file")
JNI_ReleaseStringChars :: 166
@(private = "file")
JNI_GetArrayLength :: 171
@(private = "file")
JNI_GetObjectArrayElement :: 173
@(private = "file")
JNI_NewIntArray :: 179
@(private = "file")
JNI_SetIntArrayRegion :: 211
@(private = "file")
JNI_ExceptionCheck :: 228
@(private = "file")
JNI_ExceptionClear :: 17

@(private = "file")
JNI_OK :: 0
@(private = "file")
JNI_VERSION_1_6 :: 0x0001_0006

// ---------------------------------------------------------------------------
// Constants
// ---------------------------------------------------------------------------

@(private = "file")
AKEY_EVENT_ACTION_DOWN :: 0
@(private = "file")
AKEY_EVENT_ACTION_UP :: 1
@(private = "file")
AKEY_EVENT_ACTION_MULTIPLE :: 2

@(private = "file")
AINPUT_EVENT_TYPE_KEY :: 1
@(private = "file")
AINPUT_EVENT_TYPE_MOTION :: 2

@(private = "file")
AMOTION_EVENT_ACTION_DOWN :: 0
@(private = "file")
AMOTION_EVENT_ACTION_UP :: 1
@(private = "file")
AMOTION_EVENT_ACTION_MOVE :: 2
@(private = "file")
AMOTION_EVENT_ACTION_CANCEL :: 3
@(private = "file")
AMOTION_EVENT_ACTION_OUTSIDE :: 4
@(private = "file")
AMOTION_EVENT_ACTION_POINTER_DOWN :: 5
@(private = "file")
AMOTION_EVENT_ACTION_POINTER_UP :: 6
@(private = "file")
AMOTION_EVENT_ACTION_HOVER_MOVE :: 7
@(private = "file")
AMOTION_EVENT_ACTION_SCROLL :: 8
@(private = "file")
AMOTION_EVENT_ACTION_HOVER_ENTER :: 9
@(private = "file")
AMOTION_EVENT_ACTION_HOVER_EXIT :: 10
@(private = "file")
AMOTION_EVENT_ACTION_BUTTON_PRESS :: 11
@(private = "file")
AMOTION_EVENT_ACTION_BUTTON_RELEASE :: 12
@(private = "file")
AMOTION_EVENT_ACTION_MASK :: 0xff
@(private = "file")
AMOTION_EVENT_ACTION_POINTER_INDEX_SHIFT :: 8

@(private = "file")
AMOTION_EVENT_BUTTON_PRIMARY :: 1
@(private = "file")
AMOTION_EVENT_BUTTON_SECONDARY :: 2
@(private = "file")
AMOTION_EVENT_BUTTON_TERTIARY :: 4
@(private = "file")
AMOTION_EVENT_BUTTON_BACK :: 8
@(private = "file")
AMOTION_EVENT_BUTTON_FORWARD :: 16

@(private = "file")
AMOTION_EVENT_TOOL_TYPE_FINGER :: 1
@(private = "file")
AMOTION_EVENT_TOOL_TYPE_STYLUS :: 2
@(private = "file")
AMOTION_EVENT_TOOL_TYPE_MOUSE :: 3
@(private = "file")
AMOTION_EVENT_TOOL_TYPE_ERASER :: 4

@(private = "file")
AINPUT_SOURCE_CLASS_MASK :: 0x0000_00ff
@(private = "file")
AINPUT_SOURCE_CLASS_POINTER :: 0x0000_0002
@(private = "file")
AINPUT_SOURCE_TOUCHSCREEN :: 0x0000_1002
@(private = "file")
AINPUT_SOURCE_MOUSE :: 0x0000_2002
@(private = "file")
AINPUT_SOURCE_STYLUS :: 0x0000_4002

@(private = "file")
AMOTION_EVENT_AXIS_HSCROLL :: 0x0a
@(private = "file")
AMOTION_EVENT_AXIS_VSCROLL :: 0x0b

@(private = "file")
AMETA_SHIFT_ON :: 0x1
@(private = "file")
AMETA_ALT_ON :: 0x2
@(private = "file")
AMETA_SYM_ON :: 0x4
@(private = "file")
AMETA_CTRL_ON :: 0x1000
@(private = "file")
AMETA_META_ON :: 0x10000
@(private = "file")
AMETA_CAPS_LOCK_ON :: 0x0010_0000
@(private = "file")
AMETA_NUM_LOCK_ON :: 0x0020_0000
@(private = "file")
AMETA_SCROLL_LOCK_ON :: 0x0040_0000

// From <android/native_app_glue/android_native_app_glue.h>.
@(private = "file")
APP_CMD_INPUT_CHANGED :: 0
@(private = "file")
APP_CMD_INIT_WINDOW :: 1
@(private = "file")
APP_CMD_TERM_WINDOW :: 2
@(private = "file")
APP_CMD_WINDOW_RESIZED :: 3
@(private = "file")
APP_CMD_WINDOW_REDRAW_NEEDED :: 4
@(private = "file")
APP_CMD_CONTENT_RECT_CHANGED :: 5
@(private = "file")
APP_CMD_GAINED_FOCUS :: 6
@(private = "file")
APP_CMD_LOST_FOCUS :: 7
@(private = "file")
APP_CMD_CONFIG_CHANGED :: 8
@(private = "file")
APP_CMD_LOW_MEMORY :: 9
@(private = "file")
APP_CMD_START :: 10
@(private = "file")
APP_CMD_RESUME :: 11
@(private = "file")
APP_CMD_SAVE_STATE :: 12
@(private = "file")
APP_CMD_PAUSE :: 13
@(private = "file")
APP_CMD_STOP :: 14
@(private = "file")
APP_CMD_DESTROY :: 15

@(private = "file")
LOOPER_ID_MAIN :: 1
@(private = "file")
LOOPER_ID_INPUT :: 2
@(private = "file")
LOOPER_ID_USER :: 3

@(private = "file")
ALOOPER_EVENT_INPUT :: 1

@(private = "file")
WINDOW_FORMAT_RGBA_8888 :: 1
@(private = "file")
WINDOW_FORMAT_RGBX_8888 :: 2
@(private = "file")
WINDOW_FORMAT_RGB_565 :: 4
@(private = "file")
WINDOW_FORMAT_RGBA_F16 :: 22

@(private = "file")
AWINDOW_FLAG_NOT_TOUCHABLE :: 0x0000_0010
@(private = "file")
AWINDOW_FLAG_LAYOUT_NO_LIMITS :: 0x0000_0200
@(private = "file")
AWINDOW_FLAG_FULLSCREEN :: 0x0000_0400
@(private = "file")
AWINDOW_FLAG_FORCE_NOT_FULLSCREEN :: 0x0000_0800

@(private = "file")
DISPLAY_STATE_ON :: 2

// ---------------------------------------------------------------------------
// Platform types
// ---------------------------------------------------------------------------

Platform_Info :: struct {
	dnd_build: bool,
	dnd_root:  ^Drop_Data,
	dnd_cur:   ^Drop_Data,
}

Window_Src :: struct {
	window:                ^ANativeWindow,
	gl_context:            ^GL_Context,
	hidden:                bool,
	minimized:             bool,
	maximized:             bool,
	floating:              bool,
	min_w, min_h:          i32,
	max_w, max_h:          i32,
}

Native_Image :: struct {
	buffer: [^]u8,
	window: ^ANativeWindow,
	w, h:   i32,
	format: Format,
}

Surface :: struct {
	data:         []u8,
	w, h:         i32,
	format:       Format,
	convert_func: Image_Convert_Func,
	native:       Native_Image,
}

GL_Context_Kind :: enum u8 {
	EGL,
}

GL_Context :: struct {
	kind:         GL_Context_Kind,
	ctx:          rawptr,
	egl_display:  egl.Display,
	egl_config:   egl.Config,
	egl_surface:  egl.Surface,
	egl_context:  egl.Context,
	major, minor: i32,
}

@(private = "file")
Android_Cursor :: struct {
	type:   i32,
	custom: bool,
	data:   []u8,
	w, h:   i32,
	format: Format,
}

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

@(private = "file")
android_app: ^Android_App
@(private = "file")
android_activity: ^Android_Activity
@(private = "file")
android_window: ^ANativeWindow
@(private = "file")
android_win: ^Window
@(private = "file")
android_egl_display: egl.Display
@(private = "file")
android_stop_pipe: [2]posix.FD
@(private = "file")
android_stop_valid: bool
@(private = "file")
android_stop_registered: bool
@(private = "file")
android_stop_requested: bool
@(private = "file")
android_close_sent: bool
@(private = "file")
android_primary_touch: i32 = -1
@(private = "file")
android_last_density: i32
@(private = "file")
android_mouse_x, android_mouse_y: i32
@(private = "file")
android_mouse_valid: bool
@(private = "file")
android_mouse_button_state: i32
@(private = "file")
android_poll_context: runtime.Context
@(private = "file")
android_gles_lib: dynlib.Library
@(private = "file")
android_gles_load_attempted: bool
@(private = "file")
android_egl_lib: dynlib.Library
@(private = "file")
android_egl_load_attempted: bool
@(private = "file")
android_ime_active: bool
@(private = "file")
android_last_drag_type: Transfer_Type

// ---------------------------------------------------------------------------
// Public Android entry API
// ---------------------------------------------------------------------------

android_set_app :: proc(app: ^Android_App) {android_app = app}

android_init :: proc(
	app: ^Android_App,
	class_name: string = "wind",
	flags: Init_Flags = {},
) -> Error {
	android_set_app(app)
	return init(class_name, flags)
}

android_show_soft_keyboard :: proc(show: bool) {
	if android_activity == nil {return}
	if android_java_ui_bool("showKeyboardUI", "(Landroid/app/NativeActivity;Z)V", show) {
		android_ime_active = show
	}
}

android_finish :: proc() {
	if android_activity != nil {ANativeActivity_finish(android_activity)}
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

@(private = "file")
android_ensure_egl_display :: proc() -> egl.Display {
	if android_egl_display != nil {return android_egl_display}
	d := egl.GetDisplay(egl.DEFAULT_DISPLAY)
	if d == nil {return nil}
	major, minor: i32
	if !egl.Initialize(d, &major, &minor) {return nil}
	android_egl_display = d
	return d
}

@(private = "file")
android_density :: proc() -> f32 {
	config := android_app != nil ? android_app.config : nil
	if config == nil {return 1}
	density := AConfiguration_getDensity(config)
	if density <= 0 {return 1}
	return f32(density) / 160.0
}

@(private = "file")
android_px_to_logical :: proc(v: f32) -> i32 {
	return i32(v / android_density())
}

@(private = "file")
android_window_size :: proc() -> (w, h: i32) {
	window := android_window
	if window == nil && android_app != nil {window = android_app.window}
	if window != nil {
		density := android_density()
		w = i32(f32(ANativeWindow_getWidth(window)) / density)
		h = i32(f32(ANativeWindow_getHeight(window)) / density)
	}
	if w <= 0 || h <= 0 {
		config := android_app != nil ? android_app.config : nil
		if config != nil {
			w = AConfiguration_getScreenWidthDp(config)
			h = AConfiguration_getScreenHeightDp(config)
		}
	}
	return max(w, 1), max(h, 1)
}

@(private = "file")
android_drain_stop_pipe :: proc() {
	if android_stop_valid {
		buf: [64]u8
		for {
			n := posix.read(android_stop_pipe[0], &buf[0], uint(len(buf)))
			if n <= 0 {break}
		}
	}
	android_stop_requested = false
}

@(private = "file")
android_looper_poll :: proc(timeout_ms: i32, out_data: ^rawptr) -> i32 {
	android_poll_context = context
	return ALooper_pollOnce(timeout_ms, nil, nil, out_data)
}

// ---------------------------------------------------------------------------
// Key mapping
// ---------------------------------------------------------------------------

@(private = "file")
android_key_table := [?]struct {
	code: i32,
	key:  Key,
} {
	{7, .Num_0},
	{8, .Num_1},
	{9, .Num_2},
	{10, .Num_3},
	{11, .Num_4},
	{12, .Num_5},
	{13, .Num_6},
	{14, .Num_7},
	{15, .Num_8},
	{16, .Num_9},
	{29, .A},
	{30, .B},
	{31, .C},
	{32, .D},
	{33, .E},
	{34, .F},
	{35, .G},
	{36, .H},
	{37, .I},
	{38, .J},
	{39, .K},
	{40, .L},
	{41, .M},
	{42, .N},
	{43, .O},
	{44, .P},
	{45, .Q},
	{46, .R},
	{47, .S},
	{48, .T},
	{49, .U},
	{50, .V},
	{51, .W},
	{52, .X},
	{53, .Y},
	{54, .Z},
	{55, .Comma},
	{56, .Period},
	{68, .Backtick},
	{69, .Minus},
	{70, .Equal},
	{71, .Bracket},
	{72, .CloseBracket},
	{73, .BackSlash},
	{74, .Semicolon},
	{75, .Apostrophe},
	{76, .Slash},
	{61, .Tab},
	{62, .Space},
	{66, .Return},
	{67, .BackSpace},
	{112, .Delete},
	{111, .Escape},
	{4, .Escape}, // BACK
	{19, .Up},
	{20, .Down},
	{21, .Left},
	{22, .Right},
	{92, .PageUp},
	{93, .PageDown},
	{122, .Home},
	{123, .End},
	{124, .Insert},
	{82, .Menu},
	{59, .ShiftL},
	{60, .ShiftR},
	{113, .ControlL},
	{114, .ControlR},
	{57, .AltL},
	{58, .AltR},
	{117, .SuperL},
	{118, .SuperR},
	{115, .CapsLock},
	{116, .ScrollLock},
	{143, .NumLock},
	{120, .PrintScreen},
	{121, .Pause},
	// F1..F12
	{131, .F1},
	{132, .F2},
	{133, .F3},
	{134, .F4},
	{135, .F5},
	{136, .F6},
	{137, .F7},
	{138, .F8},
	{139, .F9},
	{140, .F10},
	{141, .F11},
	{142, .F12},
	// Numpad
	{144, .Pad0},
	{145, .Pad1},
	{146, .Pad2},
	{147, .Pad3},
	{148, .Pad4},
	{149, .Pad5},
	{150, .Pad6},
	{151, .Pad7},
	{152, .Pad8},
	{153, .Pad9},
	{154, .PadSlash},
	{155, .PadMultiply},
	{156, .PadMinus},
	{157, .PadPlus},
	{158, .PadPeriod},
	{160, .PadReturn},
	{161, .PadEqual},
}

@(private = "file")
android_key_from_code :: proc(code: i32) -> Key {
	if code < 0 {return .None}
	for entry in android_key_table {
		if entry.code == code {return entry.key}
	}
	return .None
}

@(private = "file")
android_key_char :: proc(code: i32, shift, caps: bool) -> u32 {
	upper := shift != caps
	if code >= 29 && code <= 54 { // A..Z
		c := u32('a') + u32(code - 29)
		return upper ? c - 32 : c
	}
	if code >= 7 && code <= 16 { // 0..9
		if shift {
			symbols := ")!@#$%^&*("
			return u32(symbols[int(code - 7)])
		}
		return u32('0') + u32(code - 7)
	}
	if code >= 144 && code <= 153 { // numpad 0..9
		return u32('0') + u32(code - 144)
	}
	lower, upper_ch: u32
	switch code {
	case 62:
		return ' '
	case 61:
		return '\t'
	case 66, 160:
		return '\n'
	case 67:
		return '\b'
	case 112:
		return 127
	case 154:
		return '/'
	case 155:
		return '*'
	case 156:
		return '-'
	case 157:
		return '+'
	case 158:
		return '.'
	case 159:
		return ','
	case 161:
		return '='
	case 68:
		lower, upper_ch = '`', '~'
	case 69:
		lower, upper_ch = '-', '_'
	case 70:
		lower, upper_ch = '=', '+'
	case 71:
		lower, upper_ch = '[', '{'
	case 72:
		lower, upper_ch = ']', '}'
	case 73:
		lower, upper_ch = '\\', '|'
	case 74:
		lower, upper_ch = ';', ':'
	case 75:
		lower, upper_ch = '\'', '"'
	case 76:
		lower, upper_ch = '/', '?'
	case 55:
		lower, upper_ch = ',', '<'
	case 56:
		lower, upper_ch = '.', '>'
	case 81:
		lower, upper_ch = '+', '+'
	case:
		return 0
	}
	return shift ? upper_ch : lower
}

@(private = "file")
android_unicode_key_char :: proc(code, meta: i32) -> u32 {
	if android_activity == nil {return 0}
	env, attached := android_jni_env()
	if env == nil {return 0}
	defer android_jni_detach(attached)
	if android_jni_push_local_frame(env, 8) != 0 {return 0}
	defer android_jni_pop_local_frame(env)
	cls := android_jni_get_object_class(env, android_activity.clazz)
	if cls == nil {return 0}
	method := android_jni_get_static_method(env, cls, "unicodeChar", "(II)I")
	if method == nil {return 0}
	value := android_jni_call_static_int_2(env, cls, method, code, meta)
	return value > 0 ? u32(value) : 0
}

@(private = "file")
android_modifiers :: proc(meta: i32) -> Key_Modifiers {
	mod: Key_Modifiers
	if meta & AMETA_SHIFT_ON != 0 {mod += {.Shift}}
	if meta & AMETA_ALT_ON != 0 {mod += {.Alt}}
	if meta & AMETA_CTRL_ON != 0 {mod += {.Control}}
	if meta & AMETA_META_ON != 0 {mod += {.Super}}
	if meta & AMETA_CAPS_LOCK_ON != 0 {mod += {.CapsLock}}
	if meta & AMETA_NUM_LOCK_ON != 0 {mod += {.NumLock}}
	if meta & AMETA_SCROLL_LOCK_ON != 0 {mod += {.ScrollLock}}
	return mod
}

platform_init_keycodes :: proc() {
	for i in 0 ..< 256 {info.keycodes[i] = .None}
	for entry in android_key_table {
		if entry.code >= 0 && entry.code < 256 {info.keycodes[entry.code] = entry.key}
	}
}

// ---------------------------------------------------------------------------
// Lifecycle
// ---------------------------------------------------------------------------

platform_init :: proc(class_name: string, flags: Init_Flags) -> i32 {
	if android_app == nil {return 1}
	_ = class_name
	_ = flags

	android_activity = android_app.activity
	android_app.onAppCmd = android_on_app_cmd
	android_app.onInputEvent = android_on_input_event
	android_close_sent = false
	android_primary_touch = -1
	android_last_density = android_app.config != nil ? AConfiguration_getDensity(android_app.config) : 0
	android_mouse_valid = false
	android_mouse_button_state = 0

	if posix.pipe(&android_stop_pipe) == .OK {
		android_stop_valid = true
		for fd in android_stop_pipe {
			fl := posix.fcntl(fd, .GETFL, 0)
			posix.fcntl(fd, .SETFL, fl | posix.O_NONBLOCK)
		}
		if android_app.looper != nil {
			android_stop_registered =
				ALooper_addFd(
					android_app.looper,
					i32(android_stop_pipe[0]),
					LOOPER_ID_USER,
					ALOOPER_EVENT_INPUT,
					nil,
					nil,
				) >=
				0
		}
	}
	return 0
}

platform_deinit :: proc() {
	if android_app != nil {
		if android_stop_registered && android_app.looper != nil {
			ALooper_removeFd(android_app.looper, i32(android_stop_pipe[0]))
		}
		android_app.onAppCmd = nil
		android_app.onInputEvent = nil
	}
	android_stop_registered = false
	if android_stop_valid {
		posix.close(android_stop_pipe[0])
		posix.close(android_stop_pipe[1])
		android_stop_pipe = {}
		android_stop_valid = false
	}
	android_stop_requested = false

	if android_egl_display != nil {
		egl.MakeCurrent(android_egl_display, nil, nil, nil)
		egl.Terminate(android_egl_display)
		android_egl_display = nil
	}
	if android_gles_lib != nil {
		dynlib.unload_library(android_gles_lib)
		android_gles_lib = nil
	}
	android_gles_load_attempted = false
	if android_egl_lib != nil {
		dynlib.unload_library(android_egl_lib)
		android_egl_lib = nil
	}
	android_egl_load_attempted = false
	if vulkan_lib != nil {
		dynlib.unload_library(vulkan_lib)
		vulkan_lib = nil
	}
	vulkan_load_attempted = false

	android_win = nil
	android_window = nil
	android_activity = nil
	android_app = nil
	android_close_sent = false
	android_primary_touch = -1
	android_last_density = 0
	android_mouse_valid = false
	android_mouse_button_state = 0
	android_ime_active = false
}

@(private = "file")
android_on_app_cmd :: proc "c" (app: ^Android_App, cmd: i32) {
	context = android_poll_context
	win := android_win
	switch cmd {
	case APP_CMD_INIT_WINDOW:
		android_window = app.window
		if android_window != nil {
			ANativeWindow_setBuffersGeometry(android_window, 0, 0, WINDOW_FORMAT_RGBA_8888)
		}
		if win != nil {
			win.src.window = android_window
			w, h := android_window_size()
			if w != win.w || h != win.h {
				win.w, win.h = w, h
				window_resized_callback(win, w, h)
			} else {
				window_refresh_callback(win, 0, 0, w, h)
			}
			if win.src.minimized {platform_window_restore(win)}
			if win.src.gl_context != nil {platform_window_make_current_context_opengl(win)}
		}
		android_poll_monitors_impl()

	case APP_CMD_TERM_WINDOW:
		if win != nil && win.src.gl_context != nil && win.src.gl_context.egl_surface != nil {
			egl.MakeCurrent(win.src.gl_context.egl_display, nil, nil, nil)
			egl.DestroySurface(
				win.src.gl_context.egl_display,
				win.src.gl_context.egl_surface,
			)
			win.src.gl_context.egl_surface = nil
		}
		if win != nil {win.src.window = nil}
		android_window = nil
		android_ime_active = false

	case APP_CMD_WINDOW_RESIZED, APP_CMD_CONTENT_RECT_CHANGED, APP_CMD_WINDOW_REDRAW_NEEDED:
		android_window = app.window
		if win != nil {
			win.src.window = android_window
			w, h := android_window_size()
			if w != win.w || h != win.h {
				win.w, win.h = w, h
				window_resized_callback(win, w, h)
			} else {
				window_refresh_callback(win, 0, 0, w, h)
			}
		}

	case APP_CMD_GAINED_FOCUS:
		if win != nil {window_focus_callback(win, true)}

	case APP_CMD_LOST_FOCUS:
		if win != nil {
			win.internal.mod = {}
			window_focus_callback(win, false)
		}

	case APP_CMD_CONFIG_CHANGED:
		density := app.config != nil ? AConfiguration_getDensity(app.config) : 0
		if density > 0 && density != android_last_density {
			android_last_density = density
			scale := f32(density) / 160.0
			if win != nil {scale_updated_callback(win, scale, scale)}
		}
		android_poll_monitors_impl()
		if win != nil {
			w, h := android_window_size()
			if w != win.w || h != win.h {
				win.w, win.h = w, h
				window_resized_callback(win, w, h)
			}
		}

	case APP_CMD_PAUSE, APP_CMD_STOP:
		if win != nil && !win.src.minimized {
			win.src.minimized = true
			window_minimized_callback(win)
		}

	case APP_CMD_RESUME, APP_CMD_START:
		if win != nil && win.src.minimized {
			platform_window_restore(win)
		}

	case APP_CMD_DESTROY:
		android_close_sent = true
		if win != nil {window_close_callback(win)}

	case:
	}
}

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

platform_poll_events :: proc() {
	reset_prev_state()
	if android_app == nil {return}

	out_data: rawptr
	for {
		ident := android_looper_poll(0, &out_data)
		if ident < 0 {break}
		if ident == LOOPER_ID_USER {android_drain_stop_pipe()}
		if out_data != nil {
			source := (^Android_Poll_Source)(out_data)
			if source.process != nil {source.process(android_app, source)}
			out_data = nil
		}
	}

	android_poll_java_input()

	if android_app.destroyRequested != 0 && android_win != nil && !android_close_sent {
		android_close_sent = true
		window_close_callback(android_win)
	}
}

platform_wait_for_event :: proc(wait_ms: i32) {
	if android_app == nil {return}
	if android_stop_requested {android_drain_stop_pipe(); return}

	out_data: rawptr
	ident := android_looper_poll(wait_ms, &out_data)
	if ident < 0 {return}
	if ident == LOOPER_ID_USER {
		android_drain_stop_pipe()
		return
	}
	if out_data != nil {
		source := (^Android_Poll_Source)(out_data)
		if source.process != nil {source.process(android_app, source)}
	}
	android_poll_java_input()
}

platform_stop_check_events :: proc() {
	android_stop_requested = true
	if !android_stop_valid {return}
	byte: u8 = 0
	posix.write(android_stop_pipe[1], &byte, 1)
}

// ---------------------------------------------------------------------------
// Window
// ---------------------------------------------------------------------------

platform_create_window :: proc(name: string, flags: Window_Flags, win: ^Window) -> ^Window {
	if android_app == nil || android_win != nil {return nil}
	_ = name

	out_data: rawptr
	for android_app.window == nil {
		if android_app.destroyRequested != 0 || android_stop_requested {return nil}
		ident := android_looper_poll(-1, &out_data)
		if ident < 0 {return nil}
		if ident == LOOPER_ID_USER {android_drain_stop_pipe()}
		if out_data != nil {
			source := (^Android_Poll_Source)(out_data)
			if source.process != nil {source.process(android_app, source)}
			out_data = nil
		}
	}

	android_window = android_app.window
	ANativeWindow_setBuffersGeometry(android_window, 0, 0, WINDOW_FORMAT_RGBA_8888)
	win.src.window = android_window
	win.x, win.y = 0, 0
	w, h := android_window_size()
	win.w, win.h = w, h
	win.src.hidden = .Hide in flags
	android_win = win

	if android_app.activityState == APP_CMD_RESUME || android_app.activityState == APP_CMD_START {
		if !win.internal.in_focus {window_focus_callback(win, true)}
	} else if android_app.activityState == APP_CMD_PAUSE ||
	   android_app.activityState == APP_CMD_STOP {
		win.src.minimized = true
		window_minimized_callback(win)
	}
	return win
}

platform_window_close :: proc(win: ^Window) {
	if win == nil {return}
	if win.src.gl_context != nil {
		platform_delete_context_opengl(win.src.gl_context)
		win.src.gl_context = nil
	}
	win.src.window = nil
	if android_win == win {
		android_win = nil
		android_window = nil
		android_close_sent = false
		android_primary_touch = -1
		android_mouse_button_state = 0
		android_mouse_valid = false
	}
}

platform_window_show :: proc(win: ^Window) {
	if win == nil {return}
	win.src.hidden = false
	_ = android_set_view_visibility(true)
}

platform_window_hide :: proc(win: ^Window) {
	if win == nil {return}
	win.src.hidden = true
	_ = android_set_view_visibility(false)
}

platform_window_move :: proc(win: ^Window, x, y: i32) {
	if win == nil {return}
	win.x, win.y = x, y
}

platform_window_resize :: proc(win: ^Window, w, h: i32) {
	if win == nil {return}
	win.w, win.h = max(w, 1), max(h, 1)
}

platform_window_set_aspect_ratio :: proc(win: ^Window, w, h: i32) {
	if win == nil {return}
	values := [2]i32{w, h}
	_ = android_java_ui_ints("setAspectRatioUI", "(Landroid/app/NativeActivity;II)V", values[:])
}

platform_window_set_min_size :: proc(win: ^Window, w, h: i32) {
	if win == nil {return}
	win.src.min_w, win.src.min_h = max(w, 0), max(h, 0)
	android_apply_size_limits(win)
}

platform_window_set_max_size :: proc(win: ^Window, w, h: i32) {
	if win == nil {return}
	win.src.max_w, win.src.max_h = max(w, 0), max(h, 0)
	android_apply_size_limits(win)
}

@(private = "file")
android_apply_size_limits :: proc(win: ^Window) {
	density := android_density()
	values := [4]i32 {
		i32(f32(win.src.min_w) * density),
		i32(f32(win.src.min_h) * density),
		i32(f32(win.src.max_w) * density),
		i32(f32(win.src.max_h) * density),
	}
	_ = android_java_ui_ints(
		"setSizeLimitsUI",
		"(Landroid/app/NativeActivity;IIII)V",
		values[:],
	)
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

	_ = android_java_ui_noarg("minimizeUI", "(Landroid/app/NativeActivity;)V")
	window_minimized_callback(win)
}

platform_window_restore :: proc(win: ^Window) {
	if win == nil {return}
	was_restorable := win.src.maximized || win.src.minimized
	win.src.maximized = false
	win.src.minimized = false
	if was_restorable {window_restored_callback(win, win.x, win.y, win.w, win.h)}
}

platform_window_focus :: proc(win: ^Window) {
	if win == nil {return}
	_ = android_request_focus()
}
platform_window_raise :: proc(win: ^Window) {
	if win == nil {return}
	_ = android_java_ui_noarg("raiseUI", "(Landroid/app/NativeActivity;)V")
}
platform_window_set_fullscreen :: proc(win: ^Window, fullscreen: bool) {
	if win == nil || android_activity == nil {return}
	if fullscreen {
		ANativeActivity_setWindowFlags(
			android_activity,
			AWINDOW_FLAG_FULLSCREEN | AWINDOW_FLAG_LAYOUT_NO_LIMITS,
			AWINDOW_FLAG_FORCE_NOT_FULLSCREEN,
		)
	} else {
		ANativeActivity_setWindowFlags(
			android_activity,
			AWINDOW_FLAG_FORCE_NOT_FULLSCREEN,
			AWINDOW_FLAG_FULLSCREEN | AWINDOW_FLAG_LAYOUT_NO_LIMITS,
		)
	}
	_ = android_set_immersive(fullscreen)
}

platform_window_set_floating :: proc(win: ^Window, floating: bool) {
	if win == nil {return}
	win.src.floating = floating
}

platform_window_set_opacity :: proc(win: ^Window, opacity: u8) {
	if win == nil {return}
	_ = android_java_ui_float(
		"setOpacityUI",
		"(Landroid/app/NativeActivity;F)V",
		f32(opacity) / 255.0,
	)
}
platform_window_set_border :: proc(win: ^Window, border: bool) {}
platform_window_set_title :: proc(win: ^Window, name: string) {
	if win == nil {return}
	_ = android_java_ui_string(
		"setTitleUI",
		"(Landroid/app/NativeActivity;Ljava/lang/String;)V",
		name,
	)
}
platform_window_set_dnd :: proc(win: ^Window, allow: bool) {}
platform_window_set_mouse_passthrough :: proc(win: ^Window, passthrough: bool) {
	if win == nil || android_activity == nil {return}
	if passthrough {
		ANativeActivity_setWindowFlags(android_activity, AWINDOW_FLAG_NOT_TOUCHABLE, 0)
	} else {
		ANativeActivity_setWindowFlags(android_activity, 0, AWINDOW_FLAG_NOT_TOUCHABLE)
	}
}

platform_window_set_icon_ex :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	type: Icon_Flags,
) -> bool {
	if win == nil || data == nil || w <= 0 || h <= 0 {return false}
	if .Taskbar not_in type && .Both not_in type {return false}
	bpp := android_format_bytes_per_pixel(format)
	if bpp == 0 || len(data) < int(w) * int(h) * bpp {return false}
	if android_activity == nil {return false}

	env, attached := android_jni_env()
	if env == nil {return false}
	defer android_jni_detach(attached)
	if android_jni_push_local_frame(env, 8) != 0 {return false}
	defer android_jni_pop_local_frame(env)

	count := int(w) * int(h)
	pixels := make([]i32, count)
	defer delete(pixels)
	for i in 0 ..< count {
		px: [4]u8
		read_pixel(raw_data(data), i, format, &px)
		pixels[i] = i32(px[3]) << 24 | i32(px[0]) << 16 | i32(px[1]) << 8 | i32(px[2])
	}
	array := android_jni_new_int_array(env, i32(count))
	if array == nil {return false}
	android_jni_set_int_array_region(env, array, 0, i32(count), raw_data(pixels))

	args := [4]JNI_Value {
		{l = android_activity.clazz},
		{l = array},
		{i = w},
		{i = h},
	}
	return android_java_call_void(
		env,
		"setIconUI",
		"(Landroid/app/NativeActivity;[III)V",
		args[:],
	)
}

platform_window_set_cursor :: proc(win: ^Window, mouse: ^Cursor) -> bool {
	if win == nil {return false}
	if mouse == nil {return true}
	cursor := (^Android_Cursor)(rawptr(mouse^))
	if cursor == nil {return false}
	if cursor.custom {return android_set_custom_pointer_icon(cursor)}
	return android_set_pointer_icon_type(cursor.type)
}

platform_create_cursor_standard :: proc(icon: Cursor_Shape) -> ^Cursor {
	cursor := new(Android_Cursor)
	cursor.type = android_pointer_icon_type(icon)
	mouse := new(Cursor)
	mouse^ = Cursor(uintptr(cursor))
	return mouse
}

platform_create_cursor :: proc(data: []u8, w, h: i32, format: Format) -> ^Cursor {
	bpp := android_format_bytes_per_pixel(format)
	if data == nil || w <= 0 || h <= 0 || bpp == 0 {return nil}
	if len(data) < int(w) * int(h) * bpp {return nil}
	cursor := new(Android_Cursor)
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
	cursor := (^Android_Cursor)(rawptr(mouse^))
	if cursor != nil {
		delete(cursor.data)
		free(cursor)
	}
	mouse^ = 0
}

platform_window_move_cursor :: proc(win: ^Window, x, y: i32) {}

platform_window_set_cursor_visible :: proc(win: ^Window, show: bool) {
	if win == nil {return}
	_ = android_set_pointer_icon_type(show ? 1000 : 0) // ARROW / NULL (invisible)
}

platform_window_flash :: proc(win: ^Window, request: Flash_Request) {
	if win == nil {return}
	_ = android_java_ui_bool(
		"flashUI",
		"(Landroid/app/NativeActivity;Z)V",
		request == .Cancel,
	)
}

platform_window_fetch_size :: proc(win: ^Window) {
	if win == nil || win.src.window == nil {return}
	density := android_density()
	w := i32(f32(ANativeWindow_getWidth(win.src.window)) / density)
	h := i32(f32(ANativeWindow_getHeight(win.src.window)) / density)
	if w > 0 {win.w = w}
	if h > 0 {win.h = h}
}

platform_window_mouse :: proc(win: ^Window, x, y: ^i32) -> bool {
	if win == nil || !android_mouse_valid {return false}
	x^, y^ = android_mouse_x, android_mouse_y
	return true
}

platform_get_global_mouse :: proc(x, y: ^i32) -> bool {
	if !android_mouse_valid {return false}
	x^, y^ = android_mouse_x, android_mouse_y
	return true
}

platform_window_capture_mouse :: proc(win: ^Window, state: bool) {
	if win == nil {return}
	want := state || win.internal.raw_mouse
	_ = android_java_ui_bool("capturePointerUI", "(Landroid/app/NativeActivity;Z)V", want)
}

platform_set_raw_mouse_mode :: proc(win: ^Window, state: bool) {
	if win == nil {return}
	want := state || win.internal.capture_mouse
	_ = android_java_ui_bool("capturePointerUI", "(Landroid/app/NativeActivity;Z)V", want)
}

platform_window_is_hidden :: proc(win: ^Window) -> bool {
	return win != nil && win.src.hidden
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
	if win != nil {
		id := android_activity_display_id()
		for node := info.monitors.list.head; node != nil; node = node.next {
			if !node.disconnected && node.platform_id == u64(id) {return &node.mon}
		}
	}
	if info != nil && info.monitors.primary != nil {return &info.monitors.primary.mon}
	return primary_monitor()
}

// ---------------------------------------------------------------------------
// Input
// ---------------------------------------------------------------------------

@(private = "file")
android_update_mouse_pos :: proc(win: ^Window, x, y: i32) {
	android_mouse_x, android_mouse_y = x, y
	android_mouse_valid = true
	win.internal.last_mouse_x = x
	win.internal.last_mouse_y = y
}

@(private = "file")
android_mouse_button :: proc(mask: i32) -> (Mouse_Button, bool) {
	switch mask {
	case AMOTION_EVENT_BUTTON_PRIMARY:
		return .Left, true
	case AMOTION_EVENT_BUTTON_SECONDARY:
		return .Right, true
	case AMOTION_EVENT_BUTTON_TERTIARY:
		return .Middle, true
	case AMOTION_EVENT_BUTTON_BACK:
		return .Misc1, true
	case AMOTION_EVENT_BUTTON_FORWARD:
		return .Misc2, true
	}
	return .Left, false
}

@(private = "file")
android_update_mouse_buttons :: proc(win: ^Window, state: i32) {
	known := [?]i32 {
		AMOTION_EVENT_BUTTON_PRIMARY,
		AMOTION_EVENT_BUTTON_SECONDARY,
		AMOTION_EVENT_BUTTON_TERTIARY,
		AMOTION_EVENT_BUTTON_BACK,
		AMOTION_EVENT_BUTTON_FORWARD,
	}
	added := state &~ android_mouse_button_state
	removed := android_mouse_button_state &~ state
	for mask in known {
		if added & mask != 0 {
			if button, ok := android_mouse_button(mask); ok {
				mouse_button_callback(win, button, true)
			}
		}
		if removed & mask != 0 {
			if button, ok := android_mouse_button(mask); ok {
				mouse_button_callback(win, button, false)
			}
		}
	}
	android_mouse_button_state = state
}

@(private = "file")
android_on_input_event :: proc "c" (app: ^Android_App, event: ^AInput_Event) -> i32 {
	context = android_poll_context
	if event == nil {return 0}
	win := android_win
	if win == nil {return 0}

	switch AInputEvent_getType(event) {
	case AINPUT_EVENT_TYPE_KEY:
		return android_handle_key(win, event)
	case AINPUT_EVENT_TYPE_MOTION:
		return android_handle_motion(win, event)
	}
	return 0
}

@(private = "file")
android_handle_key :: proc(win: ^Window, event: ^AInput_Event) -> i32 {
	if android_ime_active {return 0}
	action := AKeyEvent_getAction(event)
	code := AKeyEvent_getKeyCode(event)
	meta := AKeyEvent_getMetaState(event)
	key := android_key_from_code(code)
	if key == .None {return 0}

	if action == AKEY_EVENT_ACTION_MULTIPLE {return 0}

	win.internal.mod = android_modifiers(meta)
	pressed := action == AKEY_EVENT_ACTION_DOWN
	repeat := AKeyEvent_getRepeatCount(event) > 0
	key_callback(win, key, win.internal.mod, repeat, pressed)

	if pressed {
		c := android_unicode_key_char(code, meta)
		if c == 0 {
			caps := .CapsLock in win.internal.mod
			c = android_key_char(code, .Shift in win.internal.mod, caps)
		}
		if c != 0 {
			key_char_callback(win, c)
		}
	}
	return 1
}

@(private = "file")
android_handle_motion :: proc(win: ^Window, event: ^AInput_Event) -> i32 {
	raw := AMotionEvent_getAction(event)
	action := raw & AMOTION_EVENT_ACTION_MASK
	index := (raw >> AMOTION_EVENT_ACTION_POINTER_INDEX_SHIFT) & 0xff
	source := AInputEvent_getSource(event)
	if win != nil {win.internal.mod = android_modifiers(AMotionEvent_getMetaState(event))}

	if source == AINPUT_SOURCE_TOUCHSCREEN {
		return android_handle_touch(win, event, action, index)
	}
	if source & AINPUT_SOURCE_CLASS_MASK == AINPUT_SOURCE_CLASS_POINTER {
		return android_handle_mouse(win, event, action)
	}
	return 0
}

@(private = "file")
android_handle_mouse :: proc(win: ^Window, event: ^AInput_Event, action: i32) -> i32 {
	x := android_px_to_logical(AMotionEvent_getX(event, 0))
	y := android_px_to_logical(AMotionEvent_getY(event, 0))
	android_update_mouse_pos(win, x, y)

	handled := true
	switch action {
	case AMOTION_EVENT_ACTION_HOVER_ENTER:
		mouse_notify_callback(win, x, y, true)
	case AMOTION_EVENT_ACTION_HOVER_EXIT:
		mouse_notify_callback(win, x, y, false)
	case AMOTION_EVENT_ACTION_HOVER_MOVE:
		if !win.internal.mouse_inside {mouse_notify_callback(win, x, y, true)}
		mouse_motion_callback(win, x, y)
	case AMOTION_EVENT_ACTION_DOWN, AMOTION_EVENT_ACTION_UP, AMOTION_EVENT_ACTION_MOVE, AMOTION_EVENT_ACTION_BUTTON_PRESS, AMOTION_EVENT_ACTION_BUTTON_RELEASE:
		mouse_motion_callback(win, x, y)
	case AMOTION_EVENT_ACTION_SCROLL:
		mouse_scroll_callback(
			win,
			AMotionEvent_getAxisValue(event, AMOTION_EVENT_AXIS_HSCROLL, 0),
			AMotionEvent_getAxisValue(event, AMOTION_EVENT_AXIS_VSCROLL, 0),
		)
	case:
		handled = false
	}

	android_update_mouse_buttons(win, AMotionEvent_getButtonState(event))
	return handled ? 1 : 0
}

@(private = "file")
android_touch_emit :: proc(
	win: ^Window,
	id: u32,
	x, y: i32,
	pressure: f32,
	act: Touch_Action,
) {
	touch_callback(win, id, x, y, pressure, act)
	android_update_mouse_pos(win, x, y)

	if act == .Down && android_primary_touch < 0 {
		android_primary_touch = i32(id)
		mouse_notify_callback(win, x, y, true)
		mouse_motion_callback(win, x, y)
		mouse_button_callback(win, .Left, true)
	} else if i32(id) == android_primary_touch {
		mouse_motion_callback(win, x, y)
		if act == .Up || act == .Cancel {
			mouse_button_callback(win, .Left, false)
			mouse_notify_callback(win, x, y, false)
			android_primary_touch = -1
		}
	}
}

@(private = "file")
android_handle_touch :: proc(
	win: ^Window,
	event: ^AInput_Event,
	action: i32,
	index: i32,
) -> i32 {
	count := AMotionEvent_getPointerCount(event)

	switch action {
	case AMOTION_EVENT_ACTION_DOWN, AMOTION_EVENT_ACTION_POINTER_DOWN:
		for i in 0 ..< count {
			if i32(i) != index {continue}
			id := AMotionEvent_getPointerId(event, i)
			x := android_px_to_logical(AMotionEvent_getX(event, i))
			y := android_px_to_logical(AMotionEvent_getY(event, i))
			p := AMotionEvent_getPressure(event, i)
			android_touch_emit(win, u32(id), x, y, p, .Down)
		}
	case AMOTION_EVENT_ACTION_MOVE:
		history := AMotionEvent_getHistorySize(event)
		for hi in 0 ..< history {
			for i in 0 ..< count {
				id := AMotionEvent_getPointerId(event, i)
				x := android_px_to_logical(AMotionEvent_getHistoricalX(event, i, hi))
				y := android_px_to_logical(AMotionEvent_getHistoricalY(event, i, hi))
				p := AMotionEvent_getHistoricalPressure(event, i, hi)
				android_touch_emit(win, u32(id), x, y, p, .Move)
			}
		}
		for i in 0 ..< count {
			id := AMotionEvent_getPointerId(event, i)
			x := android_px_to_logical(AMotionEvent_getX(event, i))
			y := android_px_to_logical(AMotionEvent_getY(event, i))
			p := AMotionEvent_getPressure(event, i)
			android_touch_emit(win, u32(id), x, y, p, .Move)
		}
	case AMOTION_EVENT_ACTION_UP, AMOTION_EVENT_ACTION_POINTER_UP:
		for i in 0 ..< count {
			if i32(i) != index {continue}
			id := AMotionEvent_getPointerId(event, i)
			x := android_px_to_logical(AMotionEvent_getX(event, i))
			y := android_px_to_logical(AMotionEvent_getY(event, i))
			p := AMotionEvent_getPressure(event, i)
			android_touch_emit(win, u32(id), x, y, p, .Up)
		}
		if action == AMOTION_EVENT_ACTION_UP && android_primary_touch >= 0 {
			x, y := win.internal.last_mouse_x, win.internal.last_mouse_y
			mouse_button_callback(win, .Left, false)
			mouse_notify_callback(win, x, y, false)
			android_primary_touch = -1
		}
	case AMOTION_EVENT_ACTION_CANCEL, AMOTION_EVENT_ACTION_OUTSIDE:
		for i in 0 ..< count {
			id := AMotionEvent_getPointerId(event, i)
			x := android_px_to_logical(AMotionEvent_getX(event, i))
			y := android_px_to_logical(AMotionEvent_getY(event, i))
			p := AMotionEvent_getPressure(event, i)
			android_touch_emit(win, u32(id), x, y, p, .Cancel)
		}
		if android_primary_touch >= 0 {
			mouse_button_callback(win, .Left, false)
			mouse_notify_callback(
				win,
				win.internal.last_mouse_x,
				win.internal.last_mouse_y,
				false,
			)
			android_primary_touch = -1
		}
	}
	return 1
}

@(private = "file")
android_ime_emit_text :: proc(text: string) {
	win := android_win
	if win == nil {return}
	for r in text {
		if r == '\b' {
			key_callback(win, .BackSpace, win.internal.mod, false, true)
			key_char_callback(win, '\b')
			key_callback(win, .BackSpace, win.internal.mod, false, false)
		} else {
			key_char_callback(win, u32(r))
		}
	}
}

@(private = "file")
android_poll_java_input :: proc() {
	if android_activity == nil {return}
	env, attached := android_jni_env()
	if env == nil {return}
	defer android_jni_detach(attached)
	if android_jni_push_local_frame(env, 64) != 0 {return}
	defer android_jni_pop_local_frame(env)

	cls := android_jni_get_object_class(env, android_activity.clazz)
	if cls == nil {return}
	win := android_win

	poll_text := android_jni_get_static_method(env, cls, "pollText", "()Ljava/lang/String;")
	if poll_text != nil {
		for {
			text_obj := android_jni_call_static_object_0(env, cls, poll_text)
			if text_obj == nil {break}
			bytes, ok := android_jni_utf8(env, text_obj)
			android_jni_delete_local_ref(env, text_obj)
			if !ok {break}
			android_ime_emit_text(string(bytes))
			delete(bytes)
		}
	}

	poll_key := android_jni_get_static_method(env, cls, "pollKey", "()J")
	if poll_key != nil {
		for {
			packed := android_jni_call_static_long_0(env, cls, poll_key)
			if packed < 0 {break}
			if win == nil {continue}
			code := i32(u64(packed) >> 32)
			action := i32(u64(packed) & 0xffff_ffff)
			key := android_key_from_code(code)
			if key == .None {continue}
			pressed := action == AKEY_EVENT_ACTION_DOWN
			key_callback(win, key, win.internal.mod, false, pressed)
			if pressed {
				caps := .CapsLock in win.internal.mod
				if c := android_key_char(code, .Shift in win.internal.mod, caps); c != 0 {
					key_char_callback(win, c)
				}
			}
		}
	}
	android_poll_java_dnd(env, cls, win)
	android_poll_java_pointer(env, cls, win)
	_ = android_jni_exception_check(env)
}

@(private = "file")
android_poll_java_dnd :: proc(env: ^JNI_Env, cls: JNI_Object, win: ^Window) {
	poll_drag := android_jni_get_static_method(env, cls, "pollDrag", "()J")
	if poll_drag != nil {
		for {
			packed := android_jni_call_static_long_0(env, cls, poll_drag)
			if packed < 0 {break}
			v := u64(packed)
			action := i32(v >> 40)
			x := i32((v >> 24) & 0xffff)
			y := i32((v >> 8) & 0xffff)
			typ := Transfer_Type(v & 0xff)
			if typ > .Unknown {typ = .Unknown}
			if win == nil {continue}
			density := android_density()
			x = i32(f32(x) / density)
			y = i32(f32(y) / density)
			switch action {
			case 1:
				data_drag_callback(win, typ, .Enter, x, y)
			case 2:
				data_drag_callback(win, typ, .Move, x, y)
			case 3:
				data_drag_callback(win, typ, .Exit, x, y)
			case 4:
				android_last_drag_type = typ
				data_drag_callback(win, typ, .Move, x, y)
			case 0:
				data_drag_callback(win, typ, .None, x, y)
			}
		}
	}

	poll_drop := android_jni_get_static_method(env, cls, "pollDrop", "()Ljava/lang/String;")
	if poll_drop != nil {
		for {
			obj := android_jni_call_static_object_0(env, cls, poll_drop)
			if obj == nil {break}
			bytes, ok := android_jni_utf8(env, obj)
			android_jni_delete_local_ref(env, obj)
			if !ok {break}
			if win != nil && len(bytes) > 0 {
				typ := android_last_drag_type
				if typ == .Unknown || typ == .None {
					text := string(bytes)
					typ = .Text
					if strings.has_prefix(text, "http://") ||
					   strings.has_prefix(text, "https://") {
						typ = .URL
					}
				}
				data_drop_callback(win, cstring(raw_data(bytes)), uint(len(bytes)), typ)
			}
			delete(bytes)
		}
	}
}

@(private = "file")
android_handle_pointer_string :: proc(win: ^Window, s: string) {
	// Encoded by WindActivity as "dx,dy,buttons".
	first := strings.index_byte(s, ',')
	if first < 0 {return}
	rest := s[first + 1:]
	second := strings.index_byte(rest, ',')
	if second < 0 {return}
	dx, dx_ok := strconv.parse_f32(s[:first])
	dy, dy_ok := strconv.parse_f32(rest[:second])
	buttons, buttons_ok := strconv.parse_int(rest[second + 1:])
	if !dx_ok || !dy_ok || !buttons_ok {return}
	if win.internal.raw_mouse || win.internal.capture_mouse {
		raw_motion_callback(win, dx, dy)
	}
	android_update_mouse_buttons(win, i32(buttons))
}

@(private = "file")
android_poll_java_pointer :: proc(env: ^JNI_Env, cls: JNI_Object, win: ^Window) {
	poll := android_jni_get_static_method(env, cls, "pollPointer", "()Ljava/lang/String;")
	if poll == nil {return}
	for {
		obj := android_jni_call_static_object_0(env, cls, poll)
		if obj == nil {break}
		bytes, ok := android_jni_utf8(env, obj)
		android_jni_delete_local_ref(env, obj)
		if !ok {break}
		if win != nil {android_handle_pointer_string(win, string(bytes))}
		delete(bytes)
	}
}

// ---------------------------------------------------------------------------
// EGL / OpenGL ES
// ---------------------------------------------------------------------------

platform_create_context_opengl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	d := android_ensure_egl_display()
	if d == nil {return nil}

	h := hints
	if h == nil {
		defaults := DEFAULT_GL_HINTS
		h = &defaults
	}

	if !egl.BindAPI(egl.OPENGL_ES_API) {
		debug_report(.Error, .EGL, "android: eglBindAPI(OPENGL_ES) failed")
		return nil
	}

	major := clamp(h.major, 2, 3)
	renderable: i32 = major >= 3 ? egl.OPENGL_ES3_BIT : egl.OPENGL_ES2_BIT
	config_attribs := [21]i32 {
		egl.SURFACE_TYPE,
		egl.WINDOW_BIT,
		egl.RENDERABLE_TYPE,
		renderable,
		egl.RED_SIZE,
		h.red,
		egl.GREEN_SIZE,
		h.green,
		egl.BLUE_SIZE,
		h.blue,
		egl.ALPHA_SIZE,
		h.alpha,
		egl.DEPTH_SIZE,
		h.depth,
		egl.STENCIL_SIZE,
		h.stencil,
		egl.SAMPLE_BUFFERS,
		h.samples > 0 ? 1 : 0,
		egl.SAMPLES,
		h.samples,
		egl.NONE,
	}
	config: egl.Config
	num: i32
	if !egl.ChooseConfig(d, &config_attribs[0], &config, 1, &num) || num == 0 {
		debug_report(.Error, .EGL, "android: eglChooseConfig found no config")
		return nil
	}

	ctx_attribs := [3]i32 {
		egl.CONTEXT_CLIENT_VERSION,
		major,
		egl.NONE,
	}
	share := h.share != nil ? h.share.egl_context : egl.Context(nil)
	ctx := egl.CreateContext(d, config, share, &ctx_attribs[0])
	if ctx == nil {
		debug_report(.Error, .EGL, "android: eglCreateContext failed")
		return nil
	}

	out := new(GL_Context)
	out.kind = .EGL
	out.ctx = rawptr(ctx)
	out.egl_display = d
	out.egl_config = config
	out.egl_context = ctx
	out.major = major
	out.minor = h.minor
	return out
}

platform_delete_context_opengl :: proc(ctx: ^GL_Context) {
	if ctx == nil {return}
	if ctx.egl_display != nil {
		egl.MakeCurrent(ctx.egl_display, nil, nil, nil)
		if ctx.egl_surface != nil {egl.DestroySurface(ctx.egl_display, ctx.egl_surface)}
		if ctx.egl_context != nil {egl.DestroyContext(ctx.egl_display, ctx.egl_context)}
	}
	free(ctx)
}

@(private = "file")
android_egl_ensure_surface :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if win == nil || ctx == nil {return false}
	if ctx.egl_surface != nil {return true}
	if win.src.window == nil {return false}
	ctx.egl_surface = egl.CreateWindowSurface(
		ctx.egl_display,
		ctx.egl_config,
		egl.NativeWindowType(rawptr(win.src.window)),
		nil,
	)
	if ctx.egl_surface == nil {
		debug_report(
			.Error,
			.EGL,
			fmt.tprintf("android: eglCreateWindowSurface failed (0x%x)", egl.GetError()),
		)
		return false
	}
	return true
}

@(private = "file")
android_egl_make_current :: proc(ctx: ^GL_Context) -> bool {
	if ctx == nil || ctx.egl_surface == nil {return false}
	if egl.MakeCurrent(ctx.egl_display, ctx.egl_surface, ctx.egl_surface, ctx.egl_context) {
		return true
	}
	err := egl.GetError()
	debug_report(.Error, .EGL, fmt.tprintf("android: eglMakeCurrent failed (0x%x)", err))
	if err == egl.CONTEXT_LOST || err == egl.BAD_SURFACE {
		egl.MakeCurrent(ctx.egl_display, nil, nil, nil)
		egl.DestroySurface(ctx.egl_display, ctx.egl_surface)
		ctx.egl_surface = nil
	}
	return false
}

platform_window_set_context_opengl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if win == nil {return false}
	if ctx == nil {
		if win.src.gl_context != nil {
			egl.MakeCurrent(win.src.gl_context.egl_display, nil, nil, nil)
		}
		win.src.gl_context = nil
		return true
	}
	if !android_egl_ensure_surface(win, ctx) {return false}
	if !android_egl_make_current(ctx) {return false}
	win.src.gl_context = ctx
	return true
}

platform_window_get_context_opengl :: proc(win: ^Window) -> ^GL_Context {
	if win == nil {return nil}
	return win.src.gl_context
}

platform_window_make_current_context_opengl :: proc(win: ^Window) {
	if win == nil {return}
	ctx := win.src.gl_context
	if ctx == nil {return}
	if !android_egl_ensure_surface(win, ctx) {return}
	_ = android_egl_make_current(ctx)
}

platform_window_swap_buffers_opengl :: proc(win: ^Window) {
	if win == nil {return}
	ctx := win.src.gl_context
	if ctx == nil || ctx.egl_surface == nil {return}
	if egl.SwapBuffers(ctx.egl_display, ctx.egl_surface) {return}
	err := egl.GetError()
	debug_report(.Error, .EGL, fmt.tprintf("android: eglSwapBuffers failed (0x%x)", err))
	if err == egl.CONTEXT_LOST || err == egl.BAD_SURFACE {
		egl.MakeCurrent(ctx.egl_display, nil, nil, nil)
		egl.DestroySurface(ctx.egl_display, ctx.egl_surface)
		ctx.egl_surface = nil
	}
}

platform_window_swap_interval_opengl :: proc(win: ^Window, interval: i32) {
	if win == nil {return}
	ctx := win.src.gl_context
	if ctx == nil {return}
	egl.SwapInterval(ctx.egl_display, interval)
}

platform_get_current_context_opengl :: proc() -> rawptr {
	return rawptr(egl.GetCurrentContext())
}

platform_get_current_surface_opengl :: proc() -> rawptr {
	return rawptr(egl.GetCurrentSurface(0x305A)) // EGL_DRAW
}

platform_get_proc_address_opengl :: proc(name: cstring) -> rawptr {
	if p := egl.GetProcAddress(name); p != nil {return p}
	if !android_gles_load_attempted {
		android_gles_load_attempted = true
		android_gles_lib, _ = dynlib.load_library("libGLESv2.so")
	}
	if android_gles_lib == nil {return nil}
	p, _ := dynlib.symbol_address(android_gles_lib, string(name))
	return p
}

platform_extension_supported_opengl :: proc(ext: string) -> bool {
	get_string := (proc "c" (name: u32) -> cstring)(
		platform_get_proc_address_opengl("glGetString"),
	)
	if get_string == nil {return false}
	exts := get_string(0x1F03) // GL_EXTENSIONS
	if exts == nil {return false}
	return strings.contains(string(exts), ext)
}

platform_create_context_egl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	return platform_create_context_opengl(hints)
}

platform_delete_context_egl :: proc(ctx: ^GL_Context) {platform_delete_context_opengl(ctx)}

platform_window_set_context_egl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	return platform_window_set_context_opengl(win, ctx)
}

platform_window_get_context_egl :: proc(win: ^Window) -> ^GL_Context {
	return platform_window_get_context_opengl(win)
}

platform_window_make_current_context_egl :: proc(win: ^Window) {
	platform_window_make_current_context_opengl(win)
}

platform_window_swap_buffers_egl :: proc(win: ^Window) {
	platform_window_swap_buffers_opengl(win)
}

platform_window_swap_interval_egl :: proc(win: ^Window, interval: i32) {
	platform_window_swap_interval_opengl(win, interval)
}

platform_get_display_egl :: proc() -> rawptr {return rawptr(android_ensure_egl_display())}

platform_get_current_context_egl :: proc() -> rawptr {
	return rawptr(egl.GetCurrentContext())
}

platform_get_current_surface_egl :: proc() -> rawptr {
	return rawptr(egl.GetCurrentSurface(0x305A))
}

platform_get_proc_address_egl :: proc(name: cstring) -> rawptr {
	if p := egl.GetProcAddress(name); p != nil {return p}
	if !android_egl_load_attempted {
		android_egl_load_attempted = true
		android_egl_lib, _ = dynlib.load_library("libEGL.so")
	}
	if android_egl_lib == nil {return nil}
	p, _ := dynlib.symbol_address(android_egl_lib, string(name))
	return p
}

platform_extension_supported_egl :: proc(ext: string) -> bool {
	d := android_ensure_egl_display()
	if d == nil {return false}
	exts := egl.QueryString(d, egl.EXTENSIONS)
	if exts == nil {return false}
	return strings.contains(string(exts), ext)
}

platform_egl_context_get_source_context :: proc(ctx: ^GL_Context) -> rawptr {
	if ctx == nil {return nil}
	return rawptr(ctx.egl_context)
}

platform_egl_context_get_surface :: proc(ctx: ^GL_Context) -> rawptr {
	if ctx == nil {return nil}
	return rawptr(ctx.egl_surface)
}

// ---------------------------------------------------------------------------
// Vulkan
// ---------------------------------------------------------------------------

Vulkan_Instance :: distinct rawptr
Vulkan_Physical_Device :: distinct rawptr
Vulkan_Surface :: distinct u64
Vulkan_Result :: distinct i32

VULKAN_SUCCESS :: Vulkan_Result(0)

@(private = "file")
VK_STRUCTURE_TYPE_ANDROID_SURFACE_CREATE_INFO_KHR :: i32(1000008000)

@(private = "file")
Android_Surface_Create_Info :: struct {
	s_type: i32,
	p_next: rawptr,
	flags:  u32,
	window: ^ANativeWindow,
}

@(private = "file")
PFN_vkCreateAndroidSurfaceKHR :: proc "c" (
	instance: Vulkan_Instance,
	create_info: ^Android_Surface_Create_Info,
	allocator: rawptr,
	surface: ^Vulkan_Surface,
) -> i32

@(private = "file")
vulkan_lib: dynlib.Library
@(private = "file")
vulkan_load_attempted: bool
@(private = "file")
android_vulkan_surface: Vulkan_Surface
@(private = "file")
required_extensions_android: [1]cstring = {"VK_KHR_android_surface"}

@(private = "file")
PFN_vkGetPhysicalDeviceSurfaceSupportKHR :: proc "c" (
	physical_device: Vulkan_Physical_Device,
	queue_family_index: u32,
	surface: Vulkan_Surface,
	supported: ^u32,
) -> i32

@(private = "file")
load_vulkan :: proc() -> bool {
	if vulkan_load_attempted {return vulkan_lib != nil}
	vulkan_load_attempted = true
	vulkan_lib, _ = dynlib.load_library("libvulkan.so")
	if vulkan_lib == nil {
		vulkan_lib, _ = dynlib.load_library("libvulkan.so.1")
	}
	return vulkan_lib != nil
}

instance_proc_address_vulkan :: proc(instance: Vulkan_Instance, procname: string) -> rawptr {
	if !load_vulkan() {return nil}
	ptr, found := dynlib.symbol_address(vulkan_lib, "vkGetInstanceProcAddr")
	if !found {return nil}
	get_proc := (proc "c" (instance: Vulkan_Instance, name: cstring) -> rawptr)(ptr)
	buf: [128]u8
	name := cstring(raw_data(procname))
	if len(procname) < len(buf) {
		copy(buf[:], procname)
		buf[len(procname)] = 0
		name = cstring(&buf[0])
	} else {
		name = strings.clone_to_cstring(procname, context.temp_allocator)
	}
	return get_proc(instance, name)
}

required_instance_extensions_vulkan :: proc() -> []cstring {
	return required_extensions_android[:]
}

window_create_surface_vulkan :: proc(
	win: ^Window,
	instance: Vulkan_Instance,
) -> (
	surface: Vulkan_Surface,
	result: Vulkan_Result,
) {
	if win == nil || win.src.window == nil {return {}, Vulkan_Result(-1)}
	proc_ptr := instance_proc_address_vulkan(instance, "vkCreateAndroidSurfaceKHR")
	if proc_ptr == nil {return {}, Vulkan_Result(-1)}
	create := (PFN_vkCreateAndroidSurfaceKHR)(proc_ptr)
	ci := Android_Surface_Create_Info {
		s_type = VK_STRUCTURE_TYPE_ANDROID_SURFACE_CREATE_INFO_KHR,
		window = win.src.window,
	}
	result = Vulkan_Result(create(instance, &ci, nil, &surface))
	if result == VULKAN_SUCCESS {android_vulkan_surface = surface}
	return
}

physical_device_presentation_support_vulkan :: proc(
	instance: Vulkan_Instance,
	physical_device: Vulkan_Physical_Device,
	queue_family_index: u32,
) -> bool {
	if android_vulkan_surface == 0 {return true} // no surface yet; cannot query
	proc_ptr := instance_proc_address_vulkan(instance, "vkGetPhysicalDeviceSurfaceSupportKHR")
	if proc_ptr == nil {return false}
	query := (PFN_vkGetPhysicalDeviceSurfaceSupportKHR)(proc_ptr)
	supported: u32
	if query(physical_device, queue_family_index, android_vulkan_surface, &supported) != 0 {
		return false
	}
	return supported != 0
}

// ---------------------------------------------------------------------------
// JNI helpers (clipboard)
// ---------------------------------------------------------------------------

@(private = "file")
android_jni_env :: proc() -> (env: ^JNI_Env, attached: bool) {
	if android_activity == nil || android_activity.vm == nil {return nil, false}
	vm := android_activity.vm
	if vm.functions == nil {return nil, false}

	if vm.functions.GetEnv(vm, &env, JNI_VERSION_1_6) == JNI_OK && env != nil {
		return env, false
	}
	env = nil
	if vm.functions.AttachCurrentThread(vm, &env, nil) != JNI_OK {return nil, false}
	return env, true
}

@(private = "file")
android_jni_detach :: proc(attached: bool) {
	if !attached || android_activity == nil || android_activity.vm == nil {return}
	if android_activity.vm.functions == nil {return}
	android_activity.vm.functions.DetachCurrentThread(android_activity.vm)
}

@(private = "file")
android_jni_find_class :: proc(env: ^JNI_Env, name: cstring) -> JNI_Object {
	f := (proc "c" (env: ^JNI_Env, name: cstring) -> JNI_Object)(env.functions[JNI_FindClass])
	return f(env, name)
}

@(private = "file")
android_jni_get_object_class :: proc(env: ^JNI_Env, obj: JNI_Object) -> JNI_Object {
	f := (proc "c" (env: ^JNI_Env, obj: JNI_Object) -> JNI_Object)(env.functions[JNI_GetObjectClass])
	return f(env, obj)
}

@(private = "file")
android_jni_get_method :: proc(
	env: ^JNI_Env,
	obj: JNI_Object,
	name, sig: cstring,
) -> JNI_Method {
	f := (proc "c" (
		env: ^JNI_Env,
		obj: JNI_Object,
		name: cstring,
		sig: cstring,
	) -> JNI_Method)(env.functions[JNI_GetMethodID])
	return f(env, obj, name, sig)
}

@(private = "file")
android_jni_get_static_method :: proc(
	env: ^JNI_Env,
	cls: JNI_Object,
	name, sig: cstring,
) -> JNI_Method {
	f := (proc "c" (
		env: ^JNI_Env,
		cls: JNI_Object,
		name: cstring,
		sig: cstring,
	) -> JNI_Method)(env.functions[JNI_GetStaticMethodID])
	return f(env, cls, name, sig)
}

@(private = "file")
android_jni_new_global_ref :: proc(env: ^JNI_Env, obj: JNI_Object) -> JNI_Object {
	f := (proc "c" (env: ^JNI_Env, obj: JNI_Object) -> JNI_Object)(
		env.functions[JNI_NewGlobalRef],
	)
	return f(env, obj)
}

@(private = "file")
android_jni_delete_local_ref :: proc(env: ^JNI_Env, obj: JNI_Object) {
	if obj == nil {return}
	f := (proc "c" (env: ^JNI_Env, obj: JNI_Object))(env.functions[JNI_DeleteLocalRef])
	f(env, obj)
}

@(private = "file")
android_jni_delete_global_ref :: proc(env: ^JNI_Env, obj: JNI_Object) {
	if obj == nil {return}
	f := (proc "c" (env: ^JNI_Env, obj: JNI_Object))(env.functions[JNI_DeleteGlobalRef])
	f(env, obj)
}

@(private = "file")
android_jni_new_object_0 :: proc(env: ^JNI_Env, cls: JNI_Object, ctor: JNI_Method) -> JNI_Object {
	f := (proc "c" (env: ^JNI_Env, cls: JNI_Object, ctor: JNI_Method) -> JNI_Object)(
		env.functions[JNI_NewObject],
	)
	return f(env, cls, ctor)
}

@(private = "file")
android_jni_new_object_1 :: proc(
	env: ^JNI_Env,
	cls: JNI_Object,
	ctor: JNI_Method,
	arg: JNI_Object,
) -> JNI_Object {
	f := (proc "c" (
		env: ^JNI_Env,
		cls: JNI_Object,
		ctor: JNI_Method,
		arg: JNI_Object,
	) -> JNI_Object)(env.functions[JNI_NewObject])
	return f(env, cls, ctor, arg)
}

@(private = "file")
android_jni_new_object_2_int :: proc(
	env: ^JNI_Env,
	cls: JNI_Object,
	ctor: JNI_Method,
	a, b: i32,
) -> JNI_Object {
	f := (proc "c" (
		env: ^JNI_Env,
		cls: JNI_Object,
		ctor: JNI_Method,
		a: i32,
		b: i32,
	) -> JNI_Object)(env.functions[JNI_NewObject])
	return f(env, cls, ctor, a, b)
}

@(private = "file")
android_jni_get_field :: proc(
	env: ^JNI_Env,
	cls: JNI_Object,
	name, sig: cstring,
) -> JNI_Field {
	f := (proc "c" (
		env: ^JNI_Env,
		cls: JNI_Object,
		name: cstring,
		sig: cstring,
	) -> JNI_Field)(env.functions[JNI_GetFieldID])
	return f(env, cls, name, sig)
}

@(private = "file")
android_jni_get_object_field :: proc(
	env: ^JNI_Env,
	obj: JNI_Object,
	field: JNI_Field,
) -> JNI_Object {
	f := (proc "c" (env: ^JNI_Env, obj: JNI_Object, field: JNI_Field) -> JNI_Object)(
		env.functions[JNI_GetObjectField],
	)
	return f(env, obj, field)
}

@(private = "file")
android_jni_get_int_field :: proc(env: ^JNI_Env, obj: JNI_Object, field: JNI_Field) -> i32 {
	f := (proc "c" (env: ^JNI_Env, obj: JNI_Object, field: JNI_Field) -> i32)(
		env.functions[JNI_GetIntField],
	)
	return f(env, obj, field)
}

@(private = "file")
android_jni_get_float_field :: proc(env: ^JNI_Env, obj: JNI_Object, field: JNI_Field) -> f32 {
	f := (proc "c" (env: ^JNI_Env, obj: JNI_Object, field: JNI_Field) -> f32)(
		env.functions[JNI_GetFloatField],
	)
	return f(env, obj, field)
}

@(private = "file")
android_jni_set_int_field :: proc(
	env: ^JNI_Env,
	obj: JNI_Object,
	field: JNI_Field,
	value: i32,
) {
	f := (proc "c" (
		env: ^JNI_Env,
		obj: JNI_Object,
		field: JNI_Field,
		value: i32,
	))(env.functions[JNI_SetIntField])
	f(env, obj, field, value)
}

@(private = "file")
android_jni_set_float_field :: proc(
	env: ^JNI_Env,
	obj: JNI_Object,
	field: JNI_Field,
	value: f32,
) {
	f := (proc "c" (
		env: ^JNI_Env,
		obj: JNI_Object,
		field: JNI_Field,
		value: f32,
	))(env.functions[JNI_SetFloatField])
	f(env, obj, field, value)
}

@(private = "file")
android_jni_get_array_length :: proc(env: ^JNI_Env, array: JNI_Object) -> i32 {
	f := (proc "c" (env: ^JNI_Env, array: JNI_Object) -> i32)(env.functions[JNI_GetArrayLength])
	return f(env, array)
}

@(private = "file")
android_jni_get_object_array_element :: proc(
	env: ^JNI_Env,
	array: JNI_Object,
	index: i32,
) -> JNI_Object {
	f := (proc "c" (
		env: ^JNI_Env,
		array: JNI_Object,
		index: i32,
	) -> JNI_Object)(env.functions[JNI_GetObjectArrayElement])
	return f(env, array, index)
}

@(private = "file")
android_jni_new_int_array :: proc(env: ^JNI_Env, len: i32) -> JNI_Object {
	f := (proc "c" (env: ^JNI_Env, len: i32) -> JNI_Object)(env.functions[JNI_NewIntArray])
	return f(env, len)
}

@(private = "file")
android_jni_set_int_array_region :: proc(
	env: ^JNI_Env,
	array: JNI_Object,
	start, len: i32,
	buf: [^]i32,
) {
	f := (proc "c" (
		env: ^JNI_Env,
		array: JNI_Object,
		start: i32,
		len: i32,
		buf: [^]i32,
	))(env.functions[JNI_SetIntArrayRegion])
	f(env, array, start, len, buf)
}

@(private = "file")
android_jni_push_local_frame :: proc(env: ^JNI_Env, capacity: i32) -> i32 {
	f := (proc "c" (env: ^JNI_Env, capacity: i32) -> i32)(env.functions[JNI_PushLocalFrame])
	return f(env, capacity)
}

@(private = "file")
android_jni_pop_local_frame :: proc(env: ^JNI_Env) {
	f := (proc "c" (env: ^JNI_Env, result: JNI_Object) -> JNI_Object)(env.functions[JNI_PopLocalFrame])
	_ = f(env, nil)
}

@(private = "file")
android_jni_exception_check :: proc(env: ^JNI_Env) -> bool {
	f := (proc "c" (env: ^JNI_Env) -> u8)(env.functions[JNI_ExceptionCheck])
	had_exception := f(env) != 0
	if had_exception {
		clear := (proc "c" (env: ^JNI_Env))(env.functions[JNI_ExceptionClear])
		clear(env)
	}
	return had_exception
}

@(private = "file")
android_jni_get_string_length :: proc(env: ^JNI_Env, str: JNI_Object) -> i32 {
	f := (proc "c" (env: ^JNI_Env, str: JNI_Object) -> i32)(env.functions[JNI_GetStringLength])
	return f(env, str)
}

@(private = "file")
android_jni_get_string_chars :: proc(env: ^JNI_Env, str: JNI_Object) -> [^]u16 {
	f := (proc "c" (env: ^JNI_Env, str: JNI_Object, is_copy: ^u8) -> [^]u16)(
		env.functions[JNI_GetStringChars],
	)
	return f(env, str, nil)
}

@(private = "file")
android_jni_release_string_chars :: proc(env: ^JNI_Env, str: JNI_Object, chars: [^]u16) {
	f := (proc "c" (env: ^JNI_Env, str: JNI_Object, chars: [^]u16))(
		env.functions[JNI_ReleaseStringChars],
	)
	f(env, str, chars)
}

@(private = "file")
android_jni_new_string :: proc(env: ^JNI_Env, text: string) -> JNI_Object {
	f := (proc "c" (env: ^JNI_Env, chars: [^]u16, len: i32) -> JNI_Object)(
		env.functions[JNI_NewString],
	)
	buf := make([]u16, len(text) + 1)
	defer delete(buf)
	n := utf16.encode_string(buf, text)
	// Always pass a valid pointer, even for the empty string.
	return f(env, ([^]u16)(raw_data(buf)), i32(n))
}

@(private = "file")
android_jni_utf8 :: proc(env: ^JNI_Env, str: JNI_Object) -> ([]u8, bool) {
	if env == nil || str == nil {return nil, false}
	n := android_jni_get_string_length(env, str)
	if n < 0 {return nil, false}
	if n == 0 {return make([]u8, 0), true}
	chars := android_jni_get_string_chars(env, str)
	if chars == nil {return nil, false}
	out := make([]u8, int(n) * 3 + 1)
	written := utf16.decode_to_utf8(out, chars[:int(n)])
	android_jni_release_string_chars(env, str, chars)
	if android_jni_exception_check(env) {delete(out); return nil, false}
	return out[:written], true
}

@(private = "file")
android_jni_call_object_0 :: proc(env: ^JNI_Env, obj: JNI_Object, method: JNI_Method) -> JNI_Object {
	f := (proc "c" (env: ^JNI_Env, obj: JNI_Object, method: JNI_Method) -> JNI_Object)(
		env.functions[JNI_CallObjectMethod],
	)
	return f(env, obj, method)
}

@(private = "file")
android_jni_call_object_1 :: proc(
	env: ^JNI_Env,
	obj: JNI_Object,
	method: JNI_Method,
	arg: JNI_Object,
) -> JNI_Object {
	f := (proc "c" (
		env: ^JNI_Env,
		obj: JNI_Object,
		method: JNI_Method,
		arg: JNI_Object,
	) -> JNI_Object)(env.functions[JNI_CallObjectMethod])
	return f(env, obj, method, arg)
}

@(private = "file")
android_jni_call_object_int :: proc(
	env: ^JNI_Env,
	obj: JNI_Object,
	method: JNI_Method,
	arg: i32,
) -> JNI_Object {
	f := (proc "c" (
		env: ^JNI_Env,
		obj: JNI_Object,
		method: JNI_Method,
		arg: i32,
	) -> JNI_Object)(env.functions[JNI_CallObjectMethod])
	return f(env, obj, method, arg)
}

@(private = "file")
android_jni_call_static_object_0 :: proc(
	env: ^JNI_Env,
	cls: JNI_Object,
	method: JNI_Method,
) -> JNI_Object {
	f := (proc "c" (env: ^JNI_Env, cls: JNI_Object, method: JNI_Method) -> JNI_Object)(
		env.functions[JNI_CallStaticObjectMethod],
	)
	return f(env, cls, method)
}

@(private = "file")
android_jni_call_static_int_2 :: proc(
	env: ^JNI_Env,
	cls: JNI_Object,
	method: JNI_Method,
	a, b: i32,
) -> i32 {
	f := (proc "c" (
		env: ^JNI_Env,
		cls: JNI_Object,
		method: JNI_Method,
		a: i32,
		b: i32,
	) -> i32)(env.functions[JNI_CallStaticIntMethod])
	return f(env, cls, method, a, b)
}

@(private = "file")
android_jni_call_static_long_0 :: proc(env: ^JNI_Env, cls: JNI_Object, method: JNI_Method) -> i64 {
	f := (proc "c" (env: ^JNI_Env, cls: JNI_Object, method: JNI_Method) -> i64)(
		env.functions[JNI_CallStaticLongMethod],
	)
	return f(env, cls, method)
}

@(private = "file")
android_jni_call_static_object_1 :: proc(
	env: ^JNI_Env,
	cls: JNI_Object,
	method: JNI_Method,
	arg: JNI_Object,
) -> JNI_Object {
	f := (proc "c" (
		env: ^JNI_Env,
		cls: JNI_Object,
		method: JNI_Method,
		arg: JNI_Object,
	) -> JNI_Object)(env.functions[JNI_CallStaticObjectMethod])
	return f(env, cls, method, arg)
}

@(private = "file")
android_jni_call_static_object_2 :: proc(
	env: ^JNI_Env,
	cls: JNI_Object,
	method: JNI_Method,
	a: JNI_Object,
	b: JNI_Object,
) -> JNI_Object {
	f := (proc "c" (
		env: ^JNI_Env,
		cls: JNI_Object,
		method: JNI_Method,
		a: JNI_Object,
		b: JNI_Object,
	) -> JNI_Object)(env.functions[JNI_CallStaticObjectMethod])
	return f(env, cls, method, a, b)
}

@(private = "file")
android_jni_call_static_object_int :: proc(
	env: ^JNI_Env,
	cls: JNI_Object,
	method: JNI_Method,
	arg: i32,
) -> JNI_Object {
	f := (proc "c" (
		env: ^JNI_Env,
		cls: JNI_Object,
		method: JNI_Method,
		arg: i32,
	) -> JNI_Object)(env.functions[JNI_CallStaticObjectMethod])
	return f(env, cls, method, arg)
}

@(private = "file")
android_jni_call_static_object_object_int :: proc(
	env: ^JNI_Env,
	cls: JNI_Object,
	method: JNI_Method,
	a: JNI_Object,
	b: i32,
) -> JNI_Object {
	f := (proc "c" (
		env: ^JNI_Env,
		cls: JNI_Object,
		method: JNI_Method,
		a: JNI_Object,
		b: i32,
	) -> JNI_Object)(env.functions[JNI_CallStaticObjectMethod])
	return f(env, cls, method, a, b)
}

@(private = "file")
android_jni_call_int_0 :: proc(env: ^JNI_Env, obj: JNI_Object, method: JNI_Method) -> i32 {
	f := (proc "c" (env: ^JNI_Env, obj: JNI_Object, method: JNI_Method) -> i32)(
		env.functions[JNI_CallIntMethod],
	)
	return f(env, obj, method)
}

@(private = "file")
android_jni_call_float_0 :: proc(env: ^JNI_Env, obj: JNI_Object, method: JNI_Method) -> f32 {
	f := (proc "c" (env: ^JNI_Env, obj: JNI_Object, method: JNI_Method) -> f32)(
		env.functions[JNI_CallFloatMethod],
	)
	return f(env, obj, method)
}

@(private = "file")
android_jni_call_boolean_0 :: proc(env: ^JNI_Env, obj: JNI_Object, method: JNI_Method) -> u8 {
	f := (proc "c" (env: ^JNI_Env, obj: JNI_Object, method: JNI_Method) -> u8)(
		env.functions[JNI_CallBooleanMethod],
	)
	return f(env, obj, method)
}

@(private = "file")
android_jni_call_void_0 :: proc(env: ^JNI_Env, obj: JNI_Object, method: JNI_Method) {
	f := (proc "c" (env: ^JNI_Env, obj: JNI_Object, method: JNI_Method))(
		env.functions[JNI_CallVoidMethod],
	)
	f(env, obj, method)
}

@(private = "file")
android_jni_call_void_int :: proc(
	env: ^JNI_Env,
	obj: JNI_Object,
	method: JNI_Method,
	arg: i32,
) {
	f := (proc "c" (env: ^JNI_Env, obj: JNI_Object, method: JNI_Method, arg: i32))(
		env.functions[JNI_CallVoidMethod],
	)
	f(env, obj, method, arg)
}

@(private = "file")
android_jni_call_void_float :: proc(
	env: ^JNI_Env,
	obj: JNI_Object,
	method: JNI_Method,
	arg: f32,
) {
	f := (proc "c" (env: ^JNI_Env, obj: JNI_Object, method: JNI_Method, arg: f32))(
		env.functions[JNI_CallVoidMethod],
	)
	f(env, obj, method, arg)
}

@(private = "file")
android_jni_call_boolean_object_int :: proc(
	env: ^JNI_Env,
	obj: JNI_Object,
	method: JNI_Method,
	a: JNI_Object,
	b: i32,
) -> u8 {
	f := (proc "c" (
		env: ^JNI_Env,
		obj: JNI_Object,
		method: JNI_Method,
		a: JNI_Object,
		b: i32,
	) -> u8)(env.functions[JNI_CallBooleanMethod])
	return f(env, obj, method, a, b)
}

@(private = "file")
android_jni_call_boolean_1 :: proc(
	env: ^JNI_Env,
	obj: JNI_Object,
	method: JNI_Method,
	arg: u8,
) -> u8 {
	f := (proc "c" (
		env: ^JNI_Env,
		obj: JNI_Object,
		method: JNI_Method,
		arg: u8,
	) -> u8)(env.functions[JNI_CallBooleanMethod])
	return f(env, obj, method, arg)
}

@(private = "file")
android_jni_call_void_1 :: proc(
	env: ^JNI_Env,
	obj: JNI_Object,
	method: JNI_Method,
	arg: JNI_Object,
) {
	f := (proc "c" (
		env: ^JNI_Env,
		obj: JNI_Object,
		method: JNI_Method,
		arg: JNI_Object,
	))(env.functions[JNI_CallVoidMethod])
	f(env, obj, method, arg)
}

@(private = "file")
android_jni_clipboard_manager :: proc(env: ^JNI_Env) -> JNI_Object {
	if android_activity == nil {return nil}
	activity_obj := android_activity.clazz
	if activity_obj == nil {return nil}
	cls := android_jni_get_object_class(env, activity_obj)
	if cls == nil {return nil}
	get_service := android_jni_get_method(
		env,
		cls,
		"getSystemService",
		"(Ljava/lang/String;)Ljava/lang/Object;",
	)
	if get_service == nil {return nil}
	name := android_jni_new_string(env, "clipboard")
	if name == nil {return nil}
	return android_jni_call_object_1(env, activity_obj, get_service, name)
}

@(private = "file")
android_jni_window :: proc(env: ^JNI_Env) -> JNI_Object {
	if android_activity == nil {return nil}
	activity := android_activity.clazz
	if activity == nil {return nil}
	cls := android_jni_get_object_class(env, activity)
	if cls == nil {return nil}
	get_window := android_jni_get_method(env, cls, "getWindow", "()Landroid/view/Window;")
	if get_window == nil {return nil}
	return android_jni_call_object_0(env, activity, get_window)
}

@(private = "file")
android_jni_decor_view :: proc(env: ^JNI_Env) -> JNI_Object {
	window := android_jni_window(env)
	if window == nil {return nil}
	cls := android_jni_get_object_class(env, window)
	if cls == nil {return nil}
	get_decor := android_jni_get_method(env, cls, "getDecorView", "()Landroid/view/View;")
	if get_decor == nil {return nil}
	return android_jni_call_object_0(env, window, get_decor)
}

@(private = "file")
android_activity_display_id :: proc() -> i32 {
	if android_activity == nil {return -1}
	env, attached := android_jni_env()
	if env == nil {return -1}
	defer android_jni_detach(attached)
	if android_jni_push_local_frame(env, 8) != 0 {return -1}
	defer android_jni_pop_local_frame(env)

	activity := android_activity.clazz
	cls := android_jni_get_object_class(env, activity)
	if cls == nil {return -1}
	get_wm := android_jni_get_method(
		env,
		cls,
		"getWindowManager",
		"()Landroid/view/WindowManager;",
	)
	wm := get_wm != nil ? android_jni_call_object_0(env, activity, get_wm) : nil
	if wm == nil {return -1}
	wm_cls := android_jni_get_object_class(env, wm)
	get_display := android_jni_get_method(
		env,
		wm_cls,
		"getDefaultDisplay",
		"()Landroid/view/Display;",
	)
	display := get_display != nil ? android_jni_call_object_0(env, wm, get_display) : nil
	if display == nil {return -1}
	display_cls := android_jni_get_object_class(env, display)
	get_id := android_jni_get_method(env, display_cls, "getDisplayId", "()I")
	if get_id == nil {return -1}
	return android_jni_call_int_0(env, display, get_id)
}

@(private = "file")
android_pointer_icon_type :: proc(shape: Cursor_Shape) -> i32 {
	// android.view.PointerIcon constants.
	switch shape {
	case .Ibeam:
		return 1004
	case .Crosshair:
		return 1007
	case .PointingHand:
		return 1002
	case .ResizeEW, .ResizeE, .ResizeW:
		return 1014
	case .ResizeNS, .ResizeN, .ResizeS:
		return 1015
	case .ResizeNESW, .ResizeNE, .ResizeSW:
		return 1016
	case .ResizeNWSE, .ResizeNW, .ResizeSE:
		return 1017
	case .ResizeAll:
		return 1013
	case .NotAllowed:
		return 1012
	case .Wait, .Progress:
		return 1005
	case .Normal, .Arrow, .Count:
		return 1000
	}
	return 1000
}

@(private = "file")
android_java_call_void :: proc(
	env: ^JNI_Env,
	name, sig: cstring,
	args: []JNI_Value,
) -> bool {
	if env == nil || android_activity == nil {return false}
	frame := android_jni_push_local_frame(env, 8) == 0
	if frame {defer android_jni_pop_local_frame(env)}

	cls := android_jni_get_object_class(env, android_activity.clazz)
	if cls == nil {return false}
	method := android_jni_get_static_method(env, cls, name, sig)
	if method == nil {return false}
	f := (proc "c" (
		env: ^JNI_Env,
		cls: JNI_Object,
		method: JNI_Method,
		args: [^]JNI_Value,
	))(env.functions[JNI_CallStaticVoidMethodA])
	f(env, cls, method, raw_data(args))
	return !android_jni_exception_check(env)
}

@(private = "file")
android_java_ui_bool :: proc(name, sig: cstring, value: bool) -> bool {
	if android_activity == nil {return false}
	env, attached := android_jni_env()
	if env == nil {return false}
	defer android_jni_detach(attached)
	args := [2]JNI_Value{{l = android_activity.clazz}, {z = value ? u8(1) : u8(0)}}
	return android_java_call_void(env, name, sig, args[:])
}

@(private = "file")
android_java_ui_int :: proc(name, sig: cstring, value: i32) -> bool {
	if android_activity == nil {return false}
	env, attached := android_jni_env()
	if env == nil {return false}
	defer android_jni_detach(attached)
	args := [2]JNI_Value{{l = android_activity.clazz}, {i = value}}
	return android_java_call_void(env, name, sig, args[:])
}

@(private = "file")
android_java_ui_float :: proc(name, sig: cstring, value: f32) -> bool {
	if android_activity == nil {return false}
	env, attached := android_jni_env()
	if env == nil {return false}
	defer android_jni_detach(attached)
	args := [2]JNI_Value{{l = android_activity.clazz}, {f = value}}
	return android_java_call_void(env, name, sig, args[:])
}

@(private = "file")
android_java_ui_noarg :: proc(name, sig: cstring) -> bool {
	if android_activity == nil {return false}
	env, attached := android_jni_env()
	if env == nil {return false}
	defer android_jni_detach(attached)
	args := [1]JNI_Value{{l = android_activity.clazz}}
	return android_java_call_void(env, name, sig, args[:])
}

@(private = "file")
android_java_ui_string :: proc(name, sig: cstring, text: string) -> bool {
	if android_activity == nil {return false}
	env, attached := android_jni_env()
	if env == nil {return false}
	defer android_jni_detach(attached)
	str := android_jni_new_string(env, text)
	args := [2]JNI_Value{{l = android_activity.clazz}, {l = str}}
	return android_java_call_void(env, name, sig, args[:])
}

@(private = "file")
android_java_ui_ints :: proc(name, sig: cstring, values: []i32) -> bool {
	if android_activity == nil {return false}
	env, attached := android_jni_env()
	if env == nil {return false}
	defer android_jni_detach(attached)
	args: [8]JNI_Value
	if len(values) + 1 > len(args) {return false}
	args[0] = {l = android_activity.clazz}
	for value, i in values {
		args[i + 1] = {i = value}
	}
	return android_java_call_void(env, name, sig, args[:len(values) + 1])
}

@(private = "file")
android_set_custom_pointer_icon :: proc(cursor: ^Android_Cursor) -> bool {
	if cursor == nil || cursor.data == nil || cursor.w <= 0 || cursor.h <= 0 {return false}
	if android_activity == nil {return false}
	env, attached := android_jni_env()
	if env == nil {return false}
	defer android_jni_detach(attached)
	if android_jni_push_local_frame(env, 8) != 0 {return false}
	defer android_jni_pop_local_frame(env)

	count := int(cursor.w) * int(cursor.h)
	pixels := make([]i32, count)
	defer delete(pixels)
	for i in 0 ..< count {
		px: [4]u8
		read_pixel(raw_data(cursor.data), i, cursor.format, &px)
		pixels[i] = i32(px[3]) << 24 | i32(px[0]) << 16 | i32(px[1]) << 8 | i32(px[2])
	}

	array := android_jni_new_int_array(env, i32(count))
	if array == nil {return false}
	android_jni_set_int_array_region(env, array, 0, i32(count), raw_data(pixels))

	args := [6]JNI_Value {
		{l = android_activity.clazz},
		{l = array},
		{i = cursor.w},
		{i = cursor.h},
		{i = 0},
		{i = 0},
	}
	return android_java_call_void(
		env,
		"setCustomPointerIconUI",
		"(Landroid/app/NativeActivity;[IIIII)V",
		args[:],
	)
}

@(private = "file")
android_set_pointer_icon_type :: proc(icon_type: i32) -> bool {
	return android_java_ui_int("setPointerIconUI", "(Landroid/app/NativeActivity;I)V", icon_type)
}

@(private = "file")
android_set_view_visibility :: proc(visible: bool) -> bool {
	return android_java_ui_bool("setVisibleUI", "(Landroid/app/NativeActivity;Z)V", visible)
}

@(private = "file")
android_set_immersive :: proc(enabled: bool) -> bool {
	return android_java_ui_bool("setImmersiveUI", "(Landroid/app/NativeActivity;Z)V", enabled)
}

@(private = "file")
android_request_focus :: proc() -> bool {
	return android_java_ui_noarg("requestFocusUI", "(Landroid/app/NativeActivity;)V")
}

// ---------------------------------------------------------------------------
// Clipboard
// ---------------------------------------------------------------------------

platform_write_clipboard :: proc(data: Transfer_Data) -> bool {
	if android_activity == nil {return false}
	if data.type != .Text &&
	   data.type != .Unknown &&
	   data.type != .File &&
	   data.type != .URL {
		return false
	}

	env, attached := android_jni_env()
	if env == nil {return false}
	defer android_jni_detach(attached)

	ok := false
	if android_jni_push_local_frame(env, 32) == 0 {
		defer android_jni_pop_local_frame(env)

		clip_class := android_jni_find_class(env, "android/content/ClipData")
		clip: JNI_Object
		if clip_class != nil {
			label := android_jni_new_string(env, "wind")
			if label != nil {
				if data.type == .Text || data.type == .Unknown {
					new_plain_text := android_jni_get_static_method(
						env,
						clip_class,
						"newPlainText",
						"(Ljava/lang/CharSequence;Ljava/lang/CharSequence;)Landroid/content/ClipData;",
					)
					text := android_jni_new_string(env, string(data.data))
					if new_plain_text != nil && text != nil {
						clip = android_jni_call_static_object_2(
							env,
							clip_class,
							new_plain_text,
							label,
							text,
						)
					}
				} else {
					uri_class := android_jni_find_class(env, "android/net/Uri")
					parse: JNI_Method
					if uri_class != nil {
						parse = android_jni_get_static_method(
							env,
							uri_class,
							"parse",
							"(Ljava/lang/String;)Landroid/net/Uri;",
						)
					}
					uri_text := android_jni_new_string(env, string(data.data))
					if parse != nil && uri_text != nil {
						uri := android_jni_call_static_object_1(env, uri_class, parse, uri_text)
						new_raw_uri := android_jni_get_static_method(
							env,
							clip_class,
							"newRawUri",
							"(Ljava/lang/CharSequence;Landroid/net/Uri;)Landroid/content/ClipData;",
						)
						if uri != nil && new_raw_uri != nil {
							clip = android_jni_call_static_object_2(
								env,
								clip_class,
								new_raw_uri,
								label,
								uri,
							)
						}
					}
				}
			}
		}

		if clip != nil {
			manager := android_jni_clipboard_manager(env)
			if manager != nil {
				manager_class := android_jni_get_object_class(env, manager)
				set_primary := android_jni_get_method(
					env,
					manager_class,
					"setPrimaryClip",
					"(Landroid/content/ClipData;)V",
				)
				if set_primary != nil {
					android_jni_call_void_1(env, manager, set_primary, clip)
					ok = !android_jni_exception_check(env)
				}
			}
		}
	}
	_ = android_jni_exception_check(env)
	return ok
}

platform_read_clipboard :: proc(requested: Transfer_Type) -> (Transfer_Data, bool) {
	if android_activity == nil {return {}, false}

	env, attached := android_jni_env()
	if env == nil {return {}, false}
	defer android_jni_detach(attached)

	data: Transfer_Data
	ok := false
	if android_jni_push_local_frame(env, 32) == 0 {
		defer android_jni_pop_local_frame(env)

		manager := android_jni_clipboard_manager(env)
		if manager != nil {
			manager_class := android_jni_get_object_class(env, manager)
			get_primary := android_jni_get_method(
				env,
				manager_class,
				"getPrimaryClip",
				"()Landroid/content/ClipData;",
			)
			if get_primary != nil {
				clip := android_jni_call_object_0(env, manager, get_primary)
				if clip != nil {
					clip_class := android_jni_get_object_class(env, clip)
					get_count := android_jni_get_method(env, clip_class, "getItemCount", "()I")
					get_item := android_jni_get_method(
						env,
						clip_class,
						"getItemAt",
						"(I)Landroid/content/ClipData$Item;",
					)
					if get_count != nil && get_item != nil {
						if android_jni_call_int_0(env, clip, get_count) > 0 {
							item := android_jni_call_object_int(env, clip, get_item, 0)
							if item != nil {
								item_class := android_jni_get_object_class(env, item)

								// URI-based clips (files, URLs, images exposed as URIs).
								if requested == .File ||
								   requested == .URL ||
								   requested == .None ||
								   requested == .Unknown {
									get_uri := android_jni_get_method(
										env,
										item_class,
										"getUri",
										"()Landroid/net/Uri;",
									)
									if get_uri != nil {
										uri := android_jni_call_object_0(env, item, get_uri)
										if uri != nil {
											uri_class := android_jni_get_object_class(env, uri)
											to_string := android_jni_get_method(
												env,
												uri_class,
												"toString",
												"()Ljava/lang/String;",
											)
											if to_string != nil {
												str := android_jni_call_object_0(
													env,
													uri,
													to_string,
												)
												if str != nil {
													if bytes, read := android_jni_utf8(env, str); read {
														typ := Transfer_Type.File
														if strings.has_prefix(string(bytes), "http://") ||
														   strings.has_prefix(string(bytes), "https://") {
															typ = .URL
														}
														data = {data = bytes, type = typ}
														ok = true
													}
												}
											}
										}
									}
								}

								// Text (plain text, HTML, intent items).
								if !ok {
									coerce := android_jni_get_method(
										env,
										item_class,
										"coerceToText",
										"(Landroid/content/Context;)Ljava/lang/CharSequence;",
									)
									if coerce != nil {
										text_obj := android_jni_call_object_1(
											env,
											item,
											coerce,
											android_activity.clazz,
										)
										if text_obj != nil {
											text_class := android_jni_get_object_class(env, text_obj)
											to_string := android_jni_get_method(
												env,
												text_class,
												"toString",
												"()Ljava/lang/String;",
											)
											if to_string != nil {
												str := android_jni_call_object_0(
													env,
													text_obj,
													to_string,
												)
												if str != nil {
													if bytes, read := android_jni_utf8(env, str);
													   read {
														data = {data = bytes, type = .Text}
														ok = true
													}
												}
											}
										}
									}
								}
							}
						}
					}
				}
			}
		}
	}
	_ = android_jni_exception_check(env)
	return data, ok
}

// ---------------------------------------------------------------------------
// Software surfaces
// ---------------------------------------------------------------------------

platform_native_format :: proc() -> Format {return .RGBA8}

@(private = "file")
android_format_bytes_per_pixel :: proc(format: Format) -> int {
	switch format {
	case .RGB8, .BGR8:
		return 3
	case .RGBA8, .ARGB8, .BGRA8, .ABGR8:
		return 4
	case .Count:
		return 0
	}
	return 0
}

@(private = "file")
android_surface_create :: proc(
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	if data == nil || w <= 0 || h <= 0 {return false}
	bpp := android_format_bytes_per_pixel(format)
	if bpp == 0 {return false}
	if len(data) < int(w) * int(h) * bpp {return false}
	surface.data = data
	surface.w, surface.h = w, h
	surface.format = format
	surface.native.w, surface.native.h = w, h
	surface.native.format = .RGBA8
	surface.native.buffer = _alloc_bytes(uint(w * h * 4))
	return surface.native.buffer != nil
}

platform_create_surface_ptr :: proc(
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	return android_surface_create(data, w, h, format, surface)
}

platform_window_create_surface_ptr :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	if !android_surface_create(data, w, h, format, surface) {return false}
	if win != nil && win.src.window != nil {
		surface.native.window = win.src.window
		ANativeWindow_acquire(surface.native.window)
	}
	return true
}

platform_window_blit_surface :: proc(win: ^Window, surface: ^Surface) {
	_ = android_window_blit_surface(win, surface)
}

/// Blits a software surface into the window's native buffer.
android_window_blit_surface :: proc(win: ^Window, surface: ^Surface) -> bool {
	if win == nil || surface == nil || surface.data == nil {return false}
	window := surface.native.window
	if window == nil {window = win.src.window}
	if window == nil {return false}

	bpp := android_format_bytes_per_pixel(surface.format)
	if bpp == 0 {return false}

	buffer: ANativeWindow_Buffer
	if ANativeWindow_lock(window, &buffer, nil) != 0 {
		debug_report(.Error, .Platform, "android: ANativeWindow_lock failed")
		return false
	}

	if buffer.bits == nil || buffer.width <= 0 || buffer.height <= 0 {
		_ = ANativeWindow_unlockAndPost(window)
		return false
	}

	pw := min(surface.w, buffer.width)
	ph := min(surface.h, buffer.height)
	if pw <= 0 || ph <= 0 {
		_ = ANativeWindow_unlockAndPost(window)
		return false
	}

	src_stride := int(surface.w) * bpp
	ok := true
	switch buffer.format {
	case WINDOW_FORMAT_RGBA_8888, WINDOW_FORMAT_RGBX_8888:
		dest := ([^]u8)(buffer.bits)
		dest_stride := int(buffer.stride) * 4
		for y in 0 ..< int(ph) {
			d := dest[y * dest_stride:][: int(pw) * 4]
			s := surface.data[y * src_stride:][:]
			convert_image_data(
				d,
				pw,
				1,
				.RGBA8,
				s,
				surface.format,
				surface.convert_func,
			)
		}
	case WINDOW_FORMAT_RGB_565:
		dest := ([^]u16)(buffer.bits)
		row := make([]u8, int(pw) * 4)
		defer delete(row)
		for y in 0 ..< int(ph) {
			s := surface.data[y * src_stride:][:]
			convert_image_data(row, pw, 1, .RGBA8, s, surface.format, surface.convert_func)
			for x in 0 ..< int(pw) {
				r := u16(row[x * 4 + 0])
				g := u16(row[x * 4 + 1])
				b := u16(row[x * 4 + 2])
				dest[y * int(buffer.stride) + x] = (r >> 3) << 11 | (g >> 2) << 5 | (b >> 3)
			}
		}
	case:
		debug_report(
			.Error,
			.Platform,
			fmt.tprintf("android: unsupported window buffer format %d", buffer.format),
		)
		ok = false
	}

	return ANativeWindow_unlockAndPost(window) == 0 && ok
}

platform_surface_free_ptr :: proc(surface: ^Surface) {
	if surface == nil {return}
	if surface.native.window != nil {
		ANativeWindow_release(surface.native.window)
		surface.native.window = nil
	}
	if surface.native.buffer != nil {
		free(surface.native.buffer)
		surface.native.buffer = nil
	}
	surface.data = nil
	surface.w, surface.h = 0, 0
}

// ---------------------------------------------------------------------------
// Monitors
// ---------------------------------------------------------------------------

@(private = "file")
android_poll_monitor_fallback :: proc() {
	node := find_or_create_monitor_node()
	if node == nil {return}
	if info.monitors.primary == nil {info.monitors.primary = node}
	node.disconnected = false
	node.platform_id = 1

	if node.modes != nil {
		delete(node.modes[:node.mode_count])
		node.modes = nil
		node.mode_count = 0
	}

	w, h := android_window_size()
	scale := android_density()

	m := &node.mon
	m.node = node
	m.x, m.y = 0, 0
	m.mode = {
		w             = w,
		h             = h,
		refresh_rate  = 0,
		red           = 8,
		green         = 8,
		blue          = 8,
	}
	m.pixel_ratio = scale
	m.scale_x, m.scale_y = scale, scale
	m.phys_w = f32(w) / 160.0
	m.phys_h = f32(h) / 160.0

	name := "Android"
	n := min(len(name), len(m.name) - 1)
	for i in 0 ..< n {m.name[i] = name[i]}
	m.name[n] = 0
}

@(private = "file")
android_find_monitor_node_by_id :: proc(id: u64) -> ^Monitor_Node {
	for node := info.monitors.list.head; node != nil; node = node.next {
		if node.platform_id == id {return node}
	}
	node := new(Monitor_Node)
	node.platform_id = id
	node.disconnected = true
	node.next = info.monitors.list.head
	info.monitors.list.head = node
	info.monitors.count += 1
	return node
}

@(private = "file")
android_display_monitor :: proc(
	env: ^JNI_Env,
	display: JNI_Object,
	x_off: ^i32,
) -> ^Monitor_Node {
	disp_cls := android_jni_get_object_class(env, display)
	if disp_cls == nil {return nil}

	get_id := android_jni_get_method(env, disp_cls, "getDisplayId", "()I")
	id := get_id != nil ? android_jni_call_int_0(env, display, get_id) : 0

	get_state := android_jni_get_method(env, disp_cls, "getState", "()I")
	if get_state != nil && android_jni_call_int_0(env, display, get_state) != DISPLAY_STATE_ON {
		return nil
	}

	node := android_find_monitor_node_by_id(u64(id))
	if node == nil {return nil}
	was_disconnected := node.disconnected

	width_px, height_px, density_dpi: i32
	xdpi, ydpi: f32
	metrics_cls := android_jni_find_class(env, "android/util/DisplayMetrics")
	if metrics_cls != nil {
		ctor := android_jni_get_method(env, metrics_cls, "<init>", "()V")
		metrics := ctor != nil ? android_jni_new_object_0(env, metrics_cls, ctor) : nil
		get_real := android_jni_get_method(
			env,
			disp_cls,
			"getRealMetrics",
			"(Landroid/util/DisplayMetrics;)V",
		)
		if metrics != nil && get_real != nil {
			android_jni_call_void_1(env, display, get_real, metrics)
			metrics_class := android_jni_get_object_class(env, metrics)
			if f := android_jni_get_field(env, metrics_class, "widthPixels", "I"); f != nil {
				width_px = android_jni_get_int_field(env, metrics, f)
			}
			if f := android_jni_get_field(env, metrics_class, "heightPixels", "I"); f != nil {
				height_px = android_jni_get_int_field(env, metrics, f)
			}
			if f := android_jni_get_field(env, metrics_class, "xdpi", "F"); f != nil {
				xdpi = android_jni_get_float_field(env, metrics, f)
			}
			if f := android_jni_get_field(env, metrics_class, "ydpi", "F"); f != nil {
				ydpi = android_jni_get_float_field(env, metrics, f)
			}
			if f := android_jni_get_field(env, metrics_class, "densityDpi", "I"); f != nil {
				density_dpi = android_jni_get_int_field(env, metrics, f)
			}
		}
	}
	if width_px <= 0 || height_px <= 0 {
		w, h := android_window_size()
		d := android_density()
		width_px = i32(f32(w) * d)
		height_px = i32(f32(h) * d)
	}
	scale := density_dpi > 0 ? f32(density_dpi) / 160.0 : android_density()

	m := &node.mon
	m.node = node
	m.x, m.y = x_off^, 0
	m.mode = {
		w            = i32(f32(width_px) / scale),
		h            = i32(f32(height_px) / scale),
		refresh_rate = 0,
		red          = 8,
		green        = 8,
		blue         = 8,
	}
	if get_refresh := android_jni_get_method(env, disp_cls, "getRefreshRate", "()F");
	   get_refresh != nil {
		m.mode.refresh_rate = android_jni_call_float_0(env, display, get_refresh)
	}
	m.pixel_ratio = scale
	m.scale_x, m.scale_y = scale, scale
	m.phys_w = xdpi > 0 ? f32(width_px) / xdpi : 0
	m.phys_h = ydpi > 0 ? f32(height_px) / ydpi : 0

	m.name = {}
	if get_name := android_jni_get_method(env, disp_cls, "getName", "()Ljava/lang/String;");
	   get_name != nil {
		name_obj := android_jni_call_object_0(env, display, get_name)
		if name_obj != nil {
			if bytes, ok := android_jni_utf8(env, name_obj); ok {
				n := min(len(bytes), len(m.name) - 1)
				for i in 0 ..< n {m.name[i] = bytes[i]}
				m.name[n] = 0
				delete(bytes)
			}
		}
	}
	if m.name[0] == 0 {
		name := id == 0 ? "Android" : "Android Display"
		n := min(len(name), len(m.name) - 1)
		for i in 0 ..< n {m.name[i] = name[i]}
		m.name[n] = 0
	}

	// Supported display modes (API 23+).
	if node.modes != nil {
		delete(node.modes[:node.mode_count])
		node.modes = nil
		node.mode_count = 0
	}
	get_modes := android_jni_get_method(
		env,
		disp_cls,
		"getSupportedModes",
		"()[Landroid/view/Display$Mode;",
	)
	if get_modes != nil {
		modes_arr := android_jni_call_object_0(env, display, get_modes)
		if modes_arr != nil {
			n := android_jni_get_array_length(env, modes_arr)
			if n > 0 {
				modes := make([]Monitor_Mode, int(n))
				for i in 0 ..< int(n) {
					mode_obj := android_jni_get_object_array_element(env, modes_arr, i32(i))
					if mode_obj == nil {continue}
					mode_cls := android_jni_get_object_class(env, mode_obj)
					mw, mh: i32
					rate: f32
					if f := android_jni_get_method(env, mode_cls, "getPhysicalWidth", "()I");
					   f != nil {
						mw = android_jni_call_int_0(env, mode_obj, f)
					}
					if f := android_jni_get_method(env, mode_cls, "getPhysicalHeight", "()I");
					   f != nil {
						mh = android_jni_call_int_0(env, mode_obj, f)
					}
					if f := android_jni_get_method(env, mode_cls, "getRefreshRate", "()F");
					   f != nil {
						rate = android_jni_call_float_0(env, mode_obj, f)
					}
					modes[i] = {
						w            = i32(f32(mw) / scale),
						h            = i32(f32(mh) / scale),
						refresh_rate = rate,
						red          = 8,
						green        = 8,
						blue         = 8,
					}
				}
				node.modes = raw_data(modes)
				node.mode_count = int(n)
			}
		}
	}

	node.disconnected = false
	x_off^ += m.mode.w
	if id == 0 || info.monitors.primary == nil {info.monitors.primary = node}
	if was_disconnected {monitor_callback(android_win, m, true)}
	return node
}

@(private = "file")
android_poll_monitors_impl :: proc() {
	if android_activity == nil {
		android_poll_monitor_fallback()
		return
	}
	env, attached := android_jni_env()
	if env == nil {
		android_poll_monitor_fallback()
		return
	}
	defer android_jni_detach(attached)
	if android_jni_push_local_frame(env, 16) != 0 {
		android_poll_monitor_fallback()
		return
	}
	defer android_jni_pop_local_frame(env)

	activity := android_activity.clazz
	activity_cls := android_jni_get_object_class(env, activity)
	get_service := android_jni_get_method(
		env,
		activity_cls,
		"getSystemService",
		"(Ljava/lang/String;)Ljava/lang/Object;",
	)
	service_name := android_jni_new_string(env, "display")
	manager: JNI_Object
	if get_service != nil && service_name != nil {
		manager = android_jni_call_object_1(env, activity, get_service, service_name)
	}
	if manager == nil {
		android_poll_monitor_fallback()
		return
	}
	manager_cls := android_jni_get_object_class(env, manager)
	get_displays := android_jni_get_method(
		env,
		manager_cls,
		"getDisplays",
		"()[Landroid/view/Display;",
	)
	displays := get_displays != nil ? android_jni_call_object_0(env, manager, get_displays) : nil
	if displays == nil {
		android_poll_monitor_fallback()
		return
	}
	count := android_jni_get_array_length(env, displays)
	if count <= 0 {
		android_poll_monitor_fallback()
		return
	}

	seen: [64]u64
	seen_count := 0
	x_off: i32
	for i in 0 ..< count {
		if android_jni_push_local_frame(env, 64) != 0 {continue}
		display := android_jni_get_object_array_element(env, displays, i)
		if display != nil {
			if node := android_display_monitor(env, display, &x_off); node != nil {
				if seen_count < len(seen) {
					seen[seen_count] = node.platform_id
					seen_count += 1
				}
			}
		}
		android_jni_pop_local_frame(env)
	}

	for node := info.monitors.list.head; node != nil; node = node.next {
		if node.disconnected {continue}
		found := false
		for i in 0 ..< seen_count {
			if seen[i] == node.platform_id {found = true; break}
		}
		if !found {
			node.disconnected = true
			monitor_callback(android_win, &node.mon, false)
		}
	}

	if info.monitors.primary != nil && info.monitors.primary.disconnected {
		info.monitors.primary = nil
		for node := info.monitors.list.head; node != nil; node = node.next {
			if !node.disconnected {
				info.monitors.primary = node
				break
			}
		}
	}
}

platform_poll_monitors :: proc() {android_poll_monitors_impl()}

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
	rx, ry, rw, rh := mon.x, mon.y, mon.mode.w, mon.mode.h

	// The content rect excludes system bars, cutouts and (when visible) the IME.
	if android_app != nil {
		r := android_app.contentRect
		if r.right > r.left && r.bottom > r.top {
			d := android_density()
			rx = i32(f32(r.left) / d)
			ry = i32(f32(r.top) / d)
			rw = i32(f32(r.right - r.left) / d)
			rh = i32(f32(r.bottom - r.top) / d)
		}
	}

	if x != nil {x^ = rx}
	if y != nil {y^ = ry}
	if width != nil {width^ = rw}
	if height != nil {height^ = rh}
	return true
}

platform_monitor_get_modes :: proc(mon: ^Monitor, count: ^int) -> [^]Monitor_Mode {
	count^ = 0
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
	return false
}

platform_monitor_set_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	return false
}

platform_monitor_set_gamma :: proc(mon: ^Monitor, gamma: f32) -> bool {return false}

platform_monitor_request_mode :: proc(
	mon: ^Monitor,
	mode: ^Monitor_Mode,
	request: Mode_Requests,
) -> bool {
	return false
}

platform_monitor_set_mode :: proc(mon: ^Monitor, mode: ^Monitor_Mode) -> bool {
	return false
}

} // ODIN_PLATFORM_SUBTARGET == .Android
