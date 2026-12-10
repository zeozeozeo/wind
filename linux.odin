// Linux platform layer shared by the X11 and Wayland backends.
#+build linux

package wind

import "core:os"
import "core:strconv"
import "core:strings"
import syslinux "core:sys/linux"
import "core:sys/posix"
import "core:time"
import egl "vendor:egl"

when ODIN_PLATFORM_SUBTARGET != .Android {
// ---------------------------------------------------------------------------
// Shared platform types
// ---------------------------------------------------------------------------

Platform_Info :: struct {
	use_wayland: bool,
	class_name:  string,

	// Drag-and-drop state is owned by the core (wind.odin) on all backends.
	dnd_build:   bool,
	dnd_root:    ^Drop_Data,
	dnd_cur:     ^Drop_Data,
	using x11:   X11_Info,
	using wl:    Wayland_Info,
}

Window_Src :: struct {
	using x11:  X11_Window,
	using wl:   Wayland_Window,
	gl_context: ^GL_Context,
}

Native_Image :: struct {
	using x11: X11_Native_Image,
	using wl:  Wayland_Native_Image,
}

Surface :: struct {
	data:         []u8,
	w, h:         i32,
	format:       Format,
	convert_func: Image_Convert_Func,
	native:       Native_Image,
}

GL_Context_Kind :: enum u8 {
	GLX,
	EGL,
}

Wl_Egl_Win_Surface :: struct {
	win:        ^Window,
	egl_window: rawptr,
	surface:    egl.Surface,
}

GL_Context :: struct {
	kind:          GL_Context_Kind,

	// GLX (X11)
	ctx:           GLX_Context,

	// EGL (X11 or Wayland)
	egl_display:   egl.Display,
	egl_config:    egl.Config,
	egl_surface:   egl.Surface,
	egl_context:   egl.Context,
	major:         i32,
	minor:         i32,

	wl_egl_window: rawptr,
	wl_surfaces:   [dynamic]Wl_Egl_Win_Surface,
}

linux_clone_egl_context :: proc(ctx: ^GL_Context) -> ^GL_Context {
	if ctx == nil || ctx.kind != .EGL || ctx.egl_display == nil {return nil}
	attribs := [5]i32 {
		egl.CONTEXT_MAJOR_VERSION,
		max(ctx.major, 1),
		egl.CONTEXT_MINOR_VERSION,
		ctx.minor,
		egl.NONE,
	}
	new_ctx := egl.CreateContext(ctx.egl_display, ctx.egl_config, ctx.egl_context, &attribs[0])
	if new_ctx == nil {return nil}
	out := new(GL_Context)
	out.kind = .EGL
	out.egl_display = ctx.egl_display
	out.egl_config = ctx.egl_config
	out.egl_context = new_ctx
	out.major, out.minor = ctx.major, ctx.minor
	return out
}



// ---------------------------------------------------------------------------
// Initialization dispatch
// ---------------------------------------------------------------------------

platform_init :: proc(class_name: string, flags: Init_Flags) -> i32 {
	info.platform.use_wayland = false
	if .X11 not_in flags {
		if wayland_init(class_name, flags) == 0 {
			info.platform.use_wayland = true
			return 0
		}
		// Wayland failed (no display, missing globals, ...): fall back to X11.
		wayland_deinit()
	}
	return x11_init(class_name, flags)
}

platform_deinit :: proc() {
	if info.platform.use_wayland {
		wayland_deinit()
	} else {
		x11_deinit()
	}
	linux_shutdown_pollers()
}

@(private = "file")
linux_shutdown_pollers :: proc() {
	for i in 0 ..< len(linux_gamepads) {
		posix.close(linux_gamepads[i].fd)
		delete(linux_gamepads[i].path)
	}
	if linux_gamepads != nil {delete(linux_gamepads); linux_gamepads = nil}
	linux_gamepad_dir_time = {}
	linux_lowmem_active = false
	linux_lowmem_started = false
}

platform_init_keycodes :: proc() {
	init_keycodes()
}

platform_create_window :: proc(name: string, flags: Window_Flags, win: ^Window) -> ^Window {
	if info.platform.use_wayland {
		return wl_create_window(name, flags, win)
	}
	return x11_create_window(name, flags, win)
}

platform_window_close :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_close(win)
		return
	}
	x11_window_close(win)
}

platform_window_show :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_show(win)
		return
	}
	x11_window_show(win)
}

platform_window_hide :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_hide(win)
		return
	}
	x11_window_hide(win)
}

platform_window_move :: proc(win: ^Window, x, y: i32) {
	if info.platform.use_wayland {
		wl_window_move(win, x, y)
		return
	}
	x11_window_move(win, x, y)
}

platform_window_resize :: proc(win: ^Window, w, h: i32) {
	if info.platform.use_wayland {
		wl_window_resize(win, w, h)
		return
	}
	x11_window_resize(win, w, h)
}

platform_window_set_aspect_ratio :: proc(win: ^Window, w, h: i32) {
	if info.platform.use_wayland {
		wl_window_set_aspect_ratio(win, w, h)
		return
	}
	x11_window_set_aspect_ratio(win, w, h)
}

platform_window_set_min_size :: proc(win: ^Window, w, h: i32) {
	if info.platform.use_wayland {
		wl_window_set_min_size(win, w, h)
		return
	}
	x11_window_set_min_size(win, w, h)
}

platform_window_set_max_size :: proc(win: ^Window, w, h: i32) {
	if info.platform.use_wayland {
		wl_window_set_max_size(win, w, h)
		return
	}
	x11_window_set_max_size(win, w, h)
}

platform_window_maximize :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_maximize(win)
		return
	}
	x11_window_maximize(win)
}

platform_window_minimize :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_minimize(win)
		return
	}
	x11_window_minimize(win)
}

platform_window_restore :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_restore(win)
		return
	}
	x11_window_restore(win)
}

platform_window_focus :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_focus(win)
		return
	}
	x11_window_focus(win)
}

platform_window_raise :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_raise(win)
		return
	}
	x11_window_raise(win)
}

platform_window_set_fullscreen :: proc(win: ^Window, fullscreen: bool) {
	if info.platform.use_wayland {
		wl_window_set_fullscreen(win, fullscreen)
		return
	}
	x11_window_set_fullscreen(win, fullscreen)
}

platform_window_set_floating :: proc(win: ^Window, floating: bool) {
	if info.platform.use_wayland {
		wl_window_set_floating(win, floating)
		return
	}
	x11_window_set_floating(win, floating)
}

platform_window_set_opacity :: proc(win: ^Window, opacity: u8) {
	if info.platform.use_wayland {
		wl_window_set_opacity(win, opacity)
		return
	}
	x11_window_set_opacity(win, opacity)
}

platform_window_set_border :: proc(win: ^Window, border: bool) {
	if info.platform.use_wayland {
		wl_window_set_border(win, border)
		return
	}
	x11_window_set_border(win, border)
}

platform_window_set_title :: proc(win: ^Window, name: string) {
	if info.platform.use_wayland {
		wl_window_set_title(win, name)
		return
	}
	x11_window_set_title(win, name)
}

platform_window_set_dnd :: proc(win: ^Window, allow: bool) {
	if info.platform.use_wayland {
		wl_window_set_dnd(win, allow)
		return
	}
	x11_window_set_dnd(win, allow)
}

platform_window_set_mouse_passthrough :: proc(win: ^Window, passthrough: bool) {
	if info.platform.use_wayland {
		wl_window_set_mouse_passthrough(win, passthrough)
		return
	}
	x11_window_set_mouse_passthrough(win, passthrough)
}

platform_window_set_icon_ex :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	type: Icon_Flags,
) -> bool {
	if info.platform.use_wayland {
		return wl_window_set_icon_ex(win, data, w, h, format, type)
	}
	return x11_window_set_icon_ex(win, data, w, h, format, type)
}

platform_window_set_cursor :: proc(win: ^Window, mouse: ^Cursor) -> bool {
	if info.platform.use_wayland {
		return wl_window_set_cursor(win, mouse)
	}
	return x11_window_set_cursor(win, mouse)
}

platform_create_cursor_standard :: proc(icon: Cursor_Shape) -> ^Cursor {
	if info.platform.use_wayland {
		return wl_create_cursor_standard(icon)
	}
	return x11_create_cursor_standard(icon)
}

platform_create_cursor :: proc(data: []u8, w, h: i32, format: Format) -> ^Cursor {
	if info.platform.use_wayland {
		return wl_create_cursor(data, w, h, format)
	}
	return x11_create_cursor(data, w, h, format)
}

platform_free_cursor :: proc(mouse: ^Cursor) {
	if info.platform.use_wayland {
		wl_free_cursor(mouse)
		return
	}
	x11_free_cursor(mouse)
}

platform_window_move_cursor :: proc(win: ^Window, x, y: i32) {
	if info.platform.use_wayland {
		wl_window_move_cursor(win, x, y)
		return
	}
	x11_window_move_cursor(win, x, y)
}

platform_window_set_cursor_visible :: proc(win: ^Window, show: bool) {
	if info.platform.use_wayland {
		wl_window_set_cursor_visible(win, show)
		return
	}
	x11_window_set_cursor_visible(win, show)
}

platform_window_flash :: proc(win: ^Window, request: Flash_Request) {
	if info.platform.use_wayland {
		wl_window_flash(win, request)
		return
	}
	x11_window_flash(win, request)
}

platform_window_fetch_size :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_fetch_size(win)
		return
	}
	x11_window_fetch_size(win)
}

platform_window_mouse :: proc(win: ^Window, x, y: ^i32) -> bool {
	if info.platform.use_wayland {
		return wl_window_mouse(win, x, y)
	}
	return x11_window_mouse(win, x, y)
}

platform_get_global_mouse :: proc(x, y: ^i32) -> bool {
	if info.platform.use_wayland {
		return wl_get_global_mouse(x, y)
	}
	return x11_get_global_mouse(x, y)
}

platform_window_capture_mouse :: proc(win: ^Window, state: bool) {
	if info.platform.use_wayland {
		wl_window_capture_mouse(win, state)
		return
	}
	x11_window_capture_mouse(win, state)
}

platform_set_raw_mouse_mode :: proc(win: ^Window, state: bool) {
	if info.platform.use_wayland {
		wl_set_raw_mouse_mode(win, state)
		return
	}
	x11_set_raw_mouse_mode(win, state)
}

platform_window_is_hidden :: proc(win: ^Window) -> bool {
	if info.platform.use_wayland {
		return wl_window_is_hidden(win)
	}
	return x11_window_is_hidden(win)
}

platform_window_is_minimized :: proc(win: ^Window) -> bool {
	if info.platform.use_wayland {
		return wl_window_is_minimized(win)
	}
	return x11_window_is_minimized(win)
}

platform_window_is_maximized :: proc(win: ^Window) -> bool {
	if info.platform.use_wayland {
		return wl_window_is_maximized(win)
	}
	return x11_window_is_maximized(win)
}

platform_window_is_floating :: proc(win: ^Window) -> bool {
	if info.platform.use_wayland {
		return wl_window_is_floating(win)
	}
	return x11_window_is_floating(win)
}

platform_window_get_monitor :: proc(win: ^Window) -> ^Monitor {
	if info.platform.use_wayland {
		return wl_window_get_monitor(win)
	}
	return x11_window_get_monitor(win)
}

platform_poll_events :: proc() {
	if info.platform.use_wayland {
		wl_poll_events()
	} else {
		x11_poll_events()
	}
	linux_poll_low_memory()
	poll_gamepad_events()
}

platform_wait_for_event :: proc(wait_ms: i32) {
	if info.platform.use_wayland {
		wl_wait_for_event(wait_ms)
		return
	}
	x11_wait_for_event(wait_ms)
}

platform_stop_check_events :: proc() {
	if info.platform.use_wayland {
		wl_stop_check_events()
		return
	}
	x11_stop_check_events()
}

platform_write_clipboard :: proc(data: Transfer_Data) -> bool {
	if info.platform.use_wayland {
		return wl_write_clipboard(data)
	}
	return x11_write_clipboard(data)
}

platform_read_clipboard :: proc(requested: Transfer_Type) -> (Transfer_Data, bool) {
	if info.platform.use_wayland {
		return wl_read_clipboard(requested)
	}
	return x11_read_clipboard(requested)
}

platform_window_create_surface_ptr :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	if info.platform.use_wayland {
		return wl_window_create_surface_ptr(win, data, w, h, format, surface)
	}
	return x11_window_create_surface_ptr(win, data, w, h, format, surface)
}

platform_create_surface_ptr :: proc(
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	if info.platform.use_wayland {
		return wl_create_surface_ptr(data, w, h, format, surface)
	}
	return x11_create_surface_ptr(data, w, h, format, surface)
}

platform_window_blit_surface :: proc(win: ^Window, surface: ^Surface) {
	if info.platform.use_wayland {
		wl_window_blit_surface(win, surface)
		return
	}
	x11_window_blit_surface(win, surface)
}

platform_surface_free_ptr :: proc(surface: ^Surface) {
	if info.platform.use_wayland {
		wl_surface_free_ptr(surface)
		return
	}
	x11_surface_free_ptr(surface)
}

platform_poll_monitors :: proc() {
	if info.platform.use_wayland {
		wl_poll_monitors()
		return
	}
	x11_poll_monitors()
}

platform_destroy_monitors :: proc() {
	if info.platform.use_wayland {
		wl_destroy_monitors()
		return
	}
	x11_destroy_monitors()
}

platform_monitor_workarea :: proc(mon: ^Monitor, x, y, width, height: ^i32) -> bool {
	if info.platform.use_wayland {
		return wl_monitor_workarea(mon, x, y, width, height)
	}
	return x11_monitor_workarea(mon, x, y, width, height)
}

platform_monitor_get_modes :: proc(mon: ^Monitor, count: ^int) -> [^]Monitor_Mode {
	if info.platform.use_wayland {
		return wl_monitor_get_modes(mon, count)
	}
	return x11_monitor_get_modes(mon, count)
}

platform_monitor_get_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	if info.platform.use_wayland {
		return wl_monitor_get_gamma_ramp(mon, ramp)
	}
	return x11_monitor_get_gamma_ramp(mon, ramp)
}

platform_monitor_set_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	if info.platform.use_wayland {
		return wl_monitor_set_gamma_ramp(mon, ramp)
	}
	return x11_monitor_set_gamma_ramp(mon, ramp)
}

platform_monitor_set_gamma :: proc(mon: ^Monitor, gamma: f32) -> bool {
	if info.platform.use_wayland {
		return wl_monitor_set_gamma(mon, gamma)
	}
	return x11_monitor_set_gamma(mon, gamma)
}

platform_monitor_request_mode :: proc(
	mon: ^Monitor,
	mode: ^Monitor_Mode,
	request: Mode_Requests,
) -> bool {
	if info.platform.use_wayland {
		return wl_monitor_request_mode(mon, mode, request)
	}
	return x11_monitor_request_mode(mon, mode, request)
}

platform_monitor_set_mode :: proc(mon: ^Monitor, mode: ^Monitor_Mode) -> bool {
	if info.platform.use_wayland {
		return wl_monitor_set_mode(mon, mode)
	}
	return x11_monitor_set_mode(mon, mode)
}

platform_create_context_opengl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	if info.platform.use_wayland {
		return wl_create_context_opengl(hints)
	}
	return x11_create_context_opengl(hints)
}

platform_delete_context_opengl :: proc(ctx: ^GL_Context) {
	if info.platform.use_wayland {
		wl_delete_context_opengl(ctx)
		return
	}
	x11_delete_context_opengl(ctx)
}

platform_window_set_context_opengl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if info.platform.use_wayland {
		return wl_window_set_context_opengl(win, ctx)
	}
	return x11_window_set_context_opengl(win, ctx)
}

platform_window_make_current_context_opengl :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_make_current_context_opengl(win)
		return
	}
	x11_window_make_current_context_opengl(win)
}

platform_window_swap_buffers_opengl :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_swap_buffers_opengl(win)
		return
	}
	x11_window_swap_buffers_opengl(win)
}

platform_window_swap_interval_opengl :: proc(win: ^Window, interval: i32) {
	if info.platform.use_wayland {
		wl_window_swap_interval_opengl(win, interval)
		return
	}
	x11_window_swap_interval_opengl(win, interval)
}

platform_extension_supported_opengl :: proc(ext: string) -> bool {
	if info.platform.use_wayland {
		return wl_extension_supported_opengl(ext)
	}
	return x11_extension_supported_opengl(ext)
}

platform_create_context_egl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	if info.platform.use_wayland {
		return wl_create_context_egl(hints)
	}
	return x11_create_context_egl(hints)
}

platform_delete_context_egl :: proc(ctx: ^GL_Context) {
	if info.platform.use_wayland {
		wl_delete_context_egl(ctx)
		return
	}
	x11_delete_context_egl(ctx)
}

platform_window_set_context_egl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if info.platform.use_wayland {
		return wl_window_set_context_egl(win, ctx)
	}
	return x11_window_set_context_egl(win, ctx)
}

platform_window_make_current_context_egl :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_make_current_context_egl(win)
		return
	}
	x11_window_make_current_context_egl(win)
}

platform_window_swap_buffers_egl :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_swap_buffers_egl(win)
		return
	}
	x11_window_swap_buffers_egl(win)
}

platform_window_swap_interval_egl :: proc(win: ^Window, interval: i32) {
	if info.platform.use_wayland {
		wl_window_swap_interval_egl(win, interval)
		return
	}
	x11_window_swap_interval_egl(win, interval)
}

platform_get_current_surface_egl :: proc() -> rawptr {
	if info.platform.use_wayland {
		return wl_get_current_surface_egl()
	}
	return x11_get_current_surface_egl()
}

platform_extension_supported_egl :: proc(ext: string) -> bool {
	if info.platform.use_wayland {
		return wl_extension_supported_egl(ext)
	}
	return x11_extension_supported_egl(ext)
}

platform_egl_context_get_source_context :: proc(ctx: ^GL_Context) -> rawptr {
	if info.platform.use_wayland {
		return wl_egl_context_get_source_context(ctx)
	}
	return x11_egl_context_get_source_context(ctx)
}

platform_egl_context_get_surface :: proc(ctx: ^GL_Context) -> rawptr {
	if info.platform.use_wayland {
		return wl_egl_context_get_surface(ctx)
	}
	return x11_egl_context_get_surface(ctx)
}

platform_native_format :: proc() -> Format {
	if info.platform.use_wayland {
		return wl_native_format()
	}
	return x11_native_format()
}

platform_window_get_context_opengl :: proc(win: ^Window) -> ^GL_Context {
	if info.platform.use_wayland {
		return wl_window_get_context_opengl(win)
	}
	return x11_window_get_context_opengl(win)
}

platform_get_current_context_opengl :: proc() -> rawptr {
	if info.platform.use_wayland {
		return wl_get_current_context_opengl()
	}
	return x11_get_current_context_opengl()
}

platform_get_current_surface_opengl :: proc() -> rawptr {
	if info.platform.use_wayland {
		return wl_get_current_surface_opengl()
	}
	return x11_get_current_surface_opengl()
}

platform_get_proc_address_opengl :: proc(name: cstring) -> rawptr {
	if info.platform.use_wayland {
		return wl_get_proc_address_opengl(name)
	}
	return x11_get_proc_address_opengl(name)
}

platform_window_get_context_egl :: proc(win: ^Window) -> ^GL_Context {
	if info.platform.use_wayland {
		return wl_window_get_context_egl(win)
	}
	return x11_window_get_context_egl(win)
}

platform_get_display_egl :: proc() -> rawptr {
	if info.platform.use_wayland {
		return wl_get_display_egl()
	}
	return x11_get_display_egl()
}

platform_get_current_context_egl :: proc() -> rawptr {
	if info.platform.use_wayland {
		return wl_get_current_context_egl()
	}
	return x11_get_current_context_egl()
}

platform_get_proc_address_egl :: proc(name: cstring) -> rawptr {
	if info.platform.use_wayland {
		return wl_get_proc_address_egl(name)
	}
	return x11_get_proc_address_egl(name)
}

// ---------------------------------------------------------------------------
// Gamepads (evdev)
// ---------------------------------------------------------------------------

@(private = "file")
EV_KEY_LINUX :: 0x01
@(private = "file")
EV_ABS_LINUX :: 0x03
@(private = "file")
ABS_X_LINUX :: 0x00
@(private = "file")
ABS_Y_LINUX :: 0x01
@(private = "file")
ABS_Z_LINUX :: 0x02
@(private = "file")
ABS_RX_LINUX :: 0x03
@(private = "file")
ABS_RY_LINUX :: 0x04
@(private = "file")
ABS_RZ_LINUX :: 0x05
@(private = "file")
ABS_HAT0X_LINUX :: 0x10
@(private = "file")
ABS_HAT0Y_LINUX :: 0x11
@(private = "file")
BTN_SOUTH_LINUX :: 0x130
@(private = "file")
BTN_EAST_LINUX :: 0x131
@(private = "file")
BTN_NORTH_LINUX :: 0x133
@(private = "file")
BTN_WEST_LINUX :: 0x134
@(private = "file")
BTN_TL_LINUX :: 0x136
@(private = "file")
BTN_TR_LINUX :: 0x137
@(private = "file")
BTN_TL2_LINUX :: 0x138
@(private = "file")
BTN_TR2_LINUX :: 0x139
@(private = "file")
BTN_SELECT_LINUX :: 0x13a
@(private = "file")
BTN_START_LINUX :: 0x13b
@(private = "file")
BTN_MODE_LINUX :: 0x13c
@(private = "file")
BTN_THUMBL_LINUX :: 0x13d
@(private = "file")
BTN_THUMBR_LINUX :: 0x13e
@(private = "file")
EV_FF_LINUX :: 0x15
@(private = "file")
FF_RUMBLE_LINUX :: 0x50

@(private = "file")
Linux_FF_Envelope :: struct {
	attack_length, attack_level, fade_length, fade_level: u16,
}

@(private = "file")
Linux_FF_Periodic :: struct {
	waveform: u16,
	period:   i16,
	magnitude: i16,
	offset:   i16,
	phase:    u16,
	envelope: Linux_FF_Envelope,
	custom_len: u32,
	custom_data: rawptr,
}

@(private = "file")
Linux_FF_Condition :: struct {
	right_saturation, left_saturation: u16,
	right_coeff, left_coeff:           i16,
	deadband:                          u16,
	center:                            i16,
}

@(private = "file")
Linux_FF_Effect :: struct {
	typ:       u16,
	id:        i16,
	direction: u16,
	trigger:   struct {
		button, interval: u16,
	},
	replay:    struct {
		length, delay: u16,
	},
	u:         struct #raw_union {
		rumble:    struct {
			strong, weak: u16,
		},
		periodic:  Linux_FF_Periodic,
		condition: [2]Linux_FF_Condition,
	},
}

@(private = "file")
Linux_Input_Absinfo :: struct {
	value, minimum, maximum, fuzz, flat, resolution: i32,
}

when ODIN_ARCH == .amd64 || ODIN_ARCH == .arm64 || ODIN_ARCH == .riscv64 {
	@(private = "file")
	Linux_Input_Event :: struct {
		sec, usec: i64,
		typ, code: u16,
		value:     i32,
	}
} else {
	@(private = "file")
	Linux_Input_Event :: struct {
		sec, usec: i32,
		typ, code: u16,
		value:     i32,
	}
}

@(private = "file")
Linux_Gamepad_Device :: struct {
	fd:            posix.FD,
	path:          string,
	state:         Gamepad_State,
	abs_min:       [64]i32,
	abs_max:       [64]i32,
	has_abs:       [64]bool,
	has_trig_axes: bool,
	has_ff:        bool,
	ff_id:         i16,
}

@(private = "file")
linux_gamepads: [dynamic]Linux_Gamepad_Device
@(private = "file")
linux_gamepad_dir_time: time.Time

@(private = "file")
linux_ev_ioc :: proc(nr: u32, len: u32) -> u32 {
	return (2 << 30) | (0x45 << 8) | nr | (len << 16)
}

@(private = "file")
linux_ev_iow :: proc(nr: u32, len: u32) -> u32 {
	return (1 << 30) | (0x45 << 8) | nr | (len << 16)
}

@(private = "file")
linux_gamepad_ioctl :: proc(fd: posix.FD, request: u32, arg: rawptr) -> bool {
	ret := syslinux.ioctl(syslinux.Fd(i32(fd)), request, uintptr(arg))
	return ret < 0x8000_0000
}

@(private = "file")
linux_gamepad_bit :: proc(bits: []u8, code: int) -> bool {
	return (bits[code / 8] >> uint(code % 8)) & 1 != 0
}

@(private = "file")
linux_gamepad_try_open :: proc(path: string) -> bool {
	cpath := strings.clone_to_cstring(path, context.temp_allocator)
	// Force feedback needs write access; fall back to read-only (input
	// still works, vibration just reports unsupported) when denied.
	fd := posix.open(cpath, {.RDWR, .NONBLOCK})
	writable := fd != -1
	if fd == -1 {
		fd = posix.open(cpath, {.NONBLOCK})
	}
	if fd == -1 {return false}

	key_bits: [96]u8
	if !linux_gamepad_ioctl(
		   fd,
		   linux_ev_ioc(0x20 + EV_KEY_LINUX, u32(size_of(key_bits))),
		   &key_bits[0],
	   ) ||
	   !linux_gamepad_bit(key_bits[:], BTN_SOUTH_LINUX) {
		posix.close(fd)
		return false
	}
	abs_bits: [8]u8
	if !linux_gamepad_ioctl(
		   fd,
		   linux_ev_ioc(0x20 + EV_ABS_LINUX, u32(size_of(abs_bits))),
		   &abs_bits[0],
	   ) ||
	   !linux_gamepad_bit(abs_bits[:], ABS_X_LINUX) ||
	   !linux_gamepad_bit(abs_bits[:], ABS_Y_LINUX) {
		posix.close(fd)
		return false
	}

	dev: Linux_Gamepad_Device
	dev.fd = fd
	dev.path = strings.clone(path)
	dev.state.connected = true
	set_axis :: proc(dev: ^Linux_Gamepad_Device, axis: int, v: i32) {
		lo := f32(dev.abs_min[axis])
		hi := f32(dev.abs_max[axis])
		if hi <= lo {return}
		norm := (f32(v) - lo) / (hi - lo)
		switch axis {
		case ABS_X_LINUX:
			dev.state.left_x = clamp(norm * 2 - 1, -1, 1)
		case ABS_Y_LINUX:
			dev.state.left_y = clamp(norm * 2 - 1, -1, 1)
		case ABS_RX_LINUX:
			dev.state.right_x = clamp(norm * 2 - 1, -1, 1)
		case ABS_RY_LINUX:
			dev.state.right_y = clamp(norm * 2 - 1, -1, 1)
		case ABS_Z_LINUX:
			dev.state.left_trigger = clamp(norm, 0, 1)
		case ABS_RZ_LINUX:
			dev.state.right_trigger = clamp(norm, 0, 1)
		case ABS_HAT0X_LINUX:
			dev.state.buttons -= {.DPad_Left, .DPad_Right}
			if v < 0 {dev.state.buttons += {.DPad_Left}}
			if v > 0 {dev.state.buttons += {.DPad_Right}}
		case ABS_HAT0Y_LINUX:
			dev.state.buttons -= {.DPad_Up, .DPad_Down}
			if v < 0 {dev.state.buttons += {.DPad_Up}}
			if v > 0 {dev.state.buttons += {.DPad_Down}}
		}
	}
	for axis in 0 ..< 64 {
		if !linux_gamepad_bit(abs_bits[:], axis) {continue}
		info: Linux_Input_Absinfo
		req := linux_ev_ioc(0x40 + u32(axis), u32(size_of(info)))
		if !linux_gamepad_ioctl(fd, req, &info) {continue}
		dev.abs_min[axis] = info.minimum
		dev.abs_max[axis] = info.maximum
		dev.has_abs[axis] = true
		if axis == ABS_Z_LINUX || axis == ABS_RZ_LINUX {dev.has_trig_axes = true}
		set_axis(&dev, axis, info.value)
	}
	dev.ff_id = -1
	if writable {
		ff_bits: [16]u8
		if linux_gamepad_ioctl(
			   fd,
			   linux_ev_ioc(0x20 + EV_FF_LINUX, u32(size_of(ff_bits))),
			   &ff_bits[0],
		   ) &&
		   linux_gamepad_bit(ff_bits[:], FF_RUMBLE_LINUX) {
			dev.has_ff = true
		}
	}
	append(&linux_gamepads, dev)
	return true
}

@(private = "file")
linux_gamepad_scan :: proc() {
	dir_info, serr := os.stat("/dev/input", context.temp_allocator)
	if serr != nil {return}
	if dir_info.modification_time == linux_gamepad_dir_time {return}
	linux_gamepad_dir_time = dir_info.modification_time

	entries, rerr := os.read_directory_by_path("/dev/input", -1, context.temp_allocator)
	if rerr != nil {return}
	paths: [dynamic]string
	defer delete(paths)
	for e in entries {
		if len(e.name) <= 5 || e.name[:5] != "event" {continue}
		only_digits := true
		for c in e.name[5:] {if c < '0' || c > '9' {only_digits = false}}
		if only_digits {append(&paths, e.fullpath)}
	}
	for i in 1 ..< len(paths) {
		for j := i; j > 0 && paths[j] < paths[j - 1]; j -= 1 {
			paths[j], paths[j - 1] = paths[j - 1], paths[j]
		}
	}
	for path in paths {
		known := false
		for d in linux_gamepads {if d.path == path {known = true; break}}
		if !known {linux_gamepad_try_open(path)}
	}
}

@(private = "file")
linux_gamepad_update :: proc(dev: ^Linux_Gamepad_Device) -> bool {
	buf: [64]Linux_Input_Event
	for {
		n := posix.read(dev.fd, ([^]u8)(&buf[0]), size_of(buf))
		if n < 0 {
			if posix.errno() == .EAGAIN {return true}
			return false
		}
		if n == 0 {return false}
		count := int(n) / size_of(Linux_Input_Event)
		for ei in 0 ..< count {
			ev := &buf[ei]
			set_btn :: proc(state: ^Gamepad_State, button: Gamepad_Button, down: bool) {
				if down {state.buttons += {button}} else {state.buttons -= {button}}
			}
			switch ev.typ {
			case EV_KEY_LINUX:
				down := ev.value != 0
				switch ev.code {
				case BTN_SOUTH_LINUX:
					set_btn(&dev.state, .A, down)
				case BTN_EAST_LINUX:
					set_btn(&dev.state, .B, down)
				case BTN_WEST_LINUX:
					set_btn(&dev.state, .X, down)
				case BTN_NORTH_LINUX:
					set_btn(&dev.state, .Y, down)
				case BTN_TL_LINUX:
					set_btn(&dev.state, .Left_Shoulder, down)
				case BTN_TR_LINUX:
					set_btn(&dev.state, .Right_Shoulder, down)
				case BTN_TL2_LINUX:
					if !dev.has_trig_axes {dev.state.left_trigger = down ? 1 : 0}
				case BTN_TR2_LINUX:
					if !dev.has_trig_axes {dev.state.right_trigger = down ? 1 : 0}
				case BTN_SELECT_LINUX:
					set_btn(&dev.state, .Back, down)
				case BTN_START_LINUX:
					set_btn(&dev.state, .Start, down)
				case BTN_MODE_LINUX:
					set_btn(&dev.state, .Guide, down)
				case BTN_THUMBL_LINUX:
					set_btn(&dev.state, .Left_Thumb, down)
				case BTN_THUMBR_LINUX:
					set_btn(&dev.state, .Right_Thumb, down)
				}
			case EV_ABS_LINUX:
				axis := int(ev.code)
				if axis >= 0 && axis < 64 && dev.has_abs[axis] {
					lo := f32(dev.abs_min[axis])
					hi := f32(dev.abs_max[axis])
					if hi > lo {
						norm := (f32(ev.value) - lo) / (hi - lo)
						switch axis {
						case ABS_X_LINUX:
							dev.state.left_x = clamp(norm * 2 - 1, -1, 1)
						case ABS_Y_LINUX:
							dev.state.left_y = clamp(norm * 2 - 1, -1, 1)
						case ABS_RX_LINUX:
							dev.state.right_x = clamp(norm * 2 - 1, -1, 1)
						case ABS_RY_LINUX:
							dev.state.right_y = clamp(norm * 2 - 1, -1, 1)
						case ABS_Z_LINUX:
							dev.state.left_trigger = clamp(norm, 0, 1)
						case ABS_RZ_LINUX:
							dev.state.right_trigger = clamp(norm, 0, 1)
						case ABS_HAT0X_LINUX:
							dev.state.buttons -= {.DPad_Left, .DPad_Right}
							if ev.value < 0 {dev.state.buttons += {.DPad_Left}}
							if ev.value > 0 {dev.state.buttons += {.DPad_Right}}
						case ABS_HAT0Y_LINUX:
							dev.state.buttons -= {.DPad_Up, .DPad_Down}
							if ev.value < 0 {dev.state.buttons += {.DPad_Up}}
							if ev.value > 0 {dev.state.buttons += {.DPad_Down}}
						}
					}
				}
			}
		}
		if n < size_of(buf) {return true}
	}
}

@(private = "file")
linux_gamepad_ff_write :: proc(dev: ^Linux_Gamepad_Device, value: i32) -> bool {
	if dev.ff_id < 0 {return true}
	ev := Linux_Input_Event{
		typ = EV_FF_LINUX,
		code = u16(dev.ff_id),
		value = value,
	}
	return int(posix.write(dev.fd, ([^]u8)(&ev), size_of(ev))) == int(size_of(ev))
}

@(private = "file")
linux_gamepad_ff_erase :: proc(dev: ^Linux_Gamepad_Device) {
	if dev.ff_id < 0 {return}
	id := dev.ff_id
	linux_gamepad_ioctl(dev.fd, linux_ev_iow(0x81, u32(size_of(id))), &id)
	dev.ff_id = -1
}

@(private = "file")
linux_gamepad_set_vibration :: proc(dev: ^Linux_Gamepad_Device, low, high: f32, duration_ms: u32) -> bool {
	if !dev.has_ff {return false}
	effect: Linux_FF_Effect
	effect.typ = FF_RUMBLE_LINUX
	effect.id = dev.ff_id
	effect.u.rumble.strong = u16(clamp(low, 0, 1) * 65535.0)
	effect.u.rumble.weak = u16(clamp(high, 0, 1) * 65535.0)
	// replay.length is u16 ms and 0 means "run until stopped" in the
	// kernel; the core layer stops us at the requested duration either way.
	effect.replay.length = duration_ms > 32767 ? 0 : u16(duration_ms)
	if !linux_gamepad_ioctl(dev.fd, linux_ev_iow(0x80, u32(size_of(effect))), &effect) {
		return false
	}
	dev.ff_id = effect.id
	return linux_gamepad_ff_write(dev, 1)
}

@(private = "file")
linux_gamepad_refresh :: proc() {
	linux_gamepad_scan()
	for i := len(linux_gamepads) - 1; i >= 0; i -= 1 {
		if !linux_gamepad_update(&linux_gamepads[i]) {
			linux_gamepad_ff_erase(&linux_gamepads[i])
			posix.close(linux_gamepads[i].fd)
			delete(linux_gamepads[i].path)
			ordered_remove(&linux_gamepads, i)
		}
	}
}

platform_gamepad_count :: proc() -> int {
	linux_gamepad_refresh()
	return len(linux_gamepads)
}

platform_gamepad_state :: proc(index: int) -> (state: Gamepad_State, ok: bool) {
	linux_gamepad_refresh()
	if index < 0 || index >= len(linux_gamepads) {return {}, false}
	return linux_gamepads[index].state, true
}

platform_gamepad_supports_vibration :: proc(index: int) -> bool {
	linux_gamepad_refresh()
	if index < 0 || index >= len(linux_gamepads) {return false}
	return linux_gamepads[index].has_ff
}

platform_gamepad_set_vibration :: proc(index: int, low, high: f32, duration_ms: u32) -> bool {
	linux_gamepad_refresh()
	if index < 0 || index >= len(linux_gamepads) {return false}
	return linux_gamepad_set_vibration(&linux_gamepads[index], low, high, duration_ms)
}

platform_gamepad_stop_vibration :: proc(index: int) -> bool {
	linux_gamepad_refresh()
	if index < 0 || index >= len(linux_gamepads) {return false}
	dev := &linux_gamepads[index]
	if !dev.has_ff {return false}
	return linux_gamepad_ff_write(dev, 0)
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
linux_lowmem_active: bool
@(private = "file")
linux_lowmem_started: bool
@(private = "file")
linux_lowmem_last: time.Tick
@(private = "file")
linux_pressure_path: cstring = "/proc/pressure/memory"

@(private = "file")
linux_poll_low_memory :: proc() {
	now := time.tick_now()
	if linux_lowmem_started && time.tick_since(linux_lowmem_last) < 250 * time.Millisecond {return}
	linux_lowmem_started = true
	linux_lowmem_last = now
	fd := posix.open(linux_pressure_path, {})
	if fd == -1 {return}
	defer posix.close(fd)
	buf: [256]u8
	n := posix.read(fd, &buf[0], size_of(buf))
	if n <= 0 {return}
	text := string(buf[:n])
	idx := strings.index(text, "avg10=")
	if idx < 0 {return}
	rest := text[idx + 6:]
	end := strings.index_byte(rest, ' ')
	if end < 0 {end = len(rest)}
	v, ok := strconv.parse_f32(rest[:end])
	if !ok {return}
	if v > 5.0 {
		if !linux_lowmem_active {
			linux_lowmem_active = true
			low_memory_callback()
		}
	} else if v < 1.0 {
		linux_lowmem_active = false
	}
}
}
