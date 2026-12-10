// Linux/X11 backend.
#+build linux, freebsd, openbsd

package wind

ADVANCED_SMOOTH_RESIZE :: #config(ADVANCED_SMOOTH_RESIZE, false)

import "core:c"
import "core:math"
import "core:strings"
import "core:sys/posix"
import "core:unicode/utf8"
import xlib "vendor:x11/xlib"

when ODIN_PLATFORM_SUBTARGET != .Android {
// ---------------------------------------------------------------------------
// Platform types
// ---------------------------------------------------------------------------

X11_Atoms :: struct {
	net_current_desktop:         xlib.Atom,
	net_wm_state_maximized_vert: xlib.Atom,
	net_wm_state_maximized_horz: xlib.Atom,
	net_wm_bypass_compositor:    xlib.Atom,
	net_wm_state:                xlib.Atom,
	motif_wm_hints:              xlib.Atom,
	wm_delete_window:            xlib.Atom,
	net_wm_sync_request_counter: xlib.Atom,
	net_wm_sync_request:         xlib.Atom,
	atom_pair:                   xlib.Atom,
	net_wm_ping:                 xlib.Atom,
	net_active_window:           xlib.Atom,
	incr:                        xlib.Atom,
	null_atom:                   xlib.Atom,
	image_png:                   xlib.Atom,
	multiple:                    xlib.Atom,
	targets:                     xlib.Atom,
	save_targets:                xlib.Atom,
	utf8_string:                 xlib.Atom,
	xdnd_type_list:              xlib.Atom,
	xdnd_selection:              xlib.Atom,
	xdnd_aware:                  xlib.Atom,
	xdnd_enter:                  xlib.Atom,
	xdnd_position:               xlib.Atom,
	xdnd_status:                 xlib.Atom,
	xdnd_leave:                  xlib.Atom,
	xdnd_drop:                   xlib.Atom,
	xdnd_finished:               xlib.Atom,
	xdnd_action_copy:            xlib.Atom,
	wm_protocols:                xlib.Atom,
	wm_state:                    xlib.Atom,
	net_wm_state_fullscreen:     xlib.Atom,
	net_wm_state_above:          xlib.Atom,
	net_wm_window_opacity:       xlib.Atom,
	net_wm_name:                 xlib.Atom,
	net_wm_icon:                 xlib.Atom,
	xsel_data:                   xlib.Atom,
	clipboard:                   xlib.Atom,
	clipboard_manager:           xlib.Atom,
	xtext_uri_list:              xlib.Atom,
	xtext_plain:                 xlib.Atom,
	string:                      xlib.Atom,
	net_wm_demands_attention:    xlib.Atom,
	net_workarea:                xlib.Atom,
}

X11_Touch_Track :: struct {
	deviceid: i32,
	sourceid: i32,
	id:       u32,
	win:      ^Window,
	x, y:     i32,
}

X11_Pressure_Axis :: struct {
	axis:       i32,
	min, max:   f64,
}

X11_Pen_Track :: struct {
	deviceid: i32,
	sourceid: i32,
	id:       u32,
	win:      ^Window,
	x, y:     i32,
	pressure: f32,
	tilt_x:   f32,
	tilt_y:   f32,
	rotation: f32,
	tool:     Pen_Tool,
	down:     bool,
}

X11_Pen_Device :: struct {
	is_pen:   bool,
	eraser:   bool,
	pressure: X11_Pressure_Axis,
	tilt_x:   X11_Pressure_Axis,
	tilt_y:   X11_Pressure_Axis,
	rotation: X11_Pressure_Axis,
	alloc_id: u32,
}

X11_Pen_Id_Name :: struct {
	len: u32,
	id:  u32,
	buf: [256]u8,
}

X11_Incr_State :: struct {
	active:     bool,
	done:       bool,
	win:        ^Window,
	property:   xlib.Atom,
	expected:   int,
	actual_type: xlib.Atom,
	deadline_ns: u64,
	data:       [dynamic]u8,
}

X11_Info :: struct {
	display:           ^xlib.Display,
	screen:            i32,
	helper_window:     xlib.Window,
	atoms:             X11_Atoms,
	windows:           map[xlib.Window]^Window,
	event_wait_stop:   [2]posix.FD,
	wait_pipe_ok:      bool,
	unix_clipboard:    Transfer_Data,
	hidden_cursor:     xlib.Cursor,
	blank_cursor:      xlib.Cursor,
	cursors:           [MOUSE_ICON_COUNT]xlib.Cursor,
	primary:           ^Monitor_Node,
	xi_available:      bool,
	xi_opcode:         i32,
	xi_minor:          i32,
	xrr_opcode:        i32,
	xrr_event_base:    i32,
	gl_visual:         ^xlib.XVisualInfo,
	im:                xlib.XIM,
	egl_display:       rawptr,
	ctx_refs:          map[^GL_Context]int,
	touches:           [dynamic]X11_Touch_Track,
	pens:              [dynamic]X11_Pen_Track,
	pen_devices:       map[i32]X11_Pen_Device,
	pen_id_names:      [dynamic]X11_Pen_Id_Name,
	next_pen_id:       u32,
	pressure_axes:     map[i32]X11_Pressure_Axis,
	sel_notify_property: xlib.Atom,
	sel_notify_valid:  bool,
	sel_expect_selection: xlib.Atom,
	sel_expect_target: xlib.Atom,
	sel_expect_property: xlib.Atom,
	incr_clip:         X11_Incr_State,
	incr_dnd:          X11_Incr_State,
}

X11_Window :: struct {
	window:        xlib.Window,
	parent:        xlib.Window,
	gc:            xlib.GC,
	ic:            xlib.XIC,
	colormap:      xlib.Colormap,
	visual:        ^xlib.XVisualInfo,
	flash_end:     u64,
	counter:       XSyncCounter,
	counter_value: i64,
	x, y, w, h:    i32,
	min_w, min_h:  i32,
	max_w, max_h:  i32,
	aspect_w, aspect_h: i32,
	drag_source:   xlib.Window,
	drag_version:  i32,
	drag_format:   xlib.Atom,
	drag_type:     Transfer_Type,
	externally_destroyed: bool,
}

X11_Native_Image :: struct {
	bitmap: ^xlib.XImage,
	buffer: [^]u8,
	format: Format,
}


// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

@(private = "file")
get_display :: proc() -> ^xlib.Display {return info.platform.display}

@(private = "file")
atom :: proc(name: cstring) -> xlib.Atom {
	return xlib.InternAtom(info.platform.display, name, false)
}

@(private = "file")
x_error_handler :: proc "c" (display: ^xlib.Display, ev: ^xlib.XErrorEvent) -> i32 {
	buf: [512]u8
	xlib.GetErrorText(display, i32(ev.error_code), &buf[0], 512)
	msg := string(cstring(&buf[0]))
	posix.write(posix.FD(2), raw_data(msg), uint(len(msg)))
	return 0
}

@(private = "file")
unix_time_ns :: proc() -> u64 {
	ts: posix.timespec
	posix.clock_gettime(.MONOTONIC, &ts)
	return u64(ts.tv_sec) * 1_000_000_000 + u64(ts.tv_nsec)
}

@(private = "file")
mask_has :: proc(mask: xlib.InputMask, bit: xlib.InputMaskBits) -> bool {
	return bit in mask
}

@(private = "file")
update_mods :: proc(win: ^Window, state: xlib.InputMask) {
	win.internal.mod = {}
	if mask_has(state, .ShiftMask) {win.internal.mod += {.Shift}}
	if mask_has(state, .ControlMask) {win.internal.mod += {.Control}}
	if mask_has(state, .Mod1Mask) {win.internal.mod += {.Alt}}
	if mask_has(state, .Mod2Mask) {win.internal.mod += {.NumLock}}
	if mask_has(state, .LockMask) {win.internal.mod += {.CapsLock}}
	if mask_has(state, .Mod4Mask) {win.internal.mod += {.Super}}
	if mask_has(state, .Mod5Mask) {win.internal.mod += {.ScrollLock}}
}

@(private = "file")
set_net_wm_state :: proc(win: ^Window, atom_state: xlib.Atom, on: bool) {
	ev: xlib.XEvent
	ev.xclient.type = .ClientMessage
	ev.xclient.send_event = true
	ev.xclient.message_type = info.platform.atoms.net_wm_state
	ev.xclient.window = win.src.window
	ev.xclient.format = 32
	ev.xclient.data.l[0] = on ? 1 : 0
	ev.xclient.data.l[1] = int(atom_state)
	ev.xclient.data.l[2] = 0
	xlib.SendEvent(
		info.platform.display,
		xlib.DefaultRootWindow(info.platform.display),
		false,
		{.SubstructureNotify, .SubstructureRedirect},
		&ev,
	)
	xlib.Flush(info.platform.display)
}

@(private = "file")
change_cardinal32 :: proc(window: xlib.Window, property: xlib.Atom, value: u32) {
	v := value
	xlib.ChangeProperty(
		info.platform.display,
		window,
		property,
		xlib.XA_CARDINAL,
		32,
		xlib.PropModeReplace,
		&v,
		1,
	)
}

@(private = "file")
ensure_wait_pipe :: proc() -> bool {
	p := &info.platform
	if p.wait_pipe_ok {return true}
	if posix.pipe(&p.event_wait_stop) != nil {return false}
	p.wait_pipe_ok = true
	return true
}

x11_ctx_ref_add :: proc(ctx: ^GL_Context) {
	p := &info.platform
	if ctx == nil {return}
	if p.ctx_refs == nil {p.ctx_refs = make(map[^GL_Context]int)}
	p.ctx_refs[ctx] = p.ctx_refs[ctx] + 1
}

x11_ctx_ref_release :: proc(ctx: ^GL_Context) -> bool {
	p := &info.platform
	if ctx == nil || p.ctx_refs == nil {return false}
	n, ok := p.ctx_refs[ctx]
	if !ok {return false}
	if n <= 1 {
		delete_key(&p.ctx_refs, ctx)
		return true
	}
	p.ctx_refs[ctx] = n - 1
	return false
}

x11_ctx_ref_drop :: proc(ctx: ^GL_Context) {
	p := &info.platform
	if ctx != nil && p.ctx_refs != nil {delete_key(&p.ctx_refs, ctx)}
}

x11_ctx_clear_windows :: proc(ctx: ^GL_Context) {
	if ctx == nil {return}
	for w := info.root; w != nil; w = w.next {
		if w.src.gl_context == ctx {w.src.gl_context = nil}
	}
}

x11_destroy_gl_context_obj :: proc(ctx: ^GL_Context) {
	if ctx == nil {return}
	when ODIN_OS == .Linux {
		if ctx.kind == .EGL {
			x11_destroy_egl_context(ctx)
			free(ctx)
			return
		}
	}
	d := info.platform.display
	if d != nil && ctx.ctx != nil {
		if GetCurrentContext() == ctx.ctx {
			MakeCurrent(d, GLX_Drawable(0), GLX_Context(nil))
		}
		DestroyContext(d, ctx.ctx)
	}
	free(ctx)
}

x11_release_ctx :: proc(ctx: ^GL_Context, detach_win: ^Window = nil) {
	if ctx == nil {return}
	when ODIN_OS == .Linux {
		if ctx.kind == .EGL && detach_win != nil {
			x11_egl_detach_from(ctx, detach_win)
		}
	}
	if x11_ctx_ref_release(ctx) {
		x11_destroy_gl_context_obj(ctx)
	}
}

x11_release_window_context :: proc(win: ^Window) {
	if win == nil {return}
	ctx := win.src.gl_context
	if ctx == nil {return}
	win.src.gl_context = nil
	x11_release_ctx(ctx, win)
}

@(private = "file")
toggle_maximized :: proc(win: ^Window, on: bool) {
	set_net_wm_state(win, info.platform.atoms.net_wm_state_maximized_vert, on)
	set_net_wm_state(win, info.platform.atoms.net_wm_state_maximized_horz, on)
}


// ---------------------------------------------------------------------------
// Init / deinit
// ---------------------------------------------------------------------------

x11_init :: proc(class_name: string, flags: Init_Flags) -> i32 {
	p := &info.platform
	p.class_name = class_name
	_ = flags

	xlib.InitThreads()
	p.display = xlib.OpenDisplay(nil)
	if p.display == nil {return -1}
	xlib.SetErrorHandler(x_error_handler)

	p.screen = xlib.DefaultScreen(p.display)

	a := &p.atoms
	a.net_current_desktop = atom("_NET_CURRENT_DESKTOP")
	a.net_wm_state_maximized_vert = atom("_NET_WM_STATE_MAXIMIZED_VERT")
	a.net_wm_state_maximized_horz = atom("_NET_WM_STATE_MAXIMIZED_HORZ")
	a.net_wm_bypass_compositor = atom("_NET_WM_BYPASS_COMPOSITOR")
	a.net_wm_state = atom("_NET_WM_STATE")
	a.motif_wm_hints = atom("_MOTIF_WM_HINTS")
	a.wm_delete_window = atom("WM_DELETE_WINDOW")
	a.net_wm_sync_request_counter = atom("_NET_WM_SYNC_REQUEST_COUNTER")
	a.net_wm_sync_request = atom("_NET_WM_SYNC_REQUEST")
	a.atom_pair = atom("ATOM_PAIR")
	a.net_wm_ping = atom("_NET_WM_PING")
	a.net_active_window = atom("_NET_ACTIVE_WINDOW")
	a.incr = atom("INCR")
	a.null_atom = atom("NULL")
	a.image_png = atom("image/png")
	a.multiple = atom("MULTIPLE")
	a.targets = atom("TARGETS")
	a.save_targets = atom("SAVE_TARGETS")
	a.utf8_string = atom("UTF8_STRING")
	a.xdnd_type_list = atom("XdndTypeList")
	a.xdnd_selection = atom("XdndSelection")
	a.xdnd_aware = atom("XdndAware")
	a.xdnd_enter = atom("XdndEnter")
	a.xdnd_position = atom("XdndPosition")
	a.xdnd_status = atom("XdndStatus")
	a.xdnd_leave = atom("XdndLeave")
	a.xdnd_drop = atom("XdndDrop")
	a.xdnd_finished = atom("XdndFinished")
	a.xdnd_action_copy = atom("XdndActionCopy")
	a.wm_protocols = atom("WM_PROTOCOLS")
	a.wm_state = atom("WM_STATE")
	a.net_wm_state_fullscreen = atom("_NET_WM_STATE_FULLSCREEN")
	a.net_wm_state_above = atom("_NET_WM_STATE_ABOVE")
	a.net_wm_window_opacity = atom("_NET_WM_WINDOW_OPACITY")
	a.net_wm_name = atom("_NET_WM_NAME")
	a.net_wm_icon = atom("_NET_WM_ICON")
	a.xsel_data = atom("XSEL_DATA")
	a.clipboard = atom("CLIPBOARD")
	a.clipboard_manager = atom("CLIPBOARD_MANAGER")
	a.xtext_uri_list = atom("text/uri-list")
	a.xtext_plain = atom("text/plain")
	a.string = atom("STRING")
	a.net_wm_demands_attention = atom("_NET_WM_DEMANDS_ATTENTION")
	a.net_workarea = atom("_NET_WORKAREA")

	p.hidden_cursor = x11_create_blank_cursor(p.display)
	p.blank_cursor = p.hidden_cursor

	wa: xlib.XSetWindowAttributes
	wa.event_mask = {.PropertyChange}
	p.helper_window = xlib.CreateWindow(
		p.display,
		xlib.DefaultRootWindow(p.display),
		0,
		0,
		1,
		1,
		0,
		0,
		.InputOnly,
		xlib.DefaultVisual(p.display, p.screen),
		{.CWEventMask},
		&wa,
	)
	if p.helper_window == 0 {
		x11_deinit()
		return -1
	}

	p.windows = make(map[xlib.Window]^Window)
	p.touches = make([dynamic]X11_Touch_Track)
	p.pens = make([dynamic]X11_Pen_Track)
	p.pen_devices = make(map[i32]X11_Pen_Device)
	p.pen_id_names = make([dynamic]X11_Pen_Id_Name)
	p.pressure_axes = make(map[i32]X11_Pressure_Axis)
	p.ctx_refs = make(map[^GL_Context]int)

	{
		op, evb, errb: i32
		if xlib.QueryExtension(p.display, "XInputExtension", &op, &evb, &errb) != false {
			p.xi_opcode = op
		}
	}
	// XI 2.2 is the first version with touch events; fall back to 2.0
	// (raw motion still works there) on older servers.
	major, minor: i32 = 2, 2
	if xlib.XIQueryVersion(p.display, &major, &minor) == .Success {
		p.xi_available = true
		p.xi_minor = minor
	} else {
		major, minor = 2, 0
		if xlib.XIQueryVersion(p.display, &major, &minor) == .Success {
			p.xi_available = true
			p.xi_minor = minor
		}
	}

	ev_base, err_base: i32
	if xlib.QueryExtension(p.display, "RANDR", &p.xrr_opcode, &ev_base, &err_base) != false {
		p.xrr_event_base = ev_base
		SelectInput(p.display, xlib.DefaultRootWindow(p.display), 1 | 2 | 4 | 8 | 64)
	} else {
		p.xrr_opcode = 0
		p.xrr_event_base = 0
	}

	if p.xi_available {
		mask: [(i32(xlib.XIEventType.HierarchyChanged) / 8) + 1]u8
		xlib.XISetMask(&mask[0], .HierarchyChanged)
		em := xlib.XIEventMask{deviceid = xlib.XIAllDevices, mask_len = i32(len(mask)), mask = &mask[0]}
		xlib.XISelectEvents(p.display, xlib.DefaultRootWindow(p.display), &em, 1)
		x11_pen_refresh_all()
	}

	xlib.SetLocaleModifiers("")
	p.im = xlib.OpenIM(p.display, nil, nil, nil)
	xlib.Sync(p.display, false)

	if !ensure_wait_pipe() {
		x11_deinit()
		return -1
	}
	return 0
}

@(private = "file")
x11_create_blank_cursor :: proc(d: ^xlib.Display) -> xlib.Cursor {
	root := xlib.DefaultRootWindow(d)
	src := xlib.CreatePixmap(d, xlib.Drawable(root), 1, 1, 1)
	mask := xlib.CreatePixmap(d, xlib.Drawable(root), 1, 1, 1)
	if src == 0 || mask == 0 {
		if src != 0 {xlib.FreePixmap(d, src)}
		if mask != 0 {xlib.FreePixmap(d, mask)}
		debug_report(.Warning, .X11, "failed to create hidden cursor pixmaps; using default cursor")
		return xlib.CreateFontCursor(d, .XC_left_ptr)
	}
	gc := xlib.CreateGC(d, xlib.Drawable(mask), {}, nil)
	if gc == nil {
		xlib.FreePixmap(d, src)
		xlib.FreePixmap(d, mask)
		debug_report(.Warning, .X11, "failed to create hidden cursor GC; using default cursor")
		return xlib.CreateFontCursor(d, .XC_left_ptr)
	}
	xlib.SetForeground(d, gc, 0)
	xlib.FillRectangle(d, xlib.Drawable(mask), gc, 0, 0, 1, 1)
	xlib.FreeGC(d, gc)
	fg: xlib.XColor
	// The vendor binding declares the color arguments by value; C takes pointers.
	create_pixmap_cursor := (proc "c" (display: ^xlib.Display, src: xlib.Pixmap, mask: xlib.Pixmap, fg: ^xlib.XColor, bg: ^xlib.XColor, x: u32, y: u32) -> xlib.Cursor)(rawptr(xlib.CreatePixmapCursor))
	bg: xlib.XColor
	cursor := create_pixmap_cursor(d, src, mask, &fg, &bg, 0, 0)
	xlib.FreePixmap(d, src)
	xlib.FreePixmap(d, mask)
	if cursor == 0 {
		debug_report(.Warning, .X11, "failed to create hidden cursor; using default cursor")
		return xlib.CreateFontCursor(d, .XC_left_ptr)
	}
	return cursor
}

@(private = "file")
cursor_shape :: proc(icon: Cursor_Shape) -> xlib.CursorShape {
	switch icon {
	case .Normal, .Arrow:
		return .XC_left_ptr
	case .Ibeam:
		return .XC_xterm
	case .Crosshair:
		return .XC_crosshair
	case .PointingHand:
		return .XC_hand1
	case .ResizeEW:
		return .XC_sb_h_double_arrow
	case .ResizeNS:
		return .XC_sb_v_double_arrow
	case .ResizeNWSE:
		return .XC_bottom_right_corner
	case .ResizeNESW:
		return .XC_bottom_left_corner
	case .ResizeNW:
		return .XC_top_left_corner
	case .ResizeN:
		return .XC_top_side
	case .ResizeNE:
		return .XC_top_right_corner
	case .ResizeE:
		return .XC_right_side
	case .ResizeSE:
		return .XC_bottom_right_corner
	case .ResizeS:
		return .XC_bottom_side
	case .ResizeSW:
		return .XC_bottom_left_corner
	case .ResizeW:
		return .XC_left_side
	case .ResizeAll:
		return .XC_fleur
	case .NotAllowed:
		return .XC_question_arrow
	case .Wait, .Progress:
		return .XC_watch
	case .Count:
		return .XC_left_ptr
	}
	return .XC_left_ptr
}

x11_deinit :: proc() {
	p := &info.platform

	if p.im != nil && p.display != nil {
		p_CloseIM(p.im)
		p.im = nil
	}

	if p.wait_pipe_ok {
		posix.close(p.event_wait_stop[0])
		posix.close(p.event_wait_stop[1])
		p.event_wait_stop = {}
		p.wait_pipe_ok = false
	}

	if p.display != nil {
		if p.hidden_cursor !=
		   0 {xlib.FreeCursor(p.display, p.hidden_cursor); p.hidden_cursor = 0}
		p.blank_cursor = 0
		if p.helper_window != 0 {
			xlib.DestroyWindow(p.display, p.helper_window)
			p.helper_window = 0
		}
		when ODIN_OS == .Linux {
			x11_terminate_egl_display(p)
		}
		xlib.CloseDisplay(p.display)
		p.display = nil
	}

	destroy_transfer_data(p.unix_clipboard)
	p.unix_clipboard = {}
	if p.windows != nil {delete(p.windows); p.windows = nil}
	if p.touches != nil {delete(p.touches); p.touches = nil}
	if p.pens != nil {delete(p.pens); p.pens = nil}
	if p.pen_devices != nil {delete(p.pen_devices); p.pen_devices = nil}
	if p.pen_id_names != nil {delete(p.pen_id_names); p.pen_id_names = nil}
	p.next_pen_id = 0
	if p.pressure_axes != nil {delete(p.pressure_axes); p.pressure_axes = nil}
	if p.ctx_refs != nil {delete(p.ctx_refs); p.ctx_refs = nil}
	x11_incr_reset()
	p.gl_visual = nil
	p.xi_available = false
	p.xi_opcode = 0
	p.xi_minor = 0
	p.xrr_opcode = 0
	p.xrr_event_base = 0
}

// ---------------------------------------------------------------------------
// Touch (XInput2)
// ---------------------------------------------------------------------------

XI_Device_Event :: struct {
	type:       xlib.EventType,
	serial:     u64,
	send_event: b32,
	display:    ^xlib.Display,
	extension:  i32,
	evtype:     xlib.XIEventType,
	time:       xlib.Time,
	deviceid:   i32,
	sourceid:   i32,
	detail:     i32,
	root:       xlib.Window,
	event:      xlib.Window,
	child:      xlib.Window,
	root_x:     f64,
	root_y:     f64,
	event_x:    f64,
	event_y:    f64,
	flags:      i32,
	buttons:    XI_Button_State,
	valuators:  xlib.XIValuatorState,
	mods:       XI_Modifier_State,
	group:      XI_Modifier_State,
}

XI_Button_State :: struct {
	mask_len: i32,
	mask:     [^]u8,
}

XI_Modifier_State :: struct {
	base, latched, locked, effective: i32,
}

XI_Hierarchy_Info :: struct {
	deviceid, attachment, use: i32,
	enabled: b32,
	flags:   i32,
}

XI_Hierarchy_Event :: struct {
	type:       xlib.EventType,
	serial:     u64,
	send_event: b32,
	display:    ^xlib.Display,
	extension:  i32,
	evtype:     xlib.XIEventType,
	time:       xlib.Time,
	flags:      i32,
	num_info:   i32,
	info:       [^]XI_Hierarchy_Info,
}

XI_Any_Class_Info :: struct {
	type:     i32,
	sourceid: i32,
}

XI_Valuator_Class_Info :: struct {
	type:     i32,
	sourceid: i32,
	number:   i32,
	label:    xlib.Atom,
	min:      f64,
	max:      f64,
	value:    f64,
	resolution: i32,
	mode:     i32,
}

XI_Device_Info :: struct {
	deviceid:    i32,
	name:        cstring,
	use:         i32,
	attachment:  i32,
	enabled:     b32,
	num_classes: i32,
	classes:     [^][^]XI_Any_Class_Info,
}

foreign import xi "system:Xi"

@(default_calling_convention = "c", link_prefix = "XI")
foreign xi {
	QueryDevice :: proc(display: ^xlib.Display, deviceid: i32, ndevices: ^i32) -> [^]XI_Device_Info ---
	FreeDeviceInfo :: proc(info: [^]XI_Device_Info) ---
}

@(private = "file")
x11_touch_find :: proc(deviceid, sourceid: i32, id: u32) -> int {
	p := &info.platform
	for i in 0 ..< len(p.touches) {
		t := p.touches[i]
		if t.deviceid == deviceid && t.sourceid == sourceid && t.id == id {return i}
	}
	return -1
}

@(private = "file")
x11_press_axis :: proc(sourceid: i32) -> X11_Pressure_Axis {
	p := &info.platform
	if p.pressure_axes != nil {
		if ax, ok := p.pressure_axes[sourceid]; ok {return ax}
	}
	ax := X11_Pressure_Axis{axis = -1}
	if p.display != nil && p.xi_available && sourceid != 0 {
		n: i32
		devs := QueryDevice(p.display, sourceid, &n)
		if devs != nil {
			defer FreeDeviceInfo(devs)
			for di in 0 ..< int(n) {
				dev := &devs[di]
				if dev.deviceid != sourceid {continue}
				for ci in 0 ..< int(dev.num_classes) {
					cls := dev.classes[ci]
					if cls == nil || cls[0].type != 2 {continue}
					vc := (^XI_Valuator_Class_Info)(rawptr(cls))
					if vc.label == 0 {continue}
					name := xlib.GetAtomName(p.display, vc.label)
					if name == nil {continue}
					s := string(name)
					lower_has := strings.contains(s, "ressure")
					xlib.Free(rawptr(name))
					if lower_has {
						ax = {axis = vc.number, min = vc.min, max = vc.max}
						break
					}
				}
				break
			}
		}
	}
	if p.pressure_axes != nil {p.pressure_axes[sourceid] = ax}
	return ax
}

@(private = "file")
x11_touch_pressure :: proc(ev: ^XI_Device_Event) -> f32 {
	ax := x11_press_axis(ev.sourceid)
	if ax.axis < 0 || ev.valuators.mask == nil || ev.valuators.values == nil {return 1}
	idx := 0
	for num in 0 ..< int(ev.valuators.mask_len) * 8 {
		if !xlib.XIMaskIsSet(ev.valuators.mask, i32(num)) {continue}
		if num == int(ax.axis) {
			v := ev.valuators.values[idx]
			if ax.max > ax.min {
				return f32(clamp((v - ax.min) / (ax.max - ax.min), 0, 1))
			}
			if v <= 1 {return f32(clamp(v, 0, 1))}
			return f32(clamp(v / 255, 0, 1))
		}
		idx += 1
	}
	return 1
}

@(private = "file")
x11_window_linked :: proc(win: ^Window) -> bool {
	for w := info.root; w != nil; w = w.next {
		if w == win {return true}
	}
	return false
}

@(private = "file")
x11_cancel_touches :: proc(match_win: ^Window = nil, match_device: i32 = 0, use_device: bool = false) {
	p := &info.platform
	for {
		found := -1
		for i := len(p.touches) - 1; i >= 0; i -= 1 {
			t := p.touches[i]
			if match_win != nil && t.win != match_win {continue}
			if use_device && t.sourceid != match_device && t.deviceid != match_device {continue}
			found = i
			break
		}
		if found < 0 {return}
		t := p.touches[found]
		ordered_remove(&p.touches, found)
		if t.win != nil {touch_callback(t.win, t.id, t.x, t.y, 0, .Cancel)}
	}
}

@(private = "file")
x11_handle_touch :: proc(ev: ^XI_Device_Event) {
	p := &info.platform
	win := p.windows[ev.event]
	if win == nil {return}
	id := u32(ev.detail)
	x := i32(ev.event_x)
	y := i32(ev.event_y)
	index := x11_touch_find(ev.deviceid, ev.sourceid, id)
	#partial switch ev.evtype {
	case .TouchBegin:
		if index >= 0 {
			old := p.touches[index]
			ordered_remove(&p.touches, index)
			if old.win != nil {touch_callback(old.win, old.id, old.x, old.y, 0, .Cancel)}
			if p.windows[ev.event] != win {return}
		}
		if p.touches != nil {append(&p.touches, X11_Touch_Track{ev.deviceid, ev.sourceid, id, win, x, y})}
		touch_callback(win, id, x, y, x11_touch_pressure(ev), .Down)
	case .TouchUpdate:
		if index < 0 {return}
		t := p.touches[index]
		p.touches[index].x, p.touches[index].y = x, y
		if t.win != nil {touch_callback(t.win, id, x, y, x11_touch_pressure(ev), .Move)}
	case .TouchEnd:
		if index < 0 {return}
		t := p.touches[index]
		ordered_remove(&p.touches, index)
		if t.win != nil {touch_callback(t.win, t.id, x, y, 0, .Up)}
	case:
	}
}

@(private = "file")
x11_handle_hierarchy :: proc(ev: ^XI_Hierarchy_Event) {
	p := &info.platform
	if ev.info == nil {return}
	for i in 0 ..< int(ev.num_info) {
		inf := &ev.info[i]
		if p.pressure_axes != nil {delete_key(&p.pressure_axes, inf.deviceid)}
		if p.pen_devices != nil {delete_key(&p.pen_devices, inf.deviceid)}
		if (inf.flags & ((1 << 1) | (1 << 3) | (1 << 5) | (1 << 7))) == 0 {continue}
		x11_cancel_touches(match_device = inf.deviceid, use_device = true)
		x11_cancel_pens(match_device = inf.deviceid, use_device = true)
	}
	x11_pen_refresh_all()
}

@(private = "file")
x11_select_touch :: proc(win: ^Window) {
	p := &info.platform
	if !p.xi_available || p.xi_minor < 2 || p.display == nil || win.src.window == 0 {return}
	mask: [(i32(xlib.XIEventType.TouchEnd) / 8) + 1]u8
	xlib.XISetMask(&mask[0], .TouchBegin)
	xlib.XISetMask(&mask[0], .TouchUpdate)
	xlib.XISetMask(&mask[0], .TouchEnd)
	em := xlib.XIEventMask{deviceid = xlib.XIAllMasterDevices, mask_len = i32(len(mask)), mask = &mask[0]}
	xlib.XISelectEvents(p.display, win.src.window, &em, 1)
}

// ---------------------------------------------------------------------------
// Pen (XInput2 pointer valuators)
// ---------------------------------------------------------------------------

X11_Pen_Values :: struct {
	pressure: f32,
	tilt_x:   f32,
	tilt_y:   f32,
	rotation: f32,
}

// Enter/Leave share the XI_Device_Event prefix through event_y; read buttons only via this layout.
XI_Enter_Event :: struct {
	type:         xlib.EventType,
	serial:       u64,
	send_event:   b32,
	display:      ^xlib.Display,
	extension:    i32,
	evtype:       xlib.XIEventType,
	time:         xlib.Time,
	deviceid:     i32,
	sourceid:     i32,
	detail:       i32,
	root:         xlib.Window,
	event:        xlib.Window,
	child:        xlib.Window,
	root_x:       f64,
	root_y:       f64,
	event_x:      f64,
	event_y:      f64,
	mode:         i32,
	focus:        b32,
	same_screen:  b32,
	buttons:      XI_Button_State,
	mods:         XI_Modifier_State,
	group:        XI_Modifier_State,
}

@(private = "file")
x11_contains_ci :: proc(s, needle: string) -> bool {
	if len(needle) == 0 {return true}
	if len(needle) > len(s) {return false}
	for i in 0 ..= len(s) - len(needle) {
		ok := true
		for j in 0 ..< len(needle) {
			c := s[i + j]
			if c >= 'A' && c <= 'Z' {c += 32}
			if c != needle[j] {
				ok = false
				break
			}
		}
		if ok {return true}
	}
	return false
}

@(private = "file")
x11_pen_alloc_id :: proc(name: string) -> u32 {
	p := &info.platform
	n := min(len(name), 256)
	truncated := name[:n]
	for i in 0 ..< len(p.pen_id_names) {
		e := &p.pen_id_names[i]
		if int(e.len) == n && string(e.buf[:e.len]) == truncated {return e.id}
	}
	p.next_pen_id += 1
	if p.next_pen_id == 0 {p.next_pen_id += 1}
	if p.pen_id_names != nil {
		e: X11_Pen_Id_Name
		e.len = u32(n)
		e.id = p.next_pen_id
		for i in 0 ..< n {e.buf[i] = truncated[i]}
		append(&p.pen_id_names, e)
	}
	return p.next_pen_id
}

@(private = "file")
x11_pen_empty_device :: proc() -> X11_Pen_Device {
	return {pressure = {axis = -1}, tilt_x = {axis = -1}, tilt_y = {axis = -1}, rotation = {axis = -1}}
}

@(private = "file")
x11_pen_classify :: proc(dev: ^XI_Device_Info) -> X11_Pen_Device {
	p := &info.platform
	res := x11_pen_empty_device()
	if dev == nil || p.display == nil || !p.xi_available {return res}
	// XI2.h: SlavePointer=3, FloatingSlave=5 (unselected until attached); masters excluded.
	if dev.use != 3 && dev.use != 5 {return res}
	if !dev.enabled {return res}
	name_str := ""
	if dev.name != nil {name_str = string(dev.name)}
	res.eraser = x11_contains_ci(name_str, "eraser")
	if !res.eraser && !x11_contains_ci(name_str, "pen") && !x11_contains_ci(name_str, "stylus") {return x11_pen_empty_device()}
	has_touch := false
	for ci in 0 ..< int(dev.num_classes) {
		cls := dev.classes[ci]
		if cls == nil {continue}
		if cls[0].type == 8 {has_touch = true; continue}
		if cls[0].type != 2 {continue}
		vc := (^XI_Valuator_Class_Info)(rawptr(cls))
		if vc.label == 0 {continue}
		atom_name := xlib.GetAtomName(p.display, vc.label)
		if atom_name == nil {continue}
		s := string(atom_name)
		is_pressure := x11_contains_ci(s, "pressure")
		is_tilt_x := x11_contains_ci(s, "tilt x")
		is_tilt_y := x11_contains_ci(s, "tilt y")
		is_rotation := x11_contains_ci(s, "rotation")
		xlib.Free(rawptr(atom_name))
		if is_pressure && res.pressure.axis < 0 {
			res.pressure = {vc.number, vc.min, vc.max}
		} else if is_tilt_x && res.tilt_x.axis < 0 {
			res.tilt_x = {vc.number, vc.min, vc.max}
		} else if is_tilt_y && res.tilt_y.axis < 0 {
			res.tilt_y = {vc.number, vc.min, vc.max}
		} else if is_rotation && res.rotation.axis < 0 {
			res.rotation = {vc.number, vc.min, vc.max}
		}
	}
	if has_touch || res.pressure.axis < 0 {return x11_pen_empty_device()}
	res.is_pen = true
	res.alloc_id = x11_pen_alloc_id(name_str)
	return res
}

@(private = "file")
x11_pen_refresh_all :: proc() {
	p := &info.platform
	if p.display == nil || !p.xi_available {return}
	if p.pen_devices != nil {delete(p.pen_devices)}
	p.pen_devices = make(map[i32]X11_Pen_Device)
	n: i32
	devs := QueryDevice(p.display, xlib.XIAllDevices, &n)
	if devs == nil {return}
	defer FreeDeviceInfo(devs)
	for i in 0 ..< int(n) {
		d := x11_pen_classify(&devs[i])
		if p.pen_devices != nil {p.pen_devices[devs[i].deviceid] = d}
	}
}

@(private = "file")
x11_pen_device :: proc(sourceid: i32) -> X11_Pen_Device {
	p := &info.platform
	res := x11_pen_empty_device()
	if sourceid == 0 {return res}
	if p.pen_devices != nil {
		if d, ok := p.pen_devices[sourceid]; ok {return d}
	}
	found := false
	if p.display != nil && p.xi_available {
		n: i32
		devs := QueryDevice(p.display, sourceid, &n)
		if devs != nil {
			defer FreeDeviceInfo(devs)
			for i in 0 ..< int(n) {
				if devs[i].deviceid == sourceid {
					res = x11_pen_classify(&devs[i])
					found = true
					break
				}
			}
		}
	}
	if found && p.pen_devices != nil {p.pen_devices[sourceid] = res}
	return res
}

@(private = "file")
x11_pen_find :: proc(id: u32) -> int {
	p := &info.platform
	for i in 0 ..< len(p.pens) {
		if p.pens[i].id == id {return i}
	}
	return -1
}

@(private = "file")
x11_pen_axis_value :: proc(ev: ^XI_Device_Event, ax: X11_Pressure_Axis) -> (f64, bool) {
	if ax.axis < 0 || ev.valuators.mask == nil || ev.valuators.values == nil {return 0, false}
	idx := 0
	for num in 0 ..< int(ev.valuators.mask_len) * 8 {
		if !xlib.XIMaskIsSet(ev.valuators.mask, i32(num)) {continue}
		if num == int(ax.axis) {return ev.valuators.values[idx], true}
		idx += 1
	}
	return 0, false
}

@(private = "file")
x11_pen_norm_tilt :: proc(v: f64, ax: X11_Pressure_Axis) -> f32 {
	if ax.max > ax.min {
		if abs(ax.min + 90) <= 1 && abs(ax.max - 90) <= 1 {return f32(clamp(v, -90, 90))}
		return f32(clamp(-90 + (v - ax.min) / (ax.max - ax.min) * 180, -90, 90))
	}
	return f32(clamp(v, -90, 90))
}

@(private = "file")
x11_pen_norm_rotation :: proc(v: f64, ax: X11_Pressure_Axis) -> f32 {
	r: f64
	if ax.max > ax.min && !(abs(ax.min) <= 1 && abs(ax.max - 360) <= 1) {
		r = clamp((v - ax.min) / (ax.max - ax.min), 0, 1) * 360
	} else {
		r = clamp(v, 0, 360)
	}
	if r >= 360 {r -= 360}
	return f32(r)
}

@(private = "file")
x11_pen_values :: proc(ev: ^XI_Device_Event, dev: X11_Pen_Device, press_fallback: bool, prev: X11_Pen_Values) -> X11_Pen_Values {
	v := prev
	if pv, ok := x11_pen_axis_value(ev, dev.pressure); ok {
		ax := dev.pressure
		if ax.max > ax.min {
			v.pressure = f32(clamp((pv - ax.min) / (ax.max - ax.min), 0, 1))
		} else if pv <= 1 {
			v.pressure = f32(clamp(pv, 0, 1))
		} else {
			v.pressure = f32(clamp(pv / 255, 0, 1))
		}
	} else if press_fallback {
		v.pressure = 1
	}
	if tv, ok := x11_pen_axis_value(ev, dev.tilt_x); ok {v.tilt_x = x11_pen_norm_tilt(tv, dev.tilt_x)}
	if tv, ok := x11_pen_axis_value(ev, dev.tilt_y); ok {v.tilt_y = x11_pen_norm_tilt(tv, dev.tilt_y)}
	if rv, ok := x11_pen_axis_value(ev, dev.rotation); ok {v.rotation = x11_pen_norm_rotation(rv, dev.rotation)}
	return v
}

@(private = "file")
x11_pen_end_track :: proc(index: int) {
	p := &info.platform
	if index < 0 || index >= len(p.pens) {return}
	t := p.pens[index]
	ordered_remove(&p.pens, index)
	if t.win == nil {return}
	if t.down {
		pen_callback(t.win, t.id, t.x, t.y, 0, t.tilt_x, t.tilt_y, t.rotation, t.tool, false, .Cancel)
		if !x11_window_linked(t.win) {return}
	}
	pen_callback(t.win, t.id, t.x, t.y, 0, t.tilt_x, t.tilt_y, t.rotation, t.tool, false, .Proximity_Out)
}

@(private = "file")
x11_cancel_pens :: proc(match_win: ^Window = nil, match_device: i32 = 0, use_device: bool = false) {
	p := &info.platform
	for {
		found := -1
		for i := len(p.pens) - 1; i >= 0; i -= 1 {
			t := p.pens[i]
			if match_win != nil && t.win != match_win {continue}
			if use_device && t.sourceid != match_device && t.deviceid != match_device {continue}
			found = i
			break
		}
		if found < 0 {return}
		x11_pen_end_track(found)
	}
}

@(private = "file")
x11_pen_event :: proc(ev: ^XI_Device_Event, win: ^Window, dev: X11_Pen_Device) {
	p := &info.platform
	tool: Pen_Tool = .Eraser if dev.eraser else .Pen
	x := i32(ev.event_x)
	y := i32(ev.event_y)
	idx := x11_pen_find(dev.alloc_id)
	if ev.evtype == .Leave {
		if idx < 0 || p.pens[idx].win != win {return}
		p.pens[idx].deviceid = ev.deviceid
		p.pens[idx].sourceid = ev.sourceid
		p.pens[idx].x, p.pens[idx].y = x, y
		x11_pen_end_track(idx)
		return
	}
	if ev.evtype == .Enter {
		enter_ev := (^XI_Enter_Event)(rawptr(ev))
		tip_down_enter := enter_ev.buttons.mask != nil && enter_ev.buttons.mask_len > 0 && xlib.XIMaskIsSet(enter_ev.buttons.mask, 0)
		if idx >= 0 {
			if p.pens[idx].win == win {
				p.pens[idx].deviceid = ev.deviceid
				p.pens[idx].sourceid = ev.sourceid
				p.pens[idx].x, p.pens[idx].y = x, y
				if tip_down_enter {p.pens[idx].down = true}
				return
			}
			x11_pen_end_track(idx)
			if p.windows[ev.event] != win {return}
			idx = -1
		}
		enter_pressure: f32 = 1 if tip_down_enter else 0
		if p.pens != nil {
			append(&p.pens, X11_Pen_Track{deviceid = ev.deviceid, sourceid = ev.sourceid, id = dev.alloc_id, win = win, x = x, y = y, pressure = enter_pressure, tool = tool, down = tip_down_enter})
		}
		pen_callback(win, dev.alloc_id, x, y, enter_pressure, 0, 0, 0, tool, tip_down_enter, .Proximity_In)
		return
	}
	is_tip_press := ev.evtype == .ButtonPress && ev.detail == 1
	is_tip_release := ev.evtype == .ButtonRelease && ev.detail == 1
	if (ev.evtype == .ButtonPress || ev.evtype == .ButtonRelease) && !is_tip_press && !is_tip_release {return}
	if is_tip_release && (idx < 0 || !p.pens[idx].down) {return}
	if idx >= 0 && p.pens[idx].win != win {
		x11_pen_end_track(idx)
		if p.windows[ev.event] != win {return}
		idx = -1
	}
	press_fallback := is_tip_press && (idx < 0 || !p.pens[idx].down)
	prev_vals: X11_Pen_Values
	if idx >= 0 {
		prev_vals = {pressure = p.pens[idx].pressure, tilt_x = p.pens[idx].tilt_x, tilt_y = p.pens[idx].tilt_y, rotation = p.pens[idx].rotation}
	}
	vals := x11_pen_values(ev, dev, press_fallback, prev_vals)
	if idx < 0 {
		if p.pens != nil {
			append(&p.pens, X11_Pen_Track{deviceid = ev.deviceid, sourceid = ev.sourceid, id = dev.alloc_id, win = win, x = x, y = y, pressure = vals.pressure, tilt_x = vals.tilt_x, tilt_y = vals.tilt_y, rotation = vals.rotation, tool = tool})
		}
		pen_callback(win, dev.alloc_id, x, y, vals.pressure, vals.tilt_x, vals.tilt_y, vals.rotation, tool, false, .Proximity_In)
		idx = x11_pen_find(dev.alloc_id)
		if idx < 0 || p.pens[idx].win != win {return}
	}
	p.pens[idx].deviceid = ev.deviceid
	p.pens[idx].sourceid = ev.sourceid
	p.pens[idx].tool = tool
	p.pens[idx].x, p.pens[idx].y = x, y
	p.pens[idx].pressure = vals.pressure
	p.pens[idx].tilt_x = vals.tilt_x
	p.pens[idx].tilt_y = vals.tilt_y
	p.pens[idx].rotation = vals.rotation
	if ev.evtype == .Motion {
		down := p.pens[idx].down
		pen_callback(win, dev.alloc_id, x, y, vals.pressure, vals.tilt_x, vals.tilt_y, vals.rotation, tool, down, .Move)
	} else if is_tip_press {
		was_down := p.pens[idx].down
		p.pens[idx].down = true
		if was_down {
			pen_callback(win, dev.alloc_id, x, y, vals.pressure, vals.tilt_x, vals.tilt_y, vals.rotation, tool, true, .Move)
		} else {
			pen_callback(win, dev.alloc_id, x, y, vals.pressure, vals.tilt_x, vals.tilt_y, vals.rotation, tool, true, .Down)
		}
	} else if is_tip_release {
		p.pens[idx].down = false
		p.pens[idx].pressure = 0
		pen_callback(win, dev.alloc_id, x, y, 0, vals.tilt_x, vals.tilt_y, vals.rotation, tool, false, .Up)
	}
}

@(private = "file")
x11_update_mods_xi :: proc(win: ^Window, mods: XI_Modifier_State) {
	m := mods.effective
	win.internal.mod = {}
	if (m & (1 << 0)) != 0 {win.internal.mod += {.Shift}}
	if (m & (1 << 2)) != 0 {win.internal.mod += {.Control}}
	if (m & (1 << 3)) != 0 {win.internal.mod += {.Alt}}
	if (m & (1 << 4)) != 0 {win.internal.mod += {.NumLock}}
	if (m & (1 << 1)) != 0 {win.internal.mod += {.CapsLock}}
	if (m & (1 << 6)) != 0 {win.internal.mod += {.Super}}
	if (m & (1 << 7)) != 0 {win.internal.mod += {.ScrollLock}}
}

@(private = "file")
x11_xi_mouse_event :: proc(win: ^Window, ev: ^XI_Device_Event) {
	x := i32(ev.event_x)
	y := i32(ev.event_y)
	#partial switch ev.evtype {
	case .Motion:
		x11_update_mods_xi(win, ev.mods)
		mouse_motion_callback(win, x, y)
	case .Enter:
		mouse_notify_callback(win, x, y, true)
	case .Leave:
		mouse_notify_callback(win, win.internal.last_mouse_x, win.internal.last_mouse_y, false)
	case .ButtonPress, .ButtonRelease:
		pressed := ev.evtype == .ButtonPress
		detail := ev.detail
		if detail >= 4 && detail <= 7 {
			if !pressed {return}
			scroll_x, scroll_y: f32
			switch detail {
			case 4:
				scroll_y = 1
			case 5:
				scroll_y = -1
			case 6:
				scroll_x = 1
			case 7:
				scroll_x = -1
			case:
			}
			x11_update_mods_xi(win, ev.mods)
			mouse_scroll_callback(win, scroll_x, scroll_y)
			return
		}
		value: Mouse_Button
		switch detail {
		case 1:
			value = .Left
		case 2:
			value = .Middle
		case 3:
			value = .Right
		case:
			value = Mouse_Button(detail - 5) if detail >= 8 && detail - 5 < i32(Mouse_Button.Count) else .Count
		}
		if int(value) >= int(Mouse_Button.Count) {return}
		x11_update_mods_xi(win, ev.mods)
		mouse_button_callback(win, value, pressed)
	case:
	}
}

@(private = "file")
x11_handle_pen :: proc(ev: ^XI_Device_Event) {
	p := &info.platform
	win := p.windows[ev.event]
	if win == nil || ev.sourceid == 0 {return}
	dev := x11_pen_device(ev.sourceid)
	if dev.is_pen {
		x11_pen_event(ev, win, dev)
		if p.windows[ev.event] != win {return}
	}
	x11_xi_mouse_event(win, ev)
}

@(private = "file")
x11_select_pen :: proc(win: ^Window) {
	p := &info.platform
	if !p.xi_available || p.display == nil || win.src.window == 0 {return}
	mask: [(i32(xlib.XIEventType.Leave) / 8) + 1]u8
	xlib.XISetMask(&mask[0], .Motion)
	xlib.XISetMask(&mask[0], .ButtonPress)
	xlib.XISetMask(&mask[0], .ButtonRelease)
	xlib.XISetMask(&mask[0], .Enter)
	xlib.XISetMask(&mask[0], .Leave)
	em := xlib.XIEventMask{deviceid = xlib.XIAllMasterDevices, mask_len = i32(len(mask)), mask = &mask[0]}
	if xlib.XISelectEvents(p.display, win.src.window, &em, 1) != 0 {
		debug_report(.Warning, .Platform, "XISelectEvents for pen events failed")
	}
}

// ---------------------------------------------------------------------------
// Window
// ---------------------------------------------------------------------------

x11_create_window :: proc(name: string, flags: Window_Flags, win: ^Window) -> ^Window {
	p := &info.platform
	d := p.display
	if d == nil {return nil}

	depth := xlib.DefaultDepth(d, p.screen)
	visual := xlib.DefaultVisual(d, p.screen)
	root := xlib.DefaultRootWindow(d)

	if .OpenGL in flags {
		attribs := [5]i32{GLX_RGBA, GLX_DOUBLEBUFFER, GLX_DEPTH_SIZE, 24, 0}
		vi := ChooseVisual(d, p.screen, &attribs[0])
		if vi != nil {
			win.src.visual = vi
			p.gl_visual = vi
			visual = vi.visual
			depth = vi.depth
		}
	}

	swa: xlib.XSetWindowAttributes
	swa.colormap = xlib.CreateColormap(d, root, visual, .AllocNone)
	win.src.colormap = swa.colormap
	swa.event_mask = {
		.KeyPress,
		.KeyRelease,
		.ButtonPress,
		.ButtonRelease,
		.PointerMotion,
		.StructureNotify,
		.FocusChange,
		.LeaveWindow,
		.EnterWindow,
		.Exposure,
		.VisibilityChange,
		.PropertyChange,
	}
	swa.background_pixmap = xlib.Pixmap(xlib.None)

	win.src.parent = root
	win.src.window = xlib.CreateWindow(
		d,
		root,
		win.x,
		win.y,
		u32(max(win.w, 1)),
		u32(max(win.h, 1)),
		0,
		depth,
		.InputOutput,
		visual,
		{.CWBorderPixel, .CWColormap, .CWEventMask},
		&swa,
	)
	if win.src.window == 0 {
		if win.src.colormap != 0 {xlib.FreeColormap(d, win.src.colormap); win.src.colormap = 0}
		if win.src.visual != nil {
			if p.gl_visual == win.src.visual {p.gl_visual = nil}
			xlib.Free(win.src.visual)
			win.src.visual = nil
		}
		return nil
	}
	win.src.x, win.src.y, win.src.w, win.src.h = win.x, win.y, win.w, win.h

	p.windows[win.src.window] = win
	win.src.gc = xlib.CreateGC(d, win.src.window, {}, nil)
	if p.im != nil {
		win.src.ic = xlib.CreateIC(
			p.im,
			xlib.XNInputStyle,
			xlib.XIMPreeditNothing | xlib.XIMStatusNothing,
			xlib.XNClientWindow,
			win.src.window,
			xlib.XNFocusWindow,
			win.src.window,
			nil,
		)
	}

	class_hint: xlib.XClassHint
	class_hint.res_name = strings.clone_to_cstring(name, context.temp_allocator)
	class_hint.res_class = strings.clone_to_cstring(p.class_name, context.temp_allocator)
	xlib.SetClassHint(d, win.src.window, &class_hint)

	wm_hints: xlib.XWMHints
	wm_hints.flags = {.StateHint}
	wm_hints.initial_state = .NormalState
	xlib.SetWMHints(d, win.src.window, &wm_hints)

	xlib.SelectInput(d, win.src.window, swa.event_mask)
	x11_select_touch(win)
	x11_select_pen(win)
	if ADVANCED_SMOOTH_RESIZE {
		protocols := [3]xlib.Atom{p.atoms.net_wm_sync_request, p.atoms.wm_delete_window, p.atoms.net_wm_ping}
		xlib.SetWMProtocols(d, win.src.window, &protocols[0], 3)

		value: XSyncValue
		SyncIntToValue(&value, 0)
		win.src.counter = SyncCreateCounter(d, value)
		xlib.ChangeProperty(
			d,
			win.src.window,
			p.atoms.net_wm_sync_request_counter,
			xlib.XA_CARDINAL,
			32,
			xlib.PropModeReplace,
			&win.src.counter,
			1,
		)
	} else {
		protocols := [2]xlib.Atom{p.atoms.wm_delete_window, p.atoms.net_wm_ping}
		xlib.SetWMProtocols(d, win.src.window, &protocols[0], 2)
	}

	window_set_title(win, name)
	xlib.MoveWindow(d, win.src.window, win.x, win.y)

	if .Allow_DND in flags {
		version: u32 = 5
		xlib.ChangeProperty(
			d,
			win.src.window,
			p.atoms.xdnd_aware,
			xlib.XA_ATOM,
			32,
			xlib.PropModeReplace,
			&version,
			1,
		)
	}

	xlib.SetWindowBackground(d, win.src.window, xlib.None)
	xlib.ClearWindow(d, win.src.window)
	xlib.SetWindowBackgroundPixmap(d, win.src.window, xlib.Pixmap(xlib.None))

	return win
}

x11_window_close :: proc(win: ^Window) {
	p := &info.platform
	if win == nil {return}
	xid := win.src.window
	gc := win.src.gc
	ic := win.src.ic
	cmap := win.src.colormap
	visual := win.src.visual
	counter := win.src.counter
	ctx := win.src.gl_context
	ext_destroyed := win.src.externally_destroyed
	drag_src := win.src.drag_source
	drag_ver := win.src.drag_version
	incr_abandoned := p.incr_dnd.active && p.incr_dnd.win == win
	win.src.window = 0
	win.src.gc = nil
	win.src.ic = nil
	win.src.colormap = 0
	win.src.visual = nil
	win.src.counter = 0
	win.src.gl_context = nil
	if p.windows != nil && xid != 0 {delete_key(&p.windows, xid)}
	if incr_abandoned {
		x11_incr_reset_slot(&p.incr_dnd)
		x11_send_xdnd_finished_ids(drag_src, xid, drag_ver, false)
	}
	x11_cancel_touches(match_win = win)
	x11_cancel_pens(match_win = win)
	if ctx != nil {x11_release_ctx(ctx, win)}
	if p.display == nil {
		if visual != nil {
			if p.gl_visual == visual {p.gl_visual = nil}
			xlib.Free(visual)
		}
		return
	}
	if ic != nil && !ext_destroyed {p_DestroyIC(ic)}
	if counter != 0 {SyncDestroyCounter(p.display, counter)}
	if gc != nil {xlib.FreeGC(p.display, gc)}
	if xid != 0 && !ext_destroyed {xlib.DestroyWindow(p.display, xid)}
	if cmap != 0 {xlib.FreeColormap(p.display, cmap)}
	if visual != nil {
		if p.gl_visual == visual {p.gl_visual = nil}
		xlib.Free(visual)
	}
	xlib.Flush(p.display)
}

x11_window_show :: proc(win: ^Window) {
	if info.platform.display == nil || win.src.window == 0 {return}
	xlib.MapRaised(info.platform.display, win.src.window)
	xlib.Flush(info.platform.display)
}

x11_window_hide :: proc(win: ^Window) {
	if info.platform.display == nil || win.src.window == 0 {return}
	xlib.UnmapWindow(info.platform.display, win.src.window)
	xlib.Flush(info.platform.display)
}

x11_window_move :: proc(win: ^Window, x, y: i32) {
	if info.platform.display == nil || win.src.window == 0 {return}
	xlib.MoveWindow(info.platform.display, win.src.window, x, y)
	xlib.Flush(info.platform.display)
}

@(private = "file")
x11_apply_size_hints_ex :: proc(win: ^Window, min_w, min_h, max_w, max_h: i32) {
	if info.platform.display == nil || win.src.window == 0 {return}
	sh: xlib.XSizeHints
	if min_w > 0 || min_h > 0 {
		sh.flags += {.PMinSize}
		sh.min_width, sh.min_height = min_w, min_h
	}
	if max_w > 0 || max_h > 0 {
		sh.flags += {.PMaxSize}
		sh.max_width, sh.max_height = max_w, max_h
	}
	if win.src.aspect_w > 0 && win.src.aspect_h > 0 {
		sh.flags += {.PAspect}
		sh.min_aspect = {win.src.aspect_w, win.src.aspect_h}
		sh.max_aspect = {win.src.aspect_w, win.src.aspect_h}
	}
	xlib.SetWMSizeHints(info.platform.display, win.src.window, &sh, xlib.XA_WM_NORMAL_HINTS)
	xlib.Flush(info.platform.display)
}

@(private = "file")
x11_apply_size_hints :: proc(win: ^Window) {
	x11_apply_size_hints_ex(win, win.src.min_w, win.src.min_h, win.src.max_w, win.src.max_h)
}

x11_window_resize :: proc(win: ^Window, w, h: i32) {
	if info.platform.display == nil || win.src.window == 0 {return}
	xlib.ResizeWindow(info.platform.display, win.src.window, u32(max(w, 1)), u32(max(h, 1)))
	if .NoResize in win.internal.flags {
		x11_apply_size_hints_ex(win, w, h, w, h)
	}
}

x11_window_set_aspect_ratio :: proc(win: ^Window, w, h: i32) {
	win.src.aspect_w, win.src.aspect_h = w, h
	x11_apply_size_hints(win)
}

x11_window_set_min_size :: proc(win: ^Window, w, h: i32) {
	win.src.min_w, win.src.min_h = w, h
	x11_apply_size_hints(win)
}

x11_window_set_max_size :: proc(win: ^Window, w, h: i32) {
	win.src.max_w, win.src.max_h = w, h
	x11_apply_size_hints(win)
}

x11_window_maximize :: proc(win: ^Window) {
	toggle_maximized(win, true)
	xlib.Flush(info.platform.display)
}

x11_window_minimize :: proc(win: ^Window) {
	if x11_window_is_maximized(win) {return}
	win.internal.old_x, win.internal.old_y = win.x, win.y
	win.internal.old_w, win.internal.old_h = win.w, win.h
	xlib.IconifyWindow(info.platform.display, win.src.window, info.platform.screen)
	xlib.Flush(info.platform.display)
}

x11_window_restore :: proc(win: ^Window) {
	d := info.platform.display
	if d == nil || win.src.window == 0 {return}
	toggle_maximized(win, false)
	if x11_window_is_minimized(win) {
		xlib.MapWindow(d, win.src.window)
	}
	xlib.Flush(d)
}

x11_window_focus :: proc(win: ^Window) {
	d := info.platform.display
	if d == nil || win.src.window == 0 {return}
	ev: xlib.XEvent
	ev.xclient.type = .ClientMessage
	ev.xclient.send_event = true
	ev.xclient.window = win.src.window
	ev.xclient.message_type = info.platform.atoms.net_active_window
	ev.xclient.format = 32
	ev.xclient.data.l[0] = 1
	xlib.SendEvent(d, xlib.DefaultRootWindow(d), false, {.SubstructureNotify, .SubstructureRedirect}, &ev)
	xlib.SetInputFocus(d, win.src.window, .RevertToPointerRoot, xlib.Time(xlib.CurrentTime))
	xlib.Flush(d)
}

x11_window_raise :: proc(win: ^Window) {
	if info.platform.display == nil || win.src.window == 0 {return}
	xlib.RaiseWindow(info.platform.display, win.src.window)
	if window_is_fullscreen(win) {
		x11_window_set_fullscreen(win, true)
	}
	xlib.Flush(info.platform.display)
}

x11_window_set_fullscreen :: proc(win: ^Window, fullscreen: bool) {
	if info.platform.display == nil || win.src.window == 0 {return}
	xlib.RaiseWindow(info.platform.display, win.src.window)
	set_net_wm_state(win, info.platform.atoms.net_wm_state_fullscreen, fullscreen)
	if .Translucent not_in win.internal.flags {
		change_cardinal32(win.src.window, info.platform.atoms.net_wm_bypass_compositor, fullscreen ? 1 : 0)
		xlib.Flush(info.platform.display)
	}
}

x11_window_set_floating :: proc(win: ^Window, floating: bool) {
	set_net_wm_state(win, info.platform.atoms.net_wm_state_above, floating)
}

x11_window_set_opacity :: proc(win: ^Window, opacity: u8) {
	if info.platform.display == nil || win.src.window == 0 {return}
	change_cardinal32(win.src.window, info.platform.atoms.net_wm_window_opacity, u32(opacity) * 0x01010101)
	xlib.Flush(info.platform.display)
}

x11_window_set_border :: proc(win: ^Window, border: bool) {
	if info.platform.display == nil || win.src.window == 0 {return}
	hints: struct {
		flags, functions, decorations: c.ulong,
		input_mode:                    c.long,
		status:                        c.ulong,
	}
	hints.flags = 2
	hints.decorations = border ? 1 : 0
	xlib.ChangeProperty(
		info.platform.display,
		win.src.window,
		info.platform.atoms.motif_wm_hints,
		info.platform.atoms.motif_wm_hints,
		32,
		xlib.PropModeReplace,
		&hints,
		i32(size_of(hints) / size_of(c.ulong)),
	)
	xlib.Flush(info.platform.display)
}

x11_window_set_title :: proc(win: ^Window, name: string) {
	d := info.platform.display
	if d == nil || win.src.window == 0 {return}
	n := strings.clone_to_cstring(name, context.temp_allocator)
	xlib.StoreName(d, win.src.window, n)
	xlib.ChangeProperty(
		d,
		win.src.window,
		info.platform.atoms.net_wm_name,
		info.platform.atoms.utf8_string,
		8,
		xlib.PropModeReplace,
		rawptr(n),
		i32(len(name)),
	)
}

x11_window_set_dnd :: proc(win: ^Window, allow: bool) {
	p := &info.platform
	if p.display == nil || win.src.window == 0 {return}
	if allow {
		version: u32 = 5
		xlib.ChangeProperty(
			p.display,
			win.src.window,
			p.atoms.xdnd_aware,
			xlib.XA_ATOM,
			32,
			xlib.PropModeReplace,
			&version,
			1,
		)
	} else {
		xlib.DeleteProperty(p.display, win.src.window, p.atoms.xdnd_aware)
		if p.incr_dnd.active && p.incr_dnd.win == win {
			x11_send_xdnd_finished(win, false)
			x11_incr_reset_slot(&p.incr_dnd)
		}
		win.src.drag_source = 0
		win.src.drag_format = 0
		win.src.drag_version = 0
		win.src.drag_type = .None
	}
	xlib.Flush(p.display)
}

x11_window_set_mouse_passthrough :: proc(win: ^Window, passthrough: bool) {
	d := info.platform.display
	if d == nil || win.src.window == 0 {return}
	if passthrough {
		region := xlib.CreateRegion()
		if region == nil {
			xlib.Flush(d)
			return
		}
		ShapeCombineRegion(
			d,
			win.src.window,
			2,
			/* ShapeInput */
			0,
			0,
			region,
			0,
			/* ShapeSet */
		)
		xlib.DestroyRegion(region)
	} else {
		ShapeCombineMask(d, win.src.window, 2, 0, 0, xlib.Pixmap(0), 0)
	}
	xlib.Flush(d)
}

x11_window_set_icon_ex :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	type: Icon_Flags,
) -> bool {
	if data == nil || w <= 0 || h <= 0 {return false}
	if info.platform.display == nil || win.src.window == 0 {return false}
	ch := int(layout(format).channels)
	if ch == 0 || i64(len(data)) < i64(w) * i64(h) * i64(ch) {return false}
	count := uint(w) * uint(h)
	icon := make([]u32, count + 2)
	defer delete(icon)
	icon[0] = u32(w)
	icon[1] = u32(h)
	for y in 0 ..< int(h) {
		for x in 0 ..< int(w) {
			i := (y * int(w) + x)
			px: [4]u8
			read_pixel(raw_data(data), i, format, &px)
			a := u32(px[3])
			icon[2 + i] = (a << 24) | (u32(px[0]) << 16) | (u32(px[1]) << 8) | u32(px[2])
		}
	}
	xlib.ChangeProperty(
		info.platform.display,
		win.src.window,
		info.platform.atoms.net_wm_icon,
		xlib.XA_CARDINAL,
		32,
		xlib.PropModeReplace,
		raw_data(icon),
		i32(len(icon)),
	)
	return true
}


x11_window_set_cursor :: proc(win: ^Window, mouse: ^Cursor) -> bool {
	if mouse == nil || win == nil || info.platform.display == nil || win.src.window == 0 {return false}
	xlib.DefineCursor(info.platform.display, win.src.window, xlib.Cursor(mouse^))
	xlib.Flush(info.platform.display)
	return true
}

x11_create_cursor_standard :: proc(icon: Cursor_Shape) -> ^Cursor {
	i := icon
	if i == .Count {i = .Normal}
	if info.platform.display == nil {return nil}
	handle := xlib.CreateFontCursor(info.platform.display, cursor_shape(i))
	if handle == 0 {return nil}
	m := new(Cursor)
	m^ = Cursor(handle)
	return m
}

x11_create_cursor :: proc(data: []u8, w, h: i32, format: Format) -> ^Cursor {
	if data == nil || w <= 0 || h <= 0 {return nil}
	if info.platform.display == nil {return nil}
	ch := int(layout(format).channels)
	if ch == 0 || i64(len(data)) < i64(w) * i64(h) * i64(ch) {return nil}
	img := xlib.cursorImageCreate(w, h)
	if img == nil {return nil}
	defer xlib.cursorImageDestroy(img)

	img.version = 1
	img.size = xlib.CursorDim(max(w, h))
	img.width = xlib.CursorDim(w)
	img.height = xlib.CursorDim(h)
	img.xhot, img.yhot, img.delay = 0, 0, 0

	for i in 0 ..< int(w * h) {
		px: [4]u8
		read_pixel(raw_data(data), i, format, &px)
		([^]xlib.CursorPixel)(img.pixels)[i] = xlib.CursorPixel(
			(u32(px[3]) << 24) | (u32(px[0]) << 16) | (u32(px[1]) << 8) | u32(px[2]),
		)
	}

	cursor := xlib.cursorImageLoadCursor(info.platform.display, img)
	if cursor == 0 {return nil}
	m := new(Cursor)
	m^ = Cursor(cursor)
	return m
}

x11_free_cursor :: proc(mouse: ^Cursor) {
	if mouse == nil || info.platform.display == nil {return}
	handle := xlib.Cursor(mouse^)
	if handle != 0 {xlib.FreeCursor(info.platform.display, handle)}
}

x11_window_move_cursor :: proc(win: ^Window, x, y: i32) {
	if info.platform.display == nil || win.src.window == 0 {return}
	xlib.WarpPointer(info.platform.display, xlib.Window(0), win.src.window, 0, 0, 0, 0, x, y)
	xlib.Flush(info.platform.display)
}

x11_window_set_cursor_visible :: proc(win: ^Window, show: bool) {
	d := info.platform.display
	if d == nil || win.src.window == 0 {return}
	if show {
		if win.internal.mouse != nil && uintptr(win.internal.mouse^) != 0 {
			xlib.DefineCursor(d, win.src.window, xlib.Cursor(win.internal.mouse^))
		} else {
			xlib.UndefineCursor(d, win.src.window)
		}
	} else if info.platform.hidden_cursor != 0 {
		xlib.DefineCursor(d, win.src.window, info.platform.hidden_cursor)
	}
	xlib.Flush(d)
}

x11_window_flash :: proc(win: ^Window, request: Flash_Request) {
	p := &info.platform
	if p.display == nil || win.src.window == 0 {return}
	switch request {
	case .Cancel:
		win.src.flash_end = 0
	case .Briefly:
		if window_is_in_focus(win) {return}
		win.src.flash_end = unix_time_ns() + 500_000_000
	case .UntilFocused:
		if window_is_in_focus(win) {return}
		win.src.flash_end = max(u64)
	}
	ev: xlib.XEvent
	ev.xclient.type = .ClientMessage
	ev.xclient.send_event = true
	ev.xclient.message_type = p.atoms.net_wm_state
	ev.xclient.window = win.src.window
	ev.xclient.format = 32
	ev.xclient.data.l[0] = request == .Cancel ? 0 : 1
	ev.xclient.data.l[1] = int(p.atoms.net_wm_demands_attention)
	ev.xclient.data.l[2] = 1
	xlib.SendEvent(
		p.display,
		xlib.DefaultRootWindow(p.display),
		false,
		{.SubstructureNotify, .SubstructureRedirect},
		&ev,
	)
	xlib.Flush(p.display)
}

x11_window_fetch_size :: proc(win: ^Window) {
	if info.platform.display == nil || win.src.window == 0 {return}
	root: xlib.Window
	x, y: i32
	w, h, border, depth: u32
	if xlib.GetGeometry(
		info.platform.display,
		xlib.Drawable(win.src.window),
		&root,
		&x,
		&y,
		&w,
		&h,
		&border,
		&depth,
	) != .Success {return}
	win.w, win.h = i32(w), i32(h)
	win.src.w, win.src.h = i32(w), i32(h)
}

x11_window_mouse :: proc(win: ^Window, x, y: ^i32) -> bool {
	if info.platform.display == nil || win.src.window == 0 {return false}
	root, child: xlib.Window
	root_x, root_y, win_x, win_y: i32
	mask: xlib.KeyMask
	ok := xlib.QueryPointer(
		info.platform.display,
		win.src.window,
		&root,
		&child,
		&root_x,
		&root_y,
		&win_x,
		&win_y,
		&mask,
	)
	if x != nil {x^ = win_x}
	if y != nil {y^ = win_y}
	return i32(ok) != 0
}

x11_get_global_mouse :: proc(x, y: ^i32) -> bool {
	d := info.platform.display
	if d == nil {return false}
	root, child: xlib.Window
	rx, ry, wx, wy: i32
	mask: xlib.KeyMask
	ok := xlib.QueryPointer(
		d,
		xlib.DefaultRootWindow(d),
		&root,
		&child,
		&rx,
		&ry,
		&wx,
		&wy,
		&mask,
	)
	if i32(ok) == 0 {return false}
	if x != nil {x^ = rx}
	if y != nil {y^ = ry}
	return true
}

x11_window_capture_mouse :: proc(win: ^Window, state: bool) {
	d := info.platform.display
	if d == nil {return}
	if state {
		if win.src.window == 0 {return}
		xlib.GrabPointer(
			d,
			win.src.window,
			true,
			{.ButtonPress, .ButtonRelease, .PointerMotion},
			.GrabModeAsync,
			.GrabModeAsync,
			win.src.window,
			xlib.Cursor(0),
			xlib.Time(xlib.CurrentTime),
		)
	} else {
		xlib.UngrabPointer(d, xlib.Time(xlib.CurrentTime))
	}
	xlib.Flush(d)
}

x11_set_raw_mouse_mode :: proc(win: ^Window, state: bool) {
	p := &info.platform
	if !p.xi_available || p.display == nil {return}
	mask: [(i32(xlib.XIEventType.RawMotion) / 8) + 1]u8
	if state {xlib.XISetMask(&mask[0], .RawMotion)}
	em: xlib.XIEventMask
	em.deviceid = xlib.XIAllMasterDevices
	em.mask_len = i32(len(mask))
	em.mask = &mask[0]
	xlib.XISelectEvents(p.display, xlib.DefaultRootWindow(p.display), &em, 1)
}

x11_window_is_hidden :: proc(win: ^Window) -> bool {
	d := info.platform.display
	if d == nil || win.src.window == 0 {return true}
	attr: xlib.XWindowAttributes
	if xlib.GetWindowAttributes(d, win.src.window, &attr) == 0 {return true}
	return attr.map_state != .IsViewable
}

x11_window_is_minimized :: proc(win: ^Window) -> bool {
	d := info.platform.display
	if d == nil || win.src.window == 0 {return false}
	actual: xlib.Atom
	format: i32
	nitems, after: uint
	props: rawptr
	status := xlib.GetWindowProperty(
		d,
		win.src.window,
		info.platform.atoms.wm_state,
		0,
		1,
		false,
		xlib.Atom(xlib.AnyPropertyType),
		&actual,
		&format,
		&nitems,
		&after,
		&props,
	)
	defer xlib.Free(props)
	if status != 0 || props == nil || nitems == 0 {return false}
	state := ([^]c.long)(props)
	return state[0] == c.long(xlib.WMHintState.IconicState)
}

x11_window_is_maximized :: proc(win: ^Window) -> bool {
	d := info.platform.display
	if d == nil || win.src.window == 0 {return false}
	actual: xlib.Atom
	format: i32
	nitems, after: uint
	props: rawptr
	status := xlib.GetWindowProperty(
		d,
		win.src.window,
		info.platform.atoms.net_wm_state,
		0,
		~int(0),
		false,
		xlib.XA_ATOM,
		&actual,
		&format,
		&nitems,
		&after,
		&props,
	)
	defer xlib.Free(props)
	if status != 0 || actual != xlib.XA_ATOM || props == nil {return false}
	atoms := ([^]xlib.Atom)(props)
	vert, horz := false, false
	for i in 0 ..< int(nitems) {
		if atoms[i] == info.platform.atoms.net_wm_state_maximized_vert {vert = true}
		if atoms[i] == info.platform.atoms.net_wm_state_maximized_horz {horz = true}
	}
	return vert && horz
}

x11_window_is_floating :: proc(win: ^Window) -> bool {
	d := info.platform.display
	if d == nil || win.src.window == 0 {return false}
	actual: xlib.Atom
	format: i32
	nitems, after: uint
	props: rawptr
	status := xlib.GetWindowProperty(
		d,
		win.src.window,
		info.platform.atoms.net_wm_state,
		0,
		~int(0),
		false,
		xlib.XA_ATOM,
		&actual,
		&format,
		&nitems,
		&after,
		&props,
	)
	defer xlib.Free(props)
	if status != 0 || actual != xlib.XA_ATOM || props == nil {return false}
	atoms := ([^]xlib.Atom)(props)
	for i in 0 ..< int(nitems) {
		if atoms[i] == info.platform.atoms.net_wm_state_above {return true}
	}
	return false
}

x11_window_get_monitor :: proc(win: ^Window) -> ^Monitor {
	center_x := win.x + win.w / 2
	center_y := win.y + win.h / 2
	for node := info.monitors.list.head; node != nil; node = node.next {
		if node.disconnected {continue}
		m := &node.mon
		if center_x >= m.x &&
		   center_x < m.x + m.mode.w &&
		   center_y >= m.y &&
		   center_y < m.y + m.mode.h {
			return m
		}
	}
	return primary_monitor()
}

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

x11_poll_events :: proc() {
	reset_prev_state()
	x11_check_dnd_incr_deadline()
	d := info.platform.display
	if d == nil {return}
	xlib.Pending(d)
	for xlib.QLength(d) > 0 {
		handle_event()
		xlib.Flush(d)
	}
}

@(private = "file")
x11_wait_stop_pending :: proc(p: ^X11_Info) -> bool {
	fd := posix.pollfd{fd = p.event_wait_stop[0], events = {.IN}}
	posix.poll(&fd, 1, 0)
	return .IN in fd.revents
}

@(private = "file")
x11_drain_wait_pipe :: proc(p: ^X11_Info) {
	for _ in 0 ..< 16 {
		if !x11_wait_stop_pending(p) {return}
		buf: [64]u8
		posix.read(p.event_wait_stop[0], &buf[0], len(buf))
	}
}

x11_wait_for_event :: proc(wait_ms: i32) {
	if wait_ms == 0 {return}
	p := &info.platform
	d := p.display
	if d == nil {return}
	if !ensure_wait_pipe() {return}
	if x11_wait_stop_pending(p) {
		x11_drain_wait_pipe(p)
		return
	}

	fds: [2]posix.pollfd
	fds[0] = {fd = posix.FD(xlib.ConnectionNumber(d)), events = {.IN}}
	fds[1] = {fd = p.event_wait_stop[0], events = {.IN}}

	deadline := wait_ms < 0 ? u64(max(u64)) : unix_time_ns() + u64(wait_ms) * 1_000_000
	for xlib.Pending(d) == 0 {
		timeout: i32 = -1
		if wait_ms >= 0 {
			left := deadline - unix_time_ns()
			if i64(left) <= 0 {break}
			timeout = i32(left / 1_000_000)
		}
		n := posix.poll(&fds[0], 2, c.int(timeout))
		if n <= 0 {break}
		if .IN in fds[1].revents {
			x11_drain_wait_pipe(p)
			return
		}
		if .IN not_in fds[0].revents {break}
	}
}

x11_stop_check_events :: proc() {
	p := &info.platform
	if !ensure_wait_pipe() {return}
	if x11_wait_stop_pending(p) {return}
	byte: u8 = 0
	posix.write(p.event_wait_stop[1], &byte, 1)
}

raw_delta_x, raw_delta_y: f32

@(private = "file")
x11_incr_reset_slot :: proc(s: ^X11_Incr_State) {
	if s.data != nil {delete(s.data)}
	s^ = {}
}

@(private = "file")
x11_incr_reset :: proc() {
	p := &info.platform
	x11_incr_reset_slot(&p.incr_clip)
	x11_incr_reset_slot(&p.incr_dnd)
}

@(private = "file")
x11_incr_begin_slot :: proc(s: ^X11_Incr_State, win: ^Window, property: xlib.Atom, expected: int, deadline_ns: u64) -> bool {
	if s.active {return false}
	s^ = {}
	s.active = true
	s.win = win
	s.property = property
	s.expected = expected
	s.deadline_ns = deadline_ns
	s.data = make([dynamic]u8)
	return true
}

@(private = "file")
x11_incr_target_slot :: proc(s: ^X11_Incr_State) -> xlib.Window {
	p := &info.platform
	if s.win != nil {return s.win.src.window}
	return p.helper_window
}

@(private = "file")
x11_incr_read_chunk :: proc(s: ^X11_Incr_State, ev: ^xlib.XEvent) -> bool {
	p := &info.platform
	d := p.display
	actual: xlib.Atom
	format: i32
	nitems, after: uint
	props: rawptr
	status := xlib.GetWindowProperty(
		d,
		ev.xproperty.window,
		s.property,
		0,
		~int(0),
		true,
		xlib.Atom(xlib.AnyPropertyType),
		&actual,
		&format,
		&nitems,
		&after,
		&props,
	)
	defer xlib.Free(props)
	if status != 0 {return false}
	// Zero-length terminator chunk (property deleted): done regardless of
	// the format reported for the empty/deleted property.
	if nitems == 0 {
		s.done = true
		return true
	}
	if props == nil {return false}
	if format != 8 && format != 16 && format != 32 {return false}
	nbytes := int(nitems) * (int(format) / 8)
	if s.actual_type == 0 {s.actual_type = actual}
	bytes := ([^]u8)(props)[:nbytes]
	append(&s.data, ..bytes)
	return false
}

@(private = "file")
x11_send_xdnd_finished_ids :: proc(source: xlib.Window, target: xlib.Window, version: i32, success: bool) {
	p := &info.platform
	if version < 2 || source == 0 || p.display == nil {return}
	reply: xlib.XEvent
	reply.xclient.type = .ClientMessage
	reply.xclient.window = source
	reply.xclient.message_type = p.atoms.xdnd_finished
	reply.xclient.format = 32
	reply.xclient.data.l[0] = int(target)
	reply.xclient.data.l[1] = success ? 1 : 0
	reply.xclient.data.l[2] = success ? int(p.atoms.xdnd_action_copy) : 0
	xlib.SendEvent(p.display, source, false, {}, &reply)
	xlib.Flush(p.display)
}

@(private = "file")
x11_send_xdnd_finished :: proc(win: ^Window, success: bool) {
	x11_send_xdnd_finished_ids(win.src.drag_source, win.src.window, win.src.drag_version, success)
}

@(private = "file")
x11_finish_dnd_incr :: proc(win: ^Window) {
	p := &info.platform
	s := &p.incr_dnd
	if win == nil {
		x11_incr_reset_slot(s)
		return
	}
	ok := (s.expected == 0 || len(s.data) >= s.expected) &&
		(win.src.drag_type == .Text || win.src.drag_type == .File)
	if ok && win.src.drag_type == .Text {
		out := make([]u8, len(s.data) + 1, context.temp_allocator)
		copy(out, s.data[:])
		data_drop_callback(win, cstring(&out[0]), uint(len(out)), .Text)
	} else if ok && win.src.drag_type == .File {
		unix_parse_uri(win, string(s.data[:]))
	}
	x11_send_xdnd_finished(win, ok)
	win.src.drag_source = 0
	win.src.drag_format = 0
	win.src.drag_version = 0
	win.src.drag_type = .None
	x11_incr_reset_slot(s)
}

@(private = "file")
x11_abandon_dnd_incr :: proc() {
	p := &info.platform
	s := &p.incr_dnd
	if !s.active {return}
	win := s.win
	x11_incr_reset_slot(s)
	if win != nil {
		x11_send_xdnd_finished(win, false)
		win.src.drag_source = 0
		win.src.drag_format = 0
		win.src.drag_version = 0
		win.src.drag_type = .None
	}
}

@(private = "file")
x11_check_dnd_incr_deadline :: proc() {
	p := &info.platform
	s := &p.incr_dnd
	if s.active && s.deadline_ns != 0 && unix_time_ns() > s.deadline_ns {
		x11_abandon_dnd_incr()
	}
}

handle_event :: proc() {
	x11_check_dnd_incr_deadline()
	d := info.platform.display
	ev: xlib.XEvent
	xlib.NextEvent(d, &ev)

	if ev.type != .GenericEvent {
		raw_delta_x = 0
		raw_delta_y = 0
	}

	if ev.type == .GenericEvent {
		cookie := &ev.xcookie
		if i32(xlib.GetEventData(d, cookie)) != 0 {
			if cookie.data != nil && info.platform.xrr_opcode != 0 &&
			   cookie.extension == info.platform.xrr_opcode {
				x11_poll_monitors()
			} else if cookie.data != nil && info.platform.xi_opcode != 0 &&
			          cookie.extension == info.platform.xi_opcode {
				#partial switch xlib.XIEventType(cookie.evtype) {
				case .RawMotion:
					raw := (^xlib.XIRawEvent)(cookie.data)
					if raw.valuators.mask_len != 0 && raw.raw_values != nil {
						index := 0
						if xlib.XIMaskIsSet(raw.valuators.mask, 0) {
							raw_delta_x += f32(raw.raw_values[index])
							index += 1
						}
						if xlib.XIMaskIsSet(raw.valuators.mask, 1) {
							raw_delta_y += f32(raw.raw_values[index])
						}
						info.vector_x = raw_delta_x
						info.vector_y = raw_delta_y
						if info.root != nil {
							raw_motion_callback(info.root, info.vector_x, info.vector_y)
						}
					}
				case .TouchBegin, .TouchUpdate, .TouchEnd:
					x11_handle_touch((^XI_Device_Event)(cookie.data))
				case .Motion, .ButtonPress, .ButtonRelease, .Enter, .Leave:
					x11_handle_pen((^XI_Device_Event)(cookie.data))
				case .HierarchyChanged:
					x11_handle_hierarchy((^XI_Hierarchy_Event)(cookie.data))
				case:
				}
			}
			xlib.FreeEventData(d, cookie)
		}
		return
	}

	if info.platform.xrr_event_base != 0 {
		et := i32(ev.type)
		if et == info.platform.xrr_event_base || et == info.platform.xrr_event_base + 1 {
			x11_poll_monitors()
			return
		}
	}

	// X11 sends auto-repeat as release+press with identical timestamps.
	key_repeat := false
	if ev.type == .KeyRelease && xlib.Pending(d) > 0 {
		next: xlib.XEvent
		xlib.PeekEvent(d, &next)
		if next.type == .KeyPress &&
		   next.xany.window == ev.xany.window &&
		   ev.xkey.time == next.xkey.time &&
		   ev.xkey.keycode == next.xkey.keycode {
			xlib.NextEvent(d, &next)
			ev = next
			key_repeat = true
		}
	}

	{
		p := &info.platform
		slots: [2]^X11_Incr_State = {&p.incr_clip, &p.incr_dnd}
		for slot in slots {
			s := slot
			if ev.type == .PropertyNotify && s.active &&
			   ev.xproperty.state == .PropertyNewValue &&
			   ev.xproperty.window == x11_incr_target_slot(s) &&
			   ev.xproperty.atom == s.property {
				is_dnd := slot == &p.incr_dnd
				win := s.win
				if x11_incr_read_chunk(s, &ev) && is_dnd {
					x11_finish_dnd_incr(win)
				}
				return
			}
		}
	}

	if ev.type == .SelectionRequest {
		handle_clipboard_selection(&ev)
		return
	}
	if ev.type == .SelectionClear {
		p := &info.platform
		if ev.xselectionclear.selection == p.atoms.clipboard &&
		   ev.xselectionclear.window == p.helper_window &&
		   xlib.GetSelectionOwner(d, p.atoms.clipboard) != p.helper_window {
			destroy_transfer_data(p.unix_clipboard)
			p.unix_clipboard = {}
		}
		return
	}
	if ev.type == .SelectionNotify &&
	   ev.xselection.requestor == info.platform.helper_window &&
	   ev.xselection.selection == info.platform.atoms.clipboard {
		p := &info.platform
		if ev.xselection.selection == p.sel_expect_selection &&
		   ev.xselection.target == p.sel_expect_target &&
		   (ev.xselection.property == p.sel_expect_property || ev.xselection.property == 0) {
			p.sel_notify_property = ev.xselection.property
			p.sel_notify_valid = true
		}
		return
	}

	win := info.platform.windows[ev.xany.window]
	if win == nil {return}

	if win.src.flash_end != 0 {
		if win.src.flash_end <= unix_time_ns() || window_is_in_focus(win) {
			x11_window_flash(win, .Cancel)
		}
	}

	#partial switch ev.type {
	case .KeyPress:
		update_mods(win, ev.xkey.state)
		key := key_from_api(ev.xkey.keycode)

		if win.src.ic != nil {
			buffer: [100]u8
			status: xlib.LookupStringStatus
			count := xlib.Xutf8LookupString(
				win.src.ic,
				&ev.xkey,
				cstring(&buffer[0]),
				i32(len(buffer) - 1),
				nil,
				&status,
			)
			if status == .BufferOverflow && count > 0 {
				big := make([]u8, int(count) + 1, context.temp_allocator)
				count = xlib.Xutf8LookupString(
					win.src.ic,
					&ev.xkey,
					cstring(&big[0]),
					i32(len(big) - 1),
					nil,
					&status,
				)
				if status == .LookupChars || status == .LookupBoth {
					bytes := big[:int(count)]
					for len(bytes) > 0 {
						r, size := utf8.decode_rune(bytes)
						if size <= 0 {break}
						key_char_callback(win, u32(r))
						bytes = bytes[size:]
					}
				}
			} else if status == .LookupChars || status == .LookupBoth {
				bytes := buffer[:int(count)]
				for len(bytes) > 0 {
					r, size := utf8.decode_rune(bytes)
					if size <= 0 {break}
					key_char_callback(win, u32(r))
					bytes = bytes[size:]
				}
			}
		} else {
			buffer: [100]u8
			keysym: xlib.KeySym
			compose: xlib.XComposeStatus
			count := xlib.LookupString(
				&ev.xkey,
				&buffer[0],
				i32(len(buffer) - 1),
				&keysym,
				&compose,
			)
			if count > 0 {
				bytes := buffer[:int(count)]
				for len(bytes) > 0 {
					r, size := utf8.decode_rune(bytes)
					if size <= 0 {break}
					key_char_callback(win, u32(r))
					bytes = bytes[size:]
				}
			}
		}
		key_callback(win, key, win.internal.mod, key_repeat, true)

	case .KeyRelease:
		update_mods(win, ev.xkey.state)
		key := key_from_api(ev.xkey.keycode)
		key_callback(win, key, win.internal.mod, false, false)

	case .ButtonPress:
		scroll :=
			int(ev.xbutton.button) >= 4 && int(ev.xbutton.button) <= 7
		scroll_x, scroll_y: f32
		value: Mouse_Button
		switch ev.xbutton.button {
		case .Button1:
			value = .Left
		case .Button2:
			value = .Middle
		case .Button3:
			value = .Right
		case .Button4:
			scroll_y = 1
		case .Button5:
			scroll_y = -1
		case xlib.MouseButton(6):
			scroll_x = 1
		case xlib.MouseButton(7):
			scroll_x = -1
		case:
			n := int(ev.xbutton.button)
			value = Mouse_Button(n - 5) if n >= 8 && n - 5 < int(Mouse_Button.Count) else .Count
		}
		if scroll {
			update_mods(win, ev.xbutton.state)
			mouse_scroll_callback(win, scroll_x, scroll_y)
			break
		}
		if int(value) >= int(Mouse_Button.Count) {break}
		update_mods(win, ev.xbutton.state)
		mouse_button_callback(win, value, true)

	case .ButtonRelease:
		if int(ev.xbutton.button) >= 4 && int(ev.xbutton.button) <= 7 {break}
		value: Mouse_Button
		switch ev.xbutton.button {
		case .Button1:
			value = .Left
		case .Button2:
			value = .Middle
		case .Button3:
			value = .Right
		case .Button4, .Button5, xlib.MouseButton(6), xlib.MouseButton(7):
			break
		case:
			n := int(ev.xbutton.button)
			value = Mouse_Button(n - 5) if n >= 8 && n - 5 < int(Mouse_Button.Count) else .Count
		}
		if int(value) >= int(Mouse_Button.Count) {break}
		update_mods(win, ev.xbutton.state)
		mouse_button_callback(win, value, false)

	case .MotionNotify:
		update_mods(win, ev.xmotion.state)
		mouse_motion_callback(win, ev.xmotion.x, ev.xmotion.y)

	case .Expose:
		window_refresh_callback(
			win,
			ev.xexpose.x,
			ev.xexpose.y,
			ev.xexpose.width,
			ev.xexpose.height,
		)
		if ADVANCED_SMOOTH_RESIZE && win.src.counter != 0 {
			value: XSyncValue
			SyncIntToValue(&value, i32(win.src.counter_value))
			SyncSetCounter(d, win.src.counter, value)
		}

	case .PropertyNotify:
		if ev.xproperty.state != .PropertyNewValue {return}
		if ev.xproperty.atom == info.platform.atoms.wm_state {
			if x11_window_is_minimized(win) && .Minimize not_in win.internal.flags {
				window_minimized_callback(win)
				return
			}
		} else if ev.xproperty.atom == info.platform.atoms.net_wm_state {
			if x11_window_is_maximized(win) && .Maximize not_in win.internal.flags {
				window_maximized_callback(win, win.x, win.y, win.w, win.h)
				return
			}
		}
		window_check_mode(win)

	case .MapNotify, .UnmapNotify:
		window_check_mode(win)

	case .DestroyNotify:
		drag_src := win.src.drag_source
		drag_ver := win.src.drag_version
		drag_tgt := win.src.window
		incr_abandoned := info.platform.incr_dnd.active && info.platform.incr_dnd.win == win
		win.src.externally_destroyed = true
		if info.platform.windows != nil {delete_key(&info.platform.windows, win.src.window)}
		win.src.window = 0
		if incr_abandoned {
			x11_incr_reset_slot(&info.platform.incr_dnd)
			x11_send_xdnd_finished_ids(drag_src, drag_tgt, drag_ver, false)
		}
		x11_cancel_touches(match_win = win)
		x11_cancel_pens(match_win = win)
		if x11_window_linked(win) {
			window_close_callback(win)
			if x11_window_linked(win) {
				win.internal.should_close = true
			}
		}

	case .ClientMessage:
		p := &info.platform
		if ev.xclient.format != 32 {break}
		if ev.xclient.message_type == p.atoms.wm_protocols {
			if ADVANCED_SMOOTH_RESIZE &&
			   ev.xclient.data.l[0] == int(p.atoms.net_wm_sync_request) {
				window_refresh_callback(win, 0, 0, win.w, win.h)
				win.src.counter_value =
					i64(ev.xclient.data.l[2]) | (i64(ev.xclient.data.l[3]) << 32)
				value: XSyncValue
				SyncIntToValue(&value, i32(win.src.counter_value))
				SyncSetCounter(d, win.src.counter, value)
				break
			}
			if ev.xclient.data.l[0] == int(p.atoms.wm_delete_window) {
				window_close_callback(win)
				break
			}
			if ev.xclient.data.l[0] == int(p.atoms.net_wm_ping) {
				reply := ev
				reply.xclient.window = xlib.DefaultRootWindow(d)
				xlib.SendEvent(d, reply.xclient.window, false, {.SubstructureNotify, .SubstructureRedirect}, &reply)
				break
			}
			break
		}

		if .Allow_DND not_in win.internal.flags {break}

		drag_x, drag_y := win.internal.last_mouse_x, win.internal.last_mouse_y
		switch ev.xclient.message_type {
		case p.atoms.xdnd_enter:
			win.src.drag_source = xlib.Window(ev.xclient.data.l[0])
			win.src.drag_version = i32(int(ev.xclient.data.l[1]) >> 24)
			win.src.drag_format = 0
			count: uint
			formats: [^]xlib.Atom
			real_formats: [3]xlib.Atom
			list := (int(ev.xclient.data.l[1]) & 1) != 0
			if list {
				actual_type: xlib.Atom
				actual_format: i32
				bytes_after: uint
				props: rawptr
				xlib.GetWindowProperty(
					d,
					win.src.drag_source,
					p.atoms.xdnd_type_list,
					0,
					~int(0),
					false,
					xlib.XA_ATOM,
					&actual_type,
					&actual_format,
					&count,
					&bytes_after,
					&props,
				)
				formats = ([^]xlib.Atom)(props)
			} else {
				count = 0
				for i in 2 ..< 5 {
					if ev.xclient.data.l[i] != 0 {
						real_formats[count] = xlib.Atom(ev.xclient.data.l[i])
						count += 1
					}
				}
				formats = &real_formats[0]
			}

			win.src.drag_type = .None
			if formats != nil && win.src.drag_version >= 1 && win.src.drag_version <= 5 {
				for i in 0 ..< int(count) {
					if formats[i] ==
					   p.atoms.xtext_uri_list {win.src.drag_type = .File} else if formats[i] == p.atoms.xtext_plain {win.src.drag_type = .Text} else {continue}
					win.src.drag_format = formats[i]
					break
				}
			}
			if list && formats != nil {xlib.Free(formats)}

			data_drag_callback(win, win.src.drag_type, .Enter, drag_x, drag_y)

		case p.atoms.xdnd_position:
			if win.src.drag_source == 0 ||
			   xlib.Window(ev.xclient.data.l[0]) != win.src.drag_source {break}
			xabs := i32((ev.xclient.data.l[2] >> 16) & 0xffff)
			yabs := i32(ev.xclient.data.l[2] & 0xffff)
			dummy: xlib.Window
			xpos, ypos: i32
			xlib.TranslateCoordinates(
				d,
				xlib.DefaultRootWindow(d),
				win.src.window,
				xabs,
				yabs,
				&xpos,
				&ypos,
				&dummy,
			)
			drag_x, drag_y = xpos, ypos

			mouse_motion_callback(win, xpos, ypos)

			reply: xlib.XEvent
			reply.xclient.type = .ClientMessage
			reply.xclient.window = win.src.drag_source
			reply.xclient.message_type = p.atoms.xdnd_status
			reply.xclient.format = 32
			reply.xclient.data.l[0] = int(win.src.window)
			reply.xclient.data.l[2] = 0
			reply.xclient.data.l[3] = 0
			if win.src.drag_format != 0 {
				reply.xclient.data.l[1] = 1
				if win.src.drag_version >= 2 {reply.xclient.data.l[4] = int(p.atoms.xdnd_action_copy)}
			}
			xlib.SendEvent(d, win.src.drag_source, false, {}, &reply)
			xlib.Flush(d)

			data_drag_callback(win, win.src.drag_type, .Move, drag_x, drag_y)

		case p.atoms.xdnd_leave:
			if win.src.drag_source == 0 ||
			   xlib.Window(ev.xclient.data.l[0]) != win.src.drag_source {break}
			data_drag_callback(win, win.src.drag_type, .Exit, drag_x, drag_y)
			win.src.drag_source = 0
			win.src.drag_format = 0
			win.src.drag_version = 0
			win.src.drag_type = .None

		case p.atoms.xdnd_drop:
			if win.src.drag_source == 0 ||
			   xlib.Window(ev.xclient.data.l[0]) != win.src.drag_source {break}
			if win.src.drag_format != 0 {
				t := xlib.Time(xlib.CurrentTime)
				if win.src.drag_version >= 1 {t = xlib.Time(ev.xclient.data.l[2])}
				xlib.ConvertSelection(
					d,
					p.atoms.xdnd_selection,
					win.src.drag_format,
					p.atoms.xdnd_selection,
					win.src.window,
					t,
				)
			} else {
				x11_send_xdnd_finished(win, false)
				win.src.drag_source = 0
				win.src.drag_format = 0
				win.src.drag_version = 0
				win.src.drag_type = .None
			}
		}

	case .FocusIn:
		if ev.xfocus.mode == .NotifyGrab || ev.xfocus.mode == .NotifyUngrab {break}
		if win.src.ic != nil {xlib.SetICFocus(win.src.ic)}
		window_focus_callback(win, true)

	case .FocusOut:
		if ev.xfocus.mode == .NotifyGrab || ev.xfocus.mode == .NotifyUngrab {break}
		if win.src.ic != nil {xlib.UnsetICFocus(win.src.ic)}
		window_focus_callback(win, false)

	case .EnterNotify:
		mouse_notify_callback(win, ev.xcrossing.x, ev.xcrossing.y, true)

	case .LeaveNotify:
		mouse_notify_callback(win, win.internal.last_mouse_x, win.internal.last_mouse_y, false)

	case .ReparentNotify:
		win.src.parent = ev.xreparent.parent

	case .ConfigureNotify:
		if ev.xconfigure.width != win.src.w || ev.xconfigure.height != win.src.h {
			win.src.w, win.src.h = ev.xconfigure.width, ev.xconfigure.height
			window_resized_callback(win, ev.xconfigure.width, ev.xconfigure.height)
			window_check_mode(win)
		}
		x, y := ev.xconfigure.x, ev.xconfigure.y
		root := xlib.DefaultRootWindow(d)
		if i32(ev.xany.send_event) == 0 && win.src.parent != root {
			dummy: xlib.Window
			xlib.TranslateCoordinates(d, win.src.parent, root, x, y, &x, &y, &dummy)
		}
		if x != win.src.x || y != win.src.y {
			win.src.x, win.src.y = x, y
			window_moved_callback(win, x, y)
		}

	case .SelectionRequest:
		handle_clipboard_selection(&ev)

	case .SelectionNotify:
		p := &info.platform
		if ev.xselection.selection != p.atoms.xdnd_selection ||
		   .Allow_DND not_in win.internal.flags {
			break
		}
		if ev.xselection.property == 0 {
			x11_send_xdnd_finished(win, false)
			win.src.drag_source = 0
			win.src.drag_format = 0
			win.src.drag_version = 0
			win.src.drag_type = .None
			break
		}
		actual_type: xlib.Atom
		actual_format: i32
		result, bytes_after: uint
		data: rawptr
		xlib.GetWindowProperty(
			d,
			ev.xselection.requestor,
			ev.xselection.property,
			0,
			~int(0),
			true,
			xlib.Atom(xlib.AnyPropertyType),
			&actual_type,
			&actual_format,
			&result,
			&bytes_after,
			&data,
		)
		defer xlib.Free(data)
		if actual_type == p.atoms.incr && data != nil {
			expected := 0
			if actual_format == 32 && result >= 1 {
				expected = int(([^]u32)(data)[0])
			}
			if !x11_incr_begin_slot(&p.incr_dnd, win, ev.xselection.property, expected, unix_time_ns() + 5_000_000_000) {
				x11_send_xdnd_finished(win, false)
				win.src.drag_source = 0
				win.src.drag_format = 0
				win.src.drag_version = 0
				win.src.drag_type = .None
			}
			break
		}
		success := actual_type != 0 && data != nil
		if success && (actual_format == 8 || actual_format == 16 || actual_format == 32) {
			nbytes := int(result) * (int(actual_format) / 8)
			bytes := ([^]u8)(data)[:nbytes]
			if win.src.drag_type == .Text {
				out := make([]u8, nbytes + 1, context.temp_allocator)
				copy(out, bytes)
				data_drop_callback(win, cstring(&out[0]), uint(len(out)), .Text)
			} else if win.src.drag_type == .File {
				unix_parse_uri(win, string(bytes))
			} else {
				success = false
			}
		} else {
			success = false
		}
		x11_send_xdnd_finished(win, success)
		win.src.drag_source = 0
		win.src.drag_format = 0
		win.src.drag_version = 0
		win.src.drag_type = .None

	case:
		return
	}

	xlib.Flush(d)
}

window_check_mode :: proc(win: ^Window) {
	if x11_window_is_minimized(win) && .Window_Minimized in win.internal.enabled_events {
		window_minimized_callback(win)
	} else if x11_window_is_maximized(win) &&
	   .Window_Maximized in win.internal.enabled_events {
		window_maximized_callback(win, win.x, win.y, win.w, win.h)
	} else if ((.Minimize in win.internal.flags && !x11_window_is_maximized(win)) ||
		   (.Maximize in win.internal.flags && !x11_window_is_maximized(win))) &&
	   .Window_Restored in win.internal.enabled_events {
		window_restored_callback(win, win.x, win.y, win.w, win.h)
	}
}

@(private = "file")
unix_parse_uri :: proc(win: ^Window, data: string) {
	str := data
	lines := strings.split_lines(str, context.temp_allocator)
	for &line in lines {
		line = strings.trim_suffix(line, "\r")
		if len(line) == 0 || line[0] == '#' {continue}
		path := line
		if strings.has_prefix(path, "file://") {
			path = path[7:]
			for len(path) > 0 && path[0] != '/' {path = path[1:]}
		}

		out := make([]u8, len(path) + 1, context.temp_allocator)
		index := 0
		i := 0
		for i < len(path) {
			if path[i] == '%' && i + 2 < len(path) && is_hex_digit(path[i + 1]) && is_hex_digit(path[i + 2]) {
				out[index] = u8(strconv_hex(path[i + 1]) * 16 + strconv_hex(path[i + 2]))
				i += 3
			} else {
				out[index] = path[i]
				i += 1
			}
			index += 1
		}
		out[index] = 0
		data_drop_callback(win, cstring(&out[0]), uint(index + 1), .File)
	}
}

@(private = "file")
is_hex_digit :: proc(c: u8) -> bool {
	return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')
}

@(private = "file")
strconv_hex :: proc(c: u8) -> u8 {
	switch {
	case c >= '0' && c <= '9':
		return c - '0'
	case c >= 'a' && c <= 'f':
		return c - 'a' + 10
	case c >= 'A' && c <= 'F':
		return c - 'A' + 10
	}
	return 0
}

// ---------------------------------------------------------------------------
// Clipboard
// ---------------------------------------------------------------------------

@(private = "file")
x11_clipboard_serve_target :: proc(requestor: xlib.Window, dest: xlib.Atom, target: xlib.Atom) -> bool {
	p := &info.platform
	d := p.display
	clip := &p.unix_clipboard
	if dest == 0 || len(clip.data) == 0 {return false}
	if target == p.atoms.targets {
		list: [5]xlib.Atom
		list[0] = p.atoms.targets
		list[1] = p.atoms.multiple
		list[2] = p.atoms.save_targets
		n := 3
		switch clip.type {
		case .File, .URL:
			list[n] = p.atoms.xtext_uri_list; n += 1
		case .Image:
			list[n] = p.atoms.image_png; n += 1
		case .Text, .Unknown, .None:
			list[n] = p.atoms.utf8_string; n += 1
			list[n] = p.atoms.string; n += 1
		}
		xlib.ChangeProperty(d, requestor, dest, xlib.XA_ATOM, 32, xlib.PropModeReplace, &list[0], i32(n))
		return true
	}
	if target == p.atoms.save_targets {
		xlib.ChangeProperty(d, requestor, dest, p.atoms.null_atom, 32, xlib.PropModeReplace, nil, 0)
		return true
	}
	supported := false
	switch clip.type {
	case .File, .URL:
		supported = target == p.atoms.xtext_uri_list
	case .Image:
		supported = target == p.atoms.image_png
	case .Text, .Unknown, .None:
		supported = target == p.atoms.utf8_string || target == p.atoms.string
	}
	if !supported {return false}
	xlib.ChangeProperty(
		d, requestor, dest, target, 8, xlib.PropModeReplace,
		rawptr(raw_data(clip.data)), i32(len(clip.data)),
	)
	return true
}

handle_clipboard_selection :: proc(ev: ^xlib.XEvent) {
	req := &ev.xselectionrequest
	p := &info.platform
	d := p.display
	reply_property: xlib.Atom = 0

	if d != nil && req.owner == p.helper_window && req.selection == p.atoms.clipboard &&
	   len(p.unix_clipboard.data) > 0 {
		if req.target == p.atoms.multiple {
			if req.property != 0 {
				actual: xlib.Atom
				format: i32
				nitems, after: uint
				props: rawptr
				status := xlib.GetWindowProperty(
					d, req.requestor, req.property, 0, ~int(0), false,
					p.atoms.atom_pair, &actual, &format, &nitems, &after, &props,
				)
				if status == 0 && props != nil && format == 32 {
					pairs := ([^]xlib.Atom)(props)
					for i := 0; i + 1 < int(nitems); i += 2 {
						if !x11_clipboard_serve_target(req.requestor, pairs[i + 1], pairs[i]) {
							pairs[i + 1] = 0
						}
					}
					if nitems > 0 {
						xlib.ChangeProperty(
							d, req.requestor, req.property, p.atoms.atom_pair, 32,
							xlib.PropModeReplace, pairs, i32(nitems),
						)
					}
					reply_property = req.property
				}
				xlib.Free(props)
			}
		} else {
			dest := req.property
			if dest == 0 {dest = req.target}
			if x11_clipboard_serve_target(req.requestor, dest, req.target) {
				reply_property = dest
			}
		}
	}

	reply: xlib.XEvent
	reply.xselection.type = .SelectionNotify
	reply.xselection.property = reply_property
	reply.xselection.display = req.display
	reply.xselection.requestor = req.requestor
	reply.xselection.selection = req.selection
	reply.xselection.target = req.target
	reply.xselection.time = req.time
	xlib.SendEvent(d, req.requestor, false, {}, &reply)
	xlib.Flush(d)
}

x11_write_clipboard :: proc(data: Transfer_Data) -> bool {
	p := &info.platform
	d := p.display
	if d == nil || p.helper_window == 0 {return false}
	destroy_transfer_data(p.unix_clipboard)
	p.unix_clipboard = {}

	if len(data.data) == 0 {
		xlib.SetSelectionOwner(d, p.atoms.clipboard, xlib.Window(0), xlib.Time(xlib.CurrentTime))
		xlib.Flush(d)
		return true
	}

	p.unix_clipboard = clone_transfer_data(data)
	xlib.SetSelectionOwner(
		d,
		p.atoms.clipboard,
		p.helper_window,
		xlib.Time(xlib.CurrentTime),
	)
	xlib.Flush(d)
	if xlib.GetSelectionOwner(d, p.atoms.clipboard) != p.helper_window {
		destroy_transfer_data(p.unix_clipboard)
		p.unix_clipboard = {}
		return false
	}
	return true
}

@(private = "file")
x11_clipboard_poll :: proc(d: ^xlib.Display, timeout_ms: i32) {
	fd := posix.pollfd{fd = posix.FD(xlib.ConnectionNumber(d)), events = {.IN}}
	posix.poll(&fd, 1, c.int(timeout_ms))
}

@(private = "file")
x11_clipboard_fetch :: proc(target: xlib.Atom) -> (bytes: []u8, actual: xlib.Atom, ok: bool) {
	p := &info.platform
	d := p.display
	prop := p.atoms.xsel_data
	p.sel_notify_valid = false
	p.sel_notify_property = 0
	p.sel_expect_selection = p.atoms.clipboard
	p.sel_expect_target = target
	p.sel_expect_property = prop
	xlib.DeleteProperty(d, p.helper_window, prop)
	xlib.ConvertSelection(d, p.atoms.clipboard, target, prop, p.helper_window, xlib.Time(xlib.CurrentTime))
	xlib.Flush(d)

	deadline := unix_time_ns() + 1_000_000_000
	for unix_time_ns() < deadline && !p.sel_notify_valid {
		xlib.Pending(d)
		for xlib.QLength(d) > 0 {
			handle_event()
			if p.sel_notify_valid {break}
		}
		if p.sel_notify_valid {break}
		left := deadline - unix_time_ns()
		if i64(left) <= 0 {break}
		x11_clipboard_poll(d, min(i32(left / 1_000_000), 50))
	}
	if !p.sel_notify_valid || p.sel_notify_property == 0 {return nil, 0, false}

	actual_type: xlib.Atom
	format: i32
	nitems, after: uint
	props: rawptr
	status := xlib.GetWindowProperty(
		d, p.helper_window, prop, 0, ~int(0), true,
		xlib.Atom(xlib.AnyPropertyType), &actual_type, &format, &nitems, &after, &props,
	)
	defer xlib.Free(props)
	if status != 0 || props == nil {return nil, 0, false}

	if actual_type == p.atoms.incr {
		expected := 0
		if format == 32 && nitems >= 1 {expected = int(([^]u32)(props)[0])}
		s := &p.incr_clip
		ideadline := unix_time_ns() + 5_000_000_000
		if !x11_incr_begin_slot(s, nil, prop, expected, ideadline) {return nil, 0, false}
		for unix_time_ns() < ideadline && !s.done {
			xlib.Pending(d)
			for xlib.QLength(d) > 0 {
				handle_event()
				if s.done {break}
			}
			if s.done {break}
			left := ideadline - unix_time_ns()
			if i64(left) <= 0 {break}
			x11_clipboard_poll(d, min(i32(left / 1_000_000), 50))
		}
		truncated := expected > 0 && len(s.data) < expected
		if !s.done || truncated {
			x11_incr_reset_slot(s)
			return nil, 0, false
		}
		out := make([]u8, len(s.data))
		copy(out, s.data[:])
		act := s.actual_type
		if act == 0 {act = target}
		x11_incr_reset_slot(s)
		return out, act, true
	}

	if format != 8 && format != 16 && format != 32 {return nil, 0, false}
	nbytes := int(nitems) * (int(format) / 8)
	out := make([]u8, nbytes)
	copy(out, ([^]u8)(props)[:nbytes])
	return out, actual_type, true
}

x11_read_clipboard :: proc(requested: Transfer_Type) -> (Transfer_Data, bool) {
	p := &info.platform
	d := p.display
	if d == nil || p.helper_window == 0 {return {}, false}

	if len(p.unix_clipboard.data) > 0 &&
	   xlib.GetSelectionOwner(d, p.atoms.clipboard) == p.helper_window {
		if requested == .None || requested == .Unknown || requested == p.unix_clipboard.type ||
		   p.unix_clipboard.type == .None || p.unix_clipboard.type == .Unknown {
			return clone_transfer_data(p.unix_clipboard), true
		}
		return {}, false
	}

	candidates_text := [2]xlib.Atom{p.atoms.utf8_string, p.atoms.string}
	candidates_file := [1]xlib.Atom{p.atoms.xtext_uri_list}
	candidates_image := [1]xlib.Atom{p.atoms.image_png}
	candidates: []xlib.Atom
	#partial switch requested {
	case .File, .URL:
		candidates = candidates_file[:]
	case .Image:
		candidates = candidates_image[:]
	case:
		candidates = candidates_text[:]
	}

	for target in candidates {
		bytes, actual, fetched := x11_clipboard_fetch(target)
		if !fetched {continue}
		if actual == p.atoms.string && len(bytes) > 0 && requested != .File && requested != .URL && requested != .Image {
			out := make([dynamic]u8)
			for b in bytes {
				if b < 128 {
					append(&out, b)
				} else {
					enc, enc_len := utf8.encode_rune(rune(b))
					append(&out, ..enc[:enc_len])
				}
			}
			delete(bytes)
			bytes = out[:]
			out = {}
			_ = out
		}
		typ := requested
		if typ == .None || typ == .Unknown {
			switch actual {
			case p.atoms.xtext_uri_list:
				typ = .File
			case p.atoms.image_png:
				typ = .Image
			case:
				typ = .Text
			}
		}
		return Transfer_Data{data = bytes, type = typ}, true
	}
	return {}, false
}

// ---------------------------------------------------------------------------
// Surfaces
// ---------------------------------------------------------------------------

x11_native_format :: proc() -> Format {return .BGRA8}

x11_window_create_surface_ptr :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	if win == nil || surface == nil || w <= 0 || h <= 0 {return false}
	if info.platform.display == nil || win.src.window == 0 {return false}
	ch := int(layout(format).channels)
	if ch == 0 || i64(len(data)) < i64(w) * i64(h) * i64(ch) {return false}
	surface.data = data
	surface.w, surface.h = w, h
	surface.format = format

	attr: xlib.XWindowAttributes
	if xlib.GetWindowAttributes(info.platform.display, win.src.window, &attr) ==
	   0 {return false}

	surface.native.bitmap = xlib.CreateImage(
		info.platform.display,
		attr.visual,
		u32(attr.depth),
		.ZPixmap,
		0,
		nil,
		u32(w),
		u32(h),
		32,
		0,
	)
	if surface.native.bitmap == nil {return false}
	surface.native.buffer = _alloc_bytes(uint(w) * uint(h) * 4)
	if surface.native.buffer == nil {
		xlib.DestroyImage(surface.native.bitmap)
		surface.native.bitmap = nil
		return false
	}
	surface.native.format = .BGRA8
	return true
}

x11_create_surface_ptr :: proc(
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	return x11_window_create_surface_ptr(info.root, data, w, h, format, surface)
}

x11_window_blit_surface :: proc(win: ^Window, surface: ^Surface) {
	if win == nil || info.platform.display == nil || win.src.window == 0 {return}
	if surface == nil || surface.native.bitmap == nil || surface.native.buffer == nil {return}
	if surface.w <= 0 || surface.h <= 0 || win.w <= 0 || win.h <= 0 {return}
	// Re-point the image at our buffer without copying: XImage.data is a raw pointer.
	surface.native.bitmap.data = rawptr(surface.native.buffer)

	convert_image_data(
		surface.native.buffer[:int(uint(surface.w) * uint(surface.h) * 4)],
		min(win.w, surface.w),
		min(win.h, surface.h),
		surface.native.format,
		surface.data,
		surface.format,
		surface.convert_func,
	)

	xlib.PutImage(
		info.platform.display,
		win.src.window,
		win.src.gc,
		surface.native.bitmap,
		0,
		0,
		0,
		0,
		u32(min(win.w, surface.w)),
		u32(min(win.h, surface.h)),
	)
	surface.native.bitmap.data = nil
}

x11_surface_free_ptr :: proc(surface: ^Surface) {
	if surface == nil {return}
	if surface.native.bitmap != nil {
		surface.native.bitmap.data = nil
		xlib.DestroyImage(surface.native.bitmap)
		surface.native.bitmap = nil
	}
	if surface.native.buffer != nil {free(surface.native.buffer); surface.native.buffer = nil}
}

// ---------------------------------------------------------------------------
// Monitors
// ---------------------------------------------------------------------------

@(private = "file")
x11_emit_monitor_diffs :: proc(prev_nodes: [dynamic]^Monitor_Node, prev_disc: [dynamic]bool) {
	for node := info.monitors.list.head; node != nil; node = node.next {
		was_connected := false
		for j in 0 ..< len(prev_nodes) {
			if prev_nodes[j] == node {
				was_connected = !prev_disc[j]
				break
			}
		}
		if was_connected && node.disconnected {
			monitor_callback(info.root, &node.mon, false)
		} else if !was_connected && !node.disconnected {
			monitor_callback(info.root, &node.mon, true)
		}
	}
}

x11_poll_monitors :: proc() {
	d := info.platform.display
	if d == nil || info.platform.xrr_opcode == 0 {return}
	count: i32
	root := xlib.DefaultRootWindow(d)

	prev_nodes := make([dynamic]^Monitor_Node, context.temp_allocator)
	prev_disc := make([dynamic]bool, context.temp_allocator)
	for n := info.monitors.list.head; n != nil; n = n.next {
		append(&prev_nodes, n)
		append(&prev_disc, n.disconnected)
	}

	mons := xlib.XRRGetMonitors(d, root, true, &count)
	defer if mons != nil {FreeMonitors(mons)}
	if mons == nil || count <= 0 {
		for node := info.monitors.list.head; node != nil; node = node.next {
			node.disconnected = true
		}
		info.monitors.primary = nil
		info.platform.primary = nil
		x11_emit_monitor_diffs(prev_nodes, prev_disc)
		return
	}

	res := xlib.XRRGetScreenResources(d, root)
	defer if res != nil {xlib.XRRFreeScreenResources(res)}

	info.monitors.primary = nil
	info.platform.primary = nil

	for i in 0 ..< int(count) {
		mi := &mons[i]
		if mi.noutput <= 0 || mi.outputs == nil {continue}
		out_id := u64(mi.outputs[0])
		node: ^Monitor_Node
		for n := info.monitors.list.head; n != nil; n = n.next {
			for j in 0 ..< int(mi.noutput) {
				if n.platform_id == u64(mi.outputs[j]) {node = n; break}
			}
			if node != nil {break}
		}
		if node == nil {
			node = find_or_create_monitor_node()
			node.platform_id = out_id
		}
		m := &node.mon
		m.node = node

		name := xlib.GetAtomName(d, mi.name)
		if name != nil {
			n := min(len(string(name)), len(m.name) - 1)
			for j in 0 ..< n {m.name[j] = u8(string(name)[j])}
			m.name[n] = 0
			xlib.Free(rawptr(name))
		}

		m.x, m.y = mi.x, mi.y
		m.mode.w, m.mode.h = mi.width, mi.height
		m.scale_x, m.scale_y = 1, 1
		m.pixel_ratio = 1
		m.phys_w = f32(mi.mwidth) / 25.4
		m.phys_h = f32(mi.mheight) / 25.4
		node.platform_id = u64(mi.outputs[0]) if mi.noutput > 0 else 0
		node.disconnected = false

		if res != nil && mi.noutput > 0 {
			out := xlib.XRRGetOutputInfo(d, res, mi.outputs[0])
			if out != nil {
				node.platform_id2 = u64(out.crtc)
				if out.crtc != 0 {
					crtc := xlib.XRRGetCrtcInfo(d, res, out.crtc)
					if crtc != nil {
						for j in 0 ..< int(res.nmode) {
							mode := &res.modes[j]
							if mode.id == crtc.mode && mode.vTotal > 0 && mode.hTotal > 0 {
								m.mode.refresh_rate =
									f32(mode.dotClock) / (f32(mode.hTotal) * f32(mode.vTotal))
								break
							}
						}
						xlib.XRRFreeCrtcInfo(crtc)
					}
				}
				xlib.XRRFreeOutputInfo(out)
			}
		}

		if i32(mi.primary) != 0 {
			info.monitors.primary = node
			info.platform.primary = node
		}
	}

	// Mark monitors that disappeared.
	for node := info.monitors.list.head; node != nil; node = node.next {
		found := false
		for i in 0 ..< int(count) {
			if mons[i].outputs == nil {continue}
			for j in 0 ..< int(mons[i].noutput) {
				if node.platform_id == u64(mons[i].outputs[j]) {found = true; break}
			}
			if found {break}
		}
		node.disconnected = !found
	}

	if info.monitors.primary == nil {
		for node := info.monitors.list.head; node != nil; node = node.next {
			if !node.disconnected {
				info.monitors.primary = node
				info.platform.primary = node
				break
			}
		}
	}

	x11_emit_monitor_diffs(prev_nodes, prev_disc)
}

x11_destroy_monitors :: proc() {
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

x11_monitor_workarea :: proc(mon: ^Monitor, x, y, width, height: ^i32) -> bool {
	if mon == nil {return false}
	d := info.platform.display
	actual: xlib.Atom
	format: i32
	nitems, after: uint
	props: rawptr
	status := xlib.GetWindowProperty(
		d,
		xlib.DefaultRootWindow(d),
		info.platform.atoms.net_workarea,
		0,
		4,
		false,
		xlib.XA_CARDINAL,
		&actual,
		&format,
		&nitems,
		&after,
		&props,
	)
	defer xlib.Free(props)
	if status == 0 && props != nil && nitems >= 4 {
		wa := ([^]c.long)(props)
		x0 := max(mon.x, i32(wa[0]))
		y0 := max(mon.y, i32(wa[1]))
		x1 := min(mon.x + mon.mode.w, i32(wa[0]) + i32(wa[2]))
		y1 := min(mon.y + mon.mode.h, i32(wa[1]) + i32(wa[3]))
		if x1 > x0 && y1 > y0 {
			if x != nil {x^ = x0}
			if y != nil {y^ = y0}
			if width != nil {width^ = x1 - x0}
			if height != nil {height^ = y1 - y0}
			return true
		}
	}
	if x != nil {x^ = mon.x}
	if y != nil {y^ = mon.y}
	if width != nil {width^ = mon.mode.w}
	if height != nil {height^ = mon.mode.h}
	return true
}

x11_monitor_get_modes :: proc(mon: ^Monitor, count: ^int) -> [^]Monitor_Mode {
	if count == nil {return nil}
	count^ = 0
	if mon == nil || mon.node == nil {return nil}
	d := info.platform.display
	if d == nil {return nil}
	res := xlib.XRRGetScreenResources(d, xlib.DefaultRootWindow(d))
	if res == nil {return nil}
	defer xlib.XRRFreeScreenResources(res)

	allowed: [^]xlib.RRMode
	nallowed: i32
	out := xlib.XRRGetOutputInfo(d, res, xlib.RROutput(mon.node.platform_id))
	defer if out != nil {xlib.XRRFreeOutputInfo(out)}
	if out != nil {
		allowed = out.modes
		nallowed = out.nmode
	}

	modes := make([dynamic]Monitor_Mode)
	defer if len(modes) == 0 {delete(modes)}
	for i in 0 ..< int(res.nmode) {
		m := &res.modes[i]
		if nallowed > 0 {
			found := false
			for j in 0 ..< int(nallowed) {
				if allowed[j] == m.id {found = true; break}
			}
			if !found {continue}
		}
		mode := Monitor_Mode{}
		mode.w, mode.h = i32(m.width), i32(m.height)
		if m.hTotal > 0 && m.vTotal > 0 {
			mode.refresh_rate = f32(m.dotClock) / (f32(m.hTotal) * f32(m.vTotal))
		}
		mode.red, mode.green, mode.blue = 8, 8, 8
		dup := false
		for existing in modes {
			if existing.w == mode.w && existing.h == mode.h &&
			   existing.refresh_rate == mode.refresh_rate {dup = true; break}
		}
		if !dup {append(&modes, mode)}
	}
	if len(modes) == 0 {return nil}
	out_modes := make([]Monitor_Mode, len(modes))
	copy(out_modes, modes[:])
	delete(modes)
	count^ = len(out_modes)
	return raw_data(out_modes)
}

x11_monitor_get_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	if mon == nil || mon.node == nil || ramp == nil {return false}
	d := info.platform.display
	if d == nil {return false}
	crtc := xlib.RRCrtc(mon.node.platform_id2)
	if crtc == 0 {return false}
	size := GetCrtcGammaSize(d, crtc)
	if size <= 0 {return false}
	g := GetCrtcGamma(d, crtc)
	if g == nil {return false}
	defer xlib.Free(g)

	red := make([]u16, int(size))
	green := make([]u16, int(size))
	blue := make([]u16, int(size))
	for i in 0 ..< int(size) {
		red[i] = g.red[i]
		green[i] = g.green[i]
		blue[i] = g.blue[i]
	}
	ramp.red = red
	ramp.green = green
	ramp.blue = blue
	return true
}

x11_monitor_set_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	if mon == nil || mon.node == nil || ramp == nil {return false}
	d := info.platform.display
	if d == nil {return false}
	crtc := xlib.RRCrtc(mon.node.platform_id2)
	if crtc == 0 {return false}
	size := GetCrtcGammaSize(d, crtc)
	if size <= 0 || int(size) != len(ramp.red) || int(size) != len(ramp.green) ||
	   int(size) != len(ramp.blue) {return false}
	g := XRRCrtcGamma {
		size  = size,
		red   = raw_data(ramp.red),
		green = raw_data(ramp.green),
		blue  = raw_data(ramp.blue),
	}
	SetCrtcGamma(d, crtc, &g)
	return true
}

x11_monitor_set_gamma :: proc(mon: ^Monitor, gamma: f32) -> bool {
	if mon == nil || mon.node == nil {return false}
	d := info.platform.display
	if d == nil {return false}
	crtc := xlib.RRCrtc(mon.node.platform_id2)
	if crtc == 0 {return false}
	size := GetCrtcGammaSize(d, crtc)
	if size <= 1 {return false}
	r := make([]u16, int(size)); defer delete(r)
	g := make([]u16, int(size)); defer delete(g)
	b := make([]u16, int(size)); defer delete(b)
	inv := 1.0 / max(gamma, 0.01)
	for i in 0 ..< int(size) {
		v := u16(65535 * math.pow(f32(i) / f32(size - 1), inv))
		r[i], g[i], b[i] = v, v, v
	}
	ramp := XRRCrtcGamma {
		size  = size,
		red   = raw_data(r),
		green = raw_data(g),
		blue  = raw_data(b),
	}
	SetCrtcGamma(d, crtc, &ramp)
	return true
}

x11_monitor_request_mode :: proc(
	mon: ^Monitor,
	mode: ^Monitor_Mode,
	request: Mode_Requests,
) -> bool {
	if mon == nil || mode == nil || mon.node == nil {return false}
	d := info.platform.display
	if d == nil {return false}
	root := xlib.DefaultRootWindow(d)
	res := xlib.XRRGetScreenResources(d, root)
	if res == nil {return false}
	defer xlib.XRRFreeScreenResources(res)

	found: xlib.RRMode
	for i in 0 ..< int(res.nmode) {
		m := &res.modes[i]
		if i32(m.width) != mode.w || i32(m.height) != mode.h {continue}
		if .Refresh in request && m.hTotal > 0 && m.vTotal > 0 {
			rate := f32(m.dotClock) / (f32(m.hTotal) * f32(m.vTotal))
			if math.abs(rate - mode.refresh_rate) > 1 {continue}
		}
		found = m.id
		break
	}
	if found == 0 {return false}

	crtc := xlib.RRCrtc(mon.node.platform_id2)
	if crtc == 0 {return false}
	crti := xlib.XRRGetCrtcInfo(d, res, crtc)
	if crti == nil {return false}
	defer xlib.XRRFreeCrtcInfo(crti)

	status := SetCrtcConfig(
		d,
		res,
		crtc,
		crti.timestamp,
		crti.x,
		crti.y,
		found,
		crti.rotation,
		crti.outputs,
		crti.noutput,
	)
	if status != .Success {return false}
	mon.mode.w, mon.mode.h = mode.w, mode.h
	if mode.refresh_rate > 0 {mon.mode.refresh_rate = mode.refresh_rate}
	return true
}

x11_monitor_set_mode :: proc(mon: ^Monitor, mode: ^Monitor_Mode) -> bool {
	return x11_monitor_request_mode(mon, mode, {.All})
}

// ---------------------------------------------------------------------------
// Direct Xext declarations (XShape)
// ---------------------------------------------------------------------------

foreign import xext "system:Xext"

@(default_calling_convention = "c", link_prefix = "X")
foreign xext {
	ShapeCombineRegion :: proc(display: ^xlib.Display, window: xlib.Window, dest_kind: i32, x_off, y_off: i32, region: xlib.Region, op: i32) ---
	ShapeCombineMask :: proc(display: ^xlib.Display, window: xlib.Window, dest_kind: i32, x_off, y_off: i32, pixmap: xlib.Pixmap, op: i32) ---
}

// ---------------------------------------------------------------------------
// Direct Xrandr declarations (mode setting / gamma)
// ---------------------------------------------------------------------------

XRRCrtcGamma :: struct {
	size:  i32,
	red:   [^]u16,
	green: [^]u16,
	blue:  [^]u16,
}

foreign import xrandr "system:Xrandr"
foreign import xlib_direct "system:X11"

@(default_calling_convention = "c")
foreign xlib_direct {
	@(link_name = "XCloseIM")
	p_CloseIM :: proc(im: xlib.XIM) -> i32 ---
	@(link_name = "XDestroyIC")
	p_DestroyIC :: proc(ic: xlib.XIC) ---
}

@(default_calling_convention = "c", link_prefix = "XRR")
foreign xrandr {
	SelectInput :: proc(dpy: ^xlib.Display, window: xlib.Window, mask: i32) ---
	FreeMonitors :: proc(mons: [^]xlib.XRRMonitorInfo) ---
	GetCrtcGammaSize :: proc(dpy: ^xlib.Display, crtc: xlib.RRCrtc) -> i32 ---
	GetCrtcGamma :: proc(dpy: ^xlib.Display, crtc: xlib.RRCrtc) -> ^XRRCrtcGamma ---
	SetCrtcGamma :: proc(dpy: ^xlib.Display, crtc: xlib.RRCrtc, gamma: ^XRRCrtcGamma) ---
	SetCrtcConfig :: proc(dpy: ^xlib.Display, resources: ^xlib.XRRScreenResources, crtc: xlib.RRCrtc, timestamp: xlib.Time, x, y: i32, mode: xlib.RRMode, rotation: xlib.Rotation, outputs: [^]xlib.RROutput, noutputs: i32) -> xlib.Status ---
}

// ---------------------------------------------------------------------------
// Native accessors and platform-agnostic entry points (Linux/X11)
// ---------------------------------------------------------------------------

is_wayland :: proc() -> bool {return info.platform.use_wayland}

display_x11 :: proc() -> rawptr {return info.platform.display}
display_wayland :: proc() -> rawptr {
	when ODIN_OS == .Linux {return info.platform.wl_display}
	return nil
}
layer_osx :: proc() -> rawptr {return nil}
macos_move_to_resource_dir :: proc() {}

window_x11 :: proc(win: ^Window) -> u64 {return u64(win.src.window)}
window_hwnd :: proc(win: ^Window) -> rawptr {return nil}
window_hdc :: proc(win: ^Window) -> rawptr {return nil}
window_view_osx :: proc(win: ^Window) -> rawptr {return nil}
window_set_layer_osx :: proc(win: ^Window, layer: rawptr) {}
window_wayland :: proc(win: ^Window) -> rawptr {
	when ODIN_OS == .Linux {return rawptr(win.src.wl_surface)}
	return nil
}


key_map_phys :: proc(key: Key) -> Key {
	if info.platform.use_wayland {return key}
	keycode := api_keycodes_for(key)
	if keycode != 0 {
		if mapped := key_from_api(u32(keycode)); mapped != .None {return mapped}
	}
	sym := xlib.KeycodeToKeysym(info.platform.display, keycode, 0)
	#partial switch sym {
	case .XK_BackSpace:
		return .BackSpace
	case .XK_Tab:
		return .Tab
	case .XK_Return:
		return .Return
	case .XK_Escape:
		return .Escape
	case .XK_Delete:
		return .Delete
	case .XK_F1:
		return .F1
	case .XK_F2:
		return .F2
	case .XK_F3:
		return .F3
	case .XK_F4:
		return .F4
	case .XK_F5:
		return .F5
	case .XK_F6:
		return .F6
	case .XK_F7:
		return .F7
	case .XK_F8:
		return .F8
	case .XK_F9:
		return .F9
	case .XK_F10:
		return .F10
	case .XK_F11:
		return .F11
	case .XK_F12:
		return .F12
	case .XK_F13:
		return .F13
	case .XK_F14:
		return .F14
	case .XK_F15:
		return .F15
	case .XK_F16:
		return .F16
	case .XK_F17:
		return .F17
	case .XK_F18:
		return .F18
	case .XK_F19:
		return .F19
	case .XK_F20:
		return .F20
	case .XK_F21:
		return .F21
	case .XK_F22:
		return .F22
	case .XK_F23:
		return .F23
	case .XK_F24:
		return .F24
	case .XK_F25:
		return .F25
	case .XK_Shift_L:
		return .ShiftL
	case .XK_Shift_R:
		return .ShiftR
	case .XK_Control_L:
		return .ControlL
	case .XK_Control_R:
		return .ControlR
	case .XK_Alt_L:
		return .AltL
	case .XK_Alt_R:
		return .AltR
	case .XK_Super_L:
		return .SuperL
	case .XK_Super_R:
		return .SuperR
	case .XK_Caps_Lock:
		return .CapsLock
	case .XK_Num_Lock:
		return .NumLock
	case .XK_Scroll_Lock:
		return .ScrollLock
	case .XK_Up:
		return .Up
	case .XK_Down:
		return .Down
	case .XK_Left:
		return .Left
	case .XK_Right:
		return .Right
	case .XK_Home:
		return .Home
	case .XK_End:
		return .End
	case .XK_Page_Up:
		return .PageUp
	case .XK_Page_Down:
		return .PageDown
	case .XK_Insert:
		return .Insert
	case .XK_Menu:
		return .Menu
	case .XK_KP_Add:
		return .PadPlus
	case .XK_KP_Subtract:
		return .PadMinus
	case .XK_KP_Multiply:
		return .PadMultiply
	case .XK_KP_Divide:
		return .PadSlash
	case .XK_KP_Equal:
		return .PadEqual
	case .XK_KP_Enter:
		return .PadReturn
	case .XK_KP_Decimal:
		return .PadPeriod
	case .XK_KP_0:
		return .Pad0
	case .XK_KP_1:
		return .Pad1
	case .XK_KP_2:
		return .Pad2
	case .XK_KP_3:
		return .Pad3
	case .XK_KP_4:
		return .Pad4
	case .XK_KP_5:
		return .Pad5
	case .XK_KP_6:
		return .Pad6
	case .XK_KP_7:
		return .Pad7
	case .XK_KP_8:
		return .Pad8
	case .XK_KP_9:
		return .Pad9
	case .XK_Print:
		return .PrintScreen
	case .XK_Pause:
		return .Pause
	case:
	}
	if (key >= .F13 && key <= .F25) ||
	   (key >= .PadSlash && key <= .PadReturn) ||
	   (key >= .World1 && key <= .World2) ||
	   key == .Pause {
		return key
	}
	if uint(sym) < 256 {return Key(u16(sym))}
	return .None
}

@(private = "file")
api_keycodes_for :: proc(key: Key) -> xlib.KeyCode {
	k := u16(key)
	if k >= KEY_FINAL {return 0}
	return xlib.KeyCode(info.api_keycodes[k])
}

// ---------------------------------------------------------------------------
// GLX
// ---------------------------------------------------------------------------

GLX_Context :: distinct rawptr
GLX_Drawable :: distinct uint
GLX_FBConfig :: distinct rawptr
GLX_Window :: distinct uint

foreign import gl "system:GL"

@(default_calling_convention = "c", link_prefix = "glX")
foreign gl {
	ChooseVisual :: proc(dpy: ^xlib.Display, screen: i32, attribs: [^]i32) -> ^xlib.XVisualInfo ---
	CreateContext :: proc(dpy: ^xlib.Display, vis: ^xlib.XVisualInfo, share: GLX_Context, direct: b32) -> GLX_Context ---
	MakeCurrent :: proc(dpy: ^xlib.Display, drawable: GLX_Drawable, ctx: GLX_Context) -> b32 ---
	SwapBuffers :: proc(dpy: ^xlib.Display, drawable: GLX_Drawable) ---
	DestroyContext :: proc(dpy: ^xlib.Display, ctx: GLX_Context) ---
	GetCurrentContext :: proc() -> GLX_Context ---
	GetCurrentDrawable :: proc() -> GLX_Drawable ---
	GetProcAddress :: proc(name: cstring) -> rawptr ---
	QueryExtensionsString :: proc(dpy: ^xlib.Display, screen: i32) -> cstring ---
}

GLX_RGBA :: i32(4)
GLX_DOUBLEBUFFER :: i32(5)
GLX_RED_SIZE :: i32(8)
GLX_GREEN_SIZE :: i32(9)
GLX_BLUE_SIZE :: i32(10)
GLX_ALPHA_SIZE :: i32(11)
GLX_DEPTH_SIZE :: i32(12)
GLX_STENCIL_SIZE :: i32(13)

glx_swap_interval_ext: rawptr
glx_swap_interval_mesa: rawptr
glx_swap_interval_sgi: rawptr

@(private = "file")
load_glx_procs :: proc() {
	if glx_swap_interval_ext != nil ||
	   glx_swap_interval_mesa != nil ||
	   glx_swap_interval_sgi != nil {return}
	glx_swap_interval_ext = GetProcAddress("glXSwapIntervalEXT")
	glx_swap_interval_mesa = GetProcAddress("glXSwapIntervalMESA")
	glx_swap_interval_sgi = GetProcAddress("glXSwapIntervalSGI")
}

x11_create_context_opengl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	p := &info.platform
	d := p.display
	if d == nil {return nil}
	vi := p.gl_visual
	varr: [^]xlib.XVisualInfo
	if vi == nil {
		tmpl := xlib.XVisualInfo{}
		tmpl.visualid = xlib.VisualIDFromVisual(xlib.DefaultVisual(d, p.screen))
		tmpl.screen = p.screen
		n: i32
		varr = xlib.GetVisualInfo(d, {.VisualIDMask, .VisualScreenMask}, &tmpl, &n)
		if varr == nil || n <= 0 {
			if varr != nil {xlib.Free(varr)}
			return nil
		}
		vi = &varr[0]
	}
	share := GLX_Context(nil)
	if hints != nil && hints.share != nil && hints.share.kind == .GLX {
		share = hints.share.ctx
	}
	ctx := new(GL_Context)
	ctx.kind = .GLX
	ctx.ctx = CreateContext(d, vi, share, true)
	if varr != nil {xlib.Free(varr)}
	if ctx.ctx == nil {
		free(ctx)
		return nil
	}
	return ctx
}

x11_delete_context_opengl :: proc(ctx: ^GL_Context) {
	if ctx == nil {return}
	x11_ctx_clear_windows(ctx)
	x11_ctx_ref_drop(ctx)
	x11_destroy_gl_context_obj(ctx)
}

x11_extension_in_list :: proc(list: string, ext: string) -> bool {
	for tok in strings.fields(list, context.temp_allocator) {
		if tok == ext {return true}
	}
	return false
}

x11_window_set_context_opengl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if win == nil || info.platform.display == nil {return false}
	if ctx == nil {
		MakeCurrent(info.platform.display, GLX_Drawable(0), GLX_Context(nil))
		x11_release_window_context(win)
		return true
	}
	if ctx.kind != .GLX {return false}
	if win.src.gl_context == ctx {
		return i32(MakeCurrent(info.platform.display, GLX_Drawable(uint(win.src.window)), ctx.ctx)) != 0
	}
	if i32(MakeCurrent(info.platform.display, GLX_Drawable(uint(win.src.window)), ctx.ctx)) ==
	   0 {
		return false
	}
	old := win.src.gl_context
	win.src.gl_context = ctx
	x11_ctx_ref_add(ctx)
	if old != nil {x11_release_ctx(old)}
	return true
}

x11_window_get_context_opengl :: proc(win: ^Window) -> ^GL_Context {return win.src.gl_context}

x11_window_make_current_context_opengl :: proc(win: ^Window) {
	ctx := win.src.gl_context
	if ctx == nil {return}
	MakeCurrent(info.platform.display, GLX_Drawable(uint(win.src.window)), ctx.ctx)
}

x11_window_swap_buffers_opengl :: proc(win: ^Window) {
	SwapBuffers(info.platform.display, GLX_Drawable(uint(win.src.window)))
}

x11_get_current_context_opengl :: proc() -> rawptr {return rawptr(GetCurrentContext())}
x11_get_current_surface_opengl :: proc() -> rawptr {return rawptr(
		uintptr(GetCurrentDrawable()),
	)}

x11_window_swap_interval_opengl :: proc(win: ^Window, interval: i32) {
	load_glx_procs()
	if glx_swap_interval_ext != nil {
		f := (proc "c" (dpy: ^xlib.Display, drawable: GLX_Drawable, interval: i32))(
			glx_swap_interval_ext,
		)
		f(info.platform.display, GLX_Drawable(uint(win.src.window)), interval)
	} else if glx_swap_interval_mesa != nil {
		f := (proc "c" (interval: i32) -> i32)(glx_swap_interval_mesa)
		f(interval)
	} else if glx_swap_interval_sgi != nil {
		f := (proc "c" (interval: i32) -> i32)(glx_swap_interval_sgi)
		f(interval)
	}
}

x11_get_proc_address_opengl :: proc(name: cstring) -> rawptr {return GetProcAddress(name)}

x11_extension_supported_opengl :: proc(ext: string) -> bool {
	if info.platform.display == nil {return false}
	exts := QueryExtensionsString(info.platform.display, info.platform.screen)
	if exts == nil {return false}
	return x11_extension_in_list(string(exts), ext)
}

// ---------------------------------------------------------------------------
// EGL
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// XSync (advanced smooth resize)
// ---------------------------------------------------------------------------

XSyncCounter :: xlib.XID

XSyncValue :: struct {
	hi: i32,
	lo: u32,
}

@(default_calling_convention = "c", link_prefix = "X")
foreign xext {
	SyncIntToValue :: proc(value: ^XSyncValue, i: i32) ---
	SyncSetCounter :: proc(display: ^xlib.Display, counter: XSyncCounter, value: XSyncValue) -> xlib.Status ---
	SyncCreateCounter :: proc(display: ^xlib.Display, value: XSyncValue) -> XSyncCounter ---
	SyncDestroyCounter :: proc(display: ^xlib.Display, counter: XSyncCounter) -> xlib.Status ---
}
}
