// Platform-independent window API. Backends provide the `platform_*` procs.
package wind

// ---------------------------------------------------------------------------
// Monitor API
// ---------------------------------------------------------------------------

poll_monitors :: proc() {
	platform_poll_monitors()
}

free_monitors :: proc() {
	platform_free_monitors()
}

// ---------------------------------------------------------------------------
// Global input / events
// ---------------------------------------------------------------------------

poll_events :: proc() {
	platform_poll_events()
}

wait_for_event :: proc(wait_ms: i32) {
	platform_wait_for_event(wait_ms)
}

stop_check_events :: proc() {
	platform_stop_check_events()
}

get_global_mouse :: proc(x, y: ^i32) -> bool {
	return platform_get_global_mouse(x, y)
}

set_raw_mouse_mode :: proc(state: bool) {
	info.raw_mouse = state
	platform_set_raw_mouse_mode(info.root, state)
}

// ---------------------------------------------------------------------------
// Window creation / destruction
// ---------------------------------------------------------------------------

create_window :: proc(name: string, x, y, w, h: i32, flags: Window_Flags) -> ^Window {
	win := wind_alloc(Window)
	ret := create_window_ptr(name, x, y, w, h, flags, win)
	if ret == nil { wind_free(win) }
	return ret
}

create_window_ptr :: proc(name: string, x, y, w, h: i32, flags: Window_Flags, win: ^Window) -> ^Window {
	win^ = {}
	reserved := flags & {.ScaleToMonitor, .Fullscreen_Exclusive, .Fullscreen_Borderless}

	win.x, win.y, win.w, win.h = x, y, w, h
	win.internal.mouse = info.standard_mice[u8(Mouse_Icon.Normal)]
	win.internal.flags = flags &~ reserved
	win.internal.enabled_events = ALL_EVENT_FLAGS
	win.next = nil

	ret := platform_create_window(name, win.internal.flags, win)
	if ret == nil {
		debug_callback(.Error, .Platform, "failed to create a window")
		return nil
	}

	info.window_count += 1
	if info.root == nil {
		info.root = win
		info.cur = info.root
	} else {
		info.cur.next = win
	}

	if .OpenGL in flags {
		ctx := create_context_opengl(nil)
		if ctx != nil {
			if !window_set_context_opengl(win, ctx) {
				delete_context_opengl(ctx)
			}
		}
	}

	if .EGL in flags {
		ctx := create_context_egl(nil)
		if ctx != nil {
			if !window_set_context_egl(win, ctx) {
				delete_context_egl(ctx)
			}
		}
	}

	window_set_flags_internal(win, flags, {})

	if .HideMouse not_in flags {
		window_set_mouse_default(win)
	}

	window_set_name(win, name)
	if .Hide not_in flags {
		window_show(win)
	} else if .Maximize in flags || .Fullscreen_Exclusive in flags || .Fullscreen_Borderless in flags {
		window_hide(win)
	}

	debug_callback(.Info, .Info_Window, "a new window was created")
	return ret
}

window_close :: proc(win: ^Window) {
	window_close_ptr(win)
	wind_free(win)
}

window_close_ptr :: proc(win: ^Window) {
	if win == nil { return }

	if .Fullscreen_Exclusive in win.internal.flags && win.internal.monitor != nil {
		platform_monitor_set_mode(win.internal.monitor, &win.internal.old_mode)
	}

	if win.internal.capture_mouse {
		window_capture_mouse(win, false)
	}

	platform_window_close(win)

	if info.root == win {
		info.root = win.next
		if info.cur == win { info.cur = nil }
	} else if info.cur == win {
		cur := info.root
		for cur.next != nil && cur.next != win { cur = cur.next }
		info.cur = cur
	}

	if info.clipboard != nil { wind_free(info.clipboard) }
	info.clipboard = nil

	info.window_count -= 1
	debug_callback(.Info, .Info_Window, "a window was freed")
}

// ---------------------------------------------------------------------------
// Window queries
// ---------------------------------------------------------------------------

window_get_position :: proc(win: ^Window, x, y: ^i32) -> bool {
	if x != nil { x^ = win.x }
	if y != nil { y^ = win.y }
	return true
}

window_get_size :: proc(win: ^Window, w, h: ^i32) -> bool {
	if w != nil { w^ = win.w }
	if h != nil { h^ = win.h }
	return true
}

window_get_size_in_pixels :: proc(win: ^Window, w, h: ^i32) -> bool {
	mon := window_get_monitor(win)
	if mon == nil { return false }
	if w != nil { w^ = i32(f32(win.w) * mon.pixel_ratio) }
	if h != nil { h^ = i32(f32(win.h) * mon.pixel_ratio) }
	return true
}

window_get_flags :: proc(win: ^Window) -> Window_Flags { return win.internal.flags }
window_get_exit_key :: proc(win: ^Window) -> Key { return win.internal.exit_key }
window_set_exit_key :: proc(win: ^Window, key: Key) { win.internal.exit_key = key }
window_set_enabled_events :: proc(win: ^Window, events: Event_Flags) { win.internal.enabled_events = events }
window_get_enabled_events :: proc(win: ^Window) -> Event_Flags { return win.internal.enabled_events }
window_set_disabled_events :: proc(win: ^Window, events: Event_Flags) { win.internal.enabled_events = ALL_EVENT_FLAGS &~ events }
window_set_event_state :: proc(win: ^Window, event: Event_Flags, state: bool) {
	if state { win.internal.enabled_events += event } else { win.internal.enabled_events -= event }
}
window_get_user_ptr :: proc(win: ^Window) -> rawptr { return win.user_ptr }
window_set_user_ptr :: proc(win: ^Window, ptr: rawptr) { win.user_ptr = ptr }
window_get_src :: proc(win: ^Window) -> ^Window_Src { return &win.src }

// ---------------------------------------------------------------------------
// Per-window event / input queries
// ---------------------------------------------------------------------------

window_check_event :: proc(win: ^Window, event: ^Event) -> bool {
	if info.event_len == 0 && !info.polled_events {
		info.queue_events = true
		poll_events()
		info.polled_events = true
	}
	if !window_check_queued_event(win, event) {
		info.polled_events = false
		return false
	}
	return true
}

window_check_queued_event :: proc(win: ^Window, event: ^Event) -> bool {
	ev := window_event_queue_pop(win)
	if ev == nil { return false }
	event^ = ev^
	return true
}

window_is_key_pressed :: proc(win: ^Window, key: Key) -> bool { return is_key_pressed(key) }
window_is_key_down :: proc(win: ^Window, key: Key) -> bool { return is_key_down(key) }
window_is_key_released :: proc(win: ^Window, key: Key) -> bool { return is_key_released(key) }
window_is_mouse_pressed :: proc(win: ^Window, button: Mouse_Button) -> bool { return is_mouse_pressed(button) }
window_is_mouse_down :: proc(win: ^Window, button: Mouse_Button) -> bool { return is_mouse_down(button) }
window_is_mouse_released :: proc(win: ^Window, button: Mouse_Button) -> bool { return is_mouse_released(button) }

window_did_mouse_leave :: proc(win: ^Window) -> bool {
	return info.window_state.win_leave == win && info.window_state.mouse_leave
}
window_did_mouse_enter :: proc(win: ^Window) -> bool {
	return info.window_state.win == win && info.window_state.mouse_enter
}
window_is_mouse_inside :: proc(win: ^Window) -> bool { return win.internal.mouse_inside }

window_is_data_dragging :: proc(win: ^Window) -> bool {
	return window_get_data_drag(win, nil, nil)
}
window_did_data_drop :: proc(win: ^Window) -> bool { return window_get_data_drop(win) != nil }

window_get_data_drag :: proc(win: ^Window, x, y: ^i32) -> bool {
	if info.window_state.win != win || !info.window_state.data_dragging { return false }
	if x != nil { x^ = info.window_state.drop_x }
	if y != nil { y^ = info.window_state.drop_y }
	return true
}

window_get_data_drop :: proc(win: ^Window) -> ^Data_Drop_Node {
	if info.window_state.win != win || !info.window_state.data_drop { return nil }
	return info.platform.dnd_root
}

// ---------------------------------------------------------------------------
// Window manipulation
// ---------------------------------------------------------------------------

window_fetch_size :: proc(win: ^Window, w, h: ^i32) -> bool {
	platform_window_fetch_size(win)
	return window_get_size(win, w, h)
}

window_move :: proc(win: ^Window, x, y: i32) {
	win.x, win.y = x, y
	platform_window_move(win, x, y)
}

window_move_to_monitor :: proc(win: ^Window, mon: ^Monitor) {
	x, y: i32
	if monitor_get_workarea(mon, &x, &y, nil, nil) {
		window_move(win, x, y)
	}
}

window_resize :: proc(win: ^Window, w, h: i32) {
	win.w, win.h = w, h
	platform_window_resize(win, w, h)
}

window_set_aspect_ratio :: proc(win: ^Window, w, h: i32) { platform_window_set_aspect_ratio(win, w, h) }
window_set_min_size :: proc(win: ^Window, w, h: i32) { platform_window_set_min_size(win, w, h) }
window_set_max_size :: proc(win: ^Window, w, h: i32) { platform_window_set_max_size(win, w, h) }
window_focus :: proc(win: ^Window) { platform_window_focus(win) }
window_is_in_focus :: proc(win: ^Window) -> bool { return win.internal.in_focus }
window_raise :: proc(win: ^Window) { platform_window_raise(win) }
window_maximize :: proc(win: ^Window) { platform_window_maximize(win) }

window_set_fullscreen :: proc(win: ^Window, mode: Fullscreen_Mode) {
	win.internal.flags -= {.Fullscreen_Exclusive, .Fullscreen_Borderless}
	switch mode {
	case .None:        platform_window_set_fullscreen(win, false)
	case .Borderless:  win.internal.flags += {.Fullscreen_Borderless}; platform_window_set_fullscreen(win, true)
	case .Exclusive:   win.internal.flags += {.Fullscreen_Exclusive}; platform_window_set_fullscreen(win, true)
	}
}

window_center :: proc(win: ^Window) {
	mon := window_get_monitor(win)
	if mon == nil { return }
	window_move(win, mon.x + (mon.mode.w - win.w) / 2, mon.y + (mon.mode.h - win.h) / 2)
}

window_minimize :: proc(win: ^Window) { platform_window_minimize(win) }
window_restore :: proc(win: ^Window) { platform_window_restore(win) }
window_set_floating :: proc(win: ^Window, floating: bool) { platform_window_set_floating(win, floating) }
window_set_opacity :: proc(win: ^Window, opacity: u8) { platform_window_set_opacity(win, opacity) }

window_set_border :: proc(win: ^Window, border: bool) {
	if border { win.internal.flags -= {.NoBorder} } else { win.internal.flags += {.NoBorder} }
	platform_window_set_border(win, border)
}

window_borderless :: proc(win: ^Window) -> bool { return .NoBorder in win.internal.flags }
window_set_dnd :: proc(win: ^Window, allow: bool) {
	if allow { win.internal.flags += {.Allow_DND} } else { win.internal.flags -= {.Allow_DND} }
	platform_window_set_dnd(win, allow)
}
window_allows_dnd :: proc(win: ^Window) -> bool { return .Allow_DND in win.internal.flags }
window_set_mouse_passthrough :: proc(win: ^Window, passthrough: bool) { platform_window_set_mouse_passthrough(win, passthrough) }
window_set_name :: proc(win: ^Window, name: string) { platform_window_set_name(win, name) }
window_set_icon :: proc(win: ^Window, data: [^]u8, w, h: i32, format: Format) -> bool {
	return window_set_icon_ex(win, data, w, h, format, {.Both})
}
window_set_icon_ex :: proc(win: ^Window, data: [^]u8, w, h: i32, format: Format, type: Icon_Type) -> bool {
	return platform_window_set_icon_ex(win, data, w, h, format, type)
}
window_set_mouse :: proc(win: ^Window, mouse: ^Mouse) -> bool {
	win.internal.mouse = mouse
	return platform_window_set_mouse(win, mouse)
}
window_set_mouse_standard :: proc(win: ^Window, icon: Mouse_Icon) -> bool {
	return platform_window_set_mouse(win, info.standard_mice[u8(icon) % MOUSE_ICON_COUNT])
}
window_set_mouse_default :: proc(win: ^Window) -> bool {
	return window_set_mouse_standard(win, .Normal)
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
window_is_raw_mouse_mode :: proc(win: ^Window) -> bool { return win.internal.raw_mouse }
window_is_captured :: proc(win: ^Window) -> bool { return win.internal.capture_mouse }

window_hide :: proc(win: ^Window) {
	win.internal.flags += {.Hide}
	platform_window_hide(win)
}
window_show :: proc(win: ^Window) {
	win.internal.flags -= {.Hide}
	platform_window_show(win)
}
window_flash :: proc(win: ^Window, request: Flash_Request) { platform_window_flash(win, request) }
window_set_should_close :: proc(win: ^Window, should_close: bool) { win.internal.should_close = should_close }

window_get_mouse :: proc(win: ^Window, x, y: ^i32) -> bool { return platform_window_get_mouse(win, x, y) }
window_show_mouse :: proc(win: ^Window, show: bool) {
	if show { win.internal.flags -= {.HideMouse}; platform_window_show_mouse(win, true) } else {
		win.internal.flags += {.HideMouse}; platform_window_show_mouse(win, false)
	}
}
window_is_mouse_hidden :: proc(win: ^Window) -> bool { return .HideMouse in win.internal.flags }
window_move_mouse :: proc(win: ^Window, x, y: i32) { platform_window_move_mouse(win, x, y) }

window_should_close :: proc(win: ^Window) -> bool {
	if win.internal.should_close { return true }
	if win.internal.exit_key != .Null && is_key_pressed(win.internal.exit_key) {
		return true
	}
	return false
}

window_is_fullscreen :: proc(win: ^Window) -> bool {
	return .Fullscreen_Exclusive in win.internal.flags || .Fullscreen_Borderless in win.internal.flags
}
window_is_fullscreen_exclusive :: proc(win: ^Window) -> bool { return .Fullscreen_Exclusive in win.internal.flags }
window_is_fullscreen_borderless :: proc(win: ^Window) -> bool { return .Fullscreen_Borderless in win.internal.flags }
window_is_hidden :: proc(win: ^Window) -> bool { return platform_window_is_hidden(win) }
window_is_minimized :: proc(win: ^Window) -> bool { return platform_window_is_minimized(win) }
window_is_maximized :: proc(win: ^Window) -> bool { return platform_window_is_maximized(win) }
window_is_floating :: proc(win: ^Window) -> bool { return platform_window_is_floating(win) }

window_scale_to_monitor :: proc(win: ^Window) {
	mon := window_get_monitor(win)
	if mon == nil || (mon.scale_x == 0 && mon.scale_y == 0) { return }
	window_resize(win, i32(mon.scale_x * f32(win.w)), i32(mon.scale_y * f32(win.h)))
}
window_get_monitor :: proc(win: ^Window) -> ^Monitor { return platform_window_get_monitor(win) }

// ---------------------------------------------------------------------------
// Clipboard
// ---------------------------------------------------------------------------

read_clipboard :: proc(requested: Data_Transfer_Type) -> ^Data_Transfer {
	check: Data_Transfer
	if !read_clipboard_ptr(requested, nil, 0, &check) || check.length == 0 { return info.clipboard }

	cont := wind_alloc_bytes(uint(size_of(Data_Transfer)) + check.length + 1)
	if cont == nil { return nil }
	data := (^Data_Transfer)(cont)
	if read_clipboard_ptr(requested, cont[uint(size_of(Data_Transfer)) - 1:], check.length + 1, data) && data.length != 0 {
		if info.clipboard != nil { wind_free(info.clipboard) }
		info.clipboard = data
		return info.clipboard
	}
	wind_free(cont)
	return nil
}

read_clipboard_string :: proc() -> ^Data_Transfer { return read_clipboard(.Text) }
read_clipboard_string_ptr :: proc(buffer: [^]u8, capacity: uint, data: ^Data_Transfer) -> bool {
	return read_clipboard_ptr(.Text, buffer, capacity, data)
}
read_clipboard_ptr :: proc(requested: Data_Transfer_Type, buffer: [^]u8, capacity: uint, data: ^Data_Transfer) -> bool {
	return platform_read_clipboard_ptr(requested, buffer, capacity, data)
}
write_clipboard :: proc(data: ^Data_Transfer) -> bool { return platform_write_clipboard(data) }

// ---------------------------------------------------------------------------
// Surfaces
// ---------------------------------------------------------------------------

create_surface :: proc(data: [^]u8, w, h: i32, format: Format) -> ^Surface {
	s := wind_alloc(Surface)
	if !create_surface_ptr(data, w, h, format, s) { wind_free(s); return nil }
	return s
}

create_surface_ptr :: proc(data: [^]u8, w, h: i32, format: Format, surface: ^Surface) -> bool {
	return platform_create_surface_ptr(data, w, h, format, surface)
}

surface_get_native_image :: proc(surface: ^Surface) -> ^Native_Image { return &surface.native }

surface_free :: proc(surface: ^Surface) {
	surface_free_ptr(surface)
	wind_free(surface)
}

surface_free_ptr :: proc(surface: ^Surface) { platform_surface_free_ptr(surface) }

window_create_surface :: proc(win: ^Window, data: [^]u8, w, h: i32, format: Format) -> ^Surface {
	s := wind_alloc(Surface)
	if !window_create_surface_ptr(win, data, w, h, format, s) { wind_free(s); return nil }
	return s
}

window_create_surface_ptr :: proc(win: ^Window, data: [^]u8, w, h: i32, format: Format, surface: ^Surface) -> bool {
	return platform_window_create_surface_ptr(win, data, w, h, format, surface)
}

surface_set_convert_func :: proc(surface: ^Surface, func: Convert_Image_Data_Func) { surface.convert_func = func }
window_blit_surface :: proc(win: ^Window, surface: ^Surface) { platform_window_blit_surface(win, surface) }
native_format :: proc() -> Format { return platform_native_format() }

copy_image_data :: proc(dest_data: [^]u8, w, h: i32, dest_format: Format,
	src_data: [^]u8, src_format: Format, func: Convert_Image_Data_Func = nil) {
	convert_image_data(dest_data, w, h, dest_format, src_data, src_format, func)
}

// ---------------------------------------------------------------------------
// Mouse objects
// ---------------------------------------------------------------------------

create_mouse :: proc(data: [^]u8, w, h: i32, format: Format) -> ^Mouse { return platform_create_mouse(data, w, h, format) }
create_mouse_standard :: proc(icon: Mouse_Icon) -> ^Mouse { return platform_create_mouse_standard(icon) }

free_mouse :: proc(mouse: ^Mouse) {
	platform_free_mouse(mouse)
	wind_free(mouse)
}

// ---------------------------------------------------------------------------
// Internal flag handling
// ---------------------------------------------------------------------------

window_set_flags_internal :: proc(win: ^Window, flags, cmp: Window_Flags) {
	if .NoBorder in flags { window_set_border(win, false) }
	else if .NoBorder in cmp { window_set_border(win, true) }
	if .Maximize in flags { window_maximize(win) }
	else if .Maximize in cmp { window_restore(win) }
	if .Minimize in flags { window_minimize(win) }
	else if .Minimize in cmp { window_restore(win) }
	if .Center in flags { window_center(win) }
	if .CenterCursor in flags { window_move_mouse(win, win.x + win.w / 2, win.y + win.h / 2) }
	if .Fullscreen_Exclusive in flags { window_set_fullscreen(win, .Exclusive) }
	else if .Fullscreen_Exclusive in cmp { window_set_fullscreen(win, .None) }
	if .Fullscreen_Borderless in flags { window_set_fullscreen(win, .Borderless) }
	else if .Fullscreen_Borderless in cmp { window_set_fullscreen(win, .None) }
	if .HideMouse in flags { window_show_mouse(win, false) }
	else if .HideMouse in cmp { window_show_mouse(win, true) }
	if .Hide in flags { window_hide(win) }
	else if .Hide in cmp { window_show(win) }
	if .Floating in flags { window_set_floating(win, true) }
	else if .Floating in cmp { window_set_floating(win, false) }
	if .RawMouse in flags { window_set_raw_mouse_mode(win, true) }
	else if .RawMouse in cmp { window_set_raw_mouse_mode(win, false) }
	if .CaptureMouse in flags { window_capture_raw_mouse(win, true) }
	else if .CaptureMouse in cmp { window_capture_raw_mouse(win, false) }
	if .Focus in flags { window_focus(win) }
	if .ScaleToMonitor in flags { window_scale_to_monitor(win) }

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
