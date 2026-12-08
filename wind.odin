// Package wind is a native Odin windowing library.
package wind

import "core:fmt"
import "core:mem"

// ---------------------------------------------------------------------------
// Constants
// ---------------------------------------------------------------------------

MAX_EVENTS :: #config(WIND_MAX_EVENTS, 32)
PREALLOCATED_MONITORS :: #config(WIND_PREALLOCATED_MONITORS, 0)
DEBUG :: #config(WIND_DEBUG, false)

KEY_FINAL :: 256
MOUSE_FINAL :: 8
MOUSE_ICON_COUNT :: 21
EVENT_COUNT :: int(Event_Type.Count)

// ---------------------------------------------------------------------------
// Basic types
// ---------------------------------------------------------------------------

/// Opaque handle to a platform mouse cursor.
Mouse :: distinct uintptr

/// Callback for debug messages.
Debug_Func :: proc(info: ^Debug_Info)

/// Callback for any event.
Generic_Func :: proc(event: ^Event)

/// Converts raw image data between two pixel layouts.
Convert_Image_Data_Func :: proc(
	dest_data: [^]u8,
	src_data: [^]u8,
	src_layout: ^Color_Layout,
	dest_layout: ^Color_Layout,
	count: uint,
)

/// Function pointer equivalent of void*.
Proc :: proc()

/// Color layout descriptor used when converting image data.
Color_Layout :: struct {
	r, g, b, a: i32,
	channels:  u32,
}

// ---------------------------------------------------------------------------
// Enums
// ---------------------------------------------------------------------------

Init_Flag :: enum u8 {
	OpenGL,   // load native OpenGL
	EGL,      // load EGL
	Vulkan,   // load Vulkan
	X11,      // force X11 over Wayland
	LibDecor, // attempt to load libdecor
}
Init_Flags :: bit_set[Init_Flag; u8]

Format :: enum u8 {
	RGB8,
	BGR8,
	RGBA8,
	ARGB8,
	BGRA8,
	ABGR8,
	Count,
}

Key :: enum u16 {
	Null = 0,

	Escape     = 0x1B,
	Backtick   = '`',
	Num_0      = '0',
	Num_1      = '1',
	Num_2      = '2',
	Num_3      = '3',
	Num_4      = '4',
	Num_5      = '5',
	Num_6      = '6',
	Num_7      = '7',
	Num_8      = '8',
	Num_9      = '9',
	Minus      = '-',
	Equal      = '=',
	BackSpace  = '\b',
	Tab        = '\t',
	Space      = ' ',
	A          = 'a',
	B          = 'b',
	C          = 'c',
	D          = 'd',
	E          = 'e',
	F          = 'f',
	G          = 'g',
	H          = 'h',
	I          = 'i',
	J          = 'j',
	K          = 'k',
	L          = 'l',
	M          = 'm',
	N          = 'n',
	O          = 'o',
	P          = 'p',
	Q          = 'q',
	R          = 'r',
	S          = 's',
	T          = 't',
	U          = 'u',
	V          = 'v',
	W          = 'w',
	X          = 'x',
	Y          = 'y',
	Z          = 'z',
	Period     = '.',
	Comma      = ',',
	Slash      = '/',
	Bracket    = '[',
	CloseBracket = ']',
	Semicolon  = ';',
	Apostrophe = '\'',
	BackSlash  = '\\',
	Return     = '\n',
	Delete     = 127,

	F1, F2, F3, F4, F5, F6, F7, F8, F9, F10, F11, F12,
	F13, F14, F15, F16, F17, F18, F19, F20, F21, F22, F23, F24, F25,

	CapsLock,
	ShiftL, ControlL, AltL, SuperL,
	ShiftR, ControlR, AltR, SuperR,
	Up, Down, Left, Right,
	Insert, Menu, End, Home, PageUp, PageDown,
	NumLock,
	PadSlash, PadMultiply, PadPlus, PadMinus, PadEqual,
	Pad1, Pad2, Pad3, Pad4, Pad5, Pad6, Pad7, Pad8, Pad9, Pad0,
	PadPeriod, PadReturn,
	ScrollLock, PrintScreen, Pause,
	World1, World2,

	Count,
}

Mouse_Button :: enum u8 {
	Left,
	Middle,
	Right,
	Misc1, Misc2, Misc3, Misc4, Misc5,
	Final,
}

Modifier :: enum u8 {
	CapsLock,
	NumLock,
	Control,
	Alt,
	Shift,
	Super,
	ScrollLock,
}
Key_Mod :: bit_set[Modifier; u8]

Dnd_Action_Type :: enum u8 {
	None,
	Enter,
	Move,
	Exit,
}

Data_Transfer_Type :: enum u8 {
	None,
	Text,
	File,
	URL,
	Image,
	Unknown,
}

Event_Type :: enum u8 {
	None,
	Key_Pressed,
	Key_Released,
	Key_Char,
	Mouse_Button_Pressed,
	Mouse_Button_Released,
	Mouse_Scroll,
	Mouse_Motion,
	Mouse_Raw_Motion,
	Mouse_Enter,
	Mouse_Leave,
	Window_Moved,
	Window_Resized,
	Window_Focus_In,
	Window_Focus_Out,
	Window_Refresh,
	Window_Close,
	Window_Maximized,
	Window_Minimized,
	Window_Restored,
	Data_Drop,
	Data_Drag,
	Scale_Updated,
	Monitor_Connected,
	Monitor_Disconnected,
	Count,
}
Event_Flags :: bit_set[Event_Type; u32]

ALL_EVENT_FLAGS :: Event_Flags{
	.Key_Pressed, .Key_Released, .Key_Char,
	.Mouse_Button_Pressed, .Mouse_Button_Released, .Mouse_Scroll,
	.Mouse_Motion, .Mouse_Raw_Motion, .Mouse_Enter, .Mouse_Leave,
	.Window_Moved, .Window_Resized, .Window_Focus_In, .Window_Focus_Out,
	.Window_Refresh, .Window_Close, .Window_Maximized, .Window_Minimized,
	.Window_Restored, .Data_Drop, .Data_Drag, .Scale_Updated,
	.Monitor_Connected, .Monitor_Disconnected,
}

EVENT_NO_WAIT :: i32(0)
EVENT_WAIT_NEXT :: i32(-1)

Fullscreen_Mode :: enum u8 {
	None,
	Borderless,
	Exclusive,
}

Window_Flag :: enum u8 {
	NoBorder,
	NoResize,
	Allow_DND,
	HideMouse,
	Fullscreen_Exclusive,
	Translucent,
	Center,
	RawMouse,
	ScaleToMonitor,
	Hide,
	Maximize,
	CenterCursor,
	Floating,
	FocusOnShow,
	Minimize,
	Focus,
	CaptureMouse,
	OpenGL,
	EGL,
	Fullscreen_Borderless,
}
Window_Flags :: bit_set[Window_Flag; u32]

Icon :: enum u8 {
	Taskbar,
	Window,
	Both,
}
Icon_Type :: bit_set[Icon; u8]

Mouse_Icon :: enum u8 {
	Normal,
	Arrow,
	Ibeam,
	Crosshair,
	PointingHand,
	ResizeEW,
	ResizeNS,
	ResizeNWSE,
	ResizeNESW,
	ResizeNW,
	ResizeN,
	ResizeNE,
	ResizeE,
	ResizeSE,
	ResizeS,
	ResizeSW,
	ResizeW,
	ResizeAll,
	NotAllowed,
	Wait,
	Progress,
	Count,
}

Flash_Request :: enum u8 {
	Cancel,
	Briefly,
	UntilFocused,
}

Debug_Type :: enum u8 {
	Error,
	Warning,
	Info,
}

Error_Code :: enum u8 {
	No_Error,

	Out_Of_Memory,
	OpenGL_Context,
	EGL_Context,
	Wayland,
	X11,
	DirectX_Context,
	IOKit,
	Clipboard,
	Failed_Func_Load,
	Buffer,
	Metal,
	Objc_Runtime,
	Platform,
	Event_Queue,
	No_Init,

	Info_Window,
	Info_Buffer,
	Info_Global,
	Info_OpenGL,

	Warning_Wayland,
	Warning_OpenGL,
}

Mode_Request :: enum u8 {
	Scale,
	Refresh,
	RGB,
	All,
}
Mode_Requests :: bit_set[Mode_Request; u8]

// ---------------------------------------------------------------------------
// Data structures
// ---------------------------------------------------------------------------

Gamma_Ramp :: struct {
	red:   [^]u16,
	green: [^]u16,
	blue:  [^]u16,
	count: uint,
}

Monitor_Mode :: struct {
	w, h:        i32,
	refresh_rate: f32,
	red, blue, green: u8,
	src:         rawptr,
}

Monitor_Node :: struct {
	mon:          Monitor,
	disconnected: bool,
	next:         ^Monitor_Node,
	platform_id:  u64,
	platform_id2: u64,
	modes:        [^]Monitor_Mode,
	mode_count:   int,
}

Monitor_List :: struct {
	head: ^Monitor_Node,
	cur:  ^Monitor_Node,
}

Monitor :: struct {
	x, y:       i32,
	name:       [128]u8,
	scale_x, scale_y: f32,
	pixel_ratio: f32,
	phys_w, phys_h: f32,
	mode:       Monitor_Mode,
	user_ptr:   rawptr,
	node:       ^Monitor_Node,
}

Monitors :: struct {
	list:    Monitor_List,
	count:   int,
	primary: ^Monitor_Node,
}

Data_Transfer :: struct {
	data:   cstring,
	length: uint,
	type:   Data_Transfer_Type,
}

Data_Drop_Node :: struct {
	data:   cstring,
	length: uint,
	data_type: Data_Transfer_Type,
	next:   ^Data_Drop_Node,
}

Debug_Info :: struct {
	type: Debug_Type,
	code: Error_Code,
	msg:  cstring,
}

Key_State :: struct {
	current: bool,
	prev:    bool,
}

Window_State :: struct {
	mouse_enter: bool,
	data_dragging: bool,
	data_drop:    bool,
	data_length:  uint,
	drop_x, drop_y: i32,
	win:          ^Window,
	mouse_leave:  bool,
	win_leave:    ^Window,
}

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

Common_Event :: struct {
	type: Event_Type,
	win:  ^Window,
}

Focus_Event :: struct {
	state: bool,
}

Button_Event :: struct {
	value: Mouse_Button,
	state: bool,
}

Delta_Event :: struct {
	x, y: f32,
}

Mouse_Event :: struct {
	x, y:     i32,
	in_window: bool,
}

Key_Event :: struct {
	value:  Key,
	repeat: bool,
	mod:    Key_Mod,
	state:  bool,
}

Key_Char_Event :: struct {
	value: u32,
}

Drop_Event :: struct {
	value: ^Data_Drop_Node,
}

Drag_Event :: struct {
	x, y:      i32,
	action:    Dnd_Action_Type,
	data_type: Data_Transfer_Type,
}

Scale_Event :: struct {
	x, y: f32,
}

Monitor_Event :: struct {
	monitor: ^Monitor,
	state:   bool,
}

Update_Event :: struct {
	x, y, w, h: i32,
}

/// Flat equivalent of the C event union: `type`/`win` plus one payload
/// per event kind. Only the payload matching `type` is meaningful.
Event :: struct {
	type: Event_Type,
	win:  ^Window,
	focus:    Focus_Event,
	update:   Update_Event,
	button:   Button_Event,
	delta:    Delta_Event,
	mouse:    Mouse_Event,
	key:      Key_Event,
	key_char: Key_Char_Event,
	drop:     Drop_Event,
	drag:     Drag_Event,
	scale:    Scale_Event,
	monitor:  Monitor_Event,
}

Callbacks :: struct {
	arr: [EVENT_COUNT]Generic_Func,
}

// ---------------------------------------------------------------------------
// Window
// ---------------------------------------------------------------------------

Window_Internal :: struct {
	exit_key:      Key,
	last_mouse_x:  i32,
	last_mouse_y:  i32,

	should_close: bool,
	raw_mouse:    bool,
	capture_mouse: bool,
	in_focus:     bool,
	mouse_inside: bool,
	mod:          Key_Mod,
	enabled_events: Event_Flags,
	flags:        Window_Flags,

	old_x, old_y, old_w, old_h: i32,
	old_borderless: bool,
	monitor:        ^Monitor,
	old_mode, new_mode: Monitor_Mode,
	mouse:          ^Mouse,
}

Window :: struct {
	src:      Window_Src,
	internal: Window_Internal,
	user_ptr: rawptr,
	next:     ^Window,
	x, y, w, h: i32,
}

// ---------------------------------------------------------------------------
// Context
// ---------------------------------------------------------------------------

Info :: struct {
	root: ^Window,
	cur:  ^Window,
	window_count: i32,

	hidden_mouse:  ^Mouse,
	standard_mice: [MOUSE_ICON_COUNT]^Mouse,

	debug_callback: Debug_Func,
	callbacks:      [EVENT_COUNT]Generic_Func,

	events:      [MAX_EVENTS]Event,
	event_bottom: i32,
	event_len:    i32,
	queue_events: bool,
	polled_events: bool,

	keycodes:     [256]Key,
	api_keycodes: [KEY_FINAL]u32,

	stop_check_events_flag: bool,

	clipboard: ^Data_Transfer,

	raw_mouse: bool,
	monitors: Monitors,
	window_state: Window_State,
	mouse_buttons: [MOUSE_FINAL]Key_State,
	keyboard:      [KEY_FINAL]Key_State,
	scroll_x, scroll_y: f32,
	vector_x, vector_y: f32,

	platform: Platform_Info,
}

static_info: Info
info: ^Info

// ---------------------------------------------------------------------------
// Allocation helpers
// ---------------------------------------------------------------------------

wind_alloc :: proc($T: typeid) -> ^T {
	return new(T)
}

wind_alloc_bytes :: proc(n: uint) -> [^]u8 {
	p, err := mem.alloc(int(n))
	if err != nil { return nil }
	return ([^]u8)(p)
}

wind_free :: proc(p: rawptr) {
	if p != nil { mem.free(p) }
}

// ---------------------------------------------------------------------------
// Context management
// ---------------------------------------------------------------------------

set_info :: proc(i: ^Info) { info = i }
get_info :: proc() -> ^Info { return info }

init :: proc(class_name: string = "wind", flags: Init_Flags = {}) -> i32 {
	return init_ptr(class_name, flags, &static_info)
}

init_ptr :: proc(class_name: string, flags: Init_Flags, i: ^Info) -> i32 {
	if i == info || i == nil { return 1 }

	set_info(i)
	i^ = {}

	platform_init_keycodes()

	out := platform_init(class_name, flags)
	if out != 0 {
		debug_callback(.Error, .Info_Global, "failed to initialize global context")
		platform_deinit()
		i^ = {}
		set_info(nil)
		return out
	}

	for icon in Mouse_Icon {
		if icon == .Count { continue }
		i.standard_mice[u8(icon)] = create_mouse_standard(icon)
	}

	poll_monitors()

	debug_callback(.Info, .Info_Global, "global context initialized")
	return out
}

deinit_ptr :: proc(i: ^Info) {
	set_info(i)
	deinit()
}

alloc :: proc(size: uint) -> rawptr {
	p, err := mem.alloc(int(size))
	if err != nil { return nil }
	return p
}

free :: proc(ptr: rawptr) { wind_free(ptr) }

sizeof_info :: proc() -> uint { return uint(size_of(Info)) }
sizeof_window :: proc() -> uint { return uint(size_of(Window)) }
sizeof_window_src :: proc() -> uint { return uint(size_of(Window_Src)) }
sizeof_native_image :: proc() -> uint { return uint(size_of(Native_Image)) }
sizeof_surface :: proc() -> uint { return uint(size_of(Surface)) }

deinit :: proc() {
	if info == nil { return }

	for icon in Mouse_Icon {
		if icon == .Count { continue }
		if info.standard_mice[u8(icon)] != nil {
			free_mouse(info.standard_mice[u8(icon)])
		}
	}

	free_monitors()
	debug_callback(.Info, .Info_Global, "global context deinitialized")
	platform_deinit()

	info.root = nil
	info.cur = nil
	info.window_count = 0
	set_info(nil)
}

// ---------------------------------------------------------------------------
// Debug
// ---------------------------------------------------------------------------

debug_callback :: proc(type: Debug_Type, code: Error_Code, msg: cstring) {
	di := Debug_Info{type = type, code = code, msg = msg}
	if info != nil && info.debug_callback != nil {
		info.debug_callback(&di)
	}

	if DEBUG {
		label := "wind INFO"
		switch type {
		case .Error:   label = "wind DEBUG"
		case .Warning: label = "wind WARNING"
		case .Info:
		}
		fmt.eprintfln("%s (%d %d): %s", label, type, code, string(msg))
	}
}

set_debug_callback :: proc(func: Debug_Func) -> Debug_Func {
	prev := info.debug_callback
	info.debug_callback = func
	return prev
}

// ---------------------------------------------------------------------------
// Callbacks
// ---------------------------------------------------------------------------

set_event_callback :: proc(type: Event_Type, func: Generic_Func) -> Generic_Func {
	old := info.callbacks[int(type)]
	info.callbacks[int(type)] = func
	return old
}

set_dual_event_callback :: proc(type: Event_Type, func: Generic_Func, first, second: ^Generic_Func) {
	f1 := set_event_callback(type, func)
	f2 := set_event_callback(Event_Type(u8(type) + 1), func)
	if first != nil { first^ = f1 }
	if second != nil { second^ = f2 }
}

set_all_event_callbacks :: proc(func: Generic_Func, callbacks: ^Callbacks) {
	for t in 1 ..< int(Event_Type.Count) {
		if callbacks != nil { callbacks.arr[t] = info.callbacks[t] }
		info.callbacks[t] = func
	}
}

// ---------------------------------------------------------------------------
// Event queue
// ---------------------------------------------------------------------------

event_queue_push :: proc(event: ^Event) {
	if !info.queue_events { return }

	if info.event_len >= MAX_EVENTS {
		debug_callback(.Error, .Event_Queue, "Event queue limit 'MAX_EVENTS' reached; flushing")
		event_queue_flush()
		return
	}

	top := (info.event_bottom + info.event_len) % MAX_EVENTS
	info.event_len += 1
	info.events[top] = event^
}

event_queue_push_and_call :: proc(event: ^Event) {
	if info.callbacks[int(event.type)] != nil {
		info.callbacks[int(event.type)](event)
	}
	event_queue_push(event)
}

event_queue_pop :: proc() -> ^Event {
	if info.event_len == 0 { return nil }

	ev := &info.events[info.event_bottom]
	info.event_len -= 1
	info.event_bottom = (info.event_bottom + 1) % MAX_EVENTS
	return ev
}

event_queue_flush :: proc() { info.event_len = 0 }

set_queue_events :: proc(queue: bool) { info.queue_events = queue }

set_build_dnd :: proc(allow: bool) { info.platform.dnd_build = allow }

check_event :: proc(event: ^Event) -> bool {
	if info.event_len == 0 && !info.polled_events {
		info.queue_events = true
		poll_events()
		info.polled_events = true
	}

	if !check_queued_event(event) {
		info.polled_events = false
		return false
	}
	return true
}

check_queued_event :: proc(event: ^Event) -> bool {
	info.queue_events = true
	ev := event_queue_pop()
	if ev != nil {
		event^ = ev^
		return true
	}
	return false
}

/// Pops the first queued event for `win`, rotating events for other windows
/// to the back of the queue.
window_event_queue_pop :: proc(win: ^Window) -> ^Event {
	info.queue_events = true
	n := info.event_len
	for _ in 0 ..< n {
		ev := event_queue_pop()
		if ev == nil { return nil }
		if ev.win == win { return ev }
		event_queue_push(ev)
	}
	return nil
}

// ---------------------------------------------------------------------------
// Input state
// ---------------------------------------------------------------------------

is_key_down :: proc(key: Key) -> bool {
	return info.keyboard[u16(key) % KEY_FINAL].current
}

is_key_pressed :: proc(key: Key) -> bool {
	s := info.keyboard[u16(key) % KEY_FINAL]
	return s.current && !s.prev
}

is_key_released :: proc(key: Key) -> bool {
	s := info.keyboard[u16(key) % KEY_FINAL]
	return !s.current && s.prev
}

is_mouse_down :: proc(button: Mouse_Button) -> bool {
	return info.mouse_buttons[u8(button) % MOUSE_FINAL].current
}

is_mouse_pressed :: proc(button: Mouse_Button) -> bool {
	s := info.mouse_buttons[u8(button) % MOUSE_FINAL]
	return s.current && !s.prev
}

is_mouse_released :: proc(button: Mouse_Button) -> bool {
	s := info.mouse_buttons[u8(button) % MOUSE_FINAL]
	return !s.current && s.prev
}

get_mouse_scroll :: proc(x, y: ^f32) {
	if x != nil { x^ = info.scroll_x }
	if y != nil { y^ = info.scroll_y }
}

get_mouse_vector :: proc(x, y: ^f32) {
	if x != nil { x^ = info.vector_x }
	if y != nil { y^ = info.vector_y }
}

reset_prev_state :: proc() {
	for i in int(Key.Space) ..< KEY_FINAL {
		info.keyboard[i].prev = info.keyboard[i].current
	}
	for i in 0 ..< MOUSE_FINAL {
		info.mouse_buttons[i].prev = info.mouse_buttons[i].current
	}
	info.scroll_x = 0
	info.scroll_y = 0
	info.vector_x = 0
	info.vector_y = 0
	info.window_state = {}

	node := info.platform.dnd_root
	for node != nil {
		next := node.next
		wind_free(node)
		node = next
	}
	info.platform.dnd_root = nil
	info.platform.dnd_cur = nil
}

reset_key :: proc() {
	for i in 0 ..< KEY_FINAL {
		info.keyboard[i] = {}
	}
}

api_key_to_wind :: proc(keycode: u32) -> Key {
	if keycode >= len(info.keycodes) { return .Null }
	return info.keycodes[keycode]
}

wind_to_api_key :: proc(key: Key) -> u32 {
	k := u16(key)
	if k >= KEY_FINAL { return 0 }
	return info.api_keycodes[k]
}

// ---------------------------------------------------------------------------
// Event callbacks (common, platform-independent)
// ---------------------------------------------------------------------------

window_maximized_callback :: proc(win: ^Window, x, y, w, h: i32) {
	win.internal.flags += {.Maximize}
	win.x, win.y, win.w, win.h = x, y, w, h
	if .Window_Maximized not_in win.internal.enabled_events { return }

	e: Event
	e.type = .Window_Maximized
	e.update = {x = x, y = y, w = w, h = h}
	e.win = win
	event_queue_push_and_call(&e)
}

window_minimized_callback :: proc(win: ^Window) {
	win.internal.flags += {.Minimize}
	if .Window_Minimized not_in win.internal.enabled_events { return }

	e: Event
	e.type = .Window_Minimized
	e.update = {x = win.x, y = win.y, w = win.w, h = win.h}
	e.win = win
	event_queue_push_and_call(&e)
}

window_restored_callback :: proc(win: ^Window, x, y, w, h: i32) {
	win.internal.flags -= {.Minimize}
	win.x, win.y, win.w, win.h = x, y, w, h
	if !window_is_maximized(win) { win.internal.flags -= {.Maximize} }
	if .Window_Restored not_in win.internal.enabled_events { return }

	e: Event
	e.type = .Window_Restored
	e.update = {x = x, y = y, w = w, h = h}
	e.win = win
	event_queue_push_and_call(&e)
}

window_moved_callback :: proc(win: ^Window, x, y: i32) {
	win.x, win.y = x, y
	if .Window_Moved not_in win.internal.enabled_events { return }

	e: Event
	e.type = .Window_Moved
	e.update = {x = x, y = y, w = win.w, h = win.h}
	e.win = win
	event_queue_push_and_call(&e)
}

window_resized_callback :: proc(win: ^Window, w, h: i32) {
	win.w, win.h = w, h
	if .Window_Resized not_in win.internal.enabled_events { return }

	e: Event
	e.type = .Window_Resized
	e.update = {x = win.x, y = win.y, w = w, h = h}
	e.win = win
	event_queue_push_and_call(&e)
}

window_close_callback :: proc(win: ^Window) {
	win.internal.should_close = true
	e: Event
	e.type = .Window_Close
	e.win = win
	event_queue_push_and_call(&e)
}

mouse_motion_callback :: proc(win: ^Window, x, y: i32) {
	win.internal.last_mouse_x = x
	win.internal.last_mouse_y = y
	if .Mouse_Motion not_in win.internal.enabled_events { return }

	e: Event
	e.type = .Mouse_Motion
	e.mouse = {x = x, y = y, in_window = win.internal.mouse_inside}
	e.win = win
	event_queue_push_and_call(&e)
}

raw_motion_callback :: proc(win: ^Window, x, y: f32) {
	info.vector_x, info.vector_y = x, y
	if .Mouse_Raw_Motion not_in win.internal.enabled_events { return }

	e: Event
	e.type = .Mouse_Raw_Motion
	e.delta = {x = x, y = y}
	e.win = win
	event_queue_push_and_call(&e)
}

window_refresh_callback :: proc(win: ^Window, x, y, w, h: i32) {
	if .Window_Refresh not_in win.internal.enabled_events { return }

	e: Event
	e.type = .Window_Refresh
	e.update = {x = x, y = y, w = w, h = h}
	e.win = win
	event_queue_push_and_call(&e)
}

window_focus_callback :: proc(win: ^Window, in_focus: bool) {
	win.internal.in_focus = in_focus

	if win.internal.capture_mouse {
		window_capture_mouse(win, in_focus)
	}

	e: Event
	e.win = win
	e.focus = {state = in_focus}

	if in_focus {
		e.type = .Window_Focus_In
	} else {
		for key in int(Key.Space) ..< KEY_FINAL {
			if !is_key_down(Key(key)) { continue }
			info.keyboard[key].current = false
			if .Key_Released in win.internal.enabled_events {
				key_callback(win, Key(key), win.internal.mod, false, false)
			}
		}
		reset_key()
		e.type = .Window_Focus_Out
	}

	event_queue_push_and_call(&e)
}

mouse_notify_callback :: proc(win: ^Window, x, y: i32, status: bool) {
	win.internal.mouse_inside = status
	info.window_state.win = win
	win.internal.last_mouse_x = x
	win.internal.last_mouse_y = y

	e: Event
	e.win = win
	e.mouse = {x = x, y = y, in_window = status}

	if status {
		if .Mouse_Enter not_in win.internal.enabled_events { return }
		info.window_state.mouse_enter = true
		info.window_state.win = win
		e.type = .Mouse_Enter
	} else {
		if .Mouse_Leave not_in win.internal.enabled_events { return }
		info.window_state.win_leave = win
		info.window_state.mouse_leave = true
		e.type = .Mouse_Leave
	}

	event_queue_push_and_call(&e)
}

data_drop_callback :: proc(win: ^Window, data: cstring, length: uint, data_type: Data_Transfer_Type) {
	if .Data_Drop not_in win.internal.enabled_events || .Allow_DND not_in win.internal.flags { return }

	info.window_state.win = win
	info.window_state.data_drop = true
	info.window_state.data_length = length

	node := Data_Drop_Node{data = data, length = length, data_type = data_type}

	e: Event
	e.type = .Data_Drop
	e.drop = {value = &node}
	e.win = win

	if info.callbacks[int(e.type)] != nil {
		info.callbacks[int(e.type)](&e)
	}

	if info.queue_events || info.platform.dnd_build {
		if info.platform.dnd_root == nil {
			info.platform.dnd_root = wind_alloc(Data_Drop_Node)
			info.platform.dnd_cur = info.platform.dnd_root
		} else if info.platform.dnd_cur != nil {
			info.platform.dnd_cur.next = wind_alloc(Data_Drop_Node)
			info.platform.dnd_cur = info.platform.dnd_cur.next
		}

		mem := wind_alloc_bytes(length)
		for i in 0 ..< int(length) { mem[i] = ([^]u8)(data)[i] }
		node.data = cstring(mem)
		info.platform.dnd_cur^ = node
		e.drop.value = info.platform.dnd_cur
		event_queue_push(&e)
	}
}

data_drag_callback :: proc(win: ^Window, data_type: Data_Transfer_Type, action: Dnd_Action_Type, x, y: i32) {
	if .Data_Drag not_in win.internal.enabled_events || .Allow_DND not_in win.internal.flags { return }

	info.window_state.win = win
	info.window_state.data_dragging = true
	info.window_state.drop_x, info.window_state.drop_y = x, y

	e: Event
	e.type = .Data_Drag
	e.drag = {x = x, y = y, action = action, data_type = data_type}
	e.win = win
	event_queue_push_and_call(&e)
}

key_char_callback :: proc(win: ^Window, codepoint: u32) {
	if .Key_Char not_in win.internal.enabled_events { return }

	e: Event
	e.type = .Key_Char
	e.key_char = {value = codepoint}
	e.win = win
	event_queue_push_and_call(&e)
}

key_callback :: proc(win: ^Window, key: Key, mod: Key_Mod, repeat: bool, state: bool) {
	e: Event

	if state {
		if .Key_Pressed not_in win.internal.enabled_events { return }
		e.type = .Key_Pressed
	} else {
		if .Key_Released not_in win.internal.enabled_events { return }
		e.type = .Key_Released
	}

	k := u16(key) % KEY_FINAL
	info.keyboard[k].prev = info.keyboard[k].current
	info.keyboard[k].current = state

	e.key = {value = key, repeat = repeat, mod = mod, state = state}
	e.win = win
	event_queue_push_and_call(&e)
}

mouse_button_callback :: proc(win: ^Window, button: Mouse_Button, press: bool) {
	e: Event

	if press {
		if .Mouse_Button_Pressed not_in win.internal.enabled_events { return }
		e.type = .Mouse_Button_Pressed
	} else {
		if .Mouse_Button_Released not_in win.internal.enabled_events { return }
		e.type = .Mouse_Button_Released
	}

	b := u8(button) % MOUSE_FINAL
	info.mouse_buttons[b].prev = info.mouse_buttons[b].current
	info.mouse_buttons[b].current = press

	e.button = {value = button, state = press}
	e.win = win
	event_queue_push_and_call(&e)
}

mouse_scroll_callback :: proc(win: ^Window, x, y: f32) {
	if .Mouse_Scroll not_in win.internal.enabled_events { return }
	info.scroll_x, info.scroll_y = x, y

	e: Event
	e.type = .Mouse_Scroll
	e.delta = {x = x, y = y}
	e.win = win
	event_queue_push_and_call(&e)
}

scale_updated_callback :: proc(win: ^Window, scale_x, scale_y: f32) {
	if .Scale_Updated not_in win.internal.enabled_events { return }

	e: Event
	e.type = .Scale_Updated
	e.scale = {x = scale_x, y = scale_y}
	e.win = win
	event_queue_push_and_call(&e)
}

monitor_callback :: proc(win: ^Window, monitor: ^Monitor, connected: bool) {
	if win != nil {
		if connected && .Monitor_Connected not_in win.internal.enabled_events { return }
		if !connected && .Monitor_Disconnected not_in win.internal.enabled_events { return }
	}

	e: Event
	e.type = connected ? .Monitor_Connected : .Monitor_Disconnected
	e.monitor = {monitor = monitor, state = connected}
	e.win = win
	event_queue_push_and_call(&e)
}
