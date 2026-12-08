// Android (NativeActivity + NDK native_app_glue) backend.
#+build linux

package wind

import "base:runtime"
import "core:dynlib"
import "core:fmt"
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
	ALooper_pollOnce                  :: proc(timeout_ms: i32, out_fd: ^i32, out_events: ^i32, out_data: ^rawptr) -> i32 ---
	ALooper_addFd                     :: proc(looper: ^ALooper, fd: i32, ident: i32, events: i32, callback: rawptr, data: rawptr) -> i32 ---
	ALooper_removeFd                  :: proc(looper: ^ALooper, fd: i32) -> i32 ---
	AInputEvent_getType               :: proc(e: ^AInput_Event) -> i32 ---
	AInputEvent_getSource             :: proc(e: ^AInput_Event) -> i32 ---
	AKeyEvent_getAction               :: proc(e: ^AInput_Event) -> i32 ---
	AKeyEvent_getKeyCode              :: proc(e: ^AInput_Event) -> i32 ---
	AKeyEvent_getMetaState            :: proc(e: ^AInput_Event) -> i32 ---
	AKeyEvent_getRepeatCount          :: proc(e: ^AInput_Event) -> i32 ---
	AMotionEvent_getAction            :: proc(e: ^AInput_Event) -> i32 ---
	AMotionEvent_getPointerCount      :: proc(e: ^AInput_Event) -> uint ---
	AMotionEvent_getPointerId         :: proc(e: ^AInput_Event, index: uint) -> i32 ---
	AMotionEvent_getX                 :: proc(e: ^AInput_Event, index: uint) -> f32 ---
	AMotionEvent_getY                 :: proc(e: ^AInput_Event, index: uint) -> f32 ---
	AMotionEvent_getPressure          :: proc(e: ^AInput_Event, index: uint) -> f32 ---
	AMotionEvent_getAxisValue         :: proc(e: ^AInput_Event, axis: i32, index: uint) -> f32 ---
	AConfiguration_getDensity         :: proc(c: ^AConfiguration) -> i32 ---
	AConfiguration_getScreenWidthDp   :: proc(c: ^AConfiguration) -> i32 ---
	AConfiguration_getScreenHeightDp  :: proc(c: ^AConfiguration) -> i32 ---
	ANativeActivity_showSoftInput     :: proc(a: ^Android_Activity, flags: u32) ---
	ANativeActivity_hideSoftInput     :: proc(a: ^Android_Activity, flags: u32) ---
}

// ---------------------------------------------------------------------------
// JNI ABI
// ---------------------------------------------------------------------------

JNI_Object :: distinct rawptr
JNI_Method :: distinct rawptr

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
JNI_DeleteLocalRef :: 23
@(private = "file")
JNI_GetObjectClass :: 31
@(private = "file")
JNI_GetMethodID :: 33
@(private = "file")
JNI_CallObjectMethod :: 34
@(private = "file")
JNI_CallIntMethod :: 49
@(private = "file")
JNI_CallVoidMethod :: 61
@(private = "file")
JNI_GetStaticMethodID :: 113
@(private = "file")
JNI_CallStaticObjectMethod :: 114
@(private = "file")
JNI_NewString :: 163
@(private = "file")
JNI_GetStringLength :: 164
@(private = "file")
JNI_GetStringChars :: 165
@(private = "file")
JNI_ReleaseStringChars :: 166
@(private = "file")
JNI_ExceptionCheck :: 228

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
AMOTION_EVENT_ACTION_MASK :: 0xff
@(private = "file")
AMOTION_EVENT_ACTION_POINTER_INDEX_SHIFT :: 8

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

// ---------------------------------------------------------------------------
// Platform types
// ---------------------------------------------------------------------------

Platform_Info :: struct {
	dnd_build: bool,
	dnd_root:  ^Drop_Data,
	dnd_cur:   ^Drop_Data,
}

Window_Src :: struct {
	window:     ^ANativeWindow,
	gl_context: ^GL_Context,
	hidden:     bool,
	minimized:  bool,
	maximized:  bool,
	floating:   bool,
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
android_egl_config: egl.Config
@(private = "file")
android_stop_pipe: [2]posix.FD
@(private = "file")
android_stop_fd: posix.FD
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
android_gles_lib: dynlib.Library
@(private = "file")
android_gles_load_attempted: bool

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

/// Shows or hides the on-screen keyboard (IME).
android_show_soft_keyboard :: proc(show: bool) {
	if android_activity == nil {return}
	if show {
		ANativeActivity_showSoftInput(android_activity, 1) // SHOW_IMPLICIT
	} else {
		ANativeActivity_hideSoftInput(android_activity, 0)
	}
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
android_window_size :: proc() -> (w, h: i32) {
	window := android_window
	if window == nil && android_app != nil {window = android_app.window}
	if window != nil {
		w = ANativeWindow_getWidth(window)
		h = ANativeWindow_getHeight(window)
	}
	if w <= 0 || h <= 0 {
		config := android_app != nil ? android_app.config : nil
		density := android_density()
		if config != nil {
			w = i32(f32(AConfiguration_getScreenWidthDp(config)) * density)
			h = i32(f32(AConfiguration_getScreenHeightDp(config)) * density)
		}
	}
	return max(w, 1), max(h, 1)
}

@(private = "file")
android_drain_stop_pipe :: proc() {
	if android_stop_fd == 0 {return}
	buf: [64]u8
	for {
		n := posix.read(android_stop_fd, &buf[0], uint(len(buf)))
		if n <= 0 {break}
	}
	android_stop_requested = false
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
	{143, .NumLock},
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
	lower, upper_ch: u32
	switch code {
	case 62:
		return ' '
	case 61:
		return '\t'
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
android_modifiers :: proc(meta: i32) -> Key_Modifiers {
	mod: Key_Modifiers
	if meta & AMETA_SHIFT_ON != 0 {mod += {.Shift}}
	if meta & AMETA_ALT_ON != 0 {mod += {.Alt}}
	if meta & AMETA_CTRL_ON != 0 {mod += {.Control}}
	if meta & (AMETA_META_ON | AMETA_SYM_ON) != 0 {mod += {.Super}}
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

	if posix.pipe(&android_stop_pipe) == .OK {
		for fd in android_stop_pipe {
			fl := posix.fcntl(fd, .GETFL, 0)
			posix.fcntl(fd, .SETFL, fl | posix.O_NONBLOCK)
		}
		android_stop_fd = android_stop_pipe[0]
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
	for fd in android_stop_pipe {
		if fd != 0 || android_stop_fd != 0 {posix.close(fd)}
	}
	if android_stop_pipe[0] != 0 || android_stop_pipe[1] != 0 {
		android_stop_pipe = {}
	}
	android_stop_fd = 0
	android_stop_requested = false

	if android_egl_display != nil {
		egl.Terminate(android_egl_display)
		android_egl_display = nil
	}
	if android_gles_lib != nil {
		dynlib.unload_library(android_gles_lib)
		android_gles_lib = nil
	}
	android_gles_load_attempted = false

	android_win = nil
	android_window = nil
	android_activity = nil
	android_app = nil
	android_close_sent = false
	android_primary_touch = -1
	android_last_density = 0
}

@(private = "file")
android_on_app_cmd :: proc "c" (app: ^Android_App, cmd: i32) {
	context = runtime.default_context()
	win := android_win
	switch cmd {
	case APP_CMD_INIT_WINDOW:
		android_window = app.window
		if win != nil {
			win.src.window = android_window
			w, h := android_window_size()
			win.w, win.h = w, h
			win.src.minimized = false
			window_refresh_callback(win, 0, 0, w, h)
		}
		android_poll_monitors_impl()

	case APP_CMD_TERM_WINDOW:
		if win != nil && win.src.gl_context != nil && win.src.gl_context.egl_surface != nil {
			egl.DestroySurface(
				win.src.gl_context.egl_display,
				win.src.gl_context.egl_surface,
			)
			win.src.gl_context.egl_surface = nil
		}
		if win != nil {win.src.window = nil}
		android_window = nil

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
		if win != nil {window_focus_callback(win, false)}

	case APP_CMD_CONFIG_CHANGED:
		density := app.config != nil ? AConfiguration_getDensity(app.config) : 0
		if win != nil && density > 0 && density != android_last_density {
			android_last_density = density
			scale := f32(density) / 160.0
			scale_updated_callback(win, scale, scale)
		}
		android_poll_monitors_impl()

	case APP_CMD_PAUSE, APP_CMD_STOP:
		if win != nil && !win.src.minimized {
			win.src.minimized = true
			window_minimized_callback(win)
		}

	case APP_CMD_RESUME, APP_CMD_START:
		if win != nil && win.src.minimized {
			win.src.minimized = false
			window_restored_callback(win, win.x, win.y, win.w, win.h)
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
		ident := ALooper_pollOnce(0, nil, nil, &out_data)
		if ident < 0 {break}
		if ident == LOOPER_ID_USER {android_drain_stop_pipe()}
		if out_data != nil {
			source := (^Android_Poll_Source)(out_data)
			if source.process != nil {source.process(android_app, source)}
			out_data = nil
		}
	}

	if android_app.destroyRequested != 0 && android_win != nil && !android_close_sent {
		android_close_sent = true
		window_close_callback(android_win)
	}
}

platform_wait_for_event :: proc(wait_ms: i32) {
	if android_app == nil {return}

	out_data: rawptr
	ident := ALooper_pollOnce(wait_ms, nil, nil, &out_data)
	if ident < 0 {return}
	if ident == LOOPER_ID_USER {
		android_drain_stop_pipe()
		return
	}
	if out_data != nil {
		source := (^Android_Poll_Source)(out_data)
		if source.process != nil {source.process(android_app, source)}
	}
}

platform_stop_check_events :: proc() {
	android_stop_requested = true
	if android_stop_pipe[1] == 0 {return}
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
		if android_app.destroyRequested != 0 {return nil}
		ident := ALooper_pollOnce(-1, nil, nil, &out_data)
		if ident < 0 {return nil}
		if out_data != nil {
			source := (^Android_Poll_Source)(out_data)
			if source.process != nil {source.process(android_app, source)}
			out_data = nil
		}
	}

	android_window = android_app.window
	win.src.window = android_window
	win.x, win.y = 0, 0
	w, h := android_window_size()
	win.w, win.h = w, h
	win.src.hidden = .Hide in flags
	android_win = win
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
	}
}

platform_window_show :: proc(win: ^Window) {
	if win == nil {return}
	win.src.hidden = false
}

platform_window_hide :: proc(win: ^Window) {
	if win == nil {return}
	win.src.hidden = true
}

platform_window_move :: proc(win: ^Window, x, y: i32) {
	if win == nil {return}
	win.x, win.y = x, y
}

platform_window_resize :: proc(win: ^Window, w, h: i32) {
	if win == nil {return}
	win.w, win.h = max(w, 1), max(h, 1)
	window_resized_callback(win, win.w, win.h)
}

platform_window_set_aspect_ratio :: proc(win: ^Window, w, h: i32) {}
platform_window_set_min_size :: proc(win: ^Window, w, h: i32) {}
platform_window_set_max_size :: proc(win: ^Window, w, h: i32) {}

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
	was_restorable := win.src.maximized || win.src.minimized
	win.src.maximized = false
	win.src.minimized = false
	if was_restorable {window_restored_callback(win, win.x, win.y, win.w, win.h)}
}

platform_window_focus :: proc(win: ^Window) {}
platform_window_raise :: proc(win: ^Window) {}
platform_window_set_fullscreen :: proc(win: ^Window, fullscreen: bool) {}

platform_window_set_floating :: proc(win: ^Window, floating: bool) {
	if win == nil {return}
	win.src.floating = floating
}

platform_window_set_opacity :: proc(win: ^Window, opacity: u8) {}
platform_window_set_border :: proc(win: ^Window, border: bool) {}
platform_window_set_title :: proc(win: ^Window, name: string) {}
platform_window_set_dnd :: proc(win: ^Window, allow: bool) {}
platform_window_set_mouse_passthrough :: proc(win: ^Window, passthrough: bool) {}

platform_window_set_icon_ex :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	type: Icon_Flags,
) -> bool {
	return false
}

platform_window_set_cursor :: proc(win: ^Window, mouse: ^Cursor) -> bool {return true}

platform_create_cursor_standard :: proc(icon: Cursor_Shape) -> ^Cursor {return nil}

platform_create_cursor :: proc(data: []u8, w, h: i32, format: Format) -> ^Cursor {return nil}

platform_free_cursor :: proc(mouse: ^Cursor) {}

platform_window_move_cursor :: proc(win: ^Window, x, y: i32) {}

platform_window_set_cursor_visible :: proc(win: ^Window, show: bool) {}

platform_window_flash :: proc(win: ^Window, request: Flash_Request) {}

platform_window_fetch_size :: proc(win: ^Window) {
	if win == nil || win.src.window == nil {return}
	w := ANativeWindow_getWidth(win.src.window)
	h := ANativeWindow_getHeight(win.src.window)
	if w > 0 {win.w = w}
	if h > 0 {win.h = h}
}

platform_window_mouse :: proc(win: ^Window, x, y: ^i32) -> bool {return false}

platform_get_global_mouse :: proc(x, y: ^i32) -> bool {return false}

platform_window_capture_mouse :: proc(win: ^Window, state: bool) {}

platform_set_raw_mouse_mode :: proc(win: ^Window, state: bool) {}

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
	if info != nil && info.monitors.primary != nil {return &info.monitors.primary.mon}
	return primary_monitor()
}

// ---------------------------------------------------------------------------
// Input
// ---------------------------------------------------------------------------

@(private = "file")
android_on_input_event :: proc "c" (app: ^Android_App, event: ^AInput_Event) -> i32 {
	context = runtime.default_context()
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
	action := AKeyEvent_getAction(event)
	code := AKeyEvent_getKeyCode(event)
	meta := AKeyEvent_getMetaState(event)
	key := android_key_from_code(code)
	if key == .None {return 0}

	win.internal.mod = android_modifiers(meta)
	pressed := action == AKEY_EVENT_ACTION_DOWN
	repeat := AKeyEvent_getRepeatCount(event) > 0
	key_callback(win, key, win.internal.mod, repeat, pressed)

	if pressed {
		caps := key == .CapsLock
		if c := android_key_char(code, .Shift in win.internal.mod, caps); c != 0 {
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
	x := i32(AMotionEvent_getX(event, 0))
	y := i32(AMotionEvent_getY(event, 0))

	switch action {
	case AMOTION_EVENT_ACTION_HOVER_ENTER:
		mouse_notify_callback(win, x, y, true)
	case AMOTION_EVENT_ACTION_HOVER_EXIT:
		mouse_notify_callback(win, x, y, false)
	case AMOTION_EVENT_ACTION_HOVER_MOVE:
		if !win.internal.mouse_inside {mouse_notify_callback(win, x, y, true)}
		mouse_motion_callback(win, x, y)
	case AMOTION_EVENT_ACTION_DOWN:
		mouse_motion_callback(win, x, y)
		mouse_button_callback(win, .Left, true)
	case AMOTION_EVENT_ACTION_UP:
		mouse_motion_callback(win, x, y)
		mouse_button_callback(win, .Left, false)
	case AMOTION_EVENT_ACTION_MOVE:
		mouse_motion_callback(win, x, y)
	case AMOTION_EVENT_ACTION_SCROLL:
		mouse_scroll_callback(
			win,
			AMotionEvent_getAxisValue(event, AMOTION_EVENT_AXIS_HSCROLL, 0),
			AMotionEvent_getAxisValue(event, AMOTION_EVENT_AXIS_VSCROLL, 0),
		)
	}
	return 1
}

@(private = "file")
android_handle_touch :: proc(
	win: ^Window,
	event: ^AInput_Event,
	action: i32,
	index: i32,
) -> i32 {
	count := AMotionEvent_getPointerCount(event)

	emit :: proc(win: ^Window, event: ^AInput_Event, i: uint, act: Touch_Action) {
		id := AMotionEvent_getPointerId(event, i)
		x := i32(AMotionEvent_getX(event, i))
		y := i32(AMotionEvent_getY(event, i))
		pressure := AMotionEvent_getPressure(event, i)
		touch_callback(win, u32(id), x, y, pressure, act)

		if act == .Down && android_primary_touch < 0 {
			android_primary_touch = id
			mouse_notify_callback(win, x, y, true)
			mouse_motion_callback(win, x, y)
			mouse_button_callback(win, .Left, true)
		} else if id == android_primary_touch {
			mouse_motion_callback(win, x, y)
			if act == .Up || act == .Cancel {
				mouse_button_callback(win, .Left, false)
				mouse_notify_callback(win, x, y, false)
				android_primary_touch = -1
			}
		}
	}

	switch action {
	case AMOTION_EVENT_ACTION_DOWN, AMOTION_EVENT_ACTION_POINTER_DOWN:
		for i in 0 ..< count {
			if i32(i) == index {emit(win, event, i, .Down)}
		}
	case AMOTION_EVENT_ACTION_MOVE:
		for i in 0 ..< count {emit(win, event, i, .Move)}
	case AMOTION_EVENT_ACTION_UP, AMOTION_EVENT_ACTION_POINTER_UP:
		for i in 0 ..< count {
			if i32(i) == index {emit(win, event, i, .Up)}
		}
		if action == AMOTION_EVENT_ACTION_UP {
			if android_primary_touch >= 0 {
				x, y := win.internal.last_mouse_x, win.internal.last_mouse_y
				mouse_button_callback(win, .Left, false)
				mouse_notify_callback(win, x, y, false)
				android_primary_touch = -1
			}
		}
	case AMOTION_EVENT_ACTION_CANCEL:
		for i in 0 ..< count {emit(win, event, i, .Cancel)}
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

	config_attribs := [15]i32 {
		egl.SURFACE_TYPE,
		egl.WINDOW_BIT,
		egl.RENDERABLE_TYPE,
		egl.OPENGL_ES2_BIT,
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
		egl.NONE,
	}
	config: egl.Config
	num: i32
	if !egl.ChooseConfig(d, &config_attribs[0], &config, 1, &num) || num == 0 {
		debug_report(.Error, .EGL, "android: eglChooseConfig found no config")
		return nil
	}

	if !egl.BindAPI(egl.OPENGL_ES_API) {
		debug_report(.Error, .EGL, "android: eglBindAPI(OPENGL_ES) failed")
		return nil
	}

	major := clamp(h.major, 2, 3)
	ctx_attribs := [3]i32 {
		egl.CONTEXT_CLIENT_VERSION,
		major,
		egl.NONE,
	}
	ctx := egl.CreateContext(d, config, nil, &ctx_attribs[0])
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
	android_egl_config = config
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

platform_window_set_context_opengl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if win == nil {return false}
	if ctx == nil {
		if win.src.gl_context != nil {
			egl.MakeCurrent(win.src.gl_context.egl_display, nil, nil, nil)
		}
		win.src.gl_context = nil
		return true
	}
	if ctx.egl_surface == nil {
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
	}
	if !egl.MakeCurrent(ctx.egl_display, ctx.egl_surface, ctx.egl_surface, ctx.egl_context) {
		debug_report(
			.Error,
			.EGL,
			fmt.tprintf("android: eglMakeCurrent failed (0x%x)", egl.GetError()),
		)
		return false
	}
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
	if ctx.egl_surface == nil {
		if win.src.window == nil {return}
		ctx.egl_surface = egl.CreateWindowSurface(
			ctx.egl_display,
			ctx.egl_config,
			egl.NativeWindowType(rawptr(win.src.window)),
			nil,
		)
		if ctx.egl_surface == nil {return}
	}
	egl.MakeCurrent(ctx.egl_display, ctx.egl_surface, ctx.egl_surface, ctx.egl_context)
}

platform_window_swap_buffers_opengl :: proc(win: ^Window) {
	if win == nil {return}
	ctx := win.src.gl_context
	if ctx == nil || ctx.egl_surface == nil {return}
	egl.SwapBuffers(ctx.egl_display, ctx.egl_surface)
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
	d := android_ensure_egl_display()
	if d == nil {return false}
	exts := egl.QueryString(d, egl.EXTENSIONS)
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
	return egl.GetProcAddress(name)
}

platform_extension_supported_egl :: proc(ext: string) -> bool {
	return platform_extension_supported_opengl(ext)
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
required_extensions_android: [1]cstring = {"VK_KHR_android_surface"}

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
	name := strings.clone_to_cstring(procname, context.temp_allocator)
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
	return
}

physical_device_presentation_support_vulkan :: proc(
	instance: Vulkan_Instance,
	physical_device: Vulkan_Physical_Device,
	queue_family_index: u32,
) -> bool {
	return true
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
	return f(env) != 0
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
	if len(text) == 0 {return f(env, nil, 0)}
	buf := make([]u16, len(text) + 1)
	defer delete(buf)
	n := utf16.encode_string(buf, text)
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
android_jni_call_int_0 :: proc(env: ^JNI_Env, obj: JNI_Object, method: JNI_Method) -> i32 {
	f := (proc "c" (env: ^JNI_Env, obj: JNI_Object, method: JNI_Method) -> i32)(
		env.functions[JNI_CallIntMethod],
	)
	return f(env, obj, method)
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

// ---------------------------------------------------------------------------
// Clipboard
// ---------------------------------------------------------------------------

platform_write_clipboard :: proc(data: Transfer_Data) -> bool {
	if android_activity == nil {return false}
	if data.type != .Text && data.type != .Unknown {return false}
	if len(data.data) == 0 {return false}

	env, attached := android_jni_env()
	if env == nil {return false}
	defer android_jni_detach(attached)

	ok := false
	if android_jni_push_local_frame(env, 32) == 0 {
		defer android_jni_pop_local_frame(env)

		clip_class := android_jni_find_class(env, "android/content/ClipData")
		if clip_class != nil {
			new_plain_text := android_jni_get_static_method(
				env,
				clip_class,
				"newPlainText",
				"(Ljava/lang/CharSequence;Ljava/lang/CharSequence;)Landroid/content/ClipData;",
			)
			if new_plain_text != nil {
				label := android_jni_new_string(env, "wind")
				text := android_jni_new_string(env, string(data.data))
				if label != nil && text != nil {
					clip := android_jni_call_static_object_2(
						env,
						clip_class,
						new_plain_text,
						label,
						text,
					)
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
			}
		}
	}
	return ok
}

platform_read_clipboard :: proc(requested: Transfer_Type) -> (Transfer_Data, bool) {
	_ = requested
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
												if bytes, read := android_jni_utf8(env, str); read {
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
	return data, ok
}

// ---------------------------------------------------------------------------
// Software surfaces
// ---------------------------------------------------------------------------

platform_native_format :: proc() -> Format {return .RGBA8}

@(private = "file")
android_surface_create :: proc(
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	if data == nil || w <= 0 || h <= 0 {return false}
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
	if win != nil {surface.native.window = win.src.window}
	return true
}

platform_window_blit_surface :: proc(win: ^Window, surface: ^Surface) {
	_ = android_window_blit_surface(win, surface)
}

/// Blits a software surface into the window's native buffer.
android_window_blit_surface :: proc(win: ^Window, surface: ^Surface) -> bool {
	if win == nil || surface == nil || surface.native.buffer == nil {return false}
	window := surface.native.window
	if window == nil {window = win.src.window}
	if window == nil {return false}

	buffer: ANativeWindow_Buffer
	if ANativeWindow_lock(window, &buffer, nil) != 0 {
		debug_report(.Error, .Platform, "android: ANativeWindow_lock failed")
		return false
	}

	if buffer.bits != nil && buffer.width > 0 && buffer.height > 0 {
		pw := min(surface.w, buffer.width)
		ph := min(surface.h, buffer.height)
		if pw > 0 && ph > 0 {
			dest := ([^]u8)(buffer.bits)
			dest_stride := int(buffer.stride) * 4
			src_stride := int(surface.w) * 4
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
		}
	}

	return ANativeWindow_unlockAndPost(window) == 0
}

platform_surface_free_ptr :: proc(surface: ^Surface) {
	if surface == nil {return}
	if surface.native.buffer != nil {
		free(surface.native.buffer)
		surface.native.buffer = nil
	}
	surface.native.window = nil
	surface.data = nil
	surface.w, surface.h = 0, 0
}

// ---------------------------------------------------------------------------
// Monitors
// ---------------------------------------------------------------------------

@(private = "file")
android_poll_monitors_impl :: proc() {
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
	m.phys_w = f32(w) / scale
	m.phys_h = f32(h) / scale

	name := "Android"
	n := min(len(name), len(m.name) - 1)
	for i in 0 ..< n {m.name[i] = name[i]}
	m.name[n] = 0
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
	if x != nil {x^ = mon.x}
	if y != nil {y^ = mon.y}
	if width != nil {width^ = mon.mode.w}
	if height != nil {height^ = mon.mode.h}
	return true
}

platform_monitor_get_modes :: proc(mon: ^Monitor, count: ^int) -> [^]Monitor_Mode {
	count^ = 0
	if mon == nil {return nil}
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
