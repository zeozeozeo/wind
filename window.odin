// Platform-independent window API. Backends provide the `platform_*` procs.
package wind

import "core:time"

// ---------------------------------------------------------------------------
// Monitor API
// ---------------------------------------------------------------------------

poll_monitors :: proc() {
	platform_poll_monitors()
}

destroy_monitors :: proc() {
	platform_destroy_monitors()
}

// ---------------------------------------------------------------------------
// Global input / events
// ---------------------------------------------------------------------------

poll_events :: proc() {
	platform_poll_events()
}

wait_for_event :: proc(timeout: time.Duration) {
	ms := i32(timeout / time.Millisecond)
	if timeout < 0 {ms = -1}
	platform_wait_for_event(ms)
}

stop_event_wait :: proc() {
	platform_stop_check_events()
}

@(require_results)
global_mouse :: proc() -> (x, y: i32, ok: bool) {
	ok = platform_get_global_mouse(&x, &y)
	return
}

set_raw_mouse :: proc(enabled: bool) {
	info.raw_mouse = enabled
	platform_set_raw_mouse_mode(info.root, enabled)
}

// ---------------------------------------------------------------------------
// Window creation / destruction
// ---------------------------------------------------------------------------

create_window :: proc(
	title: string,
	x, y, w, h: i32,
	flags: Window_Flags = {},
) -> (
	win: ^Window,
	err: Error,
) {
	win = new(Window)
	if _create_window(title, x, y, w, h, flags, win) == nil {
		free(win)
		return nil, .Platform
	}
	return win, .None
}

_create_window :: proc(
	title: string,
	x, y, w, h: i32,
	flags: Window_Flags,
	win: ^Window,
) -> ^Window {
	win^ = {}
	reserved := flags & {.ScaleToMonitor, .Fullscreen_Exclusive, .Fullscreen_Borderless}

	win.x, win.y, win.w, win.h = x, y, w, h
	win.internal.mouse = info.standard_cursors[u8(Cursor_Shape.Normal)]
	win.internal.flags = flags &~ reserved
	win.internal.enabled_events = ALL_EVENT_FLAGS
	win.next = nil

	ret := platform_create_window(title, win.internal.flags, win)
	if ret == nil {
		debug_report(.Error, .Platform, "failed to create a window")
		return nil
	}

	info.window_count += 1
	if info.root == nil {
		info.root = win
		info.cur = info.root
	} else {
		info.cur.next = win
		info.cur = win
	}

	if .OpenGL in flags {
		if ctx, ok := create_context_opengl(); ok {
			if !window_set_context_opengl(win, ctx) {
				destroy_context_opengl(ctx)
			}
		}
	}

	if .EGL in flags {
		if ctx, ok := create_context_egl(); ok {
			if !window_set_context_egl(win, ctx) {
				destroy_context_egl(ctx)
			}
		}
	}

	window_set_flags_internal(win, flags, {})

	if .HideMouse not_in flags {
		window_set_cursor_default(win)
	}

	window_set_title(win, title)
	if .Hide not_in flags {
		window_show(win)
	} else if .Maximize in flags ||
	   .Fullscreen_Exclusive in flags ||
	   .Fullscreen_Borderless in flags {
		window_hide(win)
	}

	debug_report(.Info, .Platform, "a new window was created")
	return ret
}

window_destroy :: proc(win: ^Window) {
	_window_close(win)
	free(win)
}

_window_close :: proc(win: ^Window) {
	if win == nil {return}

	if .Fullscreen_Exclusive in win.internal.flags && win.internal.monitor != nil {
		platform_monitor_set_mode(win.internal.monitor, &win.internal.old_mode)
	}

	if win.internal.capture_mouse {
		window_capture_mouse(win, false)
	}

	platform_window_close(win)

	// Callbacks above may destroy win re-entrantly; compare pointers only.
	{
		prev: ^Window = nil
		for node := info.root; node != nil; node = node.next {
			if node == win {
				if prev != nil {
					prev.next = node.next
				} else {
					info.root = node.next
				}
				if info.cur == win {info.cur = prev != nil ? prev : info.root}
				info.window_count -= 1
				break
			}
			prev = node
		}
	}
	debug_report(.Info, .Platform, "a window was freed")
}

// ---------------------------------------------------------------------------
// Window queries
// ---------------------------------------------------------------------------

@(require_results)
window_position :: proc(win: ^Window) -> (x, y: i32) {
	return win.x, win.y
}

@(require_results)
window_size :: proc(win: ^Window) -> (w, h: i32) {
	return win.w, win.h
}

@(require_results)
window_pixel_size :: proc(win: ^Window) -> (w, h: i32, ok: bool) {
	mon := window_monitor(win)
	if mon == nil {return 0, 0, false}
	return i32(f32(win.w) * mon.pixel_ratio), i32(f32(win.h) * mon.pixel_ratio), true
}

@(require_results)
window_flags :: proc(win: ^Window) -> Window_Flags {return win.internal.flags}
@(require_results)
window_exit_key :: proc(win: ^Window) -> Key {return win.internal.exit_key}
window_set_exit_key :: proc(win: ^Window, key: Key) {win.internal.exit_key = key}
window_set_enabled_events :: proc(
	win: ^Window,
	events: Event_Flags,
) {win.internal.enabled_events = events}
@(require_results)
window_enabled_events :: proc(win: ^Window) -> Event_Flags {return win.internal.enabled_events}
window_set_disabled_events :: proc(
	win: ^Window,
	events: Event_Flags,
) {win.internal.enabled_events = ALL_EVENT_FLAGS &~ events}
window_set_event_state :: proc(win: ^Window, event: Event_Type, state: bool) {
	if state {win.internal.enabled_events += {event}} else {win.internal.enabled_events -= {event}}
}
@(require_results)
window_user_data :: proc(win: ^Window) -> rawptr {return win.user_data}
window_set_user_data :: proc(win: ^Window, ptr: rawptr) {win.user_data = ptr}
@(require_results)
window_source :: proc(win: ^Window) -> ^Window_Src {return &win.src}

// ---------------------------------------------------------------------------
// Per-window event / input queries
// ---------------------------------------------------------------------------

@(require_results)
window_check_event :: proc(win: ^Window) -> (event: Event, ok: bool) {
	if info.event_len == 0 && !info.polled_events {
		info.queue_events = true
		poll_events()
		info.polled_events = true
	}
	event, ok = window_check_queued_event(win)
	if !ok {
		info.polled_events = false
	}
	return
}

@(require_results)
window_check_queued_event :: proc(win: ^Window) -> (event: Event, ok: bool) {
	return window_event_queue_pop(win)
}

window_is_key_pressed :: proc(win: ^Window, key: Key) -> bool {return is_key_pressed(key)}
window_is_key_down :: proc(win: ^Window, key: Key) -> bool {return is_key_down(key)}
window_is_key_released :: proc(win: ^Window, key: Key) -> bool {return is_key_released(key)}
window_is_mouse_pressed :: proc(
	win: ^Window,
	button: Mouse_Button,
) -> bool {return is_mouse_pressed(button)}
window_is_mouse_down :: proc(win: ^Window, button: Mouse_Button) -> bool {return is_mouse_down(
		button,
	)}
window_is_mouse_released :: proc(
	win: ^Window,
	button: Mouse_Button,
) -> bool {return is_mouse_released(button)}

window_did_mouse_leave :: proc(win: ^Window) -> bool {
	return info.window_state.win_leave == win && info.window_state.mouse_leave
}
window_did_mouse_enter :: proc(win: ^Window) -> bool {
	return info.window_state.win == win && info.window_state.mouse_enter
}
window_is_mouse_inside :: proc(win: ^Window) -> bool {return win.internal.mouse_inside}

@(require_results)
window_is_data_dragging :: proc(win: ^Window) -> bool {
	_, _, ok := window_data_drag(win)
	return ok
}

@(require_results)
window_has_data_drop :: proc(win: ^Window) -> bool {
	_, ok := window_data_drop(win)
	return ok
}

@(require_results)
window_data_drag :: proc(win: ^Window) -> (x, y: i32, ok: bool) {
	if info.window_state.win != win || !info.window_state.data_dragging {return 0, 0, false}
	return info.window_state.drop_x, info.window_state.drop_y, true
}

@(require_results)
window_data_drop :: proc(win: ^Window) -> (data: ^Drop_Data, ok: bool) {
	if info.window_state.win != win || !info.window_state.data_drop {return nil, false}
	return info.platform.dnd_root, info.platform.dnd_root != nil
}

// ---------------------------------------------------------------------------
// Window manipulation
// ---------------------------------------------------------------------------

@(require_results)
window_fetch_size :: proc(win: ^Window) -> (w, h: i32, ok: bool) {
	platform_window_fetch_size(win)
	return window_size(win), true
}

window_move :: proc(win: ^Window, x, y: i32) {
	win.x, win.y = x, y
	platform_window_move(win, x, y)
}

window_move_to_monitor :: proc(win: ^Window, mon: ^Monitor) {
	rect, ok := monitor_workarea(mon)
	if ok {
		window_move(win, rect.x, rect.y)
	}
}

window_resize :: proc(win: ^Window, w, h: i32) {
	win.w, win.h = w, h
	platform_window_resize(win, w, h)
}

window_set_aspect_ratio :: proc(win: ^Window, w, h: i32) {platform_window_set_aspect_ratio(
		win,
		w,
		h,
	)}
window_set_min_size :: proc(win: ^Window, w, h: i32) {platform_window_set_min_size(win, w, h)}
window_set_max_size :: proc(win: ^Window, w, h: i32) {platform_window_set_max_size(win, w, h)}
window_focus :: proc(win: ^Window) {platform_window_focus(win)}
window_is_in_focus :: proc(win: ^Window) -> bool {return win.internal.in_focus}
window_raise :: proc(win: ^Window) {platform_window_raise(win)}
window_maximize :: proc(win: ^Window) {platform_window_maximize(win)}

window_set_fullscreen :: proc(win: ^Window, mode: Fullscreen_Mode) {
	win.internal.flags -= {.Fullscreen_Exclusive, .Fullscreen_Borderless}
	switch mode {
	case .None:
		platform_window_set_fullscreen(win, false)
	case .Borderless:
		win.internal.flags += {.Fullscreen_Borderless}; platform_window_set_fullscreen(win, true)
	case .Exclusive:
		win.internal.flags += {.Fullscreen_Exclusive}; platform_window_set_fullscreen(win, true)
	}
}

window_center :: proc(win: ^Window) {
	mon := window_monitor(win)
	if mon == nil {return}
	window_move(win, mon.x + (mon.mode.w - win.w) / 2, mon.y + (mon.mode.h - win.h) / 2)
}

window_minimize :: proc(win: ^Window) {platform_window_minimize(win)}
window_restore :: proc(win: ^Window) {platform_window_restore(win)}
window_set_floating :: proc(win: ^Window, floating: bool) {platform_window_set_floating(
		win,
		floating,
	)}
window_set_opacity :: proc(win: ^Window, opacity: u8) {platform_window_set_opacity(win, opacity)}

window_set_border :: proc(win: ^Window, border: bool) {
	if border {win.internal.flags -= {.NoBorder}} else {win.internal.flags += {.NoBorder}}
	platform_window_set_border(win, border)
}

window_borderless :: proc(win: ^Window) -> bool {return .NoBorder in win.internal.flags}
window_set_dnd :: proc(win: ^Window, allow: bool) {
	if allow {win.internal.flags += {.Allow_DND}} else {win.internal.flags -= {.Allow_DND}}
	platform_window_set_dnd(win, allow)
}
window_allows_dnd :: proc(win: ^Window) -> bool {return .Allow_DND in win.internal.flags}
window_set_mouse_passthrough :: proc(
	win: ^Window,
	passthrough: bool,
) {platform_window_set_mouse_passthrough(win, passthrough)}
window_set_title :: proc(win: ^Window, name: string) {platform_window_set_title(win, name)}
window_set_icon :: proc(win: ^Window, data: []u8, w, h: i32, format: Format) -> bool {
	return window_set_icon_ex(win, data, w, h, format, {.Both})
}
window_set_icon_ex :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	type: Icon_Flags,
) -> bool {
	return platform_window_set_icon_ex(win, data, w, h, format, type)
}
window_set_cursor :: proc(win: ^Window, mouse: ^Cursor) -> bool {
	win.internal.mouse = mouse
	return platform_window_set_cursor(win, mouse)
}
window_set_cursor_shape :: proc(win: ^Window, icon: Cursor_Shape) -> bool {
	return platform_window_set_cursor(win, info.standard_cursors[u8(icon) % MOUSE_ICON_COUNT])
}
window_set_cursor_default :: proc(win: ^Window) -> bool {
	return window_set_cursor_shape(win, .Normal)
}

window_set_raw_mouse_mode :: proc(win: ^Window, state: bool) {
	win.internal.raw_mouse = state
	platform_set_raw_mouse_mode(win, state)
}
window_capture_mouse :: proc(win: ^Window, state: bool) {
	win.internal.capture_mouse = state
	platform_window_capture_mouse(win, state)
}
window_capture_raw_mouse :: proc(win: ^Window, state: bool) {
	window_set_raw_mouse_mode(win, state)
	window_capture_mouse(win, state)
}
window_is_raw_mouse_mode :: proc(win: ^Window) -> bool {return win.internal.raw_mouse}
window_is_captured :: proc(win: ^Window) -> bool {return win.internal.capture_mouse}

window_hide :: proc(win: ^Window) {
	win.internal.flags += {.Hide}
	platform_window_hide(win)
}
window_show :: proc(win: ^Window) {
	win.internal.flags -= {.Hide}
	platform_window_show(win)
}
window_flash :: proc(win: ^Window, request: Flash_Request) {platform_window_flash(win, request)}
window_set_should_close :: proc(win: ^Window, should_close: bool) {win.internal.should_close =
		should_close}

@(require_results)
window_mouse :: proc(win: ^Window) -> (x, y: i32, ok: bool) {
	ok = platform_window_mouse(win, &x, &y)
	return
}
window_set_cursor_visible :: proc(win: ^Window, show: bool) {
	if show {win.internal.flags -= {.HideMouse}; platform_window_set_cursor_visible(win, true)} else {
		win.internal.flags += {.HideMouse}; platform_window_set_cursor_visible(win, false)
	}
}
window_is_cursor_hidden :: proc(win: ^Window) -> bool {return .HideMouse in win.internal.flags}
window_move_cursor :: proc(win: ^Window, x, y: i32) {platform_window_move_cursor(win, x, y)}

window_should_close :: proc(win: ^Window) -> bool {
	if win.internal.should_close {return true}
	if win.internal.exit_key != .None && is_key_pressed(win.internal.exit_key) {
		return true
	}
	return false
}

window_is_fullscreen :: proc(win: ^Window) -> bool {
	return(
		.Fullscreen_Exclusive in win.internal.flags ||
		.Fullscreen_Borderless in win.internal.flags \
	)
}
window_is_fullscreen_exclusive :: proc(win: ^Window) -> bool {return(
		.Fullscreen_Exclusive in
		win.internal.flags \
	)}
window_is_fullscreen_borderless :: proc(win: ^Window) -> bool {return(
		.Fullscreen_Borderless in
		win.internal.flags \
	)}
window_is_hidden :: proc(win: ^Window) -> bool {return platform_window_is_hidden(win)}
window_is_minimized :: proc(win: ^Window) -> bool {return platform_window_is_minimized(win)}
window_is_maximized :: proc(win: ^Window) -> bool {return platform_window_is_maximized(win)}
window_is_floating :: proc(win: ^Window) -> bool {return platform_window_is_floating(win)}

window_scale_to_monitor :: proc(win: ^Window) {
	mon := window_monitor(win)
	if mon == nil || (mon.scale_x == 0 && mon.scale_y == 0) {return}
	window_resize(win, i32(mon.scale_x * f32(win.w)), i32(mon.scale_y * f32(win.h)))
}
@(require_results)
window_monitor :: proc(win: ^Window) -> ^Monitor {return platform_window_get_monitor(win)}

// ---------------------------------------------------------------------------
// Clipboard
// ---------------------------------------------------------------------------

@(require_results)
read_clipboard :: proc(type: Transfer_Type) -> (data: Transfer_Data, ok: bool) {
	return platform_read_clipboard(type)
}

@(require_results)
read_clipboard_string :: proc() -> (text: string, ok: bool) {
	data, found := read_clipboard(.Text)
	if !found {return "", false}
	return string(data.data), true
}

write_clipboard :: proc(data: Transfer_Data) -> bool {
	return platform_write_clipboard(data)
}

// ---------------------------------------------------------------------------
// Surfaces
// ---------------------------------------------------------------------------

create_surface :: proc(data: []u8, w, h: i32, format: Format) -> (surface: ^Surface, ok: bool) {
	s := new(Surface)
	if !platform_create_surface_ptr(data, w, h, format, s) {free(s); return nil, false}
	return s, true
}

@(require_results)
surface_native_image :: proc(surface: ^Surface) -> ^Native_Image {return &surface.native}

surface_destroy :: proc(surface: ^Surface) {
	platform_surface_free_ptr(surface)
	free(surface)
}

window_create_surface :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
) -> (
	surface: ^Surface,
	ok: bool,
) {
	s := new(Surface)
	if !platform_window_create_surface_ptr(win, data, w, h, format, s) {free(s); return nil, false}
	return s, true
}

surface_set_convert_func :: proc(
	surface: ^Surface,
	convert: Image_Convert_Func,
) {surface.convert_func = convert}
window_blit_surface :: proc(win: ^Window, surface: ^Surface) {platform_window_blit_surface(
		win,
		surface,
	)}
native_format :: proc() -> Format {return platform_native_format()}

copy_image_data :: proc(
	dest_data: []u8,
	w, h: i32,
	dest_format: Format,
	src_data: []u8,
	src_format: Format,
	convert: Image_Convert_Func = nil,
) {
	convert_image_data(dest_data, w, h, dest_format, src_data, src_format, convert)
}

// ---------------------------------------------------------------------------
// Cursor objects
// ---------------------------------------------------------------------------

@(require_results)
create_cursor :: proc(
	data: []u8,
	w, h: i32,
	format: Format,
) -> ^Cursor {return platform_create_cursor(data, w, h, format)}
@(require_results)
create_cursor_standard :: proc(
	icon: Cursor_Shape,
) -> ^Cursor {return platform_create_cursor_standard(icon)}

free_cursor :: proc(mouse: ^Cursor) {
	platform_free_cursor(mouse)
	free(mouse)
}

// ---------------------------------------------------------------------------
// Internal flag handling
// ---------------------------------------------------------------------------

window_set_flags_internal :: proc(win: ^Window, flags, cmp: Window_Flags) {
	if .NoBorder in
	   flags {window_set_border(win, false)} else if .NoBorder in cmp {window_set_border(win, true)}
	if .Maximize in flags {window_maximize(win)} else if .Maximize in cmp {window_restore(win)}
	if .Minimize in flags {window_minimize(win)} else if .Minimize in cmp {window_restore(win)}
	if .Center in flags {window_center(win)}
	if .CenterCursor in flags {window_move_cursor(win, win.w / 2, win.h / 2)}
	if .Fullscreen_Exclusive in
	   flags {window_set_fullscreen(win, .Exclusive)} else if .Fullscreen_Exclusive in cmp {window_set_fullscreen(win, .None)}
	if .Fullscreen_Borderless in
	   flags {window_set_fullscreen(win, .Borderless)} else if .Fullscreen_Borderless in cmp {window_set_fullscreen(win, .None)}
	if .HideMouse in
	   flags {window_set_cursor_visible(win, false)} else if .HideMouse in cmp {window_set_cursor_visible(win, true)}
	if .Hide in flags {window_hide(win)} else if .Hide in cmp {window_show(win)}
	if .Floating in
	   flags {window_set_floating(win, true)} else if .Floating in cmp {window_set_floating(win, false)}
	if .RawMouse in
	   flags {window_set_raw_mouse_mode(win, true)} else if .RawMouse in cmp {window_set_raw_mouse_mode(win, false)}
	if .CaptureMouse in
	   flags {window_capture_raw_mouse(win, true)} else if .CaptureMouse in cmp {window_capture_raw_mouse(win, false)}
	if .Focus in flags {window_focus(win)}
	if .ScaleToMonitor in flags {window_scale_to_monitor(win)}

	if .NoResize in flags {
		platform_window_set_max_size(win, win.w, win.h)
		platform_window_set_min_size(win, win.w, win.h)
	} else if .NoResize in cmp {
		platform_window_set_max_size(win, 0, 0)
		platform_window_set_min_size(win, 0, 0)
	}

	win.internal.flags = flags
}

window_set_flags :: proc(win: ^Window, flags: Window_Flags) {
	window_set_flags_internal(win, flags, win.internal.flags)
}
