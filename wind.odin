// Package wind is a native Odin windowing library.
package wind

import "core:fmt"
import "core:mem"
import "core:time"

// ---------------------------------------------------------------------------
// Constants
// ---------------------------------------------------------------------------

MAX_EVENTS :: #config(WIND_MAX_EVENTS, 32)
PREALLOCATED_MONITORS :: #config(WIND_PREALLOCATED_MONITORS, 0)
DEBUG :: #config(WIND_DEBUG, false)

WIND_GAME_ACTIVITY :: #config(WIND_GAME_ACTIVITY, false)

@(private)
KEY_FINAL :: 256
@(private)
MOUSE_FINAL :: 8
@(private)
MOUSE_ICON_COUNT :: 21
@(private)
EVENT_COUNT :: int(Event_Type.Count)

// ---------------------------------------------------------------------------
// Basic types
// ---------------------------------------------------------------------------

/// Opaque handle to a platform mouse cursor.
Cursor :: distinct uintptr

/// Callback for debug messages.
Debug_Callback :: proc(message: Debug_Message)

/// Callback for any event.
Event_Callback :: proc(event: Event)

/// Converts raw image data between two pixel layouts.
Image_Convert_Func :: proc(
	dest: []u8,
	src: []u8,
	src_layout: Color_Layout,
	dest_layout: Color_Layout,
	count: uint,
)

/// Color layout descriptor used when converting image data.
Color_Layout :: struct {
	r, g, b, a: i32,
	channels:   u32,
}

/// Rectangle in window coordinates.
Rect :: struct {
	x, y, w, h: i32,
}

// ---------------------------------------------------------------------------
// Enums
// ---------------------------------------------------------------------------

Init_Flag :: enum u8 {
	OpenGL, // load native OpenGL
	EGL, // load EGL
	Vulkan, // load Vulkan
	X11, // force X11 over Wayland
	LibDecor, // attempt to load libdecor
}
Init_Flags :: bit_set[Init_Flag;u8]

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
	None = 0,
	Escape = 0x1B,
	Backtick = '`',
	Num_0 = '0',
	Num_1 = '1',
	Num_2 = '2',
	Num_3 = '3',
	Num_4 = '4',
	Num_5 = '5',
	Num_6 = '6',
	Num_7 = '7',
	Num_8 = '8',
	Num_9 = '9',
	Minus = '-',
	Equal = '=',
	BackSpace = '\b',
	Tab = '\t',
	Space = ' ',
	A = 'a',
	B = 'b',
	C = 'c',
	D = 'd',
	E = 'e',
	F = 'f',
	G = 'g',
	H = 'h',
	I = 'i',
	J = 'j',
	K = 'k',
	L = 'l',
	M = 'm',
	N = 'n',
	O = 'o',
	P = 'p',
	Q = 'q',
	R = 'r',
	S = 's',
	T = 't',
	U = 'u',
	V = 'v',
	W = 'w',
	X = 'x',
	Y = 'y',
	Z = 'z',
	Period = '.',
	Comma = ',',
	Slash = '/',
	Bracket = '[',
	CloseBracket = ']',
	Semicolon = ';',
	Apostrophe = '\'',
	BackSlash = '\\',
	Return = '\n',
	Delete = 127,
	F1,
	F2,
	F3,
	F4,
	F5,
	F6,
	F7,
	F8,
	F9,
	F10,
	F11,
	F12,
	F13,
	F14,
	F15,
	F16,
	F17,
	F18,
	F19,
	F20,
	F21,
	F22,
	F23,
	F24,
	F25,
	CapsLock,
	ShiftL,
	ControlL,
	AltL,
	SuperL,
	ShiftR,
	ControlR,
	AltR,
	SuperR,
	Up,
	Down,
	Left,
	Right,
	Insert,
	Menu,
	End,
	Home,
	PageUp,
	PageDown,
	NumLock,
	PadSlash,
	PadMultiply,
	PadPlus,
	PadMinus,
	PadEqual,
	Pad1,
	Pad2,
	Pad3,
	Pad4,
	Pad5,
	Pad6,
	Pad7,
	Pad8,
	Pad9,
	Pad0,
	PadPeriod,
	PadReturn,
	ScrollLock,
	PrintScreen,
	Pause,
	World1,
	World2,
	Count,
}

Mouse_Button :: enum u8 {
	Left,
	Middle,
	Right,
	Misc1,
	Misc2,
	Misc3,
	Misc4,
	Misc5,
	Count,
}

Touch_Action :: enum u8 {
	Down,
	Move,
	Up,
	Cancel,
}

Pen_Action :: enum u8 {
	Down,
	Move,
	Up,
	Cancel,
	Proximity_In,
	Proximity_Out,
}

Pen_Tool :: enum u8 {
	Pen,
	Eraser,
	Brush,
	Pencil,
	Airbrush,
	Mouse,
	Finger,
}

Gamepad_Button :: enum u8 {
	A,
	B,
	X,
	Y,
	Back,
	Guide,
	Start,
	Left_Thumb,
	Right_Thumb,
	Left_Shoulder,
	Right_Shoulder,
	DPad_Up,
	DPad_Down,
	DPad_Left,
	DPad_Right,
	Count,
}

Gamepad_Buttons :: bit_set[Gamepad_Button;u16]

Gamepad_Axis :: enum u8 {
	Left_X,
	Left_Y,
	Right_X,
	Right_Y,
	Left_Trigger,
	Right_Trigger,
	Count,
}

Gamepad_State :: struct {
	buttons:                     Gamepad_Buttons,
	left_x, left_y:              f32,
	right_x, right_y:            f32,
	left_trigger, right_trigger: f32,
	connected:                   bool,
}

@(private)
Gamepad_Vibration_State :: struct {
	deadline: time.Tick,
	active:   bool,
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
Key_Modifiers :: bit_set[Modifier;u8]

DND_Action :: enum u8 {
	None,
	Enter,
	Move,
	Exit,
}

Transfer_Type :: enum u8 {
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
	Touch_Down,
	Touch_Move,
	Touch_Up,
	Touch_Cancel,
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
	Gamepad_Button_Pressed,
	Gamepad_Button_Released,
	Gamepad_Axis_Moved,
	Gamepad_Connected,
	Gamepad_Disconnected,
	Low_Memory,
	Pen_Down,
	Pen_Move,
	Pen_Up,
	Pen_Cancel,
	Pen_Proximity_In,
	Pen_Proximity_Out,
	Count,
}
Event_Flags :: bit_set[Event_Type;u64]

ALL_EVENT_FLAGS :: Event_Flags {
	.Key_Pressed,
	.Key_Released,
	.Key_Char,
	.Mouse_Button_Pressed,
	.Mouse_Button_Released,
	.Mouse_Scroll,
	.Mouse_Motion,
	.Mouse_Raw_Motion,
	.Mouse_Enter,
	.Mouse_Leave,
	.Touch_Down,
	.Touch_Move,
	.Touch_Up,
	.Touch_Cancel,
	.Window_Moved,
	.Window_Resized,
	.Window_Focus_In,
	.Window_Focus_Out,
	.Window_Refresh,
	.Window_Close,
	.Window_Maximized,
	.Window_Minimized,
	.Window_Restored,
	.Data_Drop,
	.Data_Drag,
	.Scale_Updated,
	.Monitor_Connected,
	.Monitor_Disconnected,
	.Gamepad_Button_Pressed,
	.Gamepad_Button_Released,
	.Gamepad_Axis_Moved,
	.Gamepad_Connected,
	.Gamepad_Disconnected,
	.Low_Memory,
	.Pen_Down,
	.Pen_Move,
	.Pen_Up,
	.Pen_Cancel,
	.Pen_Proximity_In,
	.Pen_Proximity_Out,
}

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
Window_Flags :: bit_set[Window_Flag;u32]

Icon :: enum u8 {
	Taskbar,
	Window,
	Both,
}
Icon_Flags :: bit_set[Icon;u8]

Cursor_Shape :: enum u8 {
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

Debug_Level :: enum u8 {
	Error,
	Warning,
	Info,
}

Error :: enum u8 {
	None,
	Out_Of_Memory,
	OpenGL,
	EGL,
	Vulkan,
	X11,
	Wayland,
	DirectX,
	IOKit,
	Clipboard,
	Library_Load,
	Buffer,
	Metal,
	ObjC_Runtime,
	Platform,
	Event_Queue,
	Not_Initialized,
}

Mode_Request :: enum u8 {
	Scale,
	Refresh,
	RGB,
	All,
}
Mode_Requests :: bit_set[Mode_Request;u8]

// ---------------------------------------------------------------------------
// Data structures
// ---------------------------------------------------------------------------

Gamma_Ramp :: struct {
	red:   []u16,
	green: []u16,
	blue:  []u16,
}

Monitor_Mode :: struct {
	w, h:             i32,
	refresh_rate:     f32,
	red, blue, green: u8,
	src:              rawptr,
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
	x, y:             i32,
	name:             [128]u8,
	scale_x, scale_y: f32,
	pixel_ratio:      f32,
	phys_w, phys_h:   f32,
	mode:             Monitor_Mode,
	user_ptr:         rawptr,
	node:             ^Monitor_Node,
}

Monitors :: struct {
	list:    Monitor_List,
	count:   int,
	primary: ^Monitor_Node,
}

Transfer_Data :: struct {
	data: []u8,
	type: Transfer_Type,
}

Drop_Data :: struct {
	data: []u8,
	type: Transfer_Type,
	next: ^Drop_Data,
}

@(private)
clone_transfer_data :: proc(data: Transfer_Data) -> Transfer_Data {
	out := Transfer_Data {
		type = data.type,
	}
	if len(data.data) > 0 {
		out.data = make([]u8, len(data.data))
		copy(out.data, data.data)
	}
	return out
}

@(private)
destroy_transfer_data :: proc(data: Transfer_Data) {
	delete(data.data)
}

Debug_Message :: struct {
	level:   Debug_Level,
	code:    Error,
	message: string,
}

Key_State :: struct {
	current: bool,
	prev:    bool,
}

Window_State :: struct {
	mouse_enter:    bool,
	data_dragging:  bool,
	data_drop:      bool,
	data_length:    uint,
	drop_x, drop_y: i32,
	win:            ^Window,
	mouse_leave:    bool,
	win_leave:      ^Window,
}

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

Event_Header :: struct {
	window: ^Window,
}

Key_Event :: struct {
	using header: Event_Header,
	key:          Key,
	modifiers:    Key_Modifiers,
	repeat:       bool,
	pressed:      bool,
}

Key_Char_Event :: struct {
	using header: Event_Header,
	codepoint:    u32,
}

Mouse_Button_Event :: struct {
	using header: Event_Header,
	button:       Mouse_Button,
	pressed:      bool,
}

Mouse_Scroll_Event :: struct {
	using header: Event_Header,
	dx, dy:       f32,
}

Mouse_Motion_Event :: struct {
	using header: Event_Header,
	x, y:         i32,
	inside:       bool,
}

Mouse_Raw_Motion_Event :: struct {
	using header: Event_Header,
	dx, dy:       f32,
}

Mouse_Enter_Event :: struct {
	using header: Event_Header,
	x, y:         i32,
}

Mouse_Leave_Event :: struct {
	using header: Event_Header,
}

Touch_Event :: struct {
	using header: Event_Header,
	id:           u32,
	x, y:         i32,
	pressure:     f32,
	action:       Touch_Action,
}

/// tilt_x/tilt_y are degrees (-90..90); positive = pen top leaning toward +x/+y.
/// id is stable per pen tool (X11: per device name; identically-named pens alias).
Pen_Event :: struct {
	using header: Event_Header,
	id:           u32,
	x, y:         i32,
	pressure:     f32,
	tilt_x:       f32,
	tilt_y:       f32,
	rotation:     f32,
	tool:         Pen_Tool,
	down:         bool,
	action:       Pen_Action,
}

Window_Update_Event :: struct {
	using header: Event_Header,
	type:         Event_Type,
	rect:         Rect,
}

Window_Focus_Event :: struct {
	using header: Event_Header,
	focused:      bool,
}

Window_Close_Event :: struct {
	using header: Event_Header,
}

Window_Minimized_Event :: struct {
	using header: Event_Header,
}

Data_Drop_Event :: struct {
	using header: Event_Header,
	data:         ^Drop_Data,
}

Data_Drag_Event :: struct {
	using header: Event_Header,
	x, y:         i32,
	action:       DND_Action,
	data_type:    Transfer_Type,
}

Scale_Event :: struct {
	using header: Event_Header,
	x, y:         f32,
}

Monitor_Event :: struct {
	using header: Event_Header,
	monitor:      ^Monitor,
	connected:    bool,
}

Gamepad_Button_Event :: struct {
	using header: Event_Header,
	index:        int,
	button:       Gamepad_Button,
	pressed:      bool,
}

Gamepad_Axis_Event :: struct {
	using header: Event_Header,
	index:        int,
	axis:         Gamepad_Axis,
	value:        f32,
}

Gamepad_Connection_Event :: struct {
	using header: Event_Header,
	index:        int,
	connected:    bool,
}

/// The OS is reporting low memory; release caches/resources. Edge-triggered:
/// emitted once per low-memory episode, not continuously.
Low_Memory_Event :: struct {
	using header: Event_Header,
}

/// A single window event. Match it with `switch event in e`.
Event :: union {
	Key_Event,
	Key_Char_Event,
	Mouse_Button_Event,
	Mouse_Scroll_Event,
	Mouse_Motion_Event,
	Mouse_Raw_Motion_Event,
	Mouse_Enter_Event,
	Mouse_Leave_Event,
	Touch_Event,
	Pen_Event,
	Window_Update_Event,
	Window_Focus_Event,
	Window_Close_Event,
	Window_Minimized_Event,
	Data_Drop_Event,
	Data_Drag_Event,
	Scale_Event,
	Monitor_Event,
	Gamepad_Button_Event,
	Gamepad_Axis_Event,
	Gamepad_Connection_Event,
	Low_Memory_Event,
}

@(require_results)
event_type :: proc(event: Event) -> Event_Type {
	switch e in event {
	case Key_Event:
		return .Key_Pressed if e.pressed else .Key_Released
	case Key_Char_Event:
		return .Key_Char
	case Mouse_Button_Event:
		return .Mouse_Button_Pressed if e.pressed else .Mouse_Button_Released
	case Mouse_Scroll_Event:
		return .Mouse_Scroll
	case Mouse_Motion_Event:
		return .Mouse_Motion
	case Mouse_Raw_Motion_Event:
		return .Mouse_Raw_Motion
	case Mouse_Enter_Event:
		return .Mouse_Enter
	case Mouse_Leave_Event:
		return .Mouse_Leave
	case Touch_Event:
		switch e.action {
		case .Down:
			return .Touch_Down
		case .Move:
			return .Touch_Move
		case .Up:
			return .Touch_Up
		case .Cancel:
			return .Touch_Cancel
		}
	case Pen_Event:
		switch e.action {
		case .Down:
			return .Pen_Down
		case .Move:
			return .Pen_Move
		case .Up:
			return .Pen_Up
		case .Cancel:
			return .Pen_Cancel
		case .Proximity_In:
			return .Pen_Proximity_In
		case .Proximity_Out:
			return .Pen_Proximity_Out
		}
	case Window_Update_Event:
		return e.type
	case Window_Focus_Event:
		return .Window_Focus_In if e.focused else .Window_Focus_Out
	case Window_Close_Event:
		return .Window_Close
	case Window_Minimized_Event:
		return .Window_Minimized
	case Data_Drop_Event:
		return .Data_Drop
	case Data_Drag_Event:
		return .Data_Drag
	case Scale_Event:
		return .Scale_Updated
	case Monitor_Event:
		return .Monitor_Connected if e.connected else .Monitor_Disconnected
	case Gamepad_Button_Event:
		return .Gamepad_Button_Pressed if e.pressed else .Gamepad_Button_Released
	case Gamepad_Axis_Event:
		return .Gamepad_Axis_Moved
	case Gamepad_Connection_Event:
		return .Gamepad_Connected if e.connected else .Gamepad_Disconnected
	case Low_Memory_Event:
		return .Low_Memory
	case nil:
		return .None
	}
	return .None
}

@(require_results)
event_window :: proc(event: Event) -> ^Window {
	switch e in event {
	case Key_Event:
		return e.window
	case Key_Char_Event:
		return e.window
	case Mouse_Button_Event:
		return e.window
	case Mouse_Scroll_Event:
		return e.window
	case Mouse_Motion_Event:
		return e.window
	case Mouse_Raw_Motion_Event:
		return e.window
	case Mouse_Enter_Event:
		return e.window
	case Mouse_Leave_Event:
		return e.window
	case Touch_Event:
		return e.window
	case Pen_Event:
		return e.window
	case Window_Update_Event:
		return e.window
	case Window_Focus_Event:
		return e.window
	case Window_Close_Event:
		return e.window
	case Window_Minimized_Event:
		return e.window
	case Data_Drop_Event:
		return e.window
	case Data_Drag_Event:
		return e.window
	case Scale_Event:
		return e.window
	case Monitor_Event:
		return e.window
	case Gamepad_Button_Event:
		return e.window
	case Gamepad_Axis_Event:
		return e.window
	case Gamepad_Connection_Event:
		return e.window
	case Low_Memory_Event:
		return e.window
	case nil:
	}
	return nil
}

// ---------------------------------------------------------------------------
// Window
// ---------------------------------------------------------------------------

Window_Internal :: struct {
	exit_key:                   Key,
	last_mouse_x:               i32,
	last_mouse_y:               i32,
	should_close:               bool,
	raw_mouse:                  bool,
	capture_mouse:              bool,
	in_focus:                   bool,
	mouse_inside:               bool,
	mod:                        Key_Modifiers,
	enabled_events:             Event_Flags,
	flags:                      Window_Flags,
	old_x, old_y, old_w, old_h: i32,
	old_borderless:             bool,
	monitor:                    ^Monitor,
	old_mode, new_mode:         Monitor_Mode,
	mouse:                      ^Cursor,
}

Window :: struct {
	x, y, w, h: i32,
	user_data:  rawptr,
	src:        Window_Src,
	internal:   Window_Internal,
	next:       ^Window,
}

// ---------------------------------------------------------------------------
// Context
// ---------------------------------------------------------------------------

@(private)
Info :: struct {
	root:                   ^Window,
	cur:                    ^Window,
	window_count:           i32,
	hidden_cursor:          ^Cursor,
	standard_cursors:       [MOUSE_ICON_COUNT]^Cursor,
	debug_callback:         Debug_Callback,
	callbacks:              [EVENT_COUNT]Event_Callback,
	events:                 [MAX_EVENTS]Event,
	event_bottom:           i32,
	event_len:              i32,
	queue_events:           bool,
	polled_events:          bool,
	keycodes:               map[u32]Key,
	api_keycodes:           map[Key]u32,
	stop_check_events_flag: bool,
	raw_mouse:              bool,
	monitors:               Monitors,
	window_state:           Window_State,
	mouse_buttons:          [MOUSE_FINAL]Key_State,
	keyboard:               [KEY_FINAL]Key_State,
	gamepad_prev:           [16]Gamepad_State,
	gamepad_vibration:      [16]Gamepad_Vibration_State,
	scroll_x, scroll_y:     f32,
	vector_x, vector_y:     f32,
	platform:               Platform_Info,
}

@(private)
static_info: Info
@(private)
info: ^Info

@(private)
_alloc_bytes :: proc(n: uint) -> [^]u8 {
	p, err := mem.alloc(int(n))
	if err != nil {return nil}
	return ([^]u8)(p)
}

// ---------------------------------------------------------------------------
// Context management
// ---------------------------------------------------------------------------

init :: proc(class_name: string = "wind", flags: Init_Flags = {}) -> Error {
	if info != nil {return .Platform}

	info = &static_info
	info^ = {}

	platform_init_keycodes()

	if platform_init(class_name, flags) != 0 {
		debug_report(.Error, .Platform, "failed to initialize global context")
		platform_deinit()
		free_keycode_maps()
		info^ = {}
		info = nil
		return .Platform
	}

	for icon in Cursor_Shape {
		if icon == .Count {continue}
		info.standard_cursors[u8(icon)] = create_cursor_standard(icon)
	}

	poll_monitors()

	debug_report(.Info, .Platform, "global context initialized")
	return .None
}

destroy :: proc() {
	if info == nil {return}

	for icon in Cursor_Shape {
		if icon == .Count {continue}
		if info.standard_cursors[u8(icon)] != nil {
			free_cursor(info.standard_cursors[u8(icon)])
		}
	}

	stop_all_vibration()

	destroy_monitors()
	debug_report(.Info, .Platform, "global context deinitialized")
	platform_deinit()
	free_keycode_maps()

	info.root = nil
	info.cur = nil
	info.window_count = 0
	info = nil
}

// ---------------------------------------------------------------------------
// Debug
// ---------------------------------------------------------------------------

debug_report :: proc(level: Debug_Level, code: Error, message: string) {
	di := Debug_Message {
		level   = level,
		code    = code,
		message = message,
	}
	if info != nil && info.debug_callback != nil {
		info.debug_callback(di)
	}

	if DEBUG {
		label := "wind INFO"
		switch level {
		case .Error:
			label = "wind DEBUG"
		case .Warning:
			label = "wind WARNING"
		case .Info:
		}
		fmt.eprintfln("%s (%d %d): %s", label, level, code, message)
	}
}

set_debug_callback :: proc(callback: Debug_Callback) {
	info.debug_callback = callback
}

// ---------------------------------------------------------------------------
// Callbacks
// ---------------------------------------------------------------------------

set_event_callback :: proc(type: Event_Type, callback: Event_Callback) {
	info.callbacks[int(type)] = callback
}

@(require_results)
event_callback :: proc(type: Event_Type) -> Event_Callback {
	return info.callbacks[int(type)]
}

// ---------------------------------------------------------------------------
// Event queue
// ---------------------------------------------------------------------------

event_queue_push :: proc(event: Event) {
	if !info.queue_events || event == nil {return}

	if info.event_len >= MAX_EVENTS {
		debug_report(.Error, .Event_Queue, "Event queue limit 'MAX_EVENTS' reached; flushing")
		event_queue_flush()
		return
	}

	top := (info.event_bottom + info.event_len) % MAX_EVENTS
	info.event_len += 1
	info.events[top] = event
}

@(private)
event_queue_push_and_call :: proc(event: Event) {
	if cb := info.callbacks[int(event_type(event))]; cb != nil {
		cb(event)
	}
	event_queue_push(event)
}

@(require_results)
event_queue_pop :: proc() -> (event: Event, ok: bool) {
	if info.event_len == 0 {return nil, false}

	ev := info.events[info.event_bottom]
	info.event_len -= 1
	info.event_bottom = (info.event_bottom + 1) % MAX_EVENTS
	return ev, true
}

event_queue_flush :: proc() {info.event_len = 0}

set_queue_events :: proc(queue: bool) {info.queue_events = queue}

set_build_dnd :: proc(allow: bool) {info.platform.dnd_build = allow}

@(require_results)
check_event :: proc() -> (event: Event, ok: bool) {
	if info.event_len == 0 && !info.polled_events {
		info.queue_events = true
		poll_events()
		info.polled_events = true
	}

	event, ok = check_queued_event()
	if !ok {
		info.polled_events = false
	}
	return
}

@(require_results)
check_queued_event :: proc() -> (event: Event, ok: bool) {
	info.queue_events = true
	return event_queue_pop()
}

/// Pops the first queued event for `win`, rotating events for other windows
/// to the back of the queue.
@(private)
window_event_queue_pop :: proc(win: ^Window) -> (event: Event, ok: bool) {
	info.queue_events = true
	n := info.event_len
	for _ in 0 ..< n {
		ev, has := event_queue_pop()
		if !has {return nil, false}
		if event_window(ev) == win {return ev, true}
		event_queue_push(ev)
	}
	return nil, false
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

@(require_results)
mouse_scroll :: proc() -> (x, y: f32) {
	return info.scroll_x, info.scroll_y
}

@(require_results)
mouse_vector :: proc() -> (x, y: f32) {
	return info.vector_x, info.vector_y
}

// ---------------------------------------------------------------------------
// Gamepads
// ---------------------------------------------------------------------------

/// Number of gamepads currently connected. Button/axis/connection
/// changes also arrive as events during polling.
@(require_results)
gamepad_count :: proc() -> int {
	return platform_gamepad_count()
}

/// State of gamepad `index` (0-based), or `ok == false` if unavailable.
@(require_results)
gamepad_state :: proc(index: int) -> (state: Gamepad_State, ok: bool) {
	return platform_gamepad_state(index)
}

/// Whether gamepad `index` can vibrate (rumble motors present and
/// reachable through this platform's OS API). False for disconnected
/// pads and for platforms/controllers without rumble support.
@(require_results)
gamepad_supports_vibration :: proc(index: int) -> bool {
	if info == nil || index < 0 || index >= 16 {return false}
	return platform_gamepad_supports_vibration(index)
}

/// Vibrate gamepad `index` for `duration_ms` milliseconds.
///
/// `low` drives the strong (low-frequency, typically left-grip) motor and
/// `high` the weak (high-frequency, typically right-grip) motor; both are
/// clamped to 0..1. `duration_ms == 0`, or `low == high == 0`, stops any
/// vibration on the pad instead (same as `gamepad_stop_vibration`). A new
/// call replaces any vibration already playing, and the effect also stops
/// automatically once the duration elapses during event polling.
///
/// Returns false if the pad is unavailable or does not support vibration.
@(require_results)
gamepad_set_vibration :: proc(index: int, low, high: f32, duration_ms: u32) -> bool {
	if info == nil || index < 0 || index >= 16 {return false}
	lo := clamp(low, 0, 1)
	hi := clamp(high, 0, 1)
	if lo != lo {lo = 0}
	if hi != hi {hi = 0}
	if duration_ms == 0 || (lo == 0 && hi == 0) {
		return gamepad_stop_vibration(index)
	}
	if !platform_gamepad_set_vibration(index, lo, hi, duration_ms) {return false}
	info.gamepad_vibration[index] = {
		deadline = time.tick_add(time.tick_now(), time.Duration(duration_ms) * time.Millisecond),
		active = true,
	}
	return true
}

/// Stop any vibration playing on gamepad `index`.
/// Returns false if the pad is unavailable or does not support vibration.
@(require_results)
gamepad_stop_vibration :: proc(index: int) -> bool {
	if info == nil || index < 0 || index >= 16 {return false}
	info.gamepad_vibration[index].active = false
	return platform_gamepad_stop_vibration(index)
}

/// Vibrate the host device itself (e.g. an Android phone's built-in
/// vibrator, an iPhone's Taptic Engine, or `navigator.vibrate` on the
/// web) - as opposed to a gamepad's rumble motors. `strength` is
/// clamped to 0..1 and maps to the device's single amplitude channel
/// where one exists. `duration_ms == 0` stops instead of starting.
///
/// Returns false on platforms with no host vibrator (most desktops)
/// or when the platform rejects the request. Note Android apps need
/// the `android.permission.VIBRATE` manifest permission (the bundled
/// example manifests already declare it).
@(require_results)
vibrate :: proc(duration_ms: u32, strength: f32 = 1) -> bool {
	if info == nil {return false}
	if duration_ms == 0 {return stop_vibration()}
	s := clamp(strength, 0, 1)
	if s != s {s = 0}
	if s == 0 {return stop_vibration()}
	return platform_vibrate(duration_ms, s)
}

/// Stop any host-device vibration started by `vibrate`.
/// Returns false on platforms with no host vibrator.
@(require_results)
stop_vibration :: proc() -> bool {
	if info == nil {return false}
	return platform_stop_vibration()
}

@(private)
stop_all_vibration :: proc() {
	if info == nil {return}
	for index in 0 ..< 16 {
		if info.gamepad_vibration[index].active {
			info.gamepad_vibration[index].active = false
			platform_gamepad_stop_vibration(index)
		}
	}
}

@(private)
gamepad_button_callback :: proc(index: int, button: Gamepad_Button, pressed: bool) {
	typ := Event_Type.Gamepad_Button_Pressed if pressed else .Gamepad_Button_Released
	win := info.root
	if win != nil && typ not_in win.internal.enabled_events {return}
	event_queue_push_and_call(
		Gamepad_Button_Event {
			header = {window = win},
			index = index,
			button = button,
			pressed = pressed,
		},
	)
}

@(private)
gamepad_axis_callback :: proc(index: int, axis: Gamepad_Axis, value: f32) {
	win := info.root
	if win != nil && .Gamepad_Axis_Moved not_in win.internal.enabled_events {return}
	event_queue_push_and_call(
		Gamepad_Axis_Event{header = {window = win}, index = index, axis = axis, value = value},
	)
}

@(private)
gamepad_connection_callback :: proc(index: int, connected: bool) {
	typ := Event_Type.Gamepad_Connected if connected else .Gamepad_Disconnected
	win := info.root
	if win != nil && typ not_in win.internal.enabled_events {return}
	event_queue_push_and_call(
		Gamepad_Connection_Event{header = {window = win}, index = index, connected = connected},
	)
}

poll_gamepad_events :: proc() {
	if info == nil {return}
	count := clamp(platform_gamepad_count(), 0, 16)
	for index in 0 ..< 16 {
		if info.gamepad_vibration[index].active && time.tick_since(info.gamepad_vibration[index].deadline) >= 0 {
			info.gamepad_vibration[index].active = false
			platform_gamepad_stop_vibration(index)
		}
		cur: Gamepad_State
		has := index < count
		if has {
			cur, has = platform_gamepad_state(index)
		}
		prev := info.gamepad_prev[index]
		if has && cur.connected && !prev.connected {
			gamepad_connection_callback(index, true)
		} else if prev.connected && (!has || !cur.connected) {
			gamepad_connection_callback(index, false)
			info.gamepad_prev[index] = {}
			info.gamepad_vibration[index] = {}
			continue
		}
		if has && cur.connected {
			for button in Gamepad_Button {
				if button == .Count {continue}
				was := button in prev.buttons
				is_now := button in cur.buttons
				if was != is_now {gamepad_button_callback(index, button, is_now)}
			}
			check_axis := proc(index: int, axis: Gamepad_Axis, prev_v, cur_v: f32) {
				if abs(cur_v - prev_v) > 0.001 {gamepad_axis_callback(index, axis, cur_v)}
			}
			check_axis(index, .Left_X, prev.left_x, cur.left_x)
			check_axis(index, .Left_Y, prev.left_y, cur.left_y)
			check_axis(index, .Right_X, prev.right_x, cur.right_x)
			check_axis(index, .Right_Y, prev.right_y, cur.right_y)
			check_axis(index, .Left_Trigger, prev.left_trigger, cur.left_trigger)
			check_axis(index, .Right_Trigger, prev.right_trigger, cur.right_trigger)
		}
		if has {
			info.gamepad_prev[index] = cur
		} else {
			info.gamepad_prev[index] = {}
		}
	}
}

@(private)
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
		free(node)
		node = next
	}
	info.platform.dnd_root = nil
	info.platform.dnd_cur = nil
}

@(private)
reset_key :: proc() {
	for i in 0 ..< KEY_FINAL {
		info.keyboard[i] = {}
	}
}

@(private)
register_keycode :: proc(code: u32, key: Key) {
	if info == nil {return}
	if info.keycodes == nil {info.keycodes = make(map[u32]Key, 128)}
	if info.api_keycodes == nil {info.api_keycodes = make(map[Key]u32, 128)}
	info.keycodes[code] = key
	if cur, ok := info.api_keycodes[key]; !ok || code < cur {
		info.api_keycodes[key] = code
	}
}

@(private)
free_keycode_maps :: proc() {
	if info == nil {return}
	if info.keycodes != nil {delete(info.keycodes); info.keycodes = nil}
	if info.api_keycodes != nil {delete(info.api_keycodes); info.api_keycodes = nil}
}

@(require_results)
key_from_api :: proc(keycode: u32) -> Key {
	if info == nil {return .None}
	key, ok := info.keycodes[keycode]
	return ok ? key : .None
}

@(require_results)
key_to_api :: proc(key: Key) -> u32 {
	if info == nil {return 0}
	code, ok := info.api_keycodes[key]
	return ok ? code : 0
}

// ---------------------------------------------------------------------------
// Event callbacks (common, platform-independent)
// ---------------------------------------------------------------------------

window_maximized_callback :: proc(win: ^Window, x, y, w, h: i32) {
	win.internal.flags += {.Maximize}
	win.x, win.y, win.w, win.h = x, y, w, h
	if .Window_Maximized not_in win.internal.enabled_events {return}

	event_queue_push_and_call(
		Window_Update_Event {
			header = {window = win},
			type = .Window_Maximized,
			rect = {x, y, w, h},
		},
	)
}

window_minimized_callback :: proc(win: ^Window) {
	win.internal.flags += {.Minimize}
	if .Window_Minimized not_in win.internal.enabled_events {return}

	event_queue_push_and_call(Window_Minimized_Event{header = {window = win}})
}

window_restored_callback :: proc(win: ^Window, x, y, w, h: i32) {
	win.internal.flags -= {.Minimize}
	win.x, win.y, win.w, win.h = x, y, w, h
	if !window_is_maximized(win) {win.internal.flags -= {.Maximize}}
	if .Window_Restored not_in win.internal.enabled_events {return}

	event_queue_push_and_call(
		Window_Update_Event{header = {window = win}, type = .Window_Restored, rect = {x, y, w, h}},
	)
}

window_moved_callback :: proc(win: ^Window, x, y: i32) {
	win.x, win.y = x, y
	if .Window_Moved not_in win.internal.enabled_events {return}

	event_queue_push_and_call(
		Window_Update_Event {
			header = {window = win},
			type = .Window_Moved,
			rect = {x, y, win.w, win.h},
		},
	)
}

window_resized_callback :: proc(win: ^Window, w, h: i32) {
	win.w, win.h = w, h
	if .Window_Resized not_in win.internal.enabled_events {return}

	event_queue_push_and_call(
		Window_Update_Event {
			header = {window = win},
			type = .Window_Resized,
			rect = {win.x, win.y, w, h},
		},
	)
}

window_close_callback :: proc(win: ^Window) {
	win.internal.should_close = true
	event_queue_push_and_call(Window_Close_Event{header = {window = win}})
}

mouse_motion_callback :: proc(win: ^Window, x, y: i32) {
	win.internal.last_mouse_x = x
	win.internal.last_mouse_y = y
	if .Mouse_Motion not_in win.internal.enabled_events {return}

	event_queue_push_and_call(
		Mouse_Motion_Event {
			header = {window = win},
			x = x,
			y = y,
			inside = win.internal.mouse_inside,
		},
	)
}

raw_motion_callback :: proc(win: ^Window, x, y: f32) {
	info.vector_x, info.vector_y = x, y
	if .Mouse_Raw_Motion not_in win.internal.enabled_events {return}

	event_queue_push_and_call(Mouse_Raw_Motion_Event{header = {window = win}, dx = x, dy = y})
}

window_refresh_callback :: proc(win: ^Window, x, y, w, h: i32) {
	if .Window_Refresh not_in win.internal.enabled_events {return}

	event_queue_push_and_call(
		Window_Update_Event{header = {window = win}, type = .Window_Refresh, rect = {x, y, w, h}},
	)
}

window_focus_callback :: proc(win: ^Window, in_focus: bool) {
	win.internal.in_focus = in_focus

	if win.internal.capture_mouse {
		window_capture_mouse(win, in_focus)
	}

	if !in_focus {
		for key in int(Key.Space) ..< KEY_FINAL {
			if !is_key_down(Key(key)) {continue}
			info.keyboard[key].current = false
			if .Key_Released in win.internal.enabled_events {
				key_callback(win, Key(key), win.internal.mod, false, false)
			}
		}
		reset_key()
	}

	event_queue_push_and_call(Window_Focus_Event{header = {window = win}, focused = in_focus})
}

mouse_notify_callback :: proc(win: ^Window, x, y: i32, status: bool) {
	win.internal.mouse_inside = status
	info.window_state.win = win
	win.internal.last_mouse_x = x
	win.internal.last_mouse_y = y

	if status {
		if .Mouse_Enter not_in win.internal.enabled_events {return}
		info.window_state.mouse_enter = true
		info.window_state.win = win
		event_queue_push_and_call(Mouse_Enter_Event{header = {window = win}, x = x, y = y})
	} else {
		if .Mouse_Leave not_in win.internal.enabled_events {return}
		info.window_state.win_leave = win
		info.window_state.mouse_leave = true
		event_queue_push_and_call(Mouse_Leave_Event{header = {window = win}})
	}
}

touch_callback :: proc(win: ^Window, id: u32, x, y: i32, pressure: f32, action: Touch_Action) {
	if win == nil {return}
	typ: Event_Type
	switch action {
	case .Down:
		typ = .Touch_Down
	case .Move:
		typ = .Touch_Move
	case .Up:
		typ = .Touch_Up
	case .Cancel:
		typ = .Touch_Cancel
	}
	if typ not_in win.internal.enabled_events {return}
	event_queue_push_and_call(
		Touch_Event {
			header = {window = win},
			id = id,
			x = x,
			y = y,
			pressure = pressure,
			action = action,
		},
	)
}

pen_callback :: proc(
	win: ^Window,
	id: u32,
	x, y: i32,
	pressure: f32,
	tilt_x: f32,
	tilt_y: f32,
	rotation: f32,
	tool: Pen_Tool,
	down: bool,
	action: Pen_Action,
) {
	if win == nil {return}
	typ: Event_Type
	switch action {
	case .Down:
		typ = .Pen_Down
	case .Move:
		typ = .Pen_Move
	case .Up:
		typ = .Pen_Up
	case .Cancel:
		typ = .Pen_Cancel
	case .Proximity_In:
		typ = .Pen_Proximity_In
	case .Proximity_Out:
		typ = .Pen_Proximity_Out
	}
	if typ not_in win.internal.enabled_events {return}
	event_queue_push_and_call(
		Pen_Event {
			header = {window = win},
			id = id,
			x = x,
			y = y,
			pressure = pressure,
			tilt_x = tilt_x,
			tilt_y = tilt_y,
			rotation = rotation,
			tool = tool,
			down = down,
			action = action,
		},
	)
}

data_drop_callback :: proc(win: ^Window, data: cstring, length: uint, type: Transfer_Type) {
	if .Data_Drop not_in win.internal.enabled_events ||
	   .Allow_DND not_in win.internal.flags {return}

	info.window_state.win = win
	info.window_state.data_drop = true
	info.window_state.data_length = length

	source := ([^]u8)(data)[:length]
	node := Drop_Data {
		type = type,
	}
	e := Data_Drop_Event {
		header = {window = win},
		data = &node,
	}

	if cb := info.callbacks[int(event_type(Event(e)))]; cb != nil {
		cb(Event(e))
	}

	if info.queue_events || info.platform.dnd_build {
		if info.platform.dnd_root == nil {
			info.platform.dnd_root = new(Drop_Data)
			info.platform.dnd_cur = info.platform.dnd_root
		} else if info.platform.dnd_cur != nil {
			info.platform.dnd_cur.next = new(Drop_Data)
			info.platform.dnd_cur = info.platform.dnd_cur.next
		}

		node.data = make([]u8, int(length))
		copy(node.data, source)
		info.platform.dnd_cur^ = node
		e.data = info.platform.dnd_cur
		event_queue_push(e)
	}
}

data_drag_callback :: proc(win: ^Window, data_type: Transfer_Type, action: DND_Action, x, y: i32) {
	if .Data_Drag not_in win.internal.enabled_events ||
	   .Allow_DND not_in win.internal.flags {return}

	info.window_state.win = win
	info.window_state.data_dragging = true
	info.window_state.drop_x, info.window_state.drop_y = x, y

	event_queue_push_and_call(
		Data_Drag_Event {
			header = {window = win},
			x = x,
			y = y,
			action = action,
			data_type = data_type,
		},
	)
}

key_char_callback :: proc(win: ^Window, codepoint: u32) {
	if .Key_Char not_in win.internal.enabled_events {return}

	event_queue_push_and_call(Key_Char_Event{header = {window = win}, codepoint = codepoint})
}

key_callback :: proc(win: ^Window, key: Key, mod: Key_Modifiers, repeat: bool, state: bool) {
	k := u16(key) % KEY_FINAL
	info.keyboard[k].prev = info.keyboard[k].current
	info.keyboard[k].current = state

	if state {
		if .Key_Pressed not_in win.internal.enabled_events {return}
	} else {
		if .Key_Released not_in win.internal.enabled_events {return}
	}

	event_queue_push_and_call(
		Key_Event {
			header = {window = win},
			key = key,
			modifiers = mod,
			repeat = repeat,
			pressed = state,
		},
	)
}

mouse_button_callback :: proc(win: ^Window, button: Mouse_Button, press: bool) {
	b := u8(button) % MOUSE_FINAL
	info.mouse_buttons[b].prev = info.mouse_buttons[b].current
	info.mouse_buttons[b].current = press

	if press {
		if .Mouse_Button_Pressed not_in win.internal.enabled_events {return}
	} else {
		if .Mouse_Button_Released not_in win.internal.enabled_events {return}
	}

	event_queue_push_and_call(
		Mouse_Button_Event{header = {window = win}, button = button, pressed = press},
	)
}

mouse_scroll_callback :: proc(win: ^Window, x, y: f32) {
	if .Mouse_Scroll not_in win.internal.enabled_events {return}
	info.scroll_x, info.scroll_y = x, y

	event_queue_push_and_call(Mouse_Scroll_Event{header = {window = win}, dx = x, dy = y})
}

scale_updated_callback :: proc(win: ^Window, scale_x, scale_y: f32) {
	if .Scale_Updated not_in win.internal.enabled_events {return}

	event_queue_push_and_call(Scale_Event{header = {window = win}, x = scale_x, y = scale_y})
}

low_memory_callback :: proc() {
	win := info.root
	if win != nil && .Low_Memory not_in win.internal.enabled_events {return}
	event_queue_push_and_call(Low_Memory_Event{header = {window = win}})
}

monitor_callback :: proc(win: ^Window, monitor: ^Monitor, connected: bool) {
	if win != nil {
		if connected && .Monitor_Connected not_in win.internal.enabled_events {return}
		if !connected && .Monitor_Disconnected not_in win.internal.enabled_events {return}
	}

	event_queue_push_and_call(
		Monitor_Event{header = {window = win}, monitor = monitor, connected = connected},
	)
}
