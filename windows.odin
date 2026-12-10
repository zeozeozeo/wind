// Windows/Win32 backend.
#+build windows

package wind

WIN_ADVANCED_SMOOTH_RESIZE :: #config(ADVANCED_SMOOTH_RESIZE, false)

// Not exposed by core:sys/windows.
@(private = "file")
LOGPIXELSX :: 88
@(private = "file")
LOGPIXELSY :: 90

import "base:runtime"
import "core:dynlib"
import "core:math"
import "core:strings"
import win "core:sys/windows"

// ---------------------------------------------------------------------------
// Platform types
// ---------------------------------------------------------------------------

Monitor_Device :: struct {
	hmonitor: win.HMONITOR,
	name:     [win.CCHDEVICENAME]u16,
}

@(private = "file")
Touch_Track_Win :: struct {
	id: u32,
	x, y: i32,
}

@(private = "file")
Pen_Track_Win :: struct {
	id:       u32,
	x, y:     i32,
	pressure: f32,
	tilt_x:   f32,
	tilt_y:   f32,
	rotation: f32,
	tool:     Pen_Tool,
	down:     bool,
}

@(private = "file")
Saved_Display_Mode :: struct {
	name: [win.CCHDEVICENAME]u16,
	mode: win.DEVMODEW,
}

@(private = "file")
Saved_Gamma :: struct {
	index: int,
	ramp:  [3][256]u16,
}

Platform_Info :: struct {
	instance:        win.HINSTANCE,
	class_name:      string,
	class_name_w:    [256]u16,
	wnd_class:       win.WNDCLASSEXW,
	helper_window:   win.HWND,
	windows:         map[win.HWND]^Window,
	cursors:         [MOUSE_ICON_COUNT]win.HCURSOR,
	hidden_cursor:   win.HCURSOR,
	custom_mice:     [dynamic]win.HCURSOR,
	primary:         ^Monitor_Node,
	monitor_devices: [dynamic]Monitor_Device,
	stop_flag:       bool,
	dnd_build:       bool,
	dnd_root:        ^Drop_Data,
	dnd_cur:         ^Drop_Data,
	per_monitor_dpi: bool,
	saved_modes:    [dynamic]Saved_Display_Mode,
	saved_gammas:   [dynamic]Saved_Gamma,
	register_pointer_proc: RegisterPointerInputMessage_Proc,
	unregister_pointer_proc: UnregisterPointerInputMessage_Proc,
	get_pointer_touch_info_proc: GetPointerTouchInfo_Proc,
	get_pointer_pen_info_proc: GetPointerPenInfo_Proc,
	mouse_in_pointer_suppressed: bool,
}

@(private = "file")
poll_context: runtime.Context
poll_context_valid: bool

Window_Src :: struct {
	window:         win.HWND,
	hdc:            win.HDC,
	gl_context:     ^GL_Context,
	x, y, w, h:     i32,
	min_w, min_h:   i32,
	max_w, max_h:   i32,
	aspect_w:       i32,
	aspect_h:       i32,
	icon_small:     win.HICON,
	icon_big:       win.HICON,
	cursor:         win.HCURSOR,
	passthrough:    bool,
	tracking_mouse: bool,
	high_surrogate: win.WCHAR,
	fullscreen:     bool,
	old_style:      win.LONG,
	old_rect:       win.RECT,
	action_frame:   bool,
	cursor_visible: bool,
	opacity:        u8,
	touches:        [dynamic]Touch_Track_Win,
	touch_registered: bool,
	pens:           [dynamic]Pen_Track_Win,
	pen_registered: bool,
	suppress_mouse_up: bool,
	suppress_seen_down: bool,
	opacity_set: bool,
	fullscreen_exclusive: bool,
	saved_devmode:  win.DEVMODEW,
	saved_devmode_valid: bool,
	saved_device: [win.CCHDEVICENAME]u16,
}

Native_Image :: struct {
	bitmap: win.HBITMAP,
	hdc:    win.HDC,
	bits:   [^]u8,
	format: Format,
	prev:   win.HGDIOBJ,
}

Surface :: struct {
	data:         []u8,
	w, h:         i32,
	format:       Format,
	convert_func: Image_Convert_Func,
	native:       Native_Image,
}

GL_Context_Kind :: enum u8 {
	WGL,
	EGL,
}

GL_Context :: struct {
	kind:        GL_Context_Kind,
	ctx:         win.HGLRC,
	egl_context: rawptr,
	format:      i32,
	pfd:         win.PIXELFORMATDESCRIPTOR,
}

// ---------------------------------------------------------------------------
// Missing Win32 declarations (not covered by core:sys/windows)
// ---------------------------------------------------------------------------

ICON_SMALL :: 0
ICON_BIG :: 1

FLASHW_STOP :: 0
FLASHW_TRAY :: 2
FLASHW_TIMERNOFG :: 12

FLASHWINFO :: struct {
	cbSize:    win.UINT,
	hwnd:      win.HWND,
	dwFlags:   win.DWORD,
	uCount:    win.UINT,
	dwTimeout: win.DWORD,
}

DM_BITSPERPEL :: 0x0004_0000
DM_PELSWIDTH :: 0x0008_0000
DM_PELSHEIGHT :: 0x0010_0000
DM_DISPLAYFREQUENCY :: 0x0040_0000
CDS_UPDATEREGISTRY :: 0x0000_0001
CDS_TEST :: 0x0000_0002
DISP_CHANGE_SUCCESSFUL :: 0
MONITORINFOF_PRIMARY :: 0x0000_0001
DISPLAY_DEVICE_ACTIVE :: 0x0000_0001
MAPVK_VK_TO_CHAR :: 2

// SDK layout is 96B; core win.POINTER_INFO is 88B (UINT PerformanceCount).
TOUCH_MASK_PRESSURE :: 0x0000_0004

POINTER_INFO :: struct {
	pointerType:            win.POINTER_INPUT_TYPE,
	pointerId:              win.UINT,
	frameId:                win.UINT,
	pointerFlags:           bit_set[win.PointerFlag; win.UINT],
	sourceDevice:           win.HANDLE,
	hwndTarget:             win.HWND,
	ptPixelLocation:        win.POINT,
	ptHimetricLocation:     win.POINT,
	ptPixelLocationRaw:     win.POINT,
	ptHimetricLocationRaw:  win.POINT,
	dwTime:                 win.DWORD,
	historyCount:           win.UINT,
	InputData:              i32,
	dwKeyStates:            win.DWORD,
	PerformanceCount:       u64,
	ButtonChangeType:       win.POINTER_BUTTON_CHANGE_TYPE,
}

POINTER_TOUCH_INFO :: struct {
	pointerInfo:  POINTER_INFO,
	touchFlags:   win.UINT,
	touchMask:    win.UINT,
	rcContact:    win.RECT,
	rcContactRaw: win.RECT,
	orientation:  win.UINT,
	pressure:     win.UINT,
}

PEN_FLAG_INVERTED :: 0x0000_0002
PEN_FLAG_ERASER :: 0x0000_0004
PEN_MASK_PRESSURE :: 0x0000_0001
PEN_MASK_ROTATION :: 0x0000_0002
PEN_MASK_TILT_X :: 0x0000_0004
PEN_MASK_TILT_Y :: 0x0000_0008

POINTER_PEN_INFO :: struct {
	pointerInfo: POINTER_INFO,
	penFlags:    win.UINT,
	penMask:     win.UINT,
	pressure:    win.UINT,
	rotation:    win.UINT,
	tiltX:       i32,
	tiltY:       i32,
}

#assert(size_of(POINTER_INFO) == 96)
#assert(size_of(POINTER_TOUCH_INFO) == 144)
#assert(offset_of(POINTER_TOUCH_INFO, touchMask) == 100)
#assert(offset_of(POINTER_TOUCH_INFO, pressure) == 140)
#assert(size_of(POINTER_PEN_INFO) == 120)
#assert(offset_of(POINTER_PEN_INFO, penFlags) == 96)
#assert(offset_of(POINTER_PEN_INFO, penMask) == 100)
#assert(offset_of(POINTER_PEN_INFO, pressure) == 104)
#assert(offset_of(POINTER_PEN_INFO, rotation) == 108)
#assert(offset_of(POINTER_PEN_INFO, tiltX) == 112)
#assert(offset_of(POINTER_PEN_INFO, tiltY) == 116)

RegisterPointerInputMessage_Proc :: proc "system" (hwnd: win.HWND, pointerType: win.POINTER_INPUT_TYPE) -> win.BOOL
UnregisterPointerInputMessage_Proc :: proc "system" (hwnd: win.HWND, pointerType: win.POINTER_INPUT_TYPE) -> win.BOOL
GetPointerTouchInfo_Proc :: proc "system" (pointerId: win.UINT, touchInfo: ^POINTER_TOUCH_INFO) -> win.BOOL
GetPointerPenInfo_Proc :: proc "system" (pointerId: win.UINT, penInfo: ^POINTER_PEN_INFO) -> win.BOOL

foreign import user32_extra "system:User32.lib"

@(default_calling_convention = "system")
foreign user32_extra {
	FlashWindowEx :: proc(pfwi: ^FLASHWINFO) -> win.BOOL ---
	ChangeDisplaySettingsExW :: proc(lpszDeviceName: win.LPCWSTR, lpDevMode: ^win.DEVMODEW, hwnd: win.HWND, dwflags: win.DWORD, lParam: win.LPVOID) -> win.LONG ---
	AttachThreadInput :: proc(idAttach: win.DWORD, idAttachTo: win.DWORD, fAttach: win.BOOL) -> win.BOOL ---
}

foreign import gdi32_extra "system:Gdi32.lib"

@(default_calling_convention = "system")
foreign gdi32_extra {
	GetDeviceGammaRamp :: proc(hdc: win.HDC, lpRamp: win.LPVOID) -> win.BOOL ---
	SetDeviceGammaRamp :: proc(hdc: win.HDC, lpRamp: win.LPVOID) -> win.BOOL ---
	CreateDCW :: proc(driver: win.LPCWSTR, device: win.LPCWSTR, init: win.LPCWSTR, devmode: ^win.DEVMODEW) -> win.HDC ---
	GetPixelFormat :: proc(hdc: win.HDC) -> i32 ---
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

@(private = "file")
wide :: proc(s: string) -> win.LPCWSTR {
	return win.utf8_to_wstring(s, context.temp_allocator)
}

@(private = "file")
to_wide_buf :: proc(dst: []u16, s: string) -> win.LPCWSTR {
	ws := win.utf8_to_utf16(s, context.temp_allocator)
	n := min(len(ws), len(dst) - 1)
	copy(dst[:n], ws[:n])
	dst[n] = 0
	return win.LPCWSTR(raw_data(dst))
}

@(private = "file")
copy_name :: proc(dst: []u8, src: string) {
	n := min(len(src), len(dst) - 1)
	copy(dst[:n], src[:n])
	dst[n] = 0
}

@(private = "file")
update_mods :: proc(win_: ^Window) {
	mod: Key_Modifiers
	if win.GetKeyState(win.VK_SHIFT) < 0 {mod += {.Shift}}
	if win.GetKeyState(win.VK_CONTROL) < 0 {mod += {.Control}}
	if win.GetKeyState(win.VK_MENU) < 0 {mod += {.Alt}}
	if win.GetKeyState(win.VK_LWIN) < 0 || win.GetKeyState(win.VK_RWIN) < 0 {mod += {.Super}}
	if (win.GetKeyState(win.VK_CAPITAL) & 1) != 0 {mod += {.CapsLock}}
	if (win.GetKeyState(win.VK_NUMLOCK) & 1) != 0 {mod += {.NumLock}}
	if (win.GetKeyState(win.VK_SCROLL) & 1) != 0 {mod += {.ScrollLock}}
	win_.internal.mod = mod
}

@(private = "file")
window_style :: proc(flags: Window_Flags) -> win.DWORD {
	style := win.DWORD(win.WS_CLIPSIBLINGS | win.WS_CLIPCHILDREN)
	if .Fullscreen_Exclusive in flags {
		style |= win.WS_POPUP
	} else {
		style |= win.WS_SYSMENU | win.WS_MINIMIZEBOX
		if .NoBorder not_in flags {
			style |= win.WS_CAPTION
			if .NoResize not_in flags {
				style |= win.WS_MAXIMIZEBOX | win.WS_THICKFRAME
			}
		} else {
			style |= win.WS_POPUP | win.WS_SYSMENU
		}
	}
	return style
}

@(private = "file")
window_ex_style :: proc(flags: Window_Flags) -> win.DWORD {
	style := win.DWORD(win.WS_EX_APPWINDOW)
	if .Fullscreen_Exclusive in flags || .Floating in flags {
		style |= win.WS_EX_TOPMOST
	}
	return style
}

@(private = "file")
style_long :: proc(mask: u32) -> win.LONG {
	return win.LONG(mask)
}

// ---------------------------------------------------------------------------
// Keycodes (Win32 virtual-key codes)
// ---------------------------------------------------------------------------

@(private = "file")
key_table := [?]struct {
	vk:  u8,
	key: Key,
} {
	{win.VK_BACK, .BackSpace},
	{win.VK_TAB, .Tab},
	{win.VK_RETURN, .Return},
	{win.VK_ESCAPE, .Escape},
	{win.VK_SPACE, .Space},
	{win.VK_CAPITAL, .CapsLock},
	{win.VK_LSHIFT, .ShiftL},
	{win.VK_RSHIFT, .ShiftR},
	{win.VK_LCONTROL, .ControlL},
	{win.VK_RCONTROL, .ControlR},
	{win.VK_LMENU, .AltL},
	{win.VK_RMENU, .AltR},
	{win.VK_LWIN, .SuperL},
	{win.VK_RWIN, .SuperR},
	{win.VK_APPS, .Menu},
	{'0', .Num_0},
	{'1', .Num_1},
	{'2', .Num_2},
	{'3', .Num_3},
	{'4', .Num_4},
	{'5', .Num_5},
	{'6', .Num_6},
	{'7', .Num_7},
	{'8', .Num_8},
	{'9', .Num_9},
	{'A', .A},
	{'B', .B},
	{'C', .C},
	{'D', .D},
	{'E', .E},
	{'F', .F},
	{'G', .G},
	{'H', .H},
	{'I', .I},
	{'J', .J},
	{'K', .K},
	{'L', .L},
	{'M', .M},
	{'N', .N},
	{'O', .O},
	{'P', .P},
	{'Q', .Q},
	{'R', .R},
	{'S', .S},
	{'T', .T},
	{'U', .U},
	{'V', .V},
	{'W', .W},
	{'X', .X},
	{'Y', .Y},
	{'Z', .Z},
	{win.VK_OEM_1, .Semicolon},
	{win.VK_OEM_PLUS, .Equal},
	{win.VK_OEM_COMMA, .Comma},
	{win.VK_OEM_MINUS, .Minus},
	{win.VK_OEM_PERIOD, .Period},
	{win.VK_OEM_2, .Slash},
	{win.VK_OEM_3, .Backtick},
	{win.VK_OEM_4, .Bracket},
	{win.VK_OEM_5, .BackSlash},
	{win.VK_OEM_6, .CloseBracket},
	{win.VK_OEM_7, .Apostrophe},
	{win.VK_F1, .F1},
	{win.VK_F2, .F2},
	{win.VK_F3, .F3},
	{win.VK_F4, .F4},
	{win.VK_F5, .F5},
	{win.VK_F6, .F6},
	{win.VK_F7, .F7},
	{win.VK_F8, .F8},
	{win.VK_F9, .F9},
	{win.VK_F10, .F10},
	{win.VK_F11, .F11},
	{win.VK_F12, .F12},
	{win.VK_F13, .F13},
	{win.VK_F14, .F14},
	{win.VK_F15, .F15},
	{win.VK_F16, .F16},
	{win.VK_F17, .F17},
	{win.VK_F18, .F18},
	{win.VK_F19, .F19},
	{win.VK_F20, .F20},
	{win.VK_F21, .F21},
	{win.VK_F22, .F22},
	{win.VK_F23, .F23},
	{win.VK_F24, .F24},
	{win.VK_INSERT, .Insert},
	{win.VK_HOME, .Home},
	{win.VK_PRIOR, .PageUp},
	{win.VK_DELETE, .Delete},
	{win.VK_END, .End},
	{win.VK_NEXT, .PageDown},
	{win.VK_LEFT, .Left},
	{win.VK_UP, .Up},
	{win.VK_RIGHT, .Right},
	{win.VK_DOWN, .Down},
	{win.VK_SNAPSHOT, .PrintScreen},
	{win.VK_PAUSE, .Pause},
	{win.VK_SCROLL, .ScrollLock},
	{win.VK_NUMLOCK, .NumLock},
	{win.VK_DIVIDE, .PadSlash},
	{win.VK_MULTIPLY, .PadMultiply},
	{win.VK_SUBTRACT, .PadMinus},
	{win.VK_ADD, .PadPlus},
	{win.VK_SEPARATOR, .PadEqual},
	{win.VK_DECIMAL, .PadPeriod},
	{win.VK_NUMPAD0, .Pad0},
	{win.VK_NUMPAD1, .Pad1},
	{win.VK_NUMPAD2, .Pad2},
	{win.VK_NUMPAD3, .Pad3},
	{win.VK_NUMPAD4, .Pad4},
	{win.VK_NUMPAD5, .Pad5},
	{win.VK_NUMPAD6, .Pad6},
	{win.VK_NUMPAD7, .Pad7},
	{win.VK_NUMPAD8, .Pad8},
	{win.VK_NUMPAD9, .Pad9},
}

platform_init_keycodes :: proc() {
	for i in 0 ..< 256 {info.keycodes[i] = .None}
	for entry in key_table {info.keycodes[entry.vk] = entry.key}

	for i in 0 ..< int(Key.Count) {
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
cursor_handle :: proc(icon: Cursor_Shape) -> win.HCURSOR {
	switch icon {
	case .Normal, .Arrow:
		return win.LoadCursorA(nil, win.IDC_ARROW)
	case .Ibeam:
		return win.LoadCursorA(nil, win.IDC_IBEAM)
	case .Crosshair:
		return win.LoadCursorA(nil, win.IDC_CROSS)
	case .PointingHand:
		return win.LoadCursorA(nil, win.IDC_HAND)
	case .ResizeEW:
		return win.LoadCursorA(nil, win.IDC_SIZEWE)
	case .ResizeNS:
		return win.LoadCursorA(nil, win.IDC_SIZENS)
	case .ResizeNWSE:
		return win.LoadCursorA(nil, win.IDC_SIZENWSE)
	case .ResizeNESW:
		return win.LoadCursorA(nil, win.IDC_SIZENESW)
	case .ResizeNW:
		return win.LoadCursorA(nil, win.IDC_SIZENWSE)
	case .ResizeN:
		return win.LoadCursorA(nil, win.IDC_SIZENS)
	case .ResizeNE:
		return win.LoadCursorA(nil, win.IDC_SIZENESW)
	case .ResizeE:
		return win.LoadCursorA(nil, win.IDC_SIZEWE)
	case .ResizeSE:
		return win.LoadCursorA(nil, win.IDC_SIZENWSE)
	case .ResizeS:
		return win.LoadCursorA(nil, win.IDC_SIZENS)
	case .ResizeSW:
		return win.LoadCursorA(nil, win.IDC_SIZENESW)
	case .ResizeW:
		return win.LoadCursorA(nil, win.IDC_SIZEWE)
	case .ResizeAll:
		return win.LoadCursorA(nil, win.IDC_SIZEALL)
	case .NotAllowed:
		return win.LoadCursorA(nil, win.IDC_NO)
	case .Wait:
		return win.LoadCursorA(nil, win.IDC_WAIT)
	case .Progress:
		return win.LoadCursorA(nil, win.IDC_APPSTARTING)
	case .Count:
		return win.LoadCursorA(nil, win.IDC_ARROW)
	}
	return win.LoadCursorA(nil, win.IDC_ARROW)
}

@(private = "file")
create_blank_cursor :: proc() -> win.HCURSOR {
	and_plane := [1]u8{0}
	xor_plane := [1]u8{0}
	return win.CreateCursor(nil, 0, 0, 1, 1, &and_plane[0], &xor_plane[0])
}

@(private = "file")
setup_pointer_input :: proc() -> bool {
	p := &info.platform
	module := win.GetModuleHandleW(wide("user32.dll"))
	if module == nil {return false}
	reg := win.GetProcAddress(module, "RegisterPointerInputMessage")
	unreg := win.GetProcAddress(module, "UnregisterPointerInputMessage")
	info_proc := win.GetProcAddress(module, "GetPointerTouchInfo")
	if reg == nil || info_proc == nil {return false}
	p.register_pointer_proc = (RegisterPointerInputMessage_Proc)(reg)
	if unreg != nil {p.unregister_pointer_proc = (UnregisterPointerInputMessage_Proc)(unreg)}
	p.get_pointer_touch_info_proc = (GetPointerTouchInfo_Proc)(info_proc)
	if pen_proc := win.GetProcAddress(module, "GetPointerPenInfo"); pen_proc != nil {
		p.get_pointer_pen_info_proc = (GetPointerPenInfo_Proc)(pen_proc)
	} else {
		debug_report(.Warning, .Platform, "Windows pen input unavailable; GetPointerPenInfo not found")
	}
	// EnableMouseInPointer gives no status; verify via IsMouseInPointerEnabled.
	win.EnableMouseInPointer(win.FALSE)
	if enabled_proc := win.GetProcAddress(module, "IsMouseInPointerEnabled");
	   enabled_proc != nil {
		is_enabled := (proc "system" () -> win.BOOL)(enabled_proc)
		p.mouse_in_pointer_suppressed = is_enabled() == false
	}
	return true
}

@(private = "file")
setup_dpi_awareness :: proc() -> bool {
	p := &info.platform
	if win.SetProcessDpiAwarenessContext(win.DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2) != false {
		p.per_monitor_dpi = true
		return true
	}
	if win.SetProcessDpiAwarenessContext(win.DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE) != false {
		p.per_monitor_dpi = true
		return true
	}
	// Dynamic: MinGW libs may lack GetDpiAwarenessContextForProcess.
	if module := win.GetModuleHandleW(wide("user32.dll")); module != nil {
		if get_ctx := win.GetProcAddress(module, "GetDpiAwarenessContextForProcess");
		   get_ctx != nil {
			getter := (proc "system" (handle: win.HANDLE) -> win.DPI_AWARENESS_CONTEXT)(get_ctx)
			ctx_awareness := getter(nil)
			if ctx_awareness == win.DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 ||
			   ctx_awareness == win.DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE {
				p.per_monitor_dpi = true
				return true
			}
		}
	}
	awareness: win.PROCESS_DPI_AWARENESS
	if win.GetProcessDpiAwareness(nil, &awareness) == 0 && awareness == .PROCESS_PER_MONITOR_DPI_AWARE {
		p.per_monitor_dpi = true
		return true
	}
	_ = win.SetProcessDPIAware()
	return false
}

platform_init :: proc(class_name: string, flags: Init_Flags) -> i32 {
	p := &info.platform
	p.class_name = class_name
	_ = flags

	setup_dpi_awareness()
	if !setup_pointer_input() {
		debug_report(.Warning, .Platform, "Windows pointer input unavailable; touch events disabled")
	}

	if WIN_ADVANCED_SMOOTH_RESIZE {
		_ = win.timeBeginPeriod(1)
	}

	p.instance = win.HINSTANCE(win.GetModuleHandleW(nil))

	to_wide_buf(p.class_name_w[:], class_name)

	p.wnd_class = win.WNDCLASSEXW {
		cbSize        = u32(size_of(win.WNDCLASSEXW)),
		style         = win.CS_OWNDC | win.CS_HREDRAW | win.CS_VREDRAW,
		lpfnWndProc   = wnd_proc,
		hInstance     = p.instance,
		hCursor       = win.LoadCursorA(nil, win.IDC_ARROW),
		hbrBackground = win.HBRUSH(win.GetStockObject(win.BLACK_BRUSH)),
		lpszClassName = win.LPCWSTR(raw_data(p.class_name_w[:])),
	}

	if win.RegisterClassExW(&p.wnd_class) == 0 {
		return -1
	}

	p.windows = make(map[win.HWND]^Window)
	p.monitor_devices = make([dynamic]Monitor_Device)

	p.helper_window = win.CreateWindowExW(
		0,
		win.LPCWSTR(raw_data(p.class_name_w[:])),
		nil,
		0,
		0,
		0,
		0,
		0,
		nil,
		nil,
		p.instance,
		nil,
	)
	if p.helper_window == nil {
		return -1
	}

	for icon in Cursor_Shape {
		if icon == .Count {continue}
		p.cursors[u8(icon)] = cursor_handle(icon)
	}
	p.hidden_cursor = create_blank_cursor()

	return 0
}

platform_deinit :: proc() {
	p := &info.platform

	restore_saved_display_state()

	if win_low_mem_handle != nil {
		win.CloseHandle(win_low_mem_handle)
		win_low_mem_handle = nil
	}
	win_low_mem_tried = false
	win_low_mem_active = false

	if WIN_ADVANCED_SMOOTH_RESIZE {
		_ = win.timeEndPeriod(1)
	}

	if p.hidden_cursor != nil {
		_ = win.DestroyCursor(p.hidden_cursor)
		p.hidden_cursor = nil
	}
	for cursor in p.custom_mice {
		_ = win.DestroyCursor(cursor)
	}

	if p.helper_window != nil {
		_ = win.DestroyWindow(p.helper_window)
		p.helper_window = nil
	}
	if p.instance != nil {
		_ = win.UnregisterClassW(win.LPCWSTR(raw_data(p.class_name_w[:])), p.instance)
	}

	if p.windows != nil {
		for _, w in p.windows {
			if w.src.touches != nil {delete(w.src.touches); w.src.touches = nil}
			if w.src.pens != nil {delete(w.src.pens); w.src.pens = nil}
		}
		delete(p.windows)
		p.windows = nil
	}
	if p.custom_mice != nil {delete(p.custom_mice)}
	if p.monitor_devices != nil {delete(p.monitor_devices)}
	p.monitor_devices = nil
	if p.saved_modes != nil {delete(p.saved_modes); p.saved_modes = nil}
	if p.saved_gammas != nil {delete(p.saved_gammas); p.saved_gammas = nil}
	p.register_pointer_proc = nil
	p.unregister_pointer_proc = nil
	p.get_pointer_touch_info_proc = nil
	p.get_pointer_pen_info_proc = nil
	poll_context_valid = false
}

// ---------------------------------------------------------------------------
// Window
// ---------------------------------------------------------------------------

platform_create_window :: proc(name: string, flags: Window_Flags, win_: ^Window) -> ^Window {
	p := &info.platform

	style := window_style(flags)
	ex_style := window_ex_style(flags)

	rect := win.RECT {
		left   = 0,
		top    = 0,
		right  = win_.w,
		bottom = win_.h,
	}
	win.AdjustWindowRectEx(&rect, style, win.FALSE, ex_style)
	outer_w := rect.right - rect.left
	outer_h := rect.bottom - rect.top

	name_w := wide(name)
	hwnd := win.CreateWindowExW(
		ex_style,
		win.LPCWSTR(raw_data(p.class_name_w[:])),
		name_w,
		style,
		win_.x + rect.left,
		win_.y + rect.top,
		outer_w,
		outer_h,
		nil,
		nil,
		p.instance,
		nil,
	)
	if hwnd == nil {return nil}

	win_.src.window = hwnd
	win_.src.hdc = win.GetDC(hwnd)
	win_.src.x, win_.src.y, win_.src.w, win_.src.h = win_.x, win_.y, win_.w, win_.h
	win_.src.cursor = win.LoadCursorA(nil, win.IDC_ARROW)
	win_.src.cursor_visible = true
	win_.src.opacity = .Translucent in flags ? u8(128) : u8(255)
	win_.src.touches = nil
	win_.src.touch_registered = false
	win_.src.pens = nil
	win_.src.pen_registered = false

	p.windows[hwnd] = win_

	if p.register_pointer_proc != nil {
		if p.register_pointer_proc(hwnd, .PT_TOUCH) != false {
			win_.src.touch_registered = true
		}
		if p.get_pointer_pen_info_proc != nil &&
		   p.register_pointer_proc(hwnd, .PT_PEN) != false {
			win_.src.pen_registered = true
		}
	}

	platform_window_resize(win_, win_.w, win_.h)

	if .Allow_DND in flags {
		win.DragAcceptFiles(hwnd, win.TRUE)
	}

	if .Translucent in flags {
		win_apply_layered(win_)
	}

	return win_
}

platform_window_close :: proc(win_: ^Window) {
	p := &info.platform
	win_touch_cancel_all(win_)
	win_pen_cancel_all(win_)
	if win_.src.touch_registered && p.unregister_pointer_proc != nil {
		_ = p.unregister_pointer_proc(win_.src.window, .PT_TOUCH)
		win_.src.touch_registered = false
	}
	if win_.src.pen_registered && p.unregister_pointer_proc != nil {
		_ = p.unregister_pointer_proc(win_.src.window, .PT_PEN)
		win_.src.pen_registered = false
	}
	if win_.src.touches != nil {delete(win_.src.touches); win_.src.touches = nil}
	if win_.src.pens != nil {delete(win_.src.pens); win_.src.pens = nil}
	if win_.src.fullscreen_exclusive {
		win_restore_exclusive_mode(win_)
		win_.src.fullscreen_exclusive = false
	}
	if win_.src.window != nil {
		delete_key(&p.windows, win_.src.window)
		if win_.src.hdc != nil {_ = win.ReleaseDC(win_.src.window, win_.src.hdc); win_.src.hdc = nil}
		_ = win.DestroyWindow(win_.src.window)
	}
	if win_.src.icon_small != nil {_ = win.DestroyIcon(win_.src.icon_small); win_.src.icon_small = nil}
	if win_.src.icon_big != nil {_ = win.DestroyIcon(win_.src.icon_big); win_.src.icon_big = nil}
	if win_.src.gl_context != nil {
		if win_.src.gl_context.ctx != nil {
			if win.wglGetCurrentContext() == win_.src.gl_context.ctx {
				_ = win.wglMakeCurrent(nil, nil)
			}
			_ = win.wglDeleteContext(win_.src.gl_context.ctx)
		}
		free(win_.src.gl_context)
		win_.src.gl_context = nil
	}
}

platform_window_show :: proc(win_: ^Window) {
	_ = win.ShowWindow(win_.src.window, win.SW_SHOW)
	_ = win.UpdateWindow(win_.src.window)
}

platform_window_hide :: proc(win_: ^Window) {
	_ = win.ShowWindow(win_.src.window, win.SW_HIDE)
}

platform_window_move :: proc(win_: ^Window, x, y: i32) {
	_ = win.SetWindowPos(
		win_.src.window,
		nil,
		x,
		y,
		0,
		0,
		win.SWP_NOSIZE | win.SWP_NOZORDER | win.SWP_NOACTIVATE | win.SWP_NOOWNERZORDER,
	)
	win_.src.x, win_.src.y = x, y
}

platform_window_resize :: proc(win_: ^Window, w, h: i32) {
	if .NoResize in win_.internal.flags {
		win_.src.min_w, win_.src.max_w = w, w
		win_.src.min_h, win_.src.max_h = h, h
	}

	rect := win.RECT {
		left   = 0,
		top    = 0,
		right  = w,
		bottom = h,
	}
	style := win.DWORD(win.GetWindowLongW(win_.src.window, win.GWL_STYLE))
	ex_style := win.DWORD(win.GetWindowLongW(win_.src.window, win.GWL_EXSTYLE))
	win.AdjustWindowRectEx(&rect, style, win.FALSE, ex_style)

	_ = win.SetWindowPos(
		win_.src.window,
		win.HWND_TOP,
		0,
		0,
		rect.right - rect.left,
		rect.bottom - rect.top,
		win.SWP_NOACTIVATE | win.SWP_NOOWNERZORDER | win.SWP_NOMOVE | win.SWP_NOZORDER,
	)
	win_.src.w, win_.src.h = w, h
}

platform_window_set_aspect_ratio :: proc(win_: ^Window, w, h: i32) {
	win_.src.aspect_w, win_.src.aspect_h = w, h
}

platform_window_set_min_size :: proc(win_: ^Window, w, h: i32) {
	win_.src.min_w, win_.src.min_h = w, h
}

platform_window_set_max_size :: proc(win_: ^Window, w, h: i32) {
	win_.src.max_w, win_.src.max_h = w, h
}

platform_window_maximize :: proc(win_: ^Window) {
	_ = win.ShowWindow(win_.src.window, win.SW_MAXIMIZE)
}

platform_window_minimize :: proc(win_: ^Window) {
	win_.internal.old_x, win_.internal.old_y = win_.x, win_.y
	win_.internal.old_w, win_.internal.old_h = win_.w, win_.h
	_ = win.ShowWindow(win_.src.window, win.SW_MINIMIZE)
}

platform_window_restore :: proc(win_: ^Window) {
	_ = win.ShowWindow(win_.src.window, win.SW_RESTORE)
}

platform_window_focus :: proc(win_: ^Window) {
	_ = win.BringWindowToTop(win_.src.window)
	if win.SetForegroundWindow(win_.src.window) == false {
		fg := win.GetForegroundWindow()
		fg_thread := win.GetWindowThreadProcessId(fg, nil)
		my_thread := win.GetCurrentThreadId()
		if fg_thread != 0 && fg_thread != my_thread &&
		   AttachThreadInput(my_thread, fg_thread, win.TRUE) != false {
			_ = win.SetForegroundWindow(win_.src.window)
			_ = AttachThreadInput(my_thread, fg_thread, win.FALSE)
		}
	}
	_ = win.SetFocus(win_.src.window)
}

platform_window_raise :: proc(win_: ^Window) {
	_ = win.BringWindowToTop(win_.src.window)
	insert_after := platform_window_is_floating(win_) ? win.HWND_TOPMOST : win.HWND_TOP
	_ = win.SetWindowPos(
		win_.src.window,
		insert_after,
		0,
		0,
		0,
		0,
		win.SWP_NOMOVE | win.SWP_NOSIZE | win.SWP_NOOWNERZORDER | win.SWP_FRAMECHANGED,
	)
}

@(private = "file")
find_saved_mode :: proc(name: [^]u16) -> int {
	p := &info.platform
	for entry, i in p.saved_modes {
		match := true
		for j in 0 ..< len(entry.name) {
			if entry.name[j] != name[j] {match = false; break}
			if name[j] == 0 {break}
		}
		if match {return i}
	}
	return -1
}

@(private = "file")
save_display_mode :: proc(name: win.LPCWSTR, dm: ^win.DEVMODEW) {
	p := &info.platform
	if name == nil || dm == nil {return}
	src := ([^]u16)(name)
	if idx := find_saved_mode(src); idx >= 0 {
		p.saved_modes[idx].mode = dm^
		return
	}
	entry := Saved_Display_Mode{mode = dm^}
	for i in 0 ..< len(entry.name) - 1 {
		entry.name[i] = src[i]
		if src[i] == 0 {break}
	}
	append(&p.saved_modes, entry)
}

@(private = "file")
apply_display_mode :: proc(name: win.LPCWSTR, dm: ^win.DEVMODEW) -> bool {
	if name == nil || dm == nil {return false}
	if ChangeDisplaySettingsExW(name, dm, nil, CDS_TEST, nil) != DISP_CHANGE_SUCCESSFUL {return false}
	return ChangeDisplaySettingsExW(name, dm, nil, 0, nil) == DISP_CHANGE_SUCCESSFUL
}

@(private = "file")
win_restore_exclusive_mode :: proc(win_: ^Window) {
	if !win_.src.saved_devmode_valid {return}
	win_.src.saved_devmode_valid = false
	name := win.LPCWSTR(rawptr(raw_data(win_.src.saved_device[:])))
	saved := win_.src.saved_devmode
	if win_.src.saved_device[0] != 0 {
		_ = apply_display_mode(name, &saved)
		platform_poll_monitors()
		still_used := false
		for w := info.root; w != nil; w = w.next {
			if w != win_ && w.src.fullscreen_exclusive &&
			   w.src.saved_device == win_.src.saved_device {
				still_used = true
				break
			}
		}
		if !still_used {
			if idx := find_saved_mode(raw_data(win_.src.saved_device[:])); idx >= 0 {
				ordered_remove(&info.platform.saved_modes, idx)
			}
		}
	}
}

@(private = "file")
win_enter_exclusive_mode :: proc(win_: ^Window, mon: ^Monitor) -> bool {
	name := monitor_device_name(mon)
	if name == nil || mon == nil {
		debug_report(.Warning, .Platform, "exclusive fullscreen: no monitor device")
		return false
	}
	dm: win.DEVMODEW
	dm.dmSize = u16(size_of(win.DEVMODEW))
	if win.EnumDisplaySettingsW(name, win.ENUM_CURRENT_SETTINGS, &dm) == false {
		debug_report(.Warning, .Platform, "exclusive fullscreen: cannot read current mode")
		return false
	}
	win_.src.saved_devmode = dm
	for i in 0 ..< len(win_.src.saved_device) - 1 {
		win_.src.saved_device[i] = ([^]u16)(name)[i]
		if win_.src.saved_device[i] == 0 {break}
	}
	save_display_mode(name, &dm)

	target := dm
	target.dmFields |= DM_PELSWIDTH | DM_PELSHEIGHT | DM_BITSPERPEL
	if mon.mode.w > 0 {target.dmPelsWidth = win.DWORD(mon.mode.w)}
	if mon.mode.h > 0 {target.dmPelsHeight = win.DWORD(mon.mode.h)}
	target.dmBitsPerPel = 32
	if mon.mode.refresh_rate > 0 {
		target.dmFields |= DM_DISPLAYFREQUENCY
		target.dmDisplayFrequency = win.DWORD(mon.mode.refresh_rate)
	}
	if !apply_display_mode(name, &target) {
		debug_report(.Warning, .Platform, "exclusive fullscreen: display mode change failed")
		return false
	}
	win_.src.saved_devmode_valid = true
	platform_poll_monitors()
	return true
}

platform_window_set_fullscreen :: proc(win_: ^Window, fullscreen: bool) {
	if fullscreen {
		exclusive := .Fullscreen_Exclusive in win_.internal.flags
		if win_.src.fullscreen {
			if exclusive == win_.src.fullscreen_exclusive {return}
			if exclusive {
				mon := platform_window_get_monitor(win_)
				if win_enter_exclusive_mode(win_, mon) {
					win_.src.fullscreen_exclusive = true
					mon2 := platform_window_get_monitor(win_)
					if mon2 != nil {
						fl := win.UINT(win.SWP_FRAMECHANGED)
						if win.IsWindowVisible(win_.src.window) != false {fl |= win.SWP_SHOWWINDOW}
						_ = win.SetWindowPos(
							win_.src.window, win.HWND_TOP, mon2.x, mon2.y, mon2.mode.w, mon2.mode.h,
							fl,
						)
					}
				}
			} else {
				win_restore_exclusive_mode(win_)
				win_.src.fullscreen_exclusive = false
				mon := platform_window_get_monitor(win_)
				if mon != nil {
					fl := win.UINT(win.SWP_FRAMECHANGED)
					if win.IsWindowVisible(win_.src.window) != false {fl |= win.SWP_SHOWWINDOW}
					_ = win.SetWindowPos(
						win_.src.window, win.HWND_TOP, mon.x, mon.y, mon.mode.w, mon.mode.h, fl,
					)
				}
			}
			return
		}
		was_visible := win.IsWindowVisible(win_.src.window) != false
		win_.src.fullscreen = true
		win_.src.old_style = win.GetWindowLongW(win_.src.window, win.GWL_STYLE)
		_ = win.GetWindowRect(win_.src.window, &win_.src.old_rect)

		mon := platform_window_get_monitor(win_)
		win_.src.fullscreen_exclusive = false
		if exclusive && mon != nil {
			if win_enter_exclusive_mode(win_, mon) {
				win_.src.fullscreen_exclusive = true
			}
			mon = platform_window_get_monitor(win_)
		}

		style := win.DWORD(win.WS_POPUP)
		if was_visible {style |= win.WS_VISIBLE}
		_ = win.SetWindowLongW(win_.src.window, win.GWL_STYLE, style_long(u32(style)))

		x, y, w, h: i32
		if mon != nil {
			x, y, w, h = mon.x, mon.y, mon.mode.w, mon.mode.h
		} else {
			x, y = 0, 0
			w = i32(win.GetSystemMetrics(win.SM_CXSCREEN))
			h = i32(win.GetSystemMetrics(win.SM_CYSCREEN))
		}
		flags := win.UINT(win.SWP_FRAMECHANGED)
		if was_visible {flags |= win.SWP_SHOWWINDOW}
		_ = win.SetWindowPos(win_.src.window, win.HWND_TOP, x, y, w, h, flags)
	} else {
		if !win_.src.fullscreen {return}
		win_.src.fullscreen = false
		if win_.src.fullscreen_exclusive {
			win_restore_exclusive_mode(win_)
			win_.src.fullscreen_exclusive = false
		}
		was_visible := (u32(win_.src.old_style) & win.WS_VISIBLE) != 0
		_ = win.SetWindowLongW(win_.src.window, win.GWL_STYLE, win_.src.old_style)
		flags := win.UINT(win.SWP_FRAMECHANGED)
		if was_visible {flags |= win.SWP_SHOWWINDOW}
		_ = win.SetWindowPos(
			win_.src.window,
			win.HWND_TOP,
			win_.src.old_rect.left,
			win_.src.old_rect.top,
			win_.src.old_rect.right - win_.src.old_rect.left,
			win_.src.old_rect.bottom - win_.src.old_rect.top,
			flags,
		)
	}
}

platform_window_set_floating :: proc(win_: ^Window, floating: bool) {
	_ = win.SetWindowPos(
		win_.src.window,
		floating ? win.HWND_TOPMOST : win.HWND_NOTOPMOST,
		0,
		0,
		0,
		0,
		win.SWP_NOMOVE | win.SWP_NOSIZE | win.SWP_NOACTIVATE,
	)
}

@(private = "file")
win_apply_layered :: proc(win_: ^Window) {
	layered := win_.src.opacity < 255 || win_.src.passthrough || .Translucent in win_.internal.flags
	ex := win.GetWindowLongW(win_.src.window, win.GWL_EXSTYLE)
	if layered {
		ex |= win.LONG(win.WS_EX_LAYERED)
	} else {
		ex &~= win.LONG(win.WS_EX_LAYERED)
	}
	_ = win.SetWindowLongW(win_.src.window, win.GWL_EXSTYLE, ex)
	if layered {
		_ = win.SetLayeredWindowAttributes(win_.src.window, 0, win.BYTE(win_.src.opacity), win.LWA_ALPHA)
	}
}

platform_window_set_opacity :: proc(win_: ^Window, opacity: u8) {
	win_.src.opacity = opacity
	win_.src.opacity_set = true
	win_apply_layered(win_)
}

platform_window_set_border :: proc(win_: ^Window, border: bool) {
	cw, ch := win_.w, win_.h
	origin := win.POINT{0, 0}
	_ = win.ClientToScreen(win_.src.window, &origin)

	style := win.GetWindowLongW(win_.src.window, win.GWL_STYLE)
	if border {
		style |= win.LONG(win.WS_OVERLAPPEDWINDOW)
		if .NoResize in win_.internal.flags {
			style &~= win.LONG(win.WS_MAXIMIZEBOX | win.WS_THICKFRAME)
		}
	} else {
		style &~= win.LONG(win.WS_OVERLAPPEDWINDOW)
		style |= style_long(win.WS_POPUP)
	}
	_ = win.SetWindowLongW(win_.src.window, win.GWL_STYLE, style)

	rect := win.RECT{left = 0, top = 0, right = cw, bottom = ch}
	ex_style := win.DWORD(win.GetWindowLongW(win_.src.window, win.GWL_EXSTYLE))
	win.AdjustWindowRectEx(&rect, win.DWORD(style), win.FALSE, ex_style)
	_ = win.SetWindowPos(
		win_.src.window,
		nil,
		origin.x + rect.left,
		origin.y + rect.top,
		rect.right - rect.left,
		rect.bottom - rect.top,
		win.SWP_FRAMECHANGED | win.SWP_NOACTIVATE | win.SWP_NOZORDER | win.SWP_NOOWNERZORDER,
	)
}

platform_window_set_title :: proc(win_: ^Window, name: string) {
	_ = win.SetWindowTextW(win_.src.window, wide(name))
}

platform_window_set_dnd :: proc(win_: ^Window, allow: bool) {
	win.DragAcceptFiles(win_.src.window, allow ? win.TRUE : win.FALSE)
}

platform_window_set_mouse_passthrough :: proc(win_: ^Window, passthrough: bool) {
	win_.src.passthrough = passthrough
	ex := win.GetWindowLongW(win_.src.window, win.GWL_EXSTYLE)
	if passthrough {
		ex |= win.LONG(win.WS_EX_TRANSPARENT)
	} else {
		ex &~= win.LONG(win.WS_EX_TRANSPARENT)
	}
	_ = win.SetWindowLongW(win_.src.window, win.GWL_EXSTYLE, ex)
	win_apply_layered(win_)
}

@(private = "file")
load_handle_image :: proc(data: []u8, w, h: i32, format: Format, icon: bool) -> win.HANDLE {
	if data == nil || w <= 0 || h <= 0 {return nil}
	if i64(w) * i64(h) > 1 << 28 {return nil}

	dc := win.GetDC(nil)
	defer _ = win.ReleaseDC(nil, dc)

	bi := win.BITMAPV5HEADER {
		bV5Size        = u32(size_of(win.BITMAPV5HEADER)),
		bV5Width       = w,
		bV5Height      = -h,
		bV5Planes      = 1,
		bV5BitCount    = 32,
		bV5Compression = win.BI_RGB,
		bV5RedMask     = 0x00FF0000,
		bV5GreenMask   = 0x0000FF00,
		bV5BlueMask    = 0x000000FF,
		bV5AlphaMask   = 0xFF000000,
	}

	target: win.LPVOID
	color := win.CreateDIBSection(dc, (^win.BITMAPINFO)(&bi), win.DIB_RGB_COLORS, &target, nil, 0)
	if color == nil || target == nil {
		if color != nil {_ = win.DeleteObject(win.HGDIOBJ(color))}
		return nil
	}
	copy_image_data((([^]u8)(target))[:int(i64(w) * i64(h) * 4)], w, h, .BGRA8, data, format, nil)

	mask := win.CreateBitmap(w, h, 1, 1, nil)

	ii := win.ICONINFO {
		fIcon    = icon ? win.TRUE : win.FALSE,
		xHotspot = win.DWORD(u32(w) / 2),
		yHotspot = win.DWORD(u32(h) / 2),
		hbmMask  = mask,
		hbmColor = color,
	}
	handle := win.CreateIconIndirect(&ii)

	_ = win.DeleteObject(win.HGDIOBJ(color))
	_ = win.DeleteObject(win.HGDIOBJ(mask))
	return win.HANDLE(handle)
}

platform_window_set_icon_ex :: proc(
	win_: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	type: Icon_Flags,
) -> bool {
	if data == nil {
		default_icon := win.LoadIconA(nil, win.IDI_APPLICATION)
		if .Window in type {
			_ = win.SendMessageW(
				win_.src.window,
				win.WM_SETICON,
				win.WPARAM(ICON_SMALL),
				win.LPARAM(uintptr(default_icon)),
			)
		}
		if .Taskbar in type {
			_ = win.SendMessageW(
				win_.src.window,
				win.WM_SETICON,
				win.WPARAM(ICON_BIG),
				win.LPARAM(uintptr(default_icon)),
			)
		}
		return true
	}
	if w <= 0 || h <= 0 {return false}

	new_small: win.HICON
	new_big: win.HICON
	if .Window in type {
		handle_small := load_handle_image(data, w, h, format, true)
		if handle_small == nil {return false}
		new_small = win.HICON(handle_small)
	}
	if .Taskbar in type {
		handle_big := load_handle_image(data, w, h, format, true)
		if handle_big == nil {
			if new_small != nil {_ = win.DestroyIcon(new_small)}
			return false
		}
		new_big = win.HICON(handle_big)
	}
	if .Window in type {
		if win_.src.icon_small != nil {_ = win.DestroyIcon(win_.src.icon_small)}
		win_.src.icon_small = new_small
		_ = win.SendMessageW(
			win_.src.window,
			win.WM_SETICON,
			win.WPARAM(ICON_SMALL),
			win.LPARAM(uintptr(win_.src.icon_small)),
		)
	}
	if .Taskbar in type {
		if win_.src.icon_big != nil {_ = win.DestroyIcon(win_.src.icon_big)}
		win_.src.icon_big = new_big
		_ = win.SendMessageW(
			win_.src.window,
			win.WM_SETICON,
			win.WPARAM(ICON_BIG),
			win.LPARAM(uintptr(win_.src.icon_big)),
		)
	}
	return true
}

platform_window_set_cursor :: proc(win_: ^Window, mouse: ^Cursor) -> bool {
	if mouse == nil {return false}
	cursor := win.HCURSOR(rawptr(mouse^))
	win_.src.cursor = cursor
	if win_.src.cursor_visible {
		_ = win.SetCursor(cursor)
	}
	return true
}

platform_create_cursor_standard :: proc(icon: Cursor_Shape) -> ^Cursor {
	i := icon
	if i == .Count {i = .Normal}
	m := new(Cursor)
	m^ = Cursor(uintptr(cursor_handle(i)))
	return m
}

platform_create_cursor :: proc(data: []u8, w, h: i32, format: Format) -> ^Cursor {
	if data == nil || w <= 0 || h <= 0 {return nil}
	cursor := win.HCURSOR(load_handle_image(data, w, h, format, false))
	if cursor == nil {return nil}
	append(&info.platform.custom_mice, cursor)
	m := new(Cursor)
	m^ = Cursor(uintptr(cursor))
	return m
}

platform_free_cursor :: proc(mouse: ^Cursor) {
	if mouse == nil {return}
	cursor := win.HCURSOR(rawptr(mouse^))
	for c, i in info.platform.custom_mice {
		if c == cursor {
			_ = win.DestroyCursor(cursor)
			ordered_remove(&info.platform.custom_mice, i)
			break
		}
	}
}

platform_window_move_cursor :: proc(win_: ^Window, x, y: i32) {
	win_.internal.last_mouse_x = x
	win_.internal.last_mouse_y = y
	pt := win.POINT{x, y}
	_ = win.ClientToScreen(win_.src.window, &pt)
	_ = win.SetCursorPos(pt.x, pt.y)
}

platform_window_set_cursor_visible :: proc(win_: ^Window, show: bool) {
	win_.src.cursor_visible = show
	cursor := show ? win_.src.cursor : info.platform.hidden_cursor
	_ = win.SetCursor(cursor)
}

platform_window_flash :: proc(win_: ^Window, request: Flash_Request) {
	if platform_window_is_focused(win_) && request != .Cancel {return}

	desc := FLASHWINFO {
		cbSize = u32(size_of(FLASHWINFO)),
		hwnd   = win_.src.window,
	}
	switch request {
	case .Cancel:
		desc.dwFlags = FLASHW_STOP
	case .Briefly:
		desc.dwFlags = FLASHW_TRAY
		desc.uCount = 1
	case .UntilFocused:
		desc.dwFlags = FLASHW_TRAY | FLASHW_TIMERNOFG
	}
	_ = FlashWindowEx(&desc)
}

platform_window_fetch_size :: proc(win_: ^Window) {
	rect: win.RECT
	if win.GetClientRect(win_.src.window, &rect) != false {
		win_.w, win_.h = i32(rect.right - rect.left), i32(rect.bottom - rect.top)
		win_.src.w, win_.src.h = win_.w, win_.h
	}
}

platform_window_mouse :: proc(win_: ^Window, x, y: ^i32) -> bool {
	p: win.POINT
	if win.GetCursorPos(&p) == false {return false}
	_ = win.ScreenToClient(win_.src.window, &p)
	if x != nil {x^ = p.x}
	if y != nil {y^ = p.y}
	return true
}

platform_get_global_mouse :: proc(x, y: ^i32) -> bool {
	p: win.POINT
	if win.GetCursorPos(&p) == false {return false}
	if x != nil {x^ = p.x}
	if y != nil {y^ = p.y}
	return true
}

platform_window_capture_mouse :: proc(win_: ^Window, state: bool) {
	if !state {
		_ = win.ClipCursor(nil)
		return
	}
	rect: win.RECT
	_ = win.GetClientRect(win_.src.window, &rect)
	top_left := win.POINT{rect.left, rect.top}
	bottom_right := win.POINT{rect.right, rect.bottom}
	_ = win.ClientToScreen(win_.src.window, &top_left)
	_ = win.ClientToScreen(win_.src.window, &bottom_right)
	clip := win.RECT{top_left.x, top_left.y, bottom_right.x, bottom_right.y}
	_ = win.ClipCursor(&clip)
}

platform_set_raw_mouse_mode :: proc(win_: ^Window, state: bool) {
	device := win.RAWINPUTDEVICE {
		usUsagePage = 0x01,
		usUsage     = 0x02,
		dwFlags     = state ? 0 : win.RIDEV_REMOVE,
		hwndTarget  = win_ != nil ? win_.src.window : nil,
	}
	_ = win.RegisterRawInputDevices(&device, 1, u32(size_of(win.RAWINPUTDEVICE)))
}

platform_window_is_hidden :: proc(win_: ^Window) -> bool {
	return win.IsWindowVisible(win_.src.window) == false && !platform_window_is_minimized(win_)
}

platform_window_is_minimized :: proc(win_: ^Window) -> bool {
	placement: win.WINDOWPLACEMENT
	placement.length = u32(size_of(win.WINDOWPLACEMENT))
	if win.GetWindowPlacement(win_.src.window, &placement) == false {return false}
	return placement.showCmd == u32(win.SW_SHOWMINIMIZED)
}
platform_window_is_maximized :: proc(win_: ^Window) -> bool {
	placement: win.WINDOWPLACEMENT
	placement.length = u32(size_of(win.WINDOWPLACEMENT))
	if win.GetWindowPlacement(win_.src.window, &placement) == false {return false}
	return placement.showCmd == u32(win.SW_SHOWMAXIMIZED) || win.IsZoomed(win_.src.window) != false
}

platform_window_is_floating :: proc(win_: ^Window) -> bool {
	ex := win.GetWindowLongPtrW(win_.src.window, win.GWL_EXSTYLE)
	return (win.DWORD(ex) & win.WS_EX_TOPMOST) != 0
}

platform_window_is_focused :: proc(win_: ^Window) -> bool {
	return win.GetForegroundWindow() == win_.src.window
}

platform_window_get_monitor :: proc(win_: ^Window) -> ^Monitor {
	hmon := win.MonitorFromWindow(win_.src.window, .MONITOR_DEFAULTTOPRIMARY)
	if hmon != nil {
		for node := info.monitors.list.head; node != nil; node = node.next {
			if !node.disconnected && node.platform_id == u64(uintptr(hmon)) {
				return &node.mon
			}
		}
	}
	return primary_monitor()
}

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

@(private = "file")
close_all_windows :: proc() {
	for node := info.root; node != nil; node = node.next {
		window_close_callback(node)
	}
}

platform_poll_events :: proc() {
	poll_context = context
	poll_context_valid = true
	reset_prev_state()
	msg: win.MSG
	for win.PeekMessageW(&msg, nil, 0, 0, win.PM_REMOVE) != false {
		if msg.message == win.WM_QUIT {
			close_all_windows()
		}
		_ = win.TranslateMessage(&msg)
		_ = win.DispatchMessageW(&msg)
	}
	windows_poll_low_memory()
	poll_gamepad_events()
}

platform_wait_for_event :: proc(wait_ms: i32) {
	if wait_ms == 0 {return}
	timeout := wait_ms < 0 ? win.INFINITE : win.DWORD(wait_ms)
	_ = win.MsgWaitForMultipleObjects(0, nil, win.FALSE, timeout, win.QS_ALLINPUT)
	if info.platform.stop_flag {info.platform.stop_flag = false}
	poll_gamepad_events()
}

platform_stop_check_events :: proc() {
	info.platform.stop_flag = true
	_ = win.PostMessageW(info.platform.helper_window, win.WM_NULL, 0, 0)
}

window_check_mode :: proc(win_: ^Window) {
	if platform_window_is_minimized(win_) && .Window_Minimized in win_.internal.enabled_events {
		window_minimized_callback(win_)
	} else if platform_window_is_maximized(win_) &&
	   .Window_Maximized in win_.internal.enabled_events {
		window_maximized_callback(win_, win_.x, win_.y, win_.w, win_.h)
	} else if ((.Minimize in win_.internal.flags && !platform_window_is_maximized(win_)) ||
		   (.Maximize in win_.internal.flags && !platform_window_is_maximized(win_))) &&
	   .Window_Restored in win_.internal.enabled_events {
		window_restored_callback(win_, win_.x, win_.y, win_.w, win_.h)
	}
}

@(private = "file")
key_from_vk :: proc(vk: win.WPARAM, lparam: win.LPARAM) -> Key {
	extended := (u32(lparam >> 24) & 1) != 0
	switch vk {
	case win.VK_CONTROL:
		return extended ? .ControlR : .ControlL
	case win.VK_SHIFT:
		return (win.MapVirtualKeyW(win.UINT(vk), win.MAPVK_VK_TO_VSC) == 0x36) ? .ShiftR : .ShiftL
	case win.VK_MENU:
		return extended ? .AltR : .AltL
	case win.VK_RETURN:
		return extended ? .PadReturn : .Return
	}
	if !extended {
		switch vk {
		case win.VK_INSERT:
			return .Pad0
		case win.VK_HOME:
			return .Pad7
		case win.VK_PRIOR:
			return .Pad9
		case win.VK_DELETE:
			return .PadPeriod
		case win.VK_END:
			return .Pad1
		case win.VK_NEXT:
			return .Pad3
		case win.VK_LEFT:
			return .Pad4
		case win.VK_UP:
			return .Pad8
		case win.VK_RIGHT:
			return .Pad6
		case win.VK_DOWN:
			return .Pad2
		}
	}
	return key_from_api(u32(vk))
}

@(private = "file")
handle_key :: proc(
	win_: ^Window,
	msg: win.UINT,
	wparam: win.WPARAM,
	lparam: win.LPARAM,
) -> win.LRESULT {
	down := msg == win.WM_KEYDOWN || msg == win.WM_SYSKEYDOWN
	update_mods(win_)
	key := key_from_vk(wparam, lparam)
	if key != .None {
		repeat := down && ((u32(lparam >> 30) & 1) != 0 || is_key_down(key))
		key_callback(win_, key, win_.internal.mod, repeat, down)
	}
	if msg == win.WM_SYSKEYDOWN || msg == win.WM_SYSKEYUP {
		return win.DefWindowProcW(win_.src.window, msg, wparam, lparam)
	}
	return 0
}

@(private = "file")
win_release_mouse_buttons :: proc(win_: ^Window) {
	for b in Mouse_Button {
		if b == .Count {break}
		if is_mouse_down(b) {mouse_button_callback(win_, b, false)}
	}
}

@(private = "file")
win_touch_find :: proc(win_: ^Window, id: u32) -> int {
	for t, i in win_.src.touches {
		if t.id == id {return i}
	}
	return -1
}

@(private = "file")
win_touch_cancel_all :: proc(win_: ^Window) {
	if win_ == nil || len(win_.src.touches) == 0 {return}
	tracks := win_.src.touches
	win_.src.touches = nil
	for t in tracks {
		touch_callback(win_, t.id, t.x, t.y, 0, .Cancel)
	}
	delete(tracks)
	win_touch_end_maybe_clear_suppress(win_)
}

@(private = "file")
win_touch_end_maybe_clear_suppress :: proc(win_: ^Window) {
	if len(win_.src.touches) > 0 || win_pen_any_down(win_) {return}
	win_.src.suppress_mouse_up = win_.src.suppress_seen_down
	win_.src.suppress_seen_down = false
}

@(private = "file")
win_touch_cancel_one :: proc(win_: ^Window, id: u32, x, y: i32, use_stored: bool) {
	idx := win_touch_find(win_, id)
	if idx < 0 {return}
	t := win_.src.touches[idx]
	ordered_remove(&win_.src.touches, idx)
	cx, cy := x, y
	if use_stored {cx, cy = t.x, t.y}
	touch_callback(win_, id, cx, cy, 0, .Cancel)
	win_touch_end_maybe_clear_suppress(win_)
}

@(private = "file")
win_pen_find :: proc(win_: ^Window, id: u32) -> int {
	for t, i in win_.src.pens {
		if t.id == id {return i}
	}
	return -1
}

@(private = "file")
win_pen_any_down :: proc(win_: ^Window) -> bool {
	for t in win_.src.pens {
		if t.down {return true}
	}
	return false
}

@(private = "file")
win_pen_end_maybe_clear_suppress :: proc(win_: ^Window) {
	if win_pen_any_down(win_) || len(win_.src.touches) > 0 {return}
	win_.src.suppress_mouse_up = win_.src.suppress_seen_down
	win_.src.suppress_seen_down = false
}

@(private = "file")
win_window_alive :: proc(win_: ^Window) -> bool {
	if win_ == nil {return false}
	for w := info.root; w != nil; w = w.next {
		if w == win_ {return true}
	}
	return false
}

@(private = "file")
win_pen_cancel_all :: proc(win_: ^Window) {
	if win_ == nil {return}
	tracks := win_.src.pens
	win_.src.pens = nil
	win_pen_end_maybe_clear_suppress(win_)
	for t in tracks {
		if !win_window_alive(win_) {break}
		if t.down {
			pen_callback(win_, t.id, t.x, t.y, 0, t.tilt_x, t.tilt_y, t.rotation, t.tool, false, .Cancel)
		}
		if !win_window_alive(win_) {break}
		pen_callback(win_, t.id, t.x, t.y, 0, t.tilt_x, t.tilt_y, t.rotation, t.tool, false, .Proximity_Out)
	}
	if tracks != nil {delete(tracks)}
}

@(private = "file")
win_pen_cancel_one :: proc(
	win_: ^Window,
	id: u32,
	x, y: i32,
	tilt_x, tilt_y, rotation: f32,
	tool: Pen_Tool,
) {
	idx := win_pen_find(win_, id)
	if idx < 0 {return}
	was_down := win_.src.pens[idx].down
	ordered_remove(&win_.src.pens, idx)
	if was_down {win_pen_end_maybe_clear_suppress(win_)}
	if was_down {
		pen_callback(win_, id, x, y, 0, tilt_x, tilt_y, rotation, tool, false, .Cancel)
		if !win_window_alive(win_) {return}
	}
	pen_callback(win_, id, x, y, 0, tilt_x, tilt_y, rotation, tool, false, .Proximity_Out)
}

@(private = "file")
handle_pen_input :: proc(
	win_: ^Window,
	msg: win.UINT,
	wparam: win.WPARAM,
	lparam: win.LPARAM,
	id: u32,
	src_info: POINTER_INFO,
	have_info: bool,
) -> win.LRESULT {
	p := &info.platform
	pen_info := POINTER_PEN_INFO{}
	have_pen := false
	info_pt := src_info
	if have_info && p.get_pointer_pen_info_proc != nil {
		have_pen = p.get_pointer_pen_info_proc(win.UINT(id), &pen_info) != false
		if have_pen {info_pt = pen_info.pointerInfo}
	}

	idx := win_pen_find(win_, id)
	tracked := idx >= 0
	stored := Pen_Track_Win{}
	if tracked {stored = win_.src.pens[idx]}

	pt := win.POINT{stored.x, stored.y}
	if have_info {
		pt = info_pt.ptPixelLocation
		_ = win.ScreenToClient(win_.src.window, &pt)
	}
	in_contact := have_info && .in_contact in info_pt.pointerFlags
	canceled := have_info && .canceled in info_pt.pointerFlags

	tool: Pen_Tool = .Pen
	pressure: f32
	tilt_x, tilt_y, rotation: f32
	if tracked {
		tool = stored.tool
		tilt_x, tilt_y, rotation = stored.tilt_x, stored.tilt_y, stored.rotation
	}
	if have_pen {
		tool = .Pen
		if (pen_info.penFlags & (PEN_FLAG_INVERTED | PEN_FLAG_ERASER)) != 0 {
			tool = .Eraser
		}
		if (pen_info.penMask & PEN_MASK_PRESSURE) != 0 {
			pressure = clamp(f32(pen_info.pressure) / 1024, 0, 1)
		} else if tracked {
			pressure = stored.pressure
		} else {
			pressure = in_contact ? 1 : 0
		}
		if (pen_info.penMask & PEN_MASK_ROTATION) != 0 {
			rotation = f32(pen_info.rotation)
		}
		if (pen_info.penMask & PEN_MASK_TILT_X) != 0 {tilt_x = f32(pen_info.tiltX)}
		if (pen_info.penMask & PEN_MASK_TILT_Y) != 0 {tilt_y = f32(pen_info.tiltY)}
	} else if tracked {
		pressure = stored.pressure
	} else if have_info {
		pressure = in_contact ? 1 : 0
	}

	switch msg {
	case win.WM_POINTERENTER:
		if canceled && tracked {
			win_pen_cancel_one(win_, id, pt.x, pt.y, tilt_x, tilt_y, rotation, tool)
			break
		}
		if canceled {break}
		if tracked {
			if have_info {
				win_.src.pens[idx].x, win_.src.pens[idx].y = pt.x, pt.y
				win_.src.pens[idx].pressure = pressure
				win_.src.pens[idx].tilt_x, win_.src.pens[idx].tilt_y = tilt_x, tilt_y
				win_.src.pens[idx].rotation = rotation
				win_.src.pens[idx].tool = tool
			}
			break
		}
		if !have_info {break}
		append(&win_.src.pens, Pen_Track_Win{id = id, x = pt.x, y = pt.y, pressure = pressure, tilt_x = tilt_x, tilt_y = tilt_y, rotation = rotation, tool = tool, down = false})
		pen_callback(win_, id, pt.x, pt.y, 0, tilt_x, tilt_y, rotation, tool, false, .Proximity_In)
	case win.WM_POINTERDOWN:
		if canceled {
			win_pen_cancel_one(win_, id, pt.x, pt.y, tilt_x, tilt_y, rotation, tool)
			break
		}
		was_down := tracked && stored.down
		if tracked {
			win_.src.pens[idx].x, win_.src.pens[idx].y = pt.x, pt.y
			win_.src.pens[idx].pressure = pressure
			win_.src.pens[idx].tilt_x, win_.src.pens[idx].tilt_y = tilt_x, tilt_y
			win_.src.pens[idx].rotation = rotation
			win_.src.pens[idx].tool = tool
			win_.src.pens[idx].down = true
		} else {
			if !have_info {break}
			append(&win_.src.pens, Pen_Track_Win{id = id, x = pt.x, y = pt.y, pressure = pressure, tilt_x = tilt_x, tilt_y = tilt_y, rotation = rotation, tool = tool, down = false})
			pen_callback(win_, id, pt.x, pt.y, 0, tilt_x, tilt_y, rotation, tool, false, .Proximity_In)
			if !win_window_alive(win_) {break}
			nidx := win_pen_find(win_, id)
			if nidx < 0 {break}
			win_.src.pens[nidx].down = true
		}
		if !was_down && !p.mouse_in_pointer_suppressed {
			win_.src.suppress_mouse_up = true
		}
		pen_callback(win_, id, pt.x, pt.y, pressure, tilt_x, tilt_y, rotation, tool, true, was_down ? .Move : .Down)
	case win.WM_POINTERUPDATE:
		if canceled {
			win_pen_cancel_one(win_, id, pt.x, pt.y, tilt_x, tilt_y, rotation, tool)
			break
		}
		down_now := in_contact
		if !have_info {down_now = stored.down}
		was_down := tracked && stored.down
		if tracked {
			win_.src.pens[idx].x, win_.src.pens[idx].y = pt.x, pt.y
			win_.src.pens[idx].pressure = pressure
			win_.src.pens[idx].tilt_x, win_.src.pens[idx].tilt_y = tilt_x, tilt_y
			win_.src.pens[idx].rotation = rotation
			win_.src.pens[idx].tool = tool
			win_.src.pens[idx].down = down_now
		} else {
			if !have_info {break}
			append(&win_.src.pens, Pen_Track_Win{id = id, x = pt.x, y = pt.y, pressure = pressure, tilt_x = tilt_x, tilt_y = tilt_y, rotation = rotation, tool = tool, down = false})
			pen_callback(win_, id, pt.x, pt.y, 0, tilt_x, tilt_y, rotation, tool, false, .Proximity_In)
			if !win_window_alive(win_) {break}
			nidx := win_pen_find(win_, id)
			if nidx < 0 {break}
			win_.src.pens[nidx].down = down_now
		}
		if down_now && !was_down && !p.mouse_in_pointer_suppressed {
			win_.src.suppress_mouse_up = true
		}
		if was_down && !down_now {win_pen_end_maybe_clear_suppress(win_)}
		action: Pen_Action = .Move
		if down_now && !was_down {action = .Down}
		pen_callback(win_, id, pt.x, pt.y, pressure, tilt_x, tilt_y, rotation, tool, down_now, action)
	case win.WM_POINTERUP:
		if !tracked {break}
		if canceled {
			win_pen_cancel_one(win_, id, pt.x, pt.y, tilt_x, tilt_y, rotation, tool)
			break
		}
		was_down := stored.down
		win_.src.pens[idx].down = false
		win_.src.pens[idx].pressure = 0
		if have_info {
			win_.src.pens[idx].x, win_.src.pens[idx].y = pt.x, pt.y
			win_.src.pens[idx].pressure = 0
			win_.src.pens[idx].tilt_x, win_.src.pens[idx].tilt_y = tilt_x, tilt_y
			win_.src.pens[idx].rotation = rotation
			win_.src.pens[idx].tool = tool
		}
		if was_down {win_pen_end_maybe_clear_suppress(win_)}
		pen_callback(win_, id, pt.x, pt.y, 0, tilt_x, tilt_y, rotation, tool, false, .Up)
	case win.WM_POINTERLEAVE:
		// Down+leave is rare (implicit capture); cancel the contact, then Out.
		if !tracked {break}
		was_down := stored.down
		ordered_remove(&win_.src.pens, idx)
		if was_down {win_pen_end_maybe_clear_suppress(win_)}
		if was_down {
			pen_callback(win_, id, pt.x, pt.y, 0, tilt_x, tilt_y, rotation, tool, false, .Cancel)
			if !win_window_alive(win_) {break}
		}
		pen_callback(win_, id, pt.x, pt.y, 0, tilt_x, tilt_y, rotation, tool, false, .Proximity_Out)
	case win.WM_POINTERCAPTURECHANGED:
		if !tracked {break}
		was_down := stored.down
		ordered_remove(&win_.src.pens, idx)
		if was_down {win_pen_end_maybe_clear_suppress(win_)}
		if was_down {
			pen_callback(win_, id, pt.x, pt.y, 0, tilt_x, tilt_y, rotation, tool, false, .Cancel)
			if !win_window_alive(win_) {break}
		}
		pen_callback(win_, id, pt.x, pt.y, 0, tilt_x, tilt_y, rotation, tool, false, .Proximity_Out)
	}
	if !win_window_alive(win_) {return 0}
	return win.DefWindowProcW(win_.src.window, msg, wparam, lparam)
}

@(private = "file")
handle_pointer_input :: proc(
	win_: ^Window,
	msg: win.UINT,
	wparam: win.WPARAM,
	lparam: win.LPARAM,
) -> win.LRESULT {
	p := &info.platform
	id := u32(wparam)

	ti := POINTER_TOUCH_INFO{}
	have_touch := false
	if p.get_pointer_touch_info_proc != nil {
		have_touch = p.get_pointer_touch_info_proc(win.UINT(id), &ti) != false
	}
	info_pt := POINTER_INFO{}
	have_info := false
	if have_touch {
		info_pt = ti.pointerInfo
		have_info = true
	} else if win.GetPointerInfo(win.UINT(id), (^win.POINTER_INFO)(rawptr(&info_pt))) != false {
		have_info = true
	}

	if !have_info && msg == win.WM_POINTERDOWN {
		return win.DefWindowProcW(win_.src.window, msg, wparam, lparam)
	}
	if have_info && info_pt.pointerType == .PT_PEN {
		return handle_pen_input(win_, msg, wparam, lparam, id, info_pt, true)
	}
	if !have_info && win_pen_find(win_, id) >= 0 {
		return handle_pen_input(win_, msg, wparam, lparam, id, info_pt, false)
	}

	pt := win.POINT{0, 0}
	if have_info {
		pt = info_pt.ptPixelLocation
		_ = win.ScreenToClient(win_.src.window, &pt)
		if info_pt.pointerType != .PT_TOUCH {
			return win.DefWindowProcW(win_.src.window, msg, wparam, lparam)
		}
	}
	canceled := have_info && .canceled in info_pt.pointerFlags
	pressure: f32 = 1
	if have_touch && (ti.touchMask & TOUCH_MASK_PRESSURE) != 0 {
		pressure = clamp(f32(ti.pressure) / 1024, 0, 1)
	}

	switch msg {
	case win.WM_POINTERDOWN:
		if canceled {
			win_touch_cancel_one(win_, id, pt.x, pt.y, !have_info)
			break
		}
		if idx := win_touch_find(win_, id); idx >= 0 {
			win_.src.touches[idx].x, win_.src.touches[idx].y = pt.x, pt.y
		} else {
			append(&win_.src.touches, Touch_Track_Win{id = id, x = pt.x, y = pt.y})
		}
		if !p.mouse_in_pointer_suppressed {
			win_.src.suppress_mouse_up = true
		}
		touch_callback(win_, id, pt.x, pt.y, pressure, .Down)
	case win.WM_POINTERUPDATE:
		idx := win_touch_find(win_, id)
		if idx < 0 {break}
		if canceled {
			win_touch_cancel_one(win_, id, pt.x, pt.y, !have_info)
		} else if have_info && .in_contact in info_pt.pointerFlags {
			win_.src.touches[idx].x, win_.src.touches[idx].y = pt.x, pt.y
			touch_callback(win_, id, pt.x, pt.y, pressure, .Move)
		}
	case win.WM_POINTERUP:
		idx := win_touch_find(win_, id)
		if idx < 0 {break}
		stored := win_.src.touches[idx]
		ordered_remove(&win_.src.touches, idx)
		fx, fy := pt.x, pt.y
		if !have_info {fx, fy = stored.x, stored.y}
		win_touch_end_maybe_clear_suppress(win_)
		if canceled {
			touch_callback(win_, id, fx, fy, 0, .Cancel)
		} else {
			touch_callback(win_, id, fx, fy, 0, .Up)
		}
	case win.WM_POINTERCAPTURECHANGED:
		win_touch_cancel_one(win_, id, pt.x, pt.y, !have_info)
	}
	return win.DefWindowProcW(win_.src.window, msg, wparam, lparam)
}

@(private = "file")
handle_mouse_button :: proc(win_: ^Window, button: Mouse_Button, down: bool) -> win.LRESULT {
	if len(win_.src.touches) > 0 ||
	   (!info.platform.mouse_in_pointer_suppressed && win_pen_any_down(win_)) {
		if down && !info.platform.mouse_in_pointer_suppressed {
			win_.src.suppress_seen_down = true
			win_.src.suppress_mouse_up = true
		}
		return 0
	}
	if down {
		win_.src.suppress_mouse_up = false
		win_.src.suppress_seen_down = false
	} else if win_.src.suppress_mouse_up {
		win_.src.suppress_mouse_up = false
		win_.src.suppress_seen_down = false
		return 0
	}
	if down {
		_ = win.SetCapture(win_.src.window)
		mouse_button_callback(win_, button, true)
	} else {
		mouse_button_callback(win_, button, false)
		all_up := true
		for b in Mouse_Button {
			if b == .Count {break}
			if is_mouse_down(b) {all_up = false; break}
		}
		if all_up {_ = win.ReleaseCapture()}
	}
	return 0
}

@(private = "file")
handle_drop_files :: proc(win_: ^Window, wparam: win.WPARAM) {
	drop := win.HDROP(rawptr(uintptr(wparam)))
	pt: win.POINT
	_ = win.DragQueryPoint(drop, &pt)
	data_drag_callback(win_, .File, .Move, pt.x, pt.y)

	if .Data_Drop in win_.internal.enabled_events {
		count := win.DragQueryFileW(drop, 0xffff_ffff, nil, 0)
		for i in 0 ..< u32(count) {
			length := win.DragQueryFileW(drop, i, nil, 0) + 1
			if length <= 1 {continue}
			buf := make([]u16, length, context.temp_allocator)
			_ = win.DragQueryFileW(drop, i, raw_data(buf), length)
			text, _ := win.wstring_to_utf8_alloc(
				win.LPCWSTR(raw_data(buf)),
				-1,
				context.temp_allocator,
			)
			out := make([]u8, len(text) + 1, context.temp_allocator)
			copy(out, text)
			out[len(text)] = 0
			data_drop_callback(win_, cstring(raw_data(out)), uint(len(out)), .File)
		}
	}
	win.DragFinish(drop)
}

@(private = "file")
handle_raw_input :: proc(win_: ^Window, wparam: win.WPARAM, lparam: win.LPARAM) -> win.LRESULT {
	if !win_.internal.raw_mouse && !info.raw_mouse {
		return win.DefWindowProcW(win_.src.window, win.WM_INPUT, wparam, lparam)
	}

	raw_storage: win.RAWINPUT
	size := win.UINT(size_of(win.RAWINPUT))
	got := win.GetRawInputData(
		win.HRAWINPUT(lparam),
		win.RID_INPUT,
		&raw_storage,
		&size,
		u32(size_of(win.RAWINPUTHEADER)),
	)
	if got == ~win.UINT(0) {
		if size == 0 || size > 1 << 20 {return win.DefWindowProcW(win_.src.window, win.WM_INPUT, wparam, lparam)}
		buf := make([]u8, int(size), context.temp_allocator)
		got = win.GetRawInputData(
			win.HRAWINPUT(lparam),
			win.RID_INPUT,
			raw_data(buf),
			&size,
			u32(size_of(win.RAWINPUTHEADER)),
		)
		if got == ~win.UINT(0) {return win.DefWindowProcW(win_.src.window, win.WM_INPUT, wparam, lparam)}
		copy(([^]u8)(&raw_storage)[:min(int(size), size_of(win.RAWINPUT))], buf[:min(int(size), size_of(win.RAWINPUT))])
	}
	raw := raw_storage
	if raw.header.dwType != win.RIM_TYPEMOUSE {return win.DefWindowProcW(win_.src.window, win.WM_INPUT, wparam, lparam)}

	dx := raw.data.mouse.lLastX
	dy := raw.data.mouse.lLastY
	if dx == 0 && dy == 0 {return win.DefWindowProcW(win_.src.window, win.WM_INPUT, wparam, lparam)}

	if (raw.data.mouse.usFlags & win.MOUSE_MOVE_ABSOLUTE) != 0 {
		pos: win.POINT
		width, height: i32
		if (raw.data.mouse.usFlags & win.MOUSE_VIRTUAL_DESKTOP) != 0 {
			pos.x = win.LONG(win.GetSystemMetrics(win.SM_XVIRTUALSCREEN))
			pos.y = win.LONG(win.GetSystemMetrics(win.SM_YVIRTUALSCREEN))
			width = i32(win.GetSystemMetrics(win.SM_CXVIRTUALSCREEN))
			height = i32(win.GetSystemMetrics(win.SM_CYVIRTUALSCREEN))
		} else {
			width = i32(win.GetSystemMetrics(win.SM_CXSCREEN))
			height = i32(win.GetSystemMetrics(win.SM_CYSCREEN))
		}
		pos.x += win.LONG(f32(dx) / 65535 * f32(width))
		pos.y += win.LONG(f32(dy) / 65535 * f32(height))
		_ = win.ScreenToClient(win_.src.window, &pos)
		dx = pos.x - win_.internal.last_mouse_x
		dy = pos.y - win_.internal.last_mouse_y
		win_.internal.last_mouse_x = pos.x
		win_.internal.last_mouse_y = pos.y
	}
	raw_motion_callback(win_, f32(dx), f32(dy))
	return win.DefWindowProcW(win_.src.window, win.WM_INPUT, wparam, lparam)
}

wnd_proc :: proc "system" (
	hwnd: win.HWND,
	msg: win.UINT,
	wparam: win.WPARAM,
	lparam: win.LPARAM,
) -> win.LRESULT {
	context = poll_context_valid ? poll_context : runtime.default_context()
	if msg == win.WM_DISPLAYCHANGE {
		platform_poll_monitors()
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)
	}
	if hwnd == info.platform.helper_window {
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)
	}

	win_ := info.platform.windows[hwnd]
	if win_ == nil {
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)
	}

	switch msg {
	case win.WM_CLOSE:
		window_close_callback(win_)
		return 0

	case win.WM_DESTROY:
		win_touch_cancel_all(win_)
		win_pen_cancel_all(win_)
		delete_key(&info.platform.windows, hwnd)
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)

	case win.WM_ERASEBKGND:
		return 1

	case win.WM_SETTINGCHANGE:
		platform_poll_monitors()
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)

	case win.WM_CANCELMODE:
		win_release_mouse_buttons(win_)
		win_touch_cancel_all(win_)
		win_pen_cancel_all(win_)
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)

	case win.WM_ACTIVATE:
		in_focus := (u32(wparam) & 0xffff) != win.WA_INACTIVE
		if !in_focus {win_release_mouse_buttons(win_)}
		if in_focus != win_.internal.in_focus {
			window_focus_callback(win_, in_focus)
		}
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)

	case win.WM_MOVE:
		x := i32(win.GET_X_LPARAM(lparam))
		y := i32(win.GET_Y_LPARAM(lparam))
		win_.src.x, win_.src.y = x, y
		window_moved_callback(win_, x, y)
		return 0

	case win.WM_SIZE:
		if u32(wparam) != win.SIZE_MINIMIZED {
			w := i32(u32(lparam) & 0xffff)
			h := i32(u32(lparam) >> 16)
			win_.src.w, win_.src.h = w, h
			window_resized_callback(win_, w, h)
		}
		window_check_mode(win_)
		return 0

	case win.WM_DPICHANGED:
		sx := f32(u32(wparam) & 0xffff) / 96
		sy := f32(u32(wparam) >> 16) / 96
		platform_poll_monitors()
		scale_updated_callback(win_, sx, sy)
		if suggested := (^win.RECT)(rawptr(uintptr(lparam))); suggested != nil {
			_ = win.SetWindowPos(
				hwnd,
				nil,
				suggested.left,
				suggested.top,
				suggested.right - suggested.left,
				suggested.bottom - suggested.top,
				win.SWP_NOZORDER | win.SWP_NOACTIVATE | win.SWP_NOOWNERZORDER,
			)
		}
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)

	case win.WM_GETMINMAXINFO:
		_ = win.DefWindowProcW(hwnd, msg, wparam, lparam)
		mmi := (^win.MINMAXINFO)(rawptr(uintptr(lparam)))
		style := win.DWORD(win.GetWindowLongW(hwnd, win.GWL_STYLE))
		ex_style := win.DWORD(win.GetWindowLongW(hwnd, win.GWL_EXSTYLE))

		min_rect := win.RECT {
			left   = 0,
			top    = 0,
			right  = win_.src.min_w,
			bottom = win_.src.min_h,
		}
		win.AdjustWindowRectEx(&min_rect, style, win.FALSE, ex_style)
		mmi.ptMinTrackSize.x = min_rect.right - min_rect.left
		mmi.ptMinTrackSize.y = min_rect.bottom - min_rect.top

		if win_.src.max_w != 0 {
			max_rect := win.RECT{left = 0, top = 0, right = win_.src.max_w, bottom = win_.src.max_h}
			win.AdjustWindowRectEx(&max_rect, style, win.FALSE, ex_style)
			mmi.ptMaxTrackSize.x = max_rect.right - max_rect.left
		}
		if win_.src.max_h != 0 {
			max_rect := win.RECT{left = 0, top = 0, right = win_.src.max_w, bottom = win_.src.max_h}
			win.AdjustWindowRectEx(&max_rect, style, win.FALSE, ex_style)
			mmi.ptMaxTrackSize.y = max_rect.bottom - max_rect.top
		}
		return 1

	case win.WM_SIZING:
		if win_.src.aspect_w == 0 || win_.src.aspect_h == 0 {
			return win.DefWindowProcW(hwnd, msg, wparam, lparam)
		}
		area := (^win.RECT)(rawptr(uintptr(lparam)))
		edge := i32(wparam)
		ratio := f64(win_.src.aspect_w) / f64(win_.src.aspect_h)

		frame: win.RECT
		win.AdjustWindowRectEx(
			&frame,
			win.DWORD(win.GetWindowLongW(hwnd, win.GWL_STYLE)),
			win.FALSE,
			win.DWORD(win.GetWindowLongW(hwnd, win.GWL_EXSTYLE)),
		)
		fw := frame.right - frame.left
		fh := frame.bottom - frame.top

		switch edge {
		case win.WMSZ_LEFT, win.WMSZ_BOTTOMLEFT, win.WMSZ_RIGHT, win.WMSZ_BOTTOMRIGHT:
			area.bottom = area.top + fh + i32(f64((area.right - area.left) - fw) / ratio)
		case win.WMSZ_TOPLEFT, win.WMSZ_TOPRIGHT:
			area.top = area.bottom - fh - i32(f64((area.right - area.left) - fw) / ratio)
		case win.WMSZ_TOP, win.WMSZ_BOTTOM:
			area.right = area.left + fw + i32(f64((area.bottom - area.top) - fh) * ratio)
		}
		return 1

	case win.WM_PAINT:
		ps: win.PAINTSTRUCT
		if win.BeginPaint(hwnd, &ps) == nil {return 0}
		window_refresh_callback(
			win_,
			ps.rcPaint.left,
			ps.rcPaint.top,
			ps.rcPaint.right - ps.rcPaint.left,
			ps.rcPaint.bottom - ps.rcPaint.top,
		)
		_ = win.EndPaint(hwnd, &ps)
		return 0

	case win.WM_KEYDOWN, win.WM_KEYUP, win.WM_SYSKEYDOWN, win.WM_SYSKEYUP:
		return handle_key(win_, msg, wparam, lparam)

	case win.WM_SYSCHAR:
		// Caveat: some AltGr layouts arrive as WM_SYSCHAR, those chars are lost.
		return 0

	case win.WM_CHAR:
		if wparam >= 0xd800 && wparam <= 0xdbff {
			win_.src.high_surrogate = win.WCHAR(wparam)
		} else {
			codepoint: u32
			if wparam >= 0xdc00 && wparam <= 0xdfff {
				if win_.src.high_surrogate != 0 {
					codepoint += u32(win_.src.high_surrogate - 0xd800) << 10
					codepoint += u32(win.WCHAR(wparam) - 0xdc00)
					codepoint += 0x10000
				}
			} else {
				codepoint = u32(win.WCHAR(wparam))
			}
			win_.src.high_surrogate = 0
			if codepoint != 0 {
				key_char_callback(win_, codepoint)
			}
		}
		return 0

	case win.WM_UNICHAR:
		if wparam == 0xffff {return 1}
		key_char_callback(win_, u32(wparam))
		return 0

	case win.WM_MOUSEMOVE:
		if len(win_.src.touches) > 0 ||
		   (!info.platform.mouse_in_pointer_suppressed && win_pen_any_down(win_)) {
			return 0
		}
		x := i32(win.GET_X_LPARAM(lparam))
		y := i32(win.GET_Y_LPARAM(lparam))
		if !win_.internal.mouse_inside {
			mouse_notify_callback(win_, x, y, true)
		}
		if !win_.src.tracking_mouse {
			tme := win.TRACKMOUSEEVENT {
				cbSize    = u32(size_of(win.TRACKMOUSEEVENT)),
				dwFlags   = 0x0000_0002, // TME_LEAVE
				hwndTrack = hwnd,
			}
			win_.src.tracking_mouse = win.TrackMouseEvent(&tme) != false
		}
		mouse_motion_callback(win_, x, y)
		return 0

	case win.WM_MOUSELEAVE:
		win_.src.tracking_mouse = false
		mouse_notify_callback(win_, win_.internal.last_mouse_x, win_.internal.last_mouse_y, false)
		return 0

	case win.WM_LBUTTONDOWN:
		return handle_mouse_button(win_, .Left, true)
	case win.WM_LBUTTONUP:
		return handle_mouse_button(win_, .Left, false)
	case win.WM_MBUTTONDOWN:
		return handle_mouse_button(win_, .Middle, true)
	case win.WM_MBUTTONUP:
		return handle_mouse_button(win_, .Middle, false)
	case win.WM_RBUTTONDOWN:
		return handle_mouse_button(win_, .Right, true)
	case win.WM_RBUTTONUP:
		return handle_mouse_button(win_, .Right, false)
	case win.WM_XBUTTONDOWN:
		button := Mouse_Button(
			u8(Mouse_Button.Misc1) + (win.GET_XBUTTON_WPARAM(wparam) == win.XBUTTON2 ? 1 : 0),
		)
		return handle_mouse_button(win_, button, true)
	case win.WM_XBUTTONUP:
		button := Mouse_Button(
			u8(Mouse_Button.Misc1) + (win.GET_XBUTTON_WPARAM(wparam) == win.XBUTTON2 ? 1 : 0),
		)
		return handle_mouse_button(win_, button, false)

	case win.WM_MOUSEWHEEL:
		delta := win.GET_WHEEL_DELTA_WPARAM(wparam)
		mouse_scroll_callback(win_, 0, f32(delta) / f32(win.WHEEL_DELTA))
		return 0

	case win.WM_MOUSEHWHEEL:
		delta := win.GET_WHEEL_DELTA_WPARAM(wparam)
		mouse_scroll_callback(win_, f32(delta) / f32(win.WHEEL_DELTA), 0)
		return 0

	case win.WM_POINTERDOWN, win.WM_POINTERUPDATE, win.WM_POINTERUP, win.WM_POINTERCAPTURECHANGED, win.WM_POINTERENTER, win.WM_POINTERLEAVE:
		return handle_pointer_input(win_, msg, wparam, lparam)

	case win.WM_INPUT:
		return handle_raw_input(win_, wparam, lparam)

	case win.WM_DROPFILES:
		handle_drop_files(win_, wparam)
		return 0

	case win.WM_SETCURSOR:
		if win.LOWORD(u32(lparam)) == win.HTCLIENT {
			cursor := win_.src.cursor_visible ? win_.src.cursor : info.platform.hidden_cursor
			_ = win.SetCursor(cursor)
			return 1
		}
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)

	case win.WM_CAPTURECHANGED:
		if lparam == 0 {
			win_release_mouse_buttons(win_)
			if win_.src.action_frame {
				platform_window_capture_mouse(win_, win_.internal.capture_mouse)
				win_.src.action_frame = false
			}
		} else if lparam != win.LPARAM(uintptr(hwnd)) {
			win_release_mouse_buttons(win_)
		}
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)

	case win.WM_DWMCOMPOSITIONCHANGED, win.WM_DWMCOLORIZATIONCOLORCHANGED:
		make_window_transparent(win_)
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)

	case win.WM_MOUSEACTIVATE:
		if win.HIWORD(u32(lparam)) == u16(win.WM_LBUTTONDOWN) {
			if win.LOWORD(u32(lparam)) != u16(win.HTCLIENT) {
				win_.src.action_frame = true
			}
		}
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)

	case win.WM_ENTERSIZEMOVE:
		if win_.src.action_frame {
			platform_window_capture_mouse(win_, win_.internal.capture_mouse)
		}
		if WIN_ADVANCED_SMOOTH_RESIZE {
			_ = win.SetTimer(hwnd, 1, win.USER_TIMER_MINIMUM, nil)
		}
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)

	case win.WM_EXITSIZEMOVE:
		if win_.src.action_frame {
			platform_window_capture_mouse(win_, win_.internal.capture_mouse)
		}
		if WIN_ADVANCED_SMOOTH_RESIZE {
			_ = win.KillTimer(hwnd, 1)
		}
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)

	case win.WM_TIMER:
		if WIN_ADVANCED_SMOOTH_RESIZE && wparam == 1 {
			window_refresh_callback(win_, 0, 0, win_.w, win_.h)
		}
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)

	case win.WM_NCLBUTTONDOWN:
		// Workaround for the half-second pause when dragging a window.
		point := win.POINT{}
		if win.SendMessageW(hwnd, win.WM_NCHITTEST, wparam, lparam) !=
			   win.LRESULT(win.HTCAPTION) ||
		   win.GetCursorPos(&point) == win.FALSE {
			return win.DefWindowProcW(hwnd, msg, wparam, lparam)
		}
		win.ScreenToClient(hwnd, &point)
		win.PostMessageW(
			hwnd,
			win.WM_MOUSEMOVE,
			0,
			win.LPARAM(u32(point.x) | (u32(point.y) << 16)),
		)
		return win.DefWindowProcW(hwnd, msg, wparam, lparam)
	}

	return win.DefWindowProcW(hwnd, msg, wparam, lparam)
}

@(private = "file")
make_window_transparent :: proc(win_: ^Window) {
	if .Translucent not_in win_.internal.flags {return}
	if !win_.src.opacity_set && win_.src.opacity == 255 {win_.src.opacity = 128}
	win_apply_layered(win_)
}

// ---------------------------------------------------------------------------
// Clipboard
// ---------------------------------------------------------------------------

@(private = "file")
open_clipboard :: proc() -> bool {
	for i in 0 ..< 10 {
		if win.OpenClipboard(nil) != false {return true}
		if i < 9 {win.Sleep(1)}
	}
	return false
}

platform_write_clipboard :: proc(data: Transfer_Data) -> bool {
	if len(data.data) == 0 || data.type != .Text {return false}

	src := win.LPSTR(rawptr(raw_data(data.data)))
	src_len := win.INT(len(data.data))
	length := win.MultiByteToWideChar(win.CP_UTF8, 0, src, src_len, nil, 0)
	if length <= 0 {return false}

	mem := win.GlobalAlloc(win.GMEM_MOVEABLE, uint(length + 1) * size_of(u16))
	if mem == nil {return false}
	hg := win.HGLOBAL(mem)
	buffer := win.GlobalLock(hg)
	if buffer == nil {
		_ = win.GlobalFree(mem)
		return false
	}
	written := win.MultiByteToWideChar(win.CP_UTF8, 0, src, src_len, win.LPWSTR(buffer), length)
	if written == 0 {
		_ = win.GlobalUnlock(hg)
		_ = win.GlobalFree(mem)
		debug_report(.Warning, .Clipboard, "clipboard text conversion failed")
		return false
	}
	buf16 := ([^]u16)(buffer)
	if int(written) < int(length) + 1 {buf16[written] = 0}
	_ = win.GlobalUnlock(hg)

	if !open_clipboard() {
		_ = win.GlobalFree(mem)
		debug_report(.Warning, .Clipboard, "failed to open clipboard for writing")
		return false
	}
	ok := win.EmptyClipboard() != false
	if ok && win.SetClipboardData(win.CF_UNICODETEXT, win.HANDLE(hg)) == nil {
		ok = false
	}
	_ = win.CloseClipboard()
	if !ok {
		_ = win.GlobalFree(mem)
		debug_report(.Warning, .Clipboard, "failed to set clipboard data")
		return false
	}
	return true
}

platform_read_clipboard :: proc(requested: Transfer_Type) -> (Transfer_Data, bool) {
	if requested != .Text {return {}, false}
	if !open_clipboard() {return {}, false}
	defer _ = win.CloseClipboard()

	hdata := win.GetClipboardData(win.CF_UNICODETEXT)
	if hdata == nil {
		ansi_handle := win.GetClipboardData(win.CF_TEXT)
		if ansi_handle == nil {return {}, false}
		ansi := ([^]u8)(win.GlobalLock(win.HGLOBAL(ansi_handle)))
		if ansi == nil {return {}, false}
		defer _ = win.GlobalUnlock(win.HGLOBAL(ansi_handle))
		ansi_len := 0
		ansi_limit := int(win.GlobalSize(win.HGLOBAL(ansi_handle)))
		for ansi_len < ansi_limit && ansi[ansi_len] != 0 {ansi_len += 1}
		wide_len := win.MultiByteToWideChar(win.CP_ACP, 0, win.LPSTR(rawptr(ansi)), win.INT(ansi_len), nil, 0)
		if wide_len <= 0 {return {}, false}
		wide_buf := make([]u16, int(wide_len), context.temp_allocator)
		_ = win.MultiByteToWideChar(win.CP_ACP, 0, win.LPSTR(rawptr(ansi)), win.INT(ansi_len), win.LPWSTR(raw_data(wide_buf)), wide_len)
		out_len := win.WideCharToMultiByte(win.CP_UTF8, 0, win.LPCWSTR(rawptr(raw_data(wide_buf))), wide_len, nil, 0, nil, nil)
		if out_len <= 0 {return {}, false}
		out := make([]u8, int(out_len))
		_ = win.WideCharToMultiByte(win.CP_UTF8, 0, win.LPCWSTR(rawptr(raw_data(wide_buf))), wide_len, win.LPSTR(raw_data(out)), out_len, nil, nil)
		return Transfer_Data{type = .Text, data = out}, true
	}

	wstr := win.LPCWSTR(win.GlobalLock(win.HGLOBAL(hdata)))
	if wstr == nil {return {}, false}
	defer _ = win.GlobalUnlock(win.HGLOBAL(hdata))

	length := win.WideCharToMultiByte(win.CP_UTF8, 0, wstr, -1, nil, 0, nil, nil)
	if length <= 0 {return {}, false}

	buffer := make([]u8, int(length))
	_ = win.WideCharToMultiByte(
		win.CP_UTF8,
		0,
		wstr,
		-1,
		win.LPSTR(raw_data(buffer)),
		win.INT(length),
		nil,
		nil,
	)
	return Transfer_Data{type = .Text, data = buffer[:length - 1]}, true
}

// ---------------------------------------------------------------------------
// Surfaces
// ---------------------------------------------------------------------------

platform_native_format :: proc() -> Format {return .BGRA8}

@(private = "file")
create_dib :: proc(hdc: win.HDC, w, h: i32, format: Format, native: ^Native_Image) -> bool {
	bi: win.BITMAPINFO

	bi.bmiHeader.biSize = u32(size_of(win.BITMAPINFOHEADER))
	bi.bmiHeader.biWidth = w
	bi.bmiHeader.biHeight = -h
	bi.bmiHeader.biPlanes = 1
	bi.bmiHeader.biBitCount = 32
	bi.bmiHeader.biCompression = win.BI_RGB

	bits: win.LPVOID
	bitmap := win.CreateDIBSection(hdc, &bi, win.DIB_RGB_COLORS, &bits, nil, 0)
	if bitmap == nil {return false}

	mem_dc := win.CreateCompatibleDC(hdc)
	if mem_dc == nil {
		_ = win.DeleteObject(win.HGDIOBJ(bitmap))
		return false
	}
	prev := win.SelectObject(mem_dc, win.HGDIOBJ(bitmap))
	if prev == nil {
		_ = win.DeleteDC(mem_dc)
		_ = win.DeleteObject(win.HGDIOBJ(bitmap))
		return false
	}

	native.bitmap = bitmap
	native.hdc = mem_dc
	native.bits = ([^]u8)(bits)
	native.format = .BGRA8
	native.prev = prev
	return true
}

platform_window_create_surface_ptr :: proc(
	win_: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	surface.data = data
	surface.w, surface.h = w, h
	surface.format = format

	hdc := win_.src.hdc
	if hdc == nil {
		hdc = win.GetDC(nil)
		defer _ = win.ReleaseDC(nil, hdc)
	}
	return create_dib(hdc, w, h, format, &surface.native)
}

platform_create_surface_ptr :: proc(
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	surface.data = data
	surface.w, surface.h = w, h
	surface.format = format

	hdc := win.GetDC(nil)
	defer _ = win.ReleaseDC(nil, hdc)
	return create_dib(hdc, w, h, format, &surface.native)
}

platform_window_blit_surface :: proc(win_: ^Window, surface: ^Surface) {
	if surface == nil || surface.native.bitmap == nil {return}
	cw := min(win_.w, surface.w)
	ch := min(win_.h, surface.h)
	if cw <= 0 || ch <= 0 {return}
	channels := int(layout(surface.format).channels)
	if channels <= 0 {return}
	for row in 0 ..< int(ch) {
		src := surface.data[row * int(surface.w) * channels:row * int(surface.w) * channels + int(cw) * channels]
		dst := surface.native.bits[row * int(surface.w) * 4:row * int(surface.w) * 4 + int(cw) * 4]
		copy_image_data(dst, cw, 1, surface.native.format, src, surface.format, surface.convert_func)
	}
	_ = win.BitBlt(win_.src.hdc, 0, 0, cw, ch, surface.native.hdc, 0, 0, win.SRCCOPY)
}

platform_surface_free_ptr :: proc(surface: ^Surface) {
	if surface.native.hdc != nil {
		if surface.native.prev != nil {
			_ = win.SelectObject(surface.native.hdc, surface.native.prev)
		}
		_ = win.DeleteDC(surface.native.hdc)
	}
	if surface.native.bitmap != nil {_ = win.DeleteObject(win.HGDIOBJ(surface.native.bitmap))}
	surface.native = {}
}

// ---------------------------------------------------------------------------
// Monitors
// ---------------------------------------------------------------------------

@(private = "file")
find_monitor_device :: proc(hmon: win.HMONITOR, name: [^]u16) -> int {
	for &device, i in info.platform.monitor_devices {
		if device.hmonitor == hmon {
			if name != nil {
				for j in 0 ..< len(device.name) - 1 {
					device.name[j] = u16(name[j])
					if name[j] == 0 {break}
				}
			}
			return i
		}
	}
	device := Monitor_Device {
		hmonitor = hmon,
	}
	if name != nil {
		for i in 0 ..< len(device.name) - 1 {
			device.name[i] = u16(name[i])
			if name[i] == 0 {break}
		}
	}
	append(&info.platform.monitor_devices, device)
	return len(info.platform.monitor_devices) - 1
}

@(private = "file")
monitor_enum_proc :: proc "system" (
	hmon: win.HMONITOR,
	hdc: win.HDC,
	rect: win.LPRECT,
	data: win.LPARAM,
) -> win.BOOL {
	_ = hdc
	_ = rect
	_ = data

	context = poll_context
	mi: win.MONITORINFOEXW
	mi.cbSize = u32(size_of(win.MONITORINFOEXW))
	if win.GetMonitorInfoW(hmon, win.LPMONITORINFO(&mi)) == false {
		return win.TRUE
	}

	device_index := find_monitor_device(hmon, &mi.szDevice[0])

	node: ^Monitor_Node
	for n := info.monitors.list.head; n != nil; n = n.next {
		if n.platform_id == u64(uintptr(hmon)) {
			node = n
			break
		}
	}
	if node == nil {
		node = find_or_create_monitor_node()
	}
	node.platform_id = u64(uintptr(hmon))
	node.platform_id2 = u64(device_index)
	node.disconnected = false

	m := &node.mon
	m.node = node
	m.x, m.y = mi.rcMonitor.left, mi.rcMonitor.top
	m.mode.w = mi.rcMonitor.right - mi.rcMonitor.left
	m.mode.h = mi.rcMonitor.bottom - mi.rcMonitor.top

	dm: win.DEVMODEW
	dm.dmSize = u16(size_of(win.DEVMODEW))
	if win.EnumDisplaySettingsW(win.LPCWSTR(&mi.szDevice[0]), win.ENUM_CURRENT_SETTINGS, &dm) !=
	   false {
		current := mode_from_devmode(&dm)
		m.mode.refresh_rate = current.refresh_rate
		m.mode.red, m.mode.green, m.mode.blue = current.red, current.green, current.blue
	}

	scale_x, scale_y := f32(1), f32(1)
	dpi_x, dpi_y: win.UINT
	if win.GetDpiForMonitor(hmon, .MDT_EFFECTIVE_DPI, &dpi_x, &dpi_y) == 0 {
		scale_x = f32(dpi_x) / 96
		scale_y = f32(dpi_y) / 96
	} else if dc := win.GetDC(nil); dc != nil {
		caps_x := win.GetDeviceCaps(dc, LOGPIXELSX)
		caps_y := win.GetDeviceCaps(dc, LOGPIXELSY)
		_ = win.ReleaseDC(nil, dc)
		if caps_x > 0 && caps_y > 0 {
			scale_x = f32(caps_x) / 96
			scale_y = f32(caps_y) / 96
		}
	}
	m.scale_x, m.scale_y = scale_x, scale_y
	m.pixel_ratio = info.platform.per_monitor_dpi ? 1 : scale_x
	if scale_x > 0 && scale_y > 0 {
		div_x := info.platform.per_monitor_dpi ? scale_x : f32(1)
		div_y := info.platform.per_monitor_dpi ? scale_y : f32(1)
		m.phys_w = f32(m.mode.w) / div_x / 96 * 25.4
		m.phys_h = f32(m.mode.h) / div_y / 96 * 25.4
	}

	name, _ := win.wstring_to_utf8_alloc(win.LPCWSTR(&mi.szDevice[0]), -1, context.temp_allocator)
	copy_name(m.name[:], name)

	if (mi.dwFlags & MONITORINFOF_PRIMARY) != 0 {
		info.monitors.primary = node
		info.platform.primary = node
	}
	return win.TRUE
}

platform_poll_monitors :: proc() {
	poll_context = context
	poll_context_valid = true
	if info.platform.instance == nil {return}

	snap_nodes: [dynamic]^Monitor_Node
	snap_connected: [dynamic]bool
	defer {delete(snap_nodes); delete(snap_connected)}
	for node := info.monitors.list.head; node != nil; node = node.next {
		append(&snap_nodes, node)
		append(&snap_connected, !node.disconnected)
		node.disconnected = true
	}
	if win.EnumDisplayMonitors(nil, nil, monitor_enum_proc, 0) == false {
		return
	}

	if info.monitors.primary == nil || info.monitors.primary.disconnected {
		info.monitors.primary = nil
		info.platform.primary = nil
		for node := info.monitors.list.head; node != nil; node = node.next {
			if !node.disconnected {
				info.monitors.primary = node
				info.platform.primary = node
				break
			}
		}
	}

	for node := info.monitors.list.head; node != nil; node = node.next {
		was_connected := false
		for snap, i in snap_nodes {
			if snap == node {was_connected = snap_connected[i]; break}
		}
		if was_connected && node.disconnected {
			monitor_callback(info.root, &node.mon, false)
		} else if !was_connected && !node.disconnected {
			monitor_callback(info.root, &node.mon, true)
		}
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
	delete(info.platform.monitor_devices)
	info.platform.monitor_devices = nil
}

@(private = "file")
monitor_device_name :: proc(mon: ^Monitor) -> win.LPCWSTR {
	if mon == nil || mon.node == nil {return nil}
	index := int(mon.node.platform_id2)
	if index < 0 || index >= len(info.platform.monitor_devices) {return nil}
	return win.LPCWSTR(&info.platform.monitor_devices[index].name[0])
}

platform_monitor_workarea :: proc(mon: ^Monitor, x, y, width, height: ^i32) -> bool {
	if mon != nil && mon.node != nil {
		mi: win.MONITORINFOEXW
		mi.cbSize = u32(size_of(win.MONITORINFOEXW))
		if win.GetMonitorInfoW(
			   win.HMONITOR(uintptr(mon.node.platform_id)),
			   win.LPMONITORINFO(&mi),
		   ) !=
		   false {
			if x != nil {x^ = mi.rcWork.left}
			if y != nil {y^ = mi.rcWork.top}
			if width != nil {width^ = mi.rcWork.right - mi.rcWork.left}
			if height != nil {height^ = mi.rcWork.bottom - mi.rcWork.top}
			return true
		}
	}
	if mon != nil {
		if x != nil {x^ = mon.x}
		if y != nil {y^ = mon.y}
		if width != nil {width^ = mon.mode.w}
		if height != nil {height^ = mon.mode.h}
	}
	return mon != nil
}

@(private = "file")
mode_from_devmode :: proc(dm: ^win.DEVMODEW) -> Monitor_Mode {
	mode := Monitor_Mode {
		w            = i32(dm.dmPelsWidth),
		h            = i32(dm.dmPelsHeight),
		refresh_rate = f32(dm.dmDisplayFrequency),
	}
	switch dm.dmBitsPerPel {
	case 16:
		mode.red, mode.green, mode.blue = 5, 6, 5
	case 24:
		mode.red, mode.green, mode.blue = 8, 8, 8
	case 32:
		mode.red, mode.green, mode.blue = 8, 8, 8
	}
	return mode
}

platform_monitor_get_modes :: proc(mon: ^Monitor, count: ^int) -> [^]Monitor_Mode {
	count^ = 0
	name := monitor_device_name(mon)
	if name == nil {return nil}

	unique: [dynamic]Monitor_Mode
	index := win.DWORD(0)
	for {
		dm: win.DEVMODEW
		dm.dmSize = u16(size_of(win.DEVMODEW))
		if win.EnumDisplaySettingsW(name, index, &dm) == false {break}
		index += 1
		if dm.dmBitsPerPel < 15 {continue}
		mode := mode_from_devmode(&dm)
		duplicate := false
		for existing in unique {
			if existing.w == mode.w &&
			   existing.h == mode.h &&
			   existing.refresh_rate == mode.refresh_rate {
				duplicate = true
				break
			}
		}
		if !duplicate {append(&unique, mode)}
	}
	if len(unique) == 0 {return nil}

	modes := make([]Monitor_Mode, len(unique))
	copy(modes, unique[:])
	count^ = len(modes)
	delete(unique)
	return raw_data(modes)
}

@(private = "file")
monitor_dc :: proc(mon: ^Monitor) -> (win.HDC, bool, int) {
	name := monitor_device_name(mon)
	if name != nil {
		if dc := CreateDCW(nil, name, nil, nil); dc != nil {
			index := -1
			if mon != nil && mon.node != nil {index = int(mon.node.platform_id2)}
			return dc, true, index
		}
	}
	primary_index := -1
	if info.monitors.primary != nil && info.monitors.primary.mon.node != nil {
		primary_index = int(info.monitors.primary.mon.node.platform_id2)
	}
	return win.GetDC(nil), false, primary_index
}

@(private = "file")
release_monitor_dc :: proc(dc: win.HDC, created: bool) {
	if created {
		_ = win.DeleteDC(dc)
	} else {
		_ = win.ReleaseDC(nil, dc)
	}
}

@(private = "file")
save_gamma_once :: proc(dc: win.HDC, index: int) {
	if index < 0 {return}
	p := &info.platform
	for saved in p.saved_gammas {
		if saved.index == index {return}
	}
	values: [3][256]u16
	if GetDeviceGammaRamp(dc, &values[0][0]) == false {return}
	append(&p.saved_gammas, Saved_Gamma{index = index, ramp = values})
}

@(private = "file")
restore_saved_display_state :: proc() {
	p := &info.platform
	for i in 0 ..< len(p.saved_modes) {
		name := win.LPCWSTR(rawptr(raw_data(p.saved_modes[i].name[:])))
		dm := p.saved_modes[i].mode
		_ = apply_display_mode(name, &dm)
	}
	for saved in p.saved_gammas {
		if saved.index < 0 || saved.index >= len(p.monitor_devices) {continue}
		dc := CreateDCW(nil, win.LPCWSTR(rawptr(raw_data(p.monitor_devices[saved.index].name[:]))), nil, nil)
		if dc == nil {continue}
		ramp := saved.ramp
		_ = SetDeviceGammaRamp(dc, &ramp[0][0])
		_ = win.DeleteDC(dc)
	}
}

platform_monitor_get_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	if ramp == nil {return false}
	values: [3][256]u16
	dc, created, _ := monitor_dc(mon)
	defer release_monitor_dc(dc, created)
	if GetDeviceGammaRamp(dc, &values[0][0]) == false {return false}

	red := make([]u16, 256)
	green := make([]u16, 256)
	blue := make([]u16, 256)
	for i in 0 ..< 256 {
		red[i] = values[0][i]
		green[i] = values[1][i]
		blue[i] = values[2][i]
	}
	ramp.red = red
	ramp.green = green
	ramp.blue = blue
	return true
}

platform_monitor_set_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	if ramp == nil || len(ramp.red) != 256 || len(ramp.green) != 256 || len(ramp.blue) != 256 {
		return false
	}
	values: [3][256]u16
	for i in 0 ..< 256 {
		values[0][i] = ramp.red[i]
		values[1][i] = ramp.green[i]
		values[2][i] = ramp.blue[i]
	}
	dc, created, dc_index := monitor_dc(mon)
	defer release_monitor_dc(dc, created)
	save_gamma_once(dc, dc_index)
	return SetDeviceGammaRamp(dc, &values[0][0]) != false
}

platform_monitor_set_gamma :: proc(mon: ^Monitor, gamma: f32) -> bool {
	values: [3][256]u16
	inv := 1.0 / max(gamma, 0.01)
	for i in 0 ..< 256 {
		v := u16(65535 * math.pow(f32(i) / 255, inv))
		values[0][i], values[1][i], values[2][i] = v, v, v
	}
	dc, created, dc_index := monitor_dc(mon)
	defer release_monitor_dc(dc, created)
	save_gamma_once(dc, dc_index)
	return SetDeviceGammaRamp(dc, &values[0][0]) != false
}

platform_monitor_request_mode :: proc(
	mon: ^Monitor,
	mode: ^Monitor_Mode,
	request: Mode_Requests,
) -> bool {
	if mon == nil || mode == nil {return false}
	name := monitor_device_name(mon)
	if name == nil {return false}

	dm: win.DEVMODEW
	dm.dmSize = u16(size_of(win.DEVMODEW))
	if win.EnumDisplaySettingsW(name, win.ENUM_CURRENT_SETTINGS, &dm) == false {return false}

	if .Scale in request || .All in request {
		dm.dmFields |= DM_PELSWIDTH | DM_PELSHEIGHT
		dm.dmPelsWidth = win.DWORD(mode.w)
		dm.dmPelsHeight = win.DWORD(mode.h)
	}
	if .Refresh in request || .All in request {
		dm.dmFields |= DM_DISPLAYFREQUENCY
		dm.dmDisplayFrequency = win.DWORD(mode.refresh_rate)
	}
	if .RGB in request || .All in request {
		dm.dmFields |= DM_BITSPERPEL
		dm.dmBitsPerPel = win.DWORD(mode.red + mode.green + mode.blue)
	}

	if ChangeDisplaySettingsExW(name, &dm, nil, CDS_TEST, nil) != DISP_CHANGE_SUCCESSFUL {
		return false
	}
	if ChangeDisplaySettingsExW(name, &dm, nil, CDS_UPDATEREGISTRY, nil) != DISP_CHANGE_SUCCESSFUL {
		return false
	}

	mon.mode = mode_from_devmode(&dm)
	return true
}

platform_monitor_set_mode :: proc(mon: ^Monitor, mode: ^Monitor_Mode) -> bool {
	return platform_monitor_request_mode(mon, mode, {.All})
}

// ---------------------------------------------------------------------------
// Native accessors and platform-agnostic entry points (Windows)
// ---------------------------------------------------------------------------

is_wayland :: proc() -> bool {return false}

display_x11 :: proc() -> rawptr {return nil}
display_wayland :: proc() -> rawptr {return nil}
layer_osx :: proc() -> rawptr {return nil}
macos_move_to_resource_dir :: proc() {}

window_x11 :: proc(win_: ^Window) -> u64 {return 0}
window_hwnd :: proc(win_: ^Window) -> rawptr {return rawptr(win_.src.window)}
window_hdc :: proc(win_: ^Window) -> rawptr {return rawptr(win_.src.hdc)}
window_view_osx :: proc(win_: ^Window) -> rawptr {return nil}
window_set_layer_osx :: proc(win_: ^Window, layer: rawptr) {}
window_wayland :: proc(win_: ^Window) -> rawptr {return nil}


key_map_phys :: proc(key: Key) -> Key {
	#partial switch key {
	case .Return, .Tab, .BackSpace, .Escape:
		return key
	}
	if key == .None || key >= .Delete {return key}

	vk := win.UINT(0)
	if u16(key) < KEY_FINAL {vk = win.UINT(info.api_keycodes[u16(key)])}
	if vk == 0 {return key}
	ch := win.MapVirtualKeyW(vk, MAPVK_VK_TO_CHAR)
	if ch >= 32 && ch < 127 {
		if ch >= 'A' && ch <= 'Z' {ch += 32}
		return Key(u16(ch))
	}
	return key
}

// ---------------------------------------------------------------------------
// WGL / OpenGL
// ---------------------------------------------------------------------------

CreateContextAttribsProc :: #type proc "system" (
	hdc: win.HDC,
	share: win.HGLRC,
	attribs: [^]i32,
) -> win.HGLRC
SwapIntervalProc :: #type proc "system" (interval: i32) -> win.BOOL
GetExtensionsStringARBProc :: #type proc "system" (hdc: win.HDC) -> cstring
GetExtensionsStringEXTProc :: #type proc "system" () -> cstring

WGL_CONTEXT_MAJOR_VERSION_ARB :: 0x2091
WGL_CONTEXT_MINOR_VERSION_ARB :: 0x2092
WGL_CONTEXT_PROFILE_MASK_ARB :: 0x9126
WGL_CONTEXT_CORE_PROFILE_BIT_ARB :: 0x0000_0001
WGL_CONTEXT_COMPATIBILITY_PROFILE_BIT_ARB :: 0x0000_0002
WGL_CONTEXT_ES_PROFILE_BIT_EXT :: 0x0000_0004
WGL_CONTEXT_FLAGS_ARB :: 0x2094
WGL_CONTEXT_DEBUG_BIT_ARB :: 0x0000_0001
WGL_CONTEXT_FORWARD_COMPATIBLE_BIT_ARB :: 0x0000_0002

platform_create_context_opengl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	if hints == nil {return nil}
	p := &info.platform

	dummy := win.CreateWindowExW(
		0,
		win.LPCWSTR(raw_data(p.class_name_w[:])),
		nil,
		0,
		0,
		0,
		1,
		1,
		nil,
		nil,
		p.instance,
		nil,
	)
	if dummy == nil {return nil}
	dc := win.GetDC(dummy)
	if dc == nil {
		_ = win.DestroyWindow(dummy)
		return nil
	}

	pfd: win.PIXELFORMATDESCRIPTOR
	pfd.nSize = u16(size_of(win.PIXELFORMATDESCRIPTOR))
	pfd.nVersion = 1
	pfd.dwFlags = win.PFD_DRAW_TO_WINDOW | win.PFD_SUPPORT_OPENGL | win.PFD_DOUBLEBUFFER
	pfd.iPixelType = win.PFD_TYPE_RGBA
	pfd.cColorBits = win.BYTE(hints.red + hints.green + hints.blue + hints.alpha)
	pfd.cAlphaBits = win.BYTE(hints.alpha)
	pfd.cDepthBits = win.BYTE(hints.depth)
	pfd.cStencilBits = win.BYTE(hints.stencil)
	pfd.cAuxBuffers = win.BYTE(hints.aux_buffers)
	pfd.iLayerType = win.PFD_MAIN_PLANE
	if hints.stereo != 0 {pfd.dwFlags |= win.PFD_STEREO}

	format := win.ChoosePixelFormat(dc, &pfd)
	if format == 0 || win.SetPixelFormat(dc, format, &pfd) == false {
		_ = win.ReleaseDC(dummy, dc)
		_ = win.DestroyWindow(dummy)
		return nil
	}

	dummy_ctx := win.wglCreateContext(dc)
	if dummy_ctx == nil {
		_ = win.ReleaseDC(dummy, dc)
		_ = win.DestroyWindow(dummy)
		return nil
	}
	_ = win.wglMakeCurrent(dc, dummy_ctx)

	attribs: [10]i32
	n := 0
	attribs[n] = WGL_CONTEXT_PROFILE_MASK_ARB; n += 1
	#partial switch hints.profile {
	case .Compatibility:
		attribs[n] = WGL_CONTEXT_COMPATIBILITY_PROFILE_BIT_ARB
	case .ES:
		attribs[n] = WGL_CONTEXT_ES_PROFILE_BIT_EXT
	case:
		attribs[n] = WGL_CONTEXT_CORE_PROFILE_BIT_ARB
	}
	n += 1
	if hints.major != 0 || hints.minor != 0 {
		attribs[n] = WGL_CONTEXT_MAJOR_VERSION_ARB; n += 1
		attribs[n] = hints.major; n += 1
		attribs[n] = WGL_CONTEXT_MINOR_VERSION_ARB; n += 1
		attribs[n] = hints.minor; n += 1
	}
	flags := i32(0)
	if hints.debug {flags |= WGL_CONTEXT_DEBUG_BIT_ARB}
	if hints.profile == .Forward_Compatibility {flags |= WGL_CONTEXT_FORWARD_COMPATIBLE_BIT_ARB}
	if flags != 0 {
		attribs[n] = WGL_CONTEXT_FLAGS_ARB; n += 1
		attribs[n] = flags; n += 1
	}
	attribs[n] = 0

	ctx := win.HGLRC(nil)
	if create := (CreateContextAttribsProc)(win.wglGetProcAddress("wglCreateContextAttribsARB"));
	   create != nil {
		ctx = create(dc, nil, &attribs[0])
	}
	if ctx == nil {
		ctx = win.wglCreateContext(dc)
	}

	_ = win.wglMakeCurrent(nil, nil)
	_ = win.wglDeleteContext(dummy_ctx)
	_ = win.ReleaseDC(dummy, dc)
	_ = win.DestroyWindow(dummy)

	if ctx == nil {return nil}
	out := new(GL_Context)
	out.kind = .WGL
	out.ctx = ctx
	out.format = format
	out.pfd = pfd
	return out
}

platform_delete_context_opengl :: proc(ctx: ^GL_Context) {
	if ctx == nil {return}
	if ctx.ctx != nil {
		if win.wglGetCurrentContext() == ctx.ctx {
			_ = win.wglMakeCurrent(nil, nil)
		}
		_ = win.wglDeleteContext(ctx.ctx)
	}
	free(ctx)
}

platform_clone_context_opengl :: proc(orig: ^GL_Context) -> ^GL_Context {
	if orig == nil || orig.ctx == nil {return nil}
	prev_ctx := win.wglGetCurrentContext()
	prev_dc := win.wglGetCurrentDC()
	defer if prev_ctx != nil {
		_ = win.wglMakeCurrent(prev_dc, prev_ctx)
	}
	p := &info.platform
	dummy := win.CreateWindowExW(
		0,
		win.LPCWSTR(raw_data(p.class_name_w[:])),
		nil,
		0,
		0,
		0,
		1,
		1,
		nil,
		nil,
		p.instance,
		nil,
	)
	if dummy == nil {return nil}
	defer _ = win.DestroyWindow(dummy)
	dc := win.GetDC(dummy)
	if dc == nil {return nil}
	defer _ = win.ReleaseDC(dummy, dc)

	pfd := orig.pfd
	format := win.ChoosePixelFormat(dc, &pfd)
	if format == 0 || win.SetPixelFormat(dc, format, &pfd) == false {return nil}
	dummy_ctx := win.wglCreateContext(dc)
	if dummy_ctx == nil {return nil}
	defer _ = win.wglDeleteContext(dummy_ctx)
	if win.wglMakeCurrent(dc, dummy_ctx) == false {return nil}
	defer _ = win.wglMakeCurrent(nil, nil)

	attribs := [1]i32{0}
	ctx := win.HGLRC(nil)
	if create := (CreateContextAttribsProc)(win.wglGetProcAddress("wglCreateContextAttribsARB"));
	   create != nil {
		ctx = create(dc, orig.ctx, &attribs[0])
	}
	if ctx == nil {return nil}
	out := new(GL_Context)
	out.kind = .WGL
	out.ctx = ctx
	out.format = format
	out.pfd = pfd
	return out
}

platform_window_set_context_opengl :: proc(win_: ^Window, ctx: ^GL_Context) -> bool {
	if ctx == nil {
		_ = win.wglMakeCurrent(nil, nil)
		win_.src.gl_context = nil
		return true
	}

	pfd_matches := proc(a, b: ^win.PIXELFORMATDESCRIPTOR) -> bool {
		flags: win.DWORD = win.PFD_DRAW_TO_WINDOW | win.PFD_SUPPORT_OPENGL | win.PFD_DOUBLEBUFFER | win.PFD_STEREO
		return a.iPixelType == b.iPixelType &&
			a.cColorBits == b.cColorBits &&
			a.cAlphaBits == b.cAlphaBits &&
			a.cDepthBits == b.cDepthBits &&
			a.cStencilBits == b.cStencilBits &&
			(a.dwFlags & flags) == (b.dwFlags & flags)
	}
	// Pixel format is set-once per DC; an existing mismatch cannot be replaced.
	if existing := GetPixelFormat(win_.src.hdc); existing != 0 {
		actual: win.PIXELFORMATDESCRIPTOR
		if win.DescribePixelFormat(win_.src.hdc, existing, u32(size_of(actual)), &actual) == 0 ||
		   !pfd_matches(&actual, &ctx.pfd) {
			debug_report(.Warning, .OpenGL, "window DC already has a mismatched pixel format")
			return false
		}
	} else {
		format := i32(ctx.format)
		actual: win.PIXELFORMATDESCRIPTOR
		described := win.DescribePixelFormat(win_.src.hdc, ctx.format, u32(size_of(actual)), &actual) != 0
		if !described || !pfd_matches(&actual, &ctx.pfd) {
			want := ctx.pfd
			chosen := win.ChoosePixelFormat(win_.src.hdc, &want)
			if chosen == 0 {
				debug_report(.Warning, .OpenGL, "no matching pixel format on target window")
				return false
			}
			format = chosen
			actual = want
		}
		if win.SetPixelFormat(win_.src.hdc, format, &actual) == false {
			debug_report(.Warning, .OpenGL, "failed to set pixel format on target window")
			return false
		}
	}
	if win.wglMakeCurrent(win_.src.hdc, ctx.ctx) == false {return false}
	win_.src.gl_context = ctx
	return true
}

platform_window_get_context_opengl :: proc(win_: ^Window) -> ^GL_Context {return(
		win_.src.gl_context \
	)}

platform_window_make_current_context_opengl :: proc(win_: ^Window) {
	ctx := win_.src.gl_context
	if ctx == nil {return}
	_ = win.wglMakeCurrent(win_.src.hdc, ctx.ctx)
}

platform_window_swap_buffers_opengl :: proc(win_: ^Window) {
	_ = win.SwapBuffers(win_.src.hdc)
}

platform_get_current_context_opengl :: proc() -> rawptr {return rawptr(win.wglGetCurrentContext())}
platform_get_current_surface_opengl :: proc() -> rawptr {return rawptr(win.wglGetCurrentDC())}

platform_window_swap_interval_opengl :: proc(win_: ^Window, interval: i32) {
	_ = win_
	if swap := (SwapIntervalProc)(win.wglGetProcAddress("wglSwapIntervalEXT")); swap != nil {
		_ = swap(interval)
	}
}

platform_get_proc_address_opengl :: proc(name: cstring) -> rawptr {
	if proc_ptr := win.wglGetProcAddress(name); proc_ptr != nil {return proc_ptr}
	module := win.GetModuleHandleW(wide("opengl32.dll"))
	if module == nil {return nil}
	return win.GetProcAddress(module, name)
}

platform_extension_supported_opengl :: proc(ext: string) -> bool {
	if get := (GetExtensionsStringARBProc)(win.wglGetProcAddress("wglGetExtensionsStringARB"));
	   get != nil {
		if exts := get(win.wglGetCurrentDC()); exts != nil {
			return strings.contains(string(exts), ext)
		}
	}
	if get := (GetExtensionsStringEXTProc)(win.wglGetProcAddress("wglGetExtensionsStringEXT"));
	   get != nil {
		if exts := get(); exts != nil {
			return strings.contains(string(exts), ext)
		}
	}
	return false
}

// ---------------------------------------------------------------------------
// EGL (not supported by the Win32 backend; WGL is used instead)
// ---------------------------------------------------------------------------

platform_create_context_egl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	_ = hints
	debug_report(.Warning, .EGL, "EGL is not supported by the Windows backend, use OpenGL")
	return nil
}

platform_delete_context_egl :: proc(ctx: ^GL_Context) {
	if ctx != nil && ctx.kind == .WGL {
		platform_delete_context_opengl(ctx)
		return
	}
	free(ctx)
}

platform_window_set_context_egl :: proc(win_: ^Window, ctx: ^GL_Context) -> bool {
	_ = win_
	_ = ctx
	return false
}

platform_window_get_context_egl :: proc(win_: ^Window) -> ^GL_Context {return win_.src.gl_context}

platform_egl_context_get_surface :: proc(ctx: ^GL_Context) -> rawptr {
	if ctx == nil || ctx.kind != .WGL {return nil}
	if win.wglGetCurrentContext() == ctx.ctx {
		return rawptr(win.wglGetCurrentDC())
	}
	return nil
}

platform_window_make_current_context_egl :: proc(win_: ^Window) {
	platform_window_make_current_context_opengl(win_)
}

platform_window_swap_buffers_egl :: proc(win_: ^Window) {
	platform_window_swap_buffers_opengl(win_)
}

platform_window_swap_interval_egl :: proc(win_: ^Window, interval: i32) {
	platform_window_swap_interval_opengl(win_, interval)
}

platform_get_display_egl :: proc() -> rawptr {return nil}
platform_get_current_context_egl :: proc() -> rawptr {return platform_get_current_context_opengl()}
platform_get_current_surface_egl :: proc() -> rawptr {return platform_get_current_surface_opengl()}

platform_get_proc_address_egl :: proc(name: cstring) -> rawptr {
	return platform_get_proc_address_opengl(name)
}

platform_extension_supported_egl :: proc(ext: string) -> bool {
	_ = ext
	return false
}

platform_egl_context_get_source_context :: proc(ctx: ^GL_Context) -> rawptr {
	if ctx == nil {return nil}
	if ctx.kind == .EGL {return ctx.egl_context}
	return rawptr(ctx.ctx)
}

// ---------------------------------------------------------------------------
// Gamepads (XInput)
// ---------------------------------------------------------------------------

@(private = "file")
XInput_Gamepad :: struct {
	buttons:    u16,
	l_trigger:  u8,
	r_trigger:  u8,
	thumb_lx:   i16,
	thumb_ly:   i16,
	thumb_rx:   i16,
	thumb_ry:   i16,
	reserved_1: u8,
	reserved_2: u8,
}

@(private = "file")
XInput_State :: struct {
	packet: u32,
	pad:    XInput_Gamepad,
}

@(private = "file")
XInput_Vibration :: struct {
	left_motor_speed, right_motor_speed: u16,
}

@(private = "file")
xinput_proc_state: proc "c" (index: u32, state: ^XInput_State) -> u32
@(private = "file")
xinput_proc_set_state: proc "c" (index: u32, vibration: ^XInput_Vibration) -> u32
@(private = "file")
xinput_tried: bool

@(private = "file")
xinput_load :: proc() -> bool {
	if xinput_tried {return xinput_proc_state != nil}
	xinput_tried = true
	for name in ([?]cstring{"xinput1_4.dll", "xinput1_3.dll", "xinput9_1_0.dll"}) {
		lib, ok := dynlib.load_library(string(name))
		if !ok {continue}
		ptr, found := dynlib.symbol_address(lib, "XInputGetState")
		if found && ptr != nil {
			xinput_proc_state = (proc "c" (index: u32, state: ^XInput_State) -> u32)(ptr)
			if vptr, vfound := dynlib.symbol_address(lib, "XInputSetState"); vfound && vptr != nil {
				xinput_proc_set_state = (proc "c" (index: u32, vibration: ^XInput_Vibration) -> u32)(vptr)
			}
			return true
		}
	}
	return false
}

@(private = "file")
xinput_convert :: proc(pad: ^XInput_Gamepad) -> Gamepad_State {
	st: Gamepad_State
	st.connected = true
	if pad.buttons & 0x0001 != 0 {st.buttons += {.DPad_Up}}
	if pad.buttons & 0x0002 != 0 {st.buttons += {.DPad_Down}}
	if pad.buttons & 0x0004 != 0 {st.buttons += {.DPad_Left}}
	if pad.buttons & 0x0008 != 0 {st.buttons += {.DPad_Right}}
	if pad.buttons & 0x0010 != 0 {st.buttons += {.Start}}
	if pad.buttons & 0x0020 != 0 {st.buttons += {.Back}}
	if pad.buttons & 0x0040 != 0 {st.buttons += {.Left_Thumb}}
	if pad.buttons & 0x0080 != 0 {st.buttons += {.Right_Thumb}}
	if pad.buttons & 0x0100 != 0 {st.buttons += {.Left_Shoulder}}
	if pad.buttons & 0x0200 != 0 {st.buttons += {.Right_Shoulder}}
	if pad.buttons & 0x0400 != 0 {st.buttons += {.Guide}}
	if pad.buttons & 0x1000 != 0 {st.buttons += {.A}}
	if pad.buttons & 0x2000 != 0 {st.buttons += {.B}}
	if pad.buttons & 0x4000 != 0 {st.buttons += {.X}}
	if pad.buttons & 0x8000 != 0 {st.buttons += {.Y}}
	// XInput thumb Y grows upward; wind reports screen coordinates (Y down).
	st.left_x = f32(pad.thumb_lx) / 32767.0
	st.left_y = -f32(pad.thumb_ly) / 32767.0
	st.right_x = f32(pad.thumb_rx) / 32767.0
	st.right_y = -f32(pad.thumb_ry) / 32767.0
	st.left_trigger = f32(pad.l_trigger) / 255.0
	st.right_trigger = f32(pad.r_trigger) / 255.0
	return st
}

platform_gamepad_count :: proc() -> int {
	if !xinput_load() {return 0}
	n := 0
	for i in 0 ..< 4 {
		state: XInput_State
		if xinput_proc_state(u32(i), &state) == 0 {n = i + 1}
	}
	return n
}

platform_gamepad_state :: proc(index: int) -> (state: Gamepad_State, ok: bool) {
	if index < 0 || index >= 4 || !xinput_load() {return {}, false}
	raw: XInput_State
	if xinput_proc_state(u32(index), &raw) != 0 {return {}, false}
	return xinput_convert(&raw.pad), true
}

platform_gamepad_supports_vibration :: proc(index: int) -> bool {
	if index < 0 || index >= 4 || !xinput_load() || xinput_proc_set_state == nil {return false}
	state: XInput_State
	return xinput_proc_state(u32(index), &state) == 0
}

platform_gamepad_set_vibration :: proc(index: int, low, high: f32, duration_ms: u32) -> bool {
	_ = duration_ms // XInput has no duration
	if index < 0 || index >= 4 || !xinput_load() || xinput_proc_set_state == nil {return false}
	vib := XInput_Vibration{
		left_motor_speed = u16(clamp(low, 0, 1) * 65535.0),
		right_motor_speed = u16(clamp(high, 0, 1) * 65535.0),
	}
	return xinput_proc_set_state(u32(index), &vib) == 0
}

platform_gamepad_stop_vibration :: proc(index: int) -> bool {
	if index < 0 || index >= 4 || !xinput_load() || xinput_proc_set_state == nil {return false}
	vib := XInput_Vibration{}
	return xinput_proc_set_state(u32(index), &vib) == 0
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
win_low_mem_handle: win.HANDLE
@(private = "file")
win_low_mem_active: bool
@(private = "file")
win_low_mem_tried: bool

@(private = "file")
windows_poll_low_memory :: proc() {
	if !win_low_mem_tried {
		win_low_mem_tried = true
		win_low_mem_handle = win.CreateMemoryResourceNotification(.LowMemoryResourceNotification)
	}
	if win_low_mem_handle == nil {return}
	state: win.BOOL
	if win.QueryMemoryResourceNotification(win_low_mem_handle, (win.PBOOL)(&state)) ==
	   false {return}
	if state {
		if !win_low_mem_active {
			win_low_mem_active = true
			low_memory_callback()
		}
	} else {
		win_low_mem_active = false
	}
}
