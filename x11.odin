// Linux/X11 backend.
#+build linux, freebsd, openbsd

package wind

ADVANCED_SMOOTH_RESIZE :: #config(ADVANCED_SMOOTH_RESIZE, false)

import "core:c"
import "core:math"
import "core:strings"
import "core:unicode/utf8"
import "core:sys/posix"
import xlib "vendor:x11/xlib"

// ---------------------------------------------------------------------------
// Platform types
// ---------------------------------------------------------------------------

X11_Atoms :: struct {
	net_current_desktop:          xlib.Atom,
	net_wm_state_maximized_vert:   xlib.Atom,
	net_wm_state_maximized_horz:   xlib.Atom,
	net_wm_bypass_compositor:      xlib.Atom,
	net_wm_state:                 xlib.Atom,
	motif_wm_hints:               xlib.Atom,
	wm_delete_window:             xlib.Atom,
	net_wm_sync_request_counter:   xlib.Atom,
	net_wm_sync_request:          xlib.Atom,
	atom_pair:                    xlib.Atom,
	multiple:                     xlib.Atom,
	targets:                      xlib.Atom,
	save_targets:                 xlib.Atom,
	utf8_string:                  xlib.Atom,
	xdnd_type_list:               xlib.Atom,
	xdnd_selection:               xlib.Atom,
	xdnd_aware:                   xlib.Atom,
	xdnd_enter:                   xlib.Atom,
	xdnd_position:                xlib.Atom,
	xdnd_status:                  xlib.Atom,
	xdnd_leave:                   xlib.Atom,
	xdnd_drop:                    xlib.Atom,
	xdnd_finished:                xlib.Atom,
	xdnd_action_copy:             xlib.Atom,
	wm_protocols:                 xlib.Atom,
	wm_state:                     xlib.Atom,
	net_wm_state_fullscreen:      xlib.Atom,
	net_wm_state_above:           xlib.Atom,
	net_wm_window_opacity:        xlib.Atom,
	net_wm_name:                  xlib.Atom,
	net_wm_icon:                  xlib.Atom,
	xsel_data:                    xlib.Atom,
	clipboard:                    xlib.Atom,
	clipboard_manager:            xlib.Atom,
	xtext_uri_list:               xlib.Atom,
	xtext_plain:                  xlib.Atom,
	string:                       xlib.Atom,
	net_wm_demands_attention:      xlib.Atom,
	net_workarea:                 xlib.Atom,
}

X11_Info :: struct {
	display:        ^xlib.Display,
	screen:         i32,
	helper_window:  xlib.Window,
	atoms:          X11_Atoms,

	windows:        map[xlib.Window]^Window,

	x11_source:     xlib.Window,
	x11_version:    int,
	x11_format:     xlib.Atom,
	x11_transfer_type: Data_Transfer_Type,

	event_wait_stop: [2]posix.FD,
	stop_flag:       bool,

	unix_clipboard: ^Data_Transfer,

	hidden_cursor: xlib.Cursor,
	blank_cursor:  xlib.Cursor,
	cursors:      [MOUSE_ICON_COUNT]xlib.Cursor,

	primary: ^Monitor_Node,
	xi_available: bool,
	gl_visual: ^xlib.XVisualInfo,
	im: xlib.XIM,
	egl_display: rawptr,
}

X11_Window :: struct {
	window:    xlib.Window,
	parent:    xlib.Window,
	gc:        xlib.GC,
	ic:        xlib.XIC,
	colormap:  xlib.Colormap,
	visual:    ^xlib.XVisualInfo,
	flash_end: u64,
	counter:   XSyncCounter,
	counter_value: i64,
	x, y, w, h: i32,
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
get_display :: proc() -> ^xlib.Display { return info.platform.display }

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
	if mask_has(state, .ShiftMask) { win.internal.mod += {.Shift} }
	if mask_has(state, .ControlMask) { win.internal.mod += {.Control} }
	if mask_has(state, .Mod1Mask) { win.internal.mod += {.Alt} }
	if mask_has(state, .Mod2Mask) { win.internal.mod += {.NumLock} }
	if mask_has(state, .LockMask) { win.internal.mod += {.CapsLock} }
	if mask_has(state, .Mod4Mask) { win.internal.mod += {.Super} }
	if mask_has(state, .Mod5Mask) { win.internal.mod += {.ScrollLock} }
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
	if p.display == nil { return -1 }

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

	p.hidden_cursor = xlib.CreateFontCursor(p.display, .XC_X_cursor)
	p.blank_cursor = p.hidden_cursor
	for icon in Mouse_Icon {
		if icon == .Count { continue }
		p.cursors[u8(icon)] = xlib.CreateFontCursor(p.display, cursor_shape(icon))
	}

	wa: xlib.XSetWindowAttributes
	wa.event_mask = {.PropertyChange}
	p.helper_window = xlib.CreateWindow(
		p.display, xlib.DefaultRootWindow(p.display), 0, 0, 1, 1, 0, 0,
		.InputOnly, xlib.DefaultVisual(p.display, p.screen),
		{.CWEventMask}, &wa,
	)
	if p.helper_window == 0 { return -1 }

	p.windows = make(map[xlib.Window]^Window)

	xlib.SetErrorHandler(x_error_handler)
	major, minor: i32 = 2, 0
	if xlib.XIQueryVersion(p.display, &major, &minor) == .Success {
		p.xi_available = true
	}

	xlib.SetLocaleModifiers("")
	p.im = xlib.OpenIM(p.display, nil, nil, nil)
	xlib.Sync(p.display, false)

	posix.pipe(&p.event_wait_stop)
	return 0
}

@(private = "file")
cursor_shape :: proc(icon: Mouse_Icon) -> xlib.CursorShape {
	switch icon {
	case .Normal, .Arrow: return .XC_left_ptr
	case .Ibeam:          return .XC_xterm
	case .Crosshair:      return .XC_crosshair
	case .PointingHand:   return .XC_hand1
	case .ResizeEW:       return .XC_sb_h_double_arrow
	case .ResizeNS:       return .XC_sb_v_double_arrow
	case .ResizeNWSE:     return .XC_bottom_right_corner
	case .ResizeNESW:     return .XC_bottom_left_corner
	case .ResizeNW:       return .XC_top_left_corner
	case .ResizeN:        return .XC_top_side
	case .ResizeNE:       return .XC_top_right_corner
	case .ResizeE:        return .XC_right_side
	case .ResizeSE:       return .XC_bottom_right_corner
	case .ResizeS:        return .XC_bottom_side
	case .ResizeSW:       return .XC_bottom_left_corner
	case .ResizeW:        return .XC_left_side
	case .ResizeAll:      return .XC_fleur
	case .NotAllowed:     return .XC_question_arrow
	case .Wait, .Progress: return .XC_watch
	case .Count:          return .XC_left_ptr
	}
	return .XC_left_ptr
}

x11_deinit :: proc() {
	p := &info.platform

	if p.im != nil && p.display != nil {
		p_CloseIM(p.im)
		p.im = nil
	}

	if p.display != nil {
		if p.hidden_cursor != 0 { xlib.FreeCursor(p.display, p.hidden_cursor); p.hidden_cursor = 0 }
		if p.helper_window != 0 {
			xlib.DestroyWindow(p.display, p.helper_window)
		}
		xlib.CloseDisplay(p.display)
		p.display = nil
	}

	if p.unix_clipboard != nil {
		wind_free(p.unix_clipboard)
		p.unix_clipboard = nil
	}
	if p.windows != nil { delete(p.windows) }
}

// ---------------------------------------------------------------------------
// Window
// ---------------------------------------------------------------------------

x11_create_window :: proc(name: string, flags: Window_Flags, win: ^Window) -> ^Window {
	p := &info.platform
	d := p.display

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
		.KeyPress, .KeyRelease, .ButtonPress, .ButtonRelease, .PointerMotion,
		.StructureNotify, .FocusChange, .LeaveWindow, .EnterWindow, .Exposure,
		.VisibilityChange, .PropertyChange,
	}
	swa.background_pixmap = xlib.Pixmap(xlib.None)

	win.src.parent = root
	win.src.window = xlib.CreateWindow(
		d, root, win.x, win.y, u32(win.w), u32(win.h), 0, depth,
		.InputOutput, visual, {.CWBorderPixel, .CWColormap, .CWEventMask}, &swa,
	)
	if win.src.window == 0 { return nil }
	win.src.x, win.src.y, win.src.w, win.src.h = win.x, win.y, win.w, win.h

	p.windows[win.src.window] = win
	win.src.gc = xlib.CreateGC(d, win.src.window, {}, nil)
	if p.im != nil {
		win.src.ic = xlib.CreateIC(p.im,
			xlib.XNInputStyle, xlib.XIMPreeditNothing | xlib.XIMStatusNothing,
			xlib.XNClientWindow, win.src.window,
			xlib.XNFocusWindow, win.src.window,
			nil)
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
	if ADVANCED_SMOOTH_RESIZE {
		protocols := [2]xlib.Atom{p.atoms.net_wm_sync_request, p.atoms.wm_delete_window}
		xlib.SetWMProtocols(d, win.src.window, &protocols[0], 2)

		value: XSyncValue
		SyncIntToValue(&value, 0)
		win.src.counter = SyncCreateCounter(d, value)
		xlib.ChangeProperty(d, win.src.window, p.atoms.net_wm_sync_request_counter,
			xlib.XA_CARDINAL, 32, xlib.PropModeReplace, &win.src.counter, 1)
	} else {
		protocols := [1]xlib.Atom{p.atoms.wm_delete_window}
		xlib.SetWMProtocols(d, win.src.window, &protocols[0], 1)
	}

	window_set_name(win, name)
	xlib.MoveWindow(d, win.src.window, win.x, win.y)

	if .Allow_DND in flags {
		version: u8 = 5
		xlib.ChangeProperty(d, win.src.window, p.atoms.xdnd_aware, xlib.Atom(4), 32,
			xlib.PropModeReplace, &version, 1)
	}

	xlib.SetWindowBackground(d, win.src.window, xlib.None)
	xlib.ClearWindow(d, win.src.window)
	xlib.SetWindowBackgroundPixmap(d, win.src.window, xlib.Pixmap(xlib.None))

	return win
}

x11_window_close :: proc(win: ^Window) {
	p := &info.platform
	if win.src.gl_context != nil {
		when ODIN_OS == .Linux {
			if win.src.gl_context.kind == .EGL {
				x11_destroy_egl_context(win.src.gl_context)
				wind_free(win.src.gl_context)
				win.src.gl_context = nil
			}
		}
		if win.src.gl_context != nil {
			if win.src.gl_context.ctx != nil {
				MakeCurrent(p.display, GLX_Drawable(0), GLX_Context(nil))
				DestroyContext(p.display, win.src.gl_context.ctx)
			}
			wind_free(win.src.gl_context)
			win.src.gl_context = nil
		}
	}
	delete_key(&p.windows, win.src.window)
	if win.src.gc != nil { xlib.FreeGC(p.display, win.src.gc) }
	if win.src.window != 0 { xlib.DestroyWindow(p.display, win.src.window) }
	if win.src.colormap != 0 { xlib.FreeColormap(p.display, win.src.colormap) }
	if win.src.visual != nil { xlib.Free(win.src.visual) }
}

x11_window_show :: proc(win: ^Window) {
	xlib.MapRaised(info.platform.display, win.src.window)
	xlib.Flush(info.platform.display)
}

x11_window_hide :: proc(win: ^Window) {
	xlib.UnmapWindow(info.platform.display, win.src.window)
	xlib.Flush(info.platform.display)
}

x11_window_move :: proc(win: ^Window, x, y: i32) {
	xlib.MoveWindow(info.platform.display, win.src.window, x, y)
	xlib.Flush(info.platform.display)
}

x11_window_resize :: proc(win: ^Window, w, h: i32) {
	if !x11_window_is_hidden(win) {
		xlib.ResizeWindow(info.platform.display, win.src.window, u32(w), u32(h))
	}
	if .NoResize in win.internal.flags {
		sh: xlib.XSizeHints
		sh.flags = {.PMinSize, .PMaxSize}
		sh.min_width = w; sh.max_width = w
		sh.min_height = h; sh.max_height = h
		xlib.SetWMSizeHints(info.platform.display, win.src.window, &sh, xlib.XA_WM_NORMAL_HINTS)
	}
}

x11_window_set_aspect_ratio :: proc(win: ^Window, w, h: i32) {
	sh: xlib.XSizeHints
	sh.flags = {.PAspect}
	sh.min_aspect = {w, h}
	sh.max_aspect = {w, h}
	xlib.SetWMSizeHints(info.platform.display, win.src.window, &sh, xlib.XA_WM_NORMAL_HINTS)
}

x11_window_set_min_size :: proc(win: ^Window, w, h: i32) {
	sh: xlib.XSizeHints
	sh.flags = {.PMinSize}
	sh.min_width, sh.min_height = w, h
	xlib.SetWMSizeHints(info.platform.display, win.src.window, &sh, xlib.XA_WM_NORMAL_HINTS)
}

x11_window_set_max_size :: proc(win: ^Window, w, h: i32) {
	sh: xlib.XSizeHints
	sh.flags = {.PMaxSize}
	sh.max_width, sh.max_height = w, h
	xlib.SetWMSizeHints(info.platform.display, win.src.window, &sh, xlib.XA_WM_NORMAL_HINTS)
}

x11_window_maximize :: proc(win: ^Window) {
	toggle_maximized(win, true)
	xlib.Flush(info.platform.display)
}

x11_window_minimize :: proc(win: ^Window) {
	if x11_window_is_maximized(win) { return }
	win.internal.old_x, win.internal.old_y = win.x, win.y
	win.internal.old_w, win.internal.old_h = win.w, win.h
	xlib.IconifyWindow(info.platform.display, win.src.window, info.platform.screen)
	xlib.Flush(info.platform.display)
}

x11_window_restore :: proc(win: ^Window) {
	toggle_maximized(win, false)
	xlib.Flush(info.platform.display)
}

x11_window_focus :: proc(win: ^Window) {
	d := info.platform.display
	attr: xlib.XWindowAttributes
	xlib.GetWindowAttributes(d, win.src.window, &attr)
	if attr.map_state != .IsViewable { return }
	xlib.SetInputFocus(d, win.src.window, .RevertToPointerRoot, xlib.Time(xlib.CurrentTime))
	xlib.Flush(d)
}

x11_window_raise :: proc(win: ^Window) {
	xlib.MapRaised(info.platform.display, win.src.window)
	x11_window_set_fullscreen(win, window_is_fullscreen(win))
}

x11_window_set_fullscreen :: proc(win: ^Window, fullscreen: bool) {
	xlib.RaiseWindow(info.platform.display, win.src.window)
	set_net_wm_state(win, info.platform.atoms.net_wm_state_fullscreen, fullscreen)
	if .Translucent not_in win.internal.flags {
		value: u8 = fullscreen ? 1 : 0
		xlib.ChangeProperty(info.platform.display, win.src.window,
			info.platform.atoms.net_wm_bypass_compositor, xlib.XA_CARDINAL, 32,
			xlib.PropModeReplace, &value, 1)
	}
}

x11_window_set_floating :: proc(win: ^Window, floating: bool) {
	set_net_wm_state(win, info.platform.atoms.net_wm_state_above, floating)
}

x11_window_set_opacity :: proc(win: ^Window, opacity: u8) {
	value := u32(0xffffffff * (u32(opacity) / 255))
	xlib.ChangeProperty(info.platform.display, win.src.window,
		info.platform.atoms.net_wm_window_opacity, xlib.XA_CARDINAL, 32,
		xlib.PropModeReplace, &value, 1)
}

x11_window_set_border :: proc(win: ^Window, border: bool) {
	hints: struct {
		flags, functions, decorations: c.ulong,
		input_mode: c.long,
		status: c.ulong,
	}
	hints.flags = 2
	hints.decorations = border ? 1 : 0
	xlib.ChangeProperty(info.platform.display, win.src.window,
		info.platform.atoms.motif_wm_hints, info.platform.atoms.motif_wm_hints, 32,
		xlib.PropModeReplace, &hints, i32(size_of(hints) / size_of(c.ulong)))
}

x11_window_set_name :: proc(win: ^Window, name: string) {
	d := info.platform.display
	n := strings.clone_to_cstring(name, context.temp_allocator)
	xlib.StoreName(d, win.src.window, n)
	xlib.ChangeProperty(d, win.src.window, info.platform.atoms.net_wm_name,
		info.platform.atoms.utf8_string, 8, xlib.PropModeReplace,
		rawptr(n), i32(len(name)))
}

x11_window_set_dnd :: proc(win: ^Window, allow: bool) {
	version: u8 = allow ? 5 : 0
	xlib.ChangeProperty(info.platform.display, win.src.window, info.platform.atoms.xdnd_aware,
		xlib.Atom(4), 32, xlib.PropModeReplace, &version, 1)
}

x11_window_set_mouse_passthrough :: proc(win: ^Window, passthrough: bool) {
	d := info.platform.display
	if passthrough {
		region := xlib.CreateRegion()
		ShapeCombineRegion(d, win.src.window, 2 /* ShapeInput */, 0, 0, region, 0 /* ShapeSet */)
		xlib.DestroyRegion(region)
	} else {
		ShapeCombineMask(d, win.src.window, 2, 0, 0, xlib.Pixmap(0), 0)
	}
	xlib.Flush(d)
}

x11_window_set_icon_ex :: proc(win: ^Window, data: [^]u8, w, h: i32, format: Format, type: Icon_Type) -> bool {
	if data == nil || w <= 0 || h <= 0 { return false }
	count := uint(w * h)
	icon := make([]u32, count + 2)
	defer delete(icon)
	icon[0] = u32(w)
	icon[1] = u32(h)
	for y in 0 ..< int(h) {
		for x in 0 ..< int(w) {
			i := (y * int(w) + x)
			px: [4]u8
			read_pixel(data, i, format, &px)
			a := u32(px[3])
			icon[2 + i] = (a << 24) | (u32(px[0]) << 16) | (u32(px[1]) << 8) | u32(px[2])
		}
	}
	xlib.ChangeProperty(info.platform.display, win.src.window, info.platform.atoms.net_wm_icon,
		xlib.XA_CARDINAL, 32, xlib.PropModeReplace, raw_data(icon), i32(len(icon)))
	return true
}


x11_window_set_mouse :: proc(win: ^Window, mouse: ^Mouse) -> bool {
	if mouse == nil { return false }
	xlib.DefineCursor(info.platform.display, win.src.window, xlib.Cursor(mouse^))
	xlib.Flush(info.platform.display)
	return true
}

x11_create_mouse_standard :: proc(icon: Mouse_Icon) -> ^Mouse {
	i := icon
	if i == .Count { i = .Normal }
	m := wind_alloc(Mouse)
	m^ = Mouse(info.platform.cursors[u8(i)])
	return m
}

x11_create_mouse :: proc(data: [^]u8, w, h: i32, format: Format) -> ^Mouse {
	if data == nil || w <= 0 || h <= 0 { return nil }
	img := xlib.cursorImageCreate(w, h)
	if img == nil { return nil }
	defer xlib.cursorImageDestroy(img)

	img.version = 1
	img.size = xlib.CursorDim(max(w, h))
	img.width = xlib.CursorDim(w)
	img.height = xlib.CursorDim(h)
	img.xhot, img.yhot, img.delay = 0, 0, 0

	for i in 0 ..< int(w * h) {
		px: [4]u8
		read_pixel(data, i, format, &px)
		([^]xlib.CursorPixel)(img.pixels)[i] = xlib.CursorPixel(
			(u32(px[3]) << 24) | (u32(px[0]) << 16) | (u32(px[1]) << 8) | u32(px[2]),
		)
	}

	cursor := xlib.cursorImageLoadCursor(info.platform.display, img)
	if cursor == 0 { return nil }
	m := wind_alloc(Mouse)
	m^ = Mouse(cursor)
	return m
}

x11_free_mouse :: proc(mouse: ^Mouse) {
	if mouse == nil || info.platform.display == nil { return }
	xlib.FreeCursor(info.platform.display, xlib.Cursor(mouse^))
}

x11_window_move_mouse :: proc(win: ^Window, x, y: i32) {
	xlib.WarpPointer(info.platform.display, xlib.Window(0), win.src.window, 0, 0, 0, 0, x, y)
	xlib.Flush(info.platform.display)
}

x11_window_show_mouse :: proc(win: ^Window, show: bool) {
	d := info.platform.display
	if show {
		xlib.UndefineCursor(d, win.src.window)
	} else {
		xlib.DefineCursor(d, win.src.window, info.platform.hidden_cursor)
	}
	xlib.Flush(d)
}

x11_window_flash :: proc(win: ^Window, request: Flash_Request) {
	switch request {
	case .Cancel:
		win.src.flash_end = 0
	case .Briefly:
		win.src.flash_end = unix_time_ns() + 500_000_000
	case .UntilFocused:
		win.src.flash_end = max(u64)
	}
	ev: xlib.XEvent
	ev.xclient.type = .ClientMessage
	ev.xclient.message_type = info.platform.atoms.net_wm_demands_attention
	ev.xclient.window = win.src.window
	ev.xclient.format = 32
	xlib.SendEvent(info.platform.display, xlib.DefaultRootWindow(info.platform.display), false,
		{.SubstructureNotify, .SubstructureRedirect}, &ev)
	xlib.Flush(info.platform.display)
}

x11_window_fetch_size :: proc(win: ^Window) {
	root: xlib.Window
	x, y: i32
	w, h, border, depth: u32
	xlib.GetGeometry(info.platform.display, xlib.Drawable(win.src.window),
		&root, &x, &y, &w, &h, &border, &depth)
	win.w, win.h = i32(w), i32(h)
}

x11_window_get_mouse :: proc(win: ^Window, x, y: ^i32) -> bool {
	root, child: xlib.Window
	root_x, root_y, win_x, win_y: i32
	mask: xlib.KeyMask
	ok := xlib.QueryPointer(info.platform.display, win.src.window, &root, &child,
		&root_x, &root_y, &win_x, &win_y, &mask)
	if x != nil { x^ = win_x }
	if y != nil { y^ = win_y }
	return i32(ok) != 0
}

x11_get_global_mouse :: proc(x, y: ^i32) -> bool {
	root, child: xlib.Window
	rx, ry, wx, wy: i32
	mask: xlib.KeyMask
	xlib.QueryPointer(info.platform.display, xlib.DefaultRootWindow(info.platform.display),
		&root, &child, &rx, &ry, &wx, &wy, &mask)
	if x != nil { x^ = rx }
	if y != nil { y^ = ry }
	return true
}

x11_window_capture_mouse :: proc(win: ^Window, state: bool) {
	d := info.platform.display
	if state {
		xlib.GrabPointer(d, win.src.window, true, {.ButtonPress, .ButtonRelease, .PointerMotion},
			.GrabModeAsync, .GrabModeAsync, win.src.window, xlib.Cursor(0), xlib.Time(xlib.CurrentTime))
	} else {
		xlib.UngrabPointer(d, xlib.Time(xlib.CurrentTime))
	}
}

x11_set_raw_mouse_mode :: proc(win: ^Window, state: bool) {
	p := &info.platform
	if !p.xi_available { return }
	mask: [(i32(xlib.XIEventType.RawMotion) / 8) + 1]u8
	if state { xlib.XISetMask(&mask[0], .RawMotion) }
	em: xlib.XIEventMask
	em.deviceid = xlib.XIAllMasterDevices
	em.mask_len = i32(len(mask))
	em.mask = &mask[0]
	xlib.XISelectEvents(p.display, xlib.DefaultRootWindow(p.display), &em, 1)
}

x11_window_is_hidden :: proc(win: ^Window) -> bool {
	attr: xlib.XWindowAttributes
	xlib.GetWindowAttributes(info.platform.display, win.src.window, &attr)
	return attr.map_state != .IsViewable
}

x11_window_is_minimized :: proc(win: ^Window) -> bool {
	d := info.platform.display
	actual: xlib.Atom
	format: i32
	nitems, after: uint
	props: rawptr
	status := xlib.GetWindowProperty(d, win.src.window, info.platform.atoms.wm_state, 0, 1, false,
		xlib.Atom(xlib.AnyPropertyType), &actual, &format, &nitems, &after, &props)
	if status != 0 || props == nil { return false }
	defer xlib.Free(props)
	state := ([^]c.long)(props)
	return state[0] == c.long(xlib.WMHintState.IconicState)
}

x11_window_is_maximized :: proc(win: ^Window) -> bool {
	d := info.platform.display
	actual: xlib.Atom
	format: i32
	nitems, after: uint
	props: rawptr
	status := xlib.GetWindowProperty(d, win.src.window, info.platform.atoms.net_wm_state, 0, ~int(0), false,
		xlib.XA_ATOM, &actual, &format, &nitems, &after, &props)
	if status != 0 || actual != xlib.XA_ATOM || props == nil { return false }
	defer xlib.Free(props)
	atoms := ([^]xlib.Atom)(props)
	vert, horz := false, false
	for i in 0 ..< int(nitems) {
		if atoms[i] == info.platform.atoms.net_wm_state_maximized_vert { vert = true }
		if atoms[i] == info.platform.atoms.net_wm_state_maximized_horz { horz = true }
	}
	return vert && horz
}

x11_window_is_floating :: proc(win: ^Window) -> bool {
	d := info.platform.display
	actual: xlib.Atom
	format: i32
	nitems, after: uint
	props: rawptr
	status := xlib.GetWindowProperty(d, win.src.window, info.platform.atoms.net_wm_state, 0, ~int(0), false,
		xlib.XA_ATOM, &actual, &format, &nitems, &after, &props)
	if status != 0 || actual != xlib.XA_ATOM || props == nil { return false }
	defer xlib.Free(props)
	atoms := ([^]xlib.Atom)(props)
	for i in 0 ..< int(nitems) {
		if atoms[i] == info.platform.atoms.net_wm_state_above { return true }
	}
	return false
}

x11_window_get_monitor :: proc(win: ^Window) -> ^Monitor {
	center_x := win.x + win.w / 2
	center_y := win.y + win.h / 2
	for node := info.monitors.list.head; node != nil; node = node.next {
		if node.disconnected { continue }
		m := &node.mon
		if center_x >= m.x && center_x < m.x + m.mode.w && center_y >= m.y && center_y < m.y + m.mode.h {
			return m
		}
	}
	return get_primary_monitor()
}

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

x11_poll_events :: proc() {
	reset_prev_state()
	d := info.platform.display
	if d == nil { return }
	xlib.Pending(d)
	for xlib.QLength(d) > 0 {
		handle_event()
	}
}

x11_wait_for_event :: proc(wait_ms: i32) {
	if wait_ms == 0 { return }
	d := info.platform.display
	if d == nil { return }

	if info.platform.event_wait_stop[0] == 0 && info.platform.event_wait_stop[1] == 0 {
		posix.pipe(&info.platform.event_wait_stop)
	}

	fds: [2]posix.pollfd
	fds[0] = {fd = posix.FD(xlib.ConnectionNumber(d)), events = {.IN}}
	fds[1] = {fd = info.platform.event_wait_stop[0], events = {.IN}}

	start := unix_time_ns()
	remaining := wait_ms
	for xlib.Pending(d) == 0 {
		timeout := remaining
		if remaining != EVENT_WAIT_NEXT {
			elapsed := i32((unix_time_ns() - start) / 1_000_000)
			timeout = max(0, remaining - elapsed)
		}
		if posix.poll(&fds[0], 2, c.int(timeout)) <= 0 { break }
		if remaining != EVENT_WAIT_NEXT {
			remaining -= i32((unix_time_ns() - start) / 1_000_000)
		}
	}

	if info.platform.stop_flag {
		buf: [64]u8
		posix.read(info.platform.event_wait_stop[0], &buf[0], len(buf))
		info.platform.stop_flag = false
	}
}

x11_stop_check_events :: proc() {
	info.platform.stop_flag = true
	byte: u8 = 0
	posix.write(info.platform.event_wait_stop[1], &byte, 1)
}

raw_delta_x, raw_delta_y: f32

handle_event :: proc() {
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
			if cookie.evtype == i32(xlib.XIEventType.RawMotion) {
				raw := (^xlib.XIRawEvent)(cookie.data)
				if raw.valuators.mask_len != 0 {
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
					raw_motion_callback(info.root, info.vector_x, info.vector_y)
				}
			}
			xlib.FreeEventData(d, cookie)
		}
		return
	}

	// X11 sends auto-repeat as release+press with identical timestamps.
	key_repeat := false
	if ev.type == .KeyRelease && xlib.Pending(d) > 0 {
		next: xlib.XEvent
		xlib.PeekEvent(d, &next)
		if next.type == .KeyPress && ev.xkey.time == next.xkey.time && ev.xkey.keycode == next.xkey.keycode {
			xlib.NextEvent(d, &next)
			ev = next
			key_repeat = true
		}
	}

	win := info.platform.windows[ev.xany.window]
	if win == nil { return }

	if win.src.flash_end != 0 {
		if win.src.flash_end <= unix_time_ns() || window_is_in_focus(win) {
			x11_window_flash(win, .Cancel)
		}
	}

	#partial switch ev.type {
	case .KeyPress:
		if .Key_Pressed not_in win.internal.enabled_events { return }
		update_mods(win, ev.xkey.state)
		key := api_key_to_wind(ev.xkey.keycode)

		if win.src.ic != nil {
			buffer: [100]u8
			status: xlib.LookupStringStatus
			count := xlib.Xutf8LookupString(win.src.ic, &ev.xkey, cstring(&buffer[0]),
				i32(len(buffer) - 1), nil, &status)
			if status == .LookupChars || status == .LookupBoth {
				bytes := buffer[:int(count)]
				for len(bytes) > 0 {
					r, size := utf8.decode_rune(bytes)
					key_char_callback(win, u32(r))
					bytes = bytes[size:]
				}
			}
		} else {
			buffer: [100]u8
			keysym: xlib.KeySym
			compose: xlib.XComposeStatus
			count := xlib.LookupString(&ev.xkey, &buffer[0], i32(len(buffer) - 1), &keysym, &compose)
			if count > 0 {
				for i in 0 ..< int(count) {
					key_char_callback(win, u32(buffer[i]))
				}
			}
		}
		key_callback(win, key, win.internal.mod, key_repeat, true)

	case .KeyRelease:
		if .Key_Released not_in win.internal.enabled_events { return }
		update_mods(win, ev.xkey.state)
		key := api_key_to_wind(ev.xkey.keycode)
		key_callback(win, key, win.internal.mod, false, false)

	case .ButtonPress:
		scroll := ev.xbutton.button >= xlib.MouseButton.Button4 && ev.xbutton.button <= .Button5
		scroll_x, scroll_y: f32
		value: Mouse_Button
		switch ev.xbutton.button {
		case .Button1: value = .Left
		case .Button2: value = .Middle
		case .Button3: value = .Right
		case .Button4: scroll_y = 1
		case .Button5: scroll_y = -1
		case:          value = Mouse_Button(u8(ev.xbutton.button) - u8(xlib.MouseButton.Button1) - 4)
		}
		if scroll {
			mouse_scroll_callback(win, scroll_x, scroll_y)
			return
		}
		mouse_button_callback(win, value, true)

	case .ButtonRelease:
		if ev.xbutton.button >= xlib.MouseButton.Button4 && ev.xbutton.button <= .Button5 { return }
		value: Mouse_Button
		switch ev.xbutton.button {
		case .Button1: value = .Left
		case .Button2: value = .Middle
		case .Button3: value = .Right
		case .Button4, .Button5: return
		case:          value = Mouse_Button(u8(ev.xbutton.button) - u8(xlib.MouseButton.Button1) - 4)
		}
		mouse_button_callback(win, value, false)

	case .MotionNotify:
		mouse_motion_callback(win, ev.xmotion.x, ev.xmotion.y)

	case .Expose:
		window_refresh_callback(win, ev.xexpose.x, ev.xexpose.y, ev.xexpose.width, ev.xexpose.height)
		if ADVANCED_SMOOTH_RESIZE && win.src.counter != 0 {
			value: XSyncValue
			SyncIntToValue(&value, i32(win.src.counter_value))
			SyncSetCounter(d, win.src.counter, value)
		}

	case .PropertyNotify:
		if ev.xproperty.state != .PropertyNewValue { return }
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

	case .ClientMessage:
		p := &info.platform
		if ADVANCED_SMOOTH_RESIZE && ev.xclient.message_type == p.atoms.wm_protocols &&
			ev.xclient.data.l[0] == int(p.atoms.net_wm_sync_request) {
			window_refresh_callback(win, 0, 0, win.w, win.h)
			win.src.counter_value = i64(ev.xclient.data.l[2]) | (i64(ev.xclient.data.l[3]) << 32)
			value: XSyncValue
			SyncIntToValue(&value, i32(win.src.counter_value))
			SyncSetCounter(d, win.src.counter, value)
			break
		}
		if ev.xclient.data.l[0] == int(p.atoms.wm_delete_window) {
			window_close_callback(win)
			break
		}

		if .Allow_DND not_in win.internal.flags || p.x11_version > 5 { return }

		drag_x, drag_y: i32
		switch ev.xclient.message_type {
		case p.atoms.xdnd_enter:
			p.x11_source = xlib.Window(ev.xclient.data.l[0])
			p.x11_version = int(ev.xclient.data.l[1]) >> 24
			p.x11_format = 0
			count: uint
			formats: [^]xlib.Atom
			real_formats: [3]xlib.Atom
			list := (int(ev.xclient.data.l[1]) & 1) != 0
			if list {
				actual_type: xlib.Atom
				actual_format: i32
				bytes_after: uint
				props: rawptr
				xlib.GetWindowProperty(d, p.x11_source, p.atoms.xdnd_type_list, 0, ~int(0),
					false, xlib.Atom(4), &actual_type, &actual_format, &count, &bytes_after, &props)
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

			p.x11_transfer_type = .None
			for i in 0 ..< int(count) {
				if formats[i] == p.atoms.xtext_uri_list { p.x11_transfer_type = .File }
				else if formats[i] == p.atoms.xtext_plain { p.x11_transfer_type = .Text }
				else { continue }
				p.x11_format = formats[i]
				break
			}
			if list && formats != nil { xlib.Free(formats) }

			data_drag_callback(win, p.x11_transfer_type, .Enter, drag_x, drag_y)

		case p.atoms.xdnd_position:
			xabs := i32((ev.xclient.data.l[2] >> 16) & 0xffff)
			yabs := i32(ev.xclient.data.l[2] & 0xffff)
			dummy: xlib.Window
			xpos, ypos: i32
			xlib.TranslateCoordinates(d, xlib.DefaultRootWindow(d), win.src.window,
				xabs, yabs, &xpos, &ypos, &dummy)
			drag_x, drag_y = xpos, ypos

			mouse_motion_callback(win, xpos, ypos)

			reply: xlib.XEvent
			reply.xclient.type = .ClientMessage
			reply.xclient.window = p.x11_source
			reply.xclient.message_type = p.atoms.xdnd_status
			reply.xclient.format = 32
			reply.xclient.data.l[0] = int(win.src.window)
			reply.xclient.data.l[2] = 0
			reply.xclient.data.l[3] = 0
			if p.x11_format != 0 {
				reply.xclient.data.l[1] = 1
				if p.x11_version >= 2 { reply.xclient.data.l[4] = int(p.atoms.xdnd_action_copy) }
			}
			xlib.SendEvent(d, p.x11_source, false, {}, &reply)
			xlib.Flush(d)

			data_drag_callback(win, p.x11_transfer_type, .Move, drag_x, drag_y)

		case p.atoms.xdnd_leave:
			data_drag_callback(win, p.x11_transfer_type, .Exit, drag_x, drag_y)

		case p.atoms.xdnd_drop:
			if p.x11_format != 0 {
				t := xlib.Time(xlib.CurrentTime)
				if p.x11_version >= 1 { t = xlib.Time(ev.xclient.data.l[2]) }
				xlib.ConvertSelection(d, p.atoms.xdnd_selection, p.x11_format,
					p.atoms.xdnd_selection, win.src.window, t)
			} else if p.x11_version >= 2 {
				reply: xlib.XEvent
				reply.xclient.type = .ClientMessage
				reply.xclient.window = p.x11_source
				reply.xclient.message_type = p.atoms.xdnd_finished
				reply.xclient.format = 32
				reply.xclient.data.l[0] = int(win.src.window)
				reply.xclient.data.l[1] = 0
				reply.xclient.data.l[2] = 0
				xlib.SendEvent(d, p.x11_source, false, {}, &reply)
				xlib.Flush(d)
			}
		}

	case .FocusIn:
		if win.src.ic != nil { xlib.SetICFocus(win.src.ic) }
		window_focus_callback(win, true)

	case .FocusOut:
		if win.src.ic != nil { xlib.UnsetICFocus(win.src.ic) } 
		window_focus_callback(win, false)

	case .EnterNotify:
		mouse_notify_callback(win, ev.xcrossing.x, ev.xcrossing.y, true)

	case .LeaveNotify:
		mouse_notify_callback(win, win.internal.last_mouse_x, win.internal.last_mouse_y, false)

	case .ReparentNotify:
		win.src.parent = ev.xreparent.parent

	case .ConfigureNotify:
		if ev.xconfigure.width != win.src.w || ev.xconfigure.height != win.src.h {
			window_check_mode(win)
			win.src.w, win.src.h = ev.xconfigure.width, ev.xconfigure.height
			window_resized_callback(win, ev.xconfigure.width, ev.xconfigure.height)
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
		// Replies for clipboard reads are handled synchronously in read_clipboard_ptr.
		p := &info.platform
		if .Data_Drop not_in win.internal.enabled_events || ev.xselection.property != p.atoms.xdnd_selection ||
			.Allow_DND not_in win.internal.flags {
			return
		}
		actual_type: xlib.Atom
		actual_format: i32
		result, bytes_after: uint
		data: rawptr
		xlib.GetWindowProperty(d, ev.xselection.requestor, ev.xselection.property, 0, ~int(0),
			false, ev.xselection.target, &actual_type, &actual_format, &result, &bytes_after, &data)
		if result != 0 && data != nil {
			unix_parse_uri(win, cstring(data))
			xlib.Free(data)
		}
		if p.x11_version >= 2 {
			reply: xlib.XEvent
			reply.xclient.type = .ClientMessage
			reply.xclient.window = p.x11_source
			reply.xclient.message_type = p.atoms.xdnd_finished
			reply.xclient.format = 32
			reply.xclient.data.l[0] = int(win.src.window)
			reply.xclient.data.l[1] = int(result)
			reply.xclient.data.l[2] = int(p.atoms.xdnd_action_copy)
			xlib.SendEvent(d, p.x11_source, false, {}, &reply)
			xlib.Flush(d)
		}

	case:
		return
	}

	xlib.Flush(d)
}

window_check_mode :: proc(win: ^Window) {
	if x11_window_is_minimized(win) && .Window_Minimized in win.internal.enabled_events {
		window_minimized_callback(win)
	} else if x11_window_is_maximized(win) && .Window_Maximized in win.internal.enabled_events {
		window_maximized_callback(win, win.x, win.y, win.w, win.h)
	} else if ((.Minimize in win.internal.flags && !x11_window_is_maximized(win)) ||
		(.Maximize in win.internal.flags && !x11_window_is_maximized(win))) &&
		.Window_Restored in win.internal.enabled_events {
		window_restored_callback(win, win.x, win.y, win.w, win.h)
	}
}

@(private = "file")
unix_parse_uri :: proc(win: ^Window, data: cstring) {
	str := string(data)
	lines := strings.split_lines(str, context.temp_allocator)
	for line in lines {
		if len(line) == 0 || line[0] == '#' { continue }
		path := line
		if strings.has_prefix(path, "file://") {
			path = path[7:]
			for len(path) > 0 && path[0] != '/' { path = path[1:] }
		}

		out := make([]u8, len(path) + 1, context.temp_allocator)
		index := 0
		i := 0
		for i < len(path) {
			if path[i] == '%' && i + 2 < len(path) {
				out[index] = u8(strconv_hex(path[i+1]) * 16 + strconv_hex(path[i+2]))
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
strconv_hex :: proc(c: u8) -> u8 {
	switch {
	case c >= '0' && c <= '9': return c - '0'
	case c >= 'a' && c <= 'f': return c - 'a' + 10
	case c >= 'A' && c <= 'F': return c - 'A' + 10
	}
	return 0
}

// ---------------------------------------------------------------------------
// Clipboard
// ---------------------------------------------------------------------------

handle_clipboard_selection :: proc(ev: ^xlib.XEvent) {
	req := &ev.xselectionrequest
	d := info.platform.display
	clip := info.platform.unix_clipboard
	if clip == nil { return }

	targets: [3]xlib.Atom
	targets[0] = info.platform.atoms.targets
	targets[1] = info.platform.atoms.utf8_string
	targets[2] = info.platform.atoms.string

	if req.target == info.platform.atoms.targets {
		xlib.ChangeProperty(d, req.requestor, req.property, xlib.XA_ATOM, 32,
			xlib.PropModeReplace, &targets[0], i32(len(targets)))
	} else if req.target == info.platform.atoms.utf8_string || req.target == info.platform.atoms.string {
		xlib.ChangeProperty(d, req.requestor, req.property, req.target, 8,
			xlib.PropModeReplace, rawptr(clip.data), i32(clip.length))
	}

	reply: xlib.XEvent
	reply.xselection.type = .SelectionNotify
	reply.xselection.property = req.property
	reply.xselection.display = req.display
	reply.xselection.requestor = req.requestor
	reply.xselection.selection = req.selection
	reply.xselection.target = req.target
	reply.xselection.time = req.time
	xlib.SendEvent(d, req.requestor, false, {}, &reply)
	xlib.Flush(d)
}

x11_write_clipboard :: proc(data: ^Data_Transfer) -> bool {
	d := info.platform.display
	if info.platform.unix_clipboard != nil { wind_free(info.platform.unix_clipboard) }

	length := data.length
	if length == 0 || ([^]u8)(data.data)[length - 1] != 0 { length += 1 }

	buf := wind_alloc_bytes(uint(size_of(Data_Transfer)) + length)
	if buf == nil { return false }
	clip := (^Data_Transfer)(buf)
	clip.type = data.type
	clip.length = length
	clipdata := buf[uint(size_of(Data_Transfer)):]
	for i in 0 ..< int(data.length) { clipdata[i] = ([^]u8)(data.data)[i] }
	clipdata[length - 1] = 0
	clip.data = cstring(clipdata)
	info.platform.unix_clipboard = clip

	xlib.SetSelectionOwner(d, info.platform.atoms.clipboard, info.platform.helper_window, xlib.Time(xlib.CurrentTime))
	xlib.Flush(d)
	return true
}

x11_read_clipboard_ptr :: proc(requested: Data_Transfer_Type, buffer: [^]u8, capacity: uint, data: ^Data_Transfer) -> bool {
	d := info.platform.display
	if info.platform.unix_clipboard != nil &&
		xlib.GetSelectionOwner(d, info.platform.atoms.clipboard) == info.platform.helper_window {
		clip := info.platform.unix_clipboard
		data.type = clip.type
		data.length = clip.length
		if buffer != nil && capacity > 0 {
			n := min(int(capacity), int(clip.length))
			for i in 0 ..< n { buffer[i] = ([^]u8)(clip.data)[i] }
			if n < int(capacity) { buffer[n] = 0 } else { buffer[capacity - 1] = 0 }
			data.data = cstring(buffer)
		}
		return true
	}

	prop := info.platform.atoms.xsel_data
	xlib.ConvertSelection(d, info.platform.atoms.clipboard, info.platform.atoms.utf8_string,
		prop, info.platform.helper_window, xlib.Time(xlib.CurrentTime))

	ev: xlib.XEvent
	deadline := unix_time_ns() + 1_000_000_000
	for unix_time_ns() < deadline {
		if xlib.Pending(d) == 0 { continue }
		xlib.NextEvent(d, &ev)
		if ev.type == .SelectionNotify { break }
		handle_event()
	}
	if ev.type != .SelectionNotify || ev.xselection.property == 0 { return false }

	actual: xlib.Atom
	format: i32
	nitems, after: uint
	props: rawptr
	status := xlib.GetWindowProperty(d, info.platform.helper_window, prop, 0, ~int(0), false,
		xlib.Atom(xlib.AnyPropertyType), &actual, &format, &nitems, &after, &props)
	if status != 0 || props == nil { return false }
	defer xlib.Free(props)

	data.type = requested
	data.length = nitems
	if buffer != nil && capacity > 0 {
		n := min(int(capacity), int(nitems))
		for i in 0 ..< n { buffer[i] = ([^]u8)(props)[i] }
		if n < int(capacity) { buffer[n] = 0 } else { buffer[capacity - 1] = 0 }
		data.data = cstring(buffer)
	}
	return true
}

// ---------------------------------------------------------------------------
// Surfaces
// ---------------------------------------------------------------------------

x11_native_format :: proc() -> Format { return .BGRA8 }

x11_window_create_surface_ptr :: proc(win: ^Window, data: [^]u8, w, h: i32, format: Format, surface: ^Surface) -> bool {
	surface.data = data
	surface.w, surface.h = w, h
	surface.format = format

	attr: xlib.XWindowAttributes
	if xlib.GetWindowAttributes(info.platform.display, win.src.window, &attr) == 0 { return false }

	surface.native.bitmap = xlib.CreateImage(info.platform.display, attr.visual, u32(attr.depth),
		.ZPixmap, 0, nil, u32(w), u32(h), 32, 0)
	if surface.native.bitmap == nil { return false }
	surface.native.buffer = wind_alloc_bytes(uint(w * h * 4))
	surface.native.format = .BGRA8
	return true
}

x11_create_surface_ptr :: proc(data: [^]u8, w, h: i32, format: Format, surface: ^Surface) -> bool {
	return x11_window_create_surface_ptr(info.root, data, w, h, format, surface)
}

x11_window_blit_surface :: proc(win: ^Window, surface: ^Surface) {
	if surface == nil || surface.native.bitmap == nil { return }
	// Re-point the image at our buffer without copying: XImage.data is a raw pointer.
	surface.native.bitmap.data = rawptr(surface.native.buffer)

	convert_image_data(surface.native.buffer, min(win.w, surface.w), min(win.h, surface.h),
		surface.native.format, surface.data, surface.format, surface.convert_func)

	xlib.PutImage(info.platform.display, win.src.window, win.src.gc, surface.native.bitmap,
		0, 0, 0, 0, u32(min(win.w, surface.w)), u32(min(win.h, surface.h)))
	surface.native.bitmap.data = nil
}

x11_surface_free_ptr :: proc(surface: ^Surface) {
	if surface.native.buffer != nil { wind_free(surface.native.buffer) }
	if surface.native.bitmap != nil { xlib.DestroyImage(surface.native.bitmap) }
}

// ---------------------------------------------------------------------------
// Monitors
// ---------------------------------------------------------------------------

x11_poll_monitors :: proc() {
	d := info.platform.display
	if d == nil { return }
	count: i32
	root := xlib.DefaultRootWindow(d)
	mons := xlib.XRRGetMonitors(d, root, true, &count)
	if mons == nil || count <= 0 { return }

	res := xlib.XRRGetScreenResources(d, root)
	defer if res != nil { xlib.XRRFreeScreenResources(res) }

	for i in 0 ..< int(count) {
		mi := &mons[i]
		node := find_or_create_monitor_node()
		m := &node.mon
		m.node = node

		name := xlib.GetAtomName(d, mi.name)
		if name != nil {
			n := min(len(string(name)), len(m.name) - 1)
			for j in 0 ..< n { m.name[j] = u8(string(name)[j]) }
			m.name[n] = 0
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
								m.mode.refresh_rate = f32(mode.dotClock) / (f32(mode.hTotal) * f32(mode.vTotal))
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
			if node.platform_id == u64(mons[i].outputs[0]) { found = true; break }
		}
		node.disconnected = !found
	}
	xlib.Free(mons)
}

x11_free_monitors :: proc() {
	node := info.monitors.list.head
	for node != nil {
		next := node.next
		if node.modes != nil { delete(node.modes[:node.mode_count]) }
		wind_free(node)
		node = next
	}
	info.monitors = {}
	info.platform.primary = nil
}

x11_monitor_get_workarea :: proc(mon: ^Monitor, x, y, width, height: ^i32) -> bool {
	d := info.platform.display
	actual: xlib.Atom
	format: i32
	nitems, after: uint
	props: rawptr
	status := xlib.GetWindowProperty(d, xlib.DefaultRootWindow(d), info.platform.atoms.net_workarea,
		0, 4, false, xlib.XA_CARDINAL, &actual, &format, &nitems, &after, &props)
	if status == 0 && props != nil && nitems >= 4 {
		defer xlib.Free(props)
		wa := ([^]c.long)(props)
		if x != nil { x^ = i32(wa[0]) }
		if y != nil { y^ = i32(wa[1]) }
		if width != nil { width^ = i32(wa[2]) }
		if height != nil { height^ = i32(wa[3]) }
		return true
	}
	if x != nil { x^ = mon.x }
	if y != nil { y^ = mon.y }
	if width != nil { width^ = mon.mode.w }
	if height != nil { height^ = mon.mode.h }
	return true
}

x11_monitor_get_modes :: proc(mon: ^Monitor, count: ^int) -> [^]Monitor_Mode {
	count^ = 0
	d := info.platform.display
	res := xlib.XRRGetScreenResources(d, xlib.DefaultRootWindow(d))
	if res == nil { return nil }
	defer xlib.XRRFreeScreenResources(res)

	modes := make([]Monitor_Mode, res.nmode)
	for i in 0 ..< int(res.nmode) {
		m := &res.modes[i]
		modes[i].w, modes[i].h = i32(m.width), i32(m.height)
		if m.hTotal > 0 && m.vTotal > 0 {
			modes[i].refresh_rate = f32(m.dotClock) / (f32(m.hTotal) * f32(m.vTotal))
		}
		modes[i].red, modes[i].green, modes[i].blue = 8, 8, 8
	}
	count^ = int(res.nmode)
	return raw_data(modes)
}

x11_monitor_get_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	d := info.platform.display
	crtc := xlib.RRCrtc(mon.node.platform_id2)
	if crtc == 0 { return false }
	size := GetCrtcGammaSize(d, crtc)
	if size <= 0 { return false }
	g := GetCrtcGamma(d, crtc)
	if g == nil { return false }
	defer xlib.Free(g)

	red := make([]u16, int(size))
	green := make([]u16, int(size))
	blue := make([]u16, int(size))
	for i in 0 ..< int(size) {
		red[i] = g.red[i]
		green[i] = g.green[i]
		blue[i] = g.blue[i]
	}
	ramp.red = raw_data(red)
	ramp.green = raw_data(green)
	ramp.blue = raw_data(blue)
	ramp.count = uint(size)
	return true
}

x11_monitor_set_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	d := info.platform.display
	crtc := xlib.RRCrtc(mon.node.platform_id2)
	if crtc == 0 || ramp == nil { return false }
	size := GetCrtcGammaSize(d, crtc)
	if size <= 0 || int(size) != int(ramp.count) { return false }
	g := XRRCrtcGamma{size = size, red = ramp.red, green = ramp.green, blue = ramp.blue}
	SetCrtcGamma(d, crtc, &g)
	return true
}

x11_monitor_set_gamma :: proc(mon: ^Monitor, gamma: f32) -> bool {
	d := info.platform.display
	crtc := xlib.RRCrtc(mon.node.platform_id2)
	if crtc == 0 { return false }
	size := GetCrtcGammaSize(d, crtc)
	if size <= 0 { return false }
	r := make([]u16, int(size)); defer delete(r)
	g := make([]u16, int(size)); defer delete(g)
	b := make([]u16, int(size)); defer delete(b)
	inv := 1.0 / max(gamma, 0.01)
	for i in 0 ..< int(size) {
		v := u16(65535 * math.pow(f32(i) / f32(size - 1), inv))
		r[i], g[i], b[i] = v, v, v
	}
	ramp := XRRCrtcGamma{size = size, red = raw_data(r), green = raw_data(g), blue = raw_data(b)}
	SetCrtcGamma(d, crtc, &ramp)
	return true
}

x11_monitor_request_mode :: proc(mon: ^Monitor, mode: ^Monitor_Mode, request: Mode_Requests) -> bool {
	if mon == nil || mode == nil || mon.node == nil { return false }
	d := info.platform.display
	root := xlib.DefaultRootWindow(d)
	res := xlib.XRRGetScreenResources(d, root)
	if res == nil { return false }
	defer xlib.XRRFreeScreenResources(res)

	found: xlib.RRMode
	for i in 0 ..< int(res.nmode) {
		m := &res.modes[i]
		if i32(m.width) != mode.w || i32(m.height) != mode.h { continue }
		if .Refresh in request && m.hTotal > 0 && m.vTotal > 0 {
			rate := f32(m.dotClock) / (f32(m.hTotal) * f32(m.vTotal))
			if math.abs(rate - mode.refresh_rate) > 1 { continue }
		}
		found = m.id
		break
	}
	if found == 0 { return false }

	crtc := xlib.RRCrtc(mon.node.platform_id2)
	if crtc == 0 { return false }
	crti := xlib.XRRGetCrtcInfo(d, res, crtc)
	if crti == nil { return false }
	defer xlib.XRRFreeCrtcInfo(crti)

	status := SetCrtcConfig(d, res, crtc, crti.timestamp, crti.x, crti.y,
		found, crti.rotation, crti.outputs, crti.noutput)
	if status != .Success { return false }
	mon.mode.w, mon.mode.h = mode.w, mode.h
	if mode.refresh_rate > 0 { mon.mode.refresh_rate = mode.refresh_rate }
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
	ShapeCombineRegion :: proc(display: ^xlib.Display, window: xlib.Window, dest_kind: i32,
		x_off, y_off: i32, region: xlib.Region, op: i32) ---
	ShapeCombineMask :: proc(display: ^xlib.Display, window: xlib.Window, dest_kind: i32,
		x_off, y_off: i32, pixmap: xlib.Pixmap, op: i32) ---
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
}

@(default_calling_convention = "c", link_prefix = "XRR")
foreign xrandr {
	GetCrtcGammaSize :: proc(dpy: ^xlib.Display, crtc: xlib.RRCrtc) -> i32 ---
	GetCrtcGamma :: proc(dpy: ^xlib.Display, crtc: xlib.RRCrtc) -> ^XRRCrtcGamma ---
	SetCrtcGamma :: proc(dpy: ^xlib.Display, crtc: xlib.RRCrtc, gamma: ^XRRCrtcGamma) ---
	SetCrtcConfig :: proc(dpy: ^xlib.Display, resources: ^xlib.XRRScreenResources,
		crtc: xlib.RRCrtc, timestamp: xlib.Time, x, y: i32, mode: xlib.RRMode,
		rotation: xlib.Rotation, outputs: [^]xlib.RROutput, noutputs: i32) -> xlib.Status ---
}

// ---------------------------------------------------------------------------
// Native accessors and platform-agnostic entry points (Linux/X11)
// ---------------------------------------------------------------------------

using_wayland :: proc() -> bool { return info.platform.use_wayland }

get_display_x11 :: proc() -> rawptr { return info.platform.display }
get_display_wayland :: proc() -> rawptr {
	when ODIN_OS == .Linux { return info.platform.wl_display }
	return nil
}
get_layer_osx :: proc() -> rawptr { return nil }
move_to_macos_resource_dir :: proc() {}

window_get_window_x11 :: proc(win: ^Window) -> u64 { return u64(win.src.window) }
window_get_hwnd :: proc(win: ^Window) -> rawptr { return nil }
window_get_hdc :: proc(win: ^Window) -> rawptr { return nil }
window_get_view_osx :: proc(win: ^Window) -> rawptr { return nil }
window_set_layer_osx :: proc(win: ^Window, layer: rawptr) {}
window_get_window_wayland :: proc(win: ^Window) -> rawptr {
	when ODIN_OS == .Linux { return rawptr(win.src.wl_surface) }
	return nil
}

set_root_window :: proc(win: ^Window) { info.root = win }
get_root_window :: proc() -> ^Window { return info.root }

physical_to_mapped_key :: proc(key: Key) -> Key {
	if info.platform.use_wayland { return key }
	keycode := api_keycodes_for(key)
	sym := xlib.KeycodeToKeysym(info.platform.display, keycode, 0)
	#partial switch sym {
	case .XK_BackSpace: return .BackSpace
	case .XK_Tab:       return .Tab
	case .XK_Return:    return .Return
	case .XK_Escape:    return .Escape
	case .XK_Delete:    return .Delete
	case .XK_F1:  return .F1
	case .XK_F2:  return .F2
	case .XK_F3:  return .F3
	case .XK_F4:  return .F4
	case .XK_F5:  return .F5
	case .XK_F6:  return .F6
	case .XK_F7:  return .F7
	case .XK_F8:  return .F8
	case .XK_F9:  return .F9
	case .XK_F10: return .F10
	case .XK_F11: return .F11
	case .XK_F12: return .F12
	case .XK_F13: return .F13
	case .XK_F14: return .F14
	case .XK_F15: return .F15
	case .XK_F16: return .F16
	case .XK_F17: return .F17
	case .XK_F18: return .F18
	case .XK_F19: return .F19
	case .XK_F20: return .F20
	case .XK_F21: return .F21
	case .XK_F22: return .F22
	case .XK_F23: return .F23
	case .XK_F24: return .F24
	case .XK_F25: return .F25
	case .XK_Shift_L:   return .ShiftL
	case .XK_Shift_R:   return .ShiftR
	case .XK_Control_L: return .ControlL
	case .XK_Control_R: return .ControlR
	case .XK_Alt_L:     return .AltL
	case .XK_Alt_R:     return .AltR
	case .XK_Super_L:   return .SuperL
	case .XK_Super_R:   return .SuperR
	case .XK_Caps_Lock: return .CapsLock
	case .XK_Num_Lock:  return .NumLock
	case .XK_Scroll_Lock: return .ScrollLock
	case .XK_Up:        return .Up
	case .XK_Down:      return .Down
	case .XK_Left:      return .Left
	case .XK_Right:     return .Right
	case .XK_Home:      return .Home
	case .XK_End:       return .End
	case .XK_Page_Up:   return .PageUp
	case .XK_Page_Down: return .PageDown
	case .XK_Insert:    return .Insert
	case .XK_Menu:      return .Menu
	case .XK_KP_Add:      return .PadPlus
	case .XK_KP_Subtract: return .PadMinus
	case .XK_KP_Multiply: return .PadMultiply
	case .XK_KP_Divide:   return .PadSlash
	case .XK_KP_Equal:    return .PadEqual
	case .XK_KP_Enter:    return .PadReturn
	case .XK_KP_Decimal:  return .PadPeriod
	case .XK_KP_0: return .Pad0
	case .XK_KP_1: return .Pad1
	case .XK_KP_2: return .Pad2
	case .XK_KP_3: return .Pad3
	case .XK_KP_4: return .Pad4
	case .XK_KP_5: return .Pad5
	case .XK_KP_6: return .Pad6
	case .XK_KP_7: return .Pad7
	case .XK_KP_8: return .Pad8
	case .XK_KP_9: return .Pad9
	case .XK_Print: return .PrintScreen
	case .XK_Pause: return .Pause
	case:
	}
	if (key >= .F13 && key <= .F25) || (key >= .PadSlash && key <= .PadReturn) ||
		(key >= .World1 && key <= .World2) || key == .Pause {
		return key
	}
	if uint(sym) < 256 { return Key(u16(sym)) }
	return .Null
}

@(private = "file")
api_keycodes_for :: proc(key: Key) -> xlib.KeyCode {
	k := u16(key)
	if k >= KEY_FINAL { return 0 }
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
	if glx_swap_interval_ext != nil || glx_swap_interval_mesa != nil || glx_swap_interval_sgi != nil { return }
	glx_swap_interval_ext = GetProcAddress("glXSwapIntervalEXT")
	glx_swap_interval_mesa = GetProcAddress("glXSwapIntervalMESA")
	glx_swap_interval_sgi = GetProcAddress("glXSwapIntervalSGI")
}

x11_create_context_opengl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	vi := info.platform.gl_visual
	if vi == nil { return nil }
	ctx := wind_alloc(GL_Context)
	ctx.kind = .GLX
	ctx.ctx = CreateContext(info.platform.display, vi, nil, true)
	if ctx.ctx == nil {
		wind_free(ctx)
		return nil
	}
	return ctx
}

x11_delete_context_opengl :: proc(ctx: ^GL_Context) {
	if ctx == nil { return }
	if ctx.ctx != nil { DestroyContext(info.platform.display, ctx.ctx) }
	wind_free(ctx)
}

x11_window_set_context_opengl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if ctx == nil {
		MakeCurrent(info.platform.display, GLX_Drawable(0), GLX_Context(nil))
		win.src.gl_context = nil
		return true
	}
	if i32(MakeCurrent(info.platform.display, GLX_Drawable(uint(win.src.window)), ctx.ctx)) == 0 {
		return false
	}
	win.src.gl_context = ctx
	return true
}

x11_window_get_context_opengl :: proc(win: ^Window) -> ^GL_Context { return win.src.gl_context }

x11_window_make_current_context_opengl :: proc(win: ^Window) {
	ctx := win.src.gl_context
	if ctx == nil { return }
	MakeCurrent(info.platform.display, GLX_Drawable(uint(win.src.window)), ctx.ctx)
}

x11_window_swap_buffers_opengl :: proc(win: ^Window) {
	SwapBuffers(info.platform.display, GLX_Drawable(uint(win.src.window)))
}

x11_get_current_context_opengl :: proc() -> rawptr { return rawptr(GetCurrentContext()) }
x11_get_current_surface_opengl :: proc() -> rawptr { return rawptr(uintptr(GetCurrentDrawable())) }

x11_window_swap_interval_opengl :: proc(win: ^Window, interval: i32) {
	load_glx_procs()
	if glx_swap_interval_ext != nil {
		f := (proc "c" (dpy: ^xlib.Display, drawable: GLX_Drawable, interval: i32))(glx_swap_interval_ext)
		f(info.platform.display, GLX_Drawable(uint(win.src.window)), interval)
	} else if glx_swap_interval_mesa != nil {
		f := (proc "c" (interval: i32) -> i32)(glx_swap_interval_mesa)
		f(interval)
	} else if glx_swap_interval_sgi != nil {
		f := (proc "c" (interval: i32) -> i32)(glx_swap_interval_sgi)
		f(interval)
	}
}

x11_get_proc_address_opengl :: proc(name: cstring) -> rawptr { return GetProcAddress(name) }

x11_extension_supported_opengl :: proc(ext: string) -> bool {
	exts := QueryExtensionsString(info.platform.display, info.platform.screen)
	if exts == nil { return false }
	return strings.contains(string(exts), ext)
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
}
