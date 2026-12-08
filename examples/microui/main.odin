package main

import wind "../.."
import "core:fmt"
import "core:os"
import "core:unicode/utf8"
import mu "vendor:microui"

AUX_FLAGS := [?]wind.Window_Flag {
	.NoBorder,
	.NoResize,
	.Allow_DND,
	.HideMouse,
	.Fullscreen_Exclusive,
	.Translucent,
	.Center,
	.RawMouse,
	.ScaleToMonitor,
	.Hide,
	.Maximize,
	.CenterCursor,
	.Floating,
	.FocusOnShow,
	.Minimize,
	.Focus,
	.CaptureMouse,
	.Fullscreen_Borderless,
}

App :: struct {
	window:             ^wind.Window,
	aux:                ^wind.Window,
	ctx:                mu.Context,
	gl:                 GL_Functions,
	atlas:              u32,
	aux_flags:          wind.Window_Flags,
	aux_opacity:        f32,
	opacity:            f32,
	cursor_index:       int,
	passthrough:        bool,
	title_buf:          [64]u8,
	title_len:          int,
	clip_buf:           [512]u8,
	clip_len:           int,
	status:             [192]u8,
	status_len:         int,
	mouse_x, mouse_y:   i32,
	last_key:           wind.Key,
	last_char:          rune,
	scroll_x, scroll_y: f32,
	log_buf:            [16][160]u8,
	log_len:            [16]int,
	log_next:           int,
	log_count:          int,
}

main :: proc() {
	if err := wind.init("wind-microui-example", {.OpenGL}); err != .None {
		fmt.eprintfln("wind.init failed: %v", err)
		os.exit(1)
	}
	defer wind.destroy()

	win, werr := wind.create_window("Wind + microui", 80, 80, 520, 680, {.OpenGL, .Allow_DND})
	if werr != .None {
		fmt.eprintln("failed to create window")
		os.exit(1)
	}
	defer wind.window_destroy(win)
	wind.window_set_exit_key(win, .Q)

	app := new(App)
	defer free(app)
	app^ = App {
		window      = win,
		opacity     = 255,
		aux_opacity = 255,
	}
	copy(app.title_buf[:], "Wind + microui")
	app.title_len = len("Wind + microui")

	wind.window_make_current_opengl(win)
	if !gl_load(&app.gl) {
		fmt.eprintln("failed to load OpenGL entry points")
		os.exit(1)
	}
	app.atlas = upload_atlas(&app.gl)

	mu.init(&app.ctx)
	app.ctx.text_width = mu.default_atlas_text_width
	app.ctx.text_height = mu.default_atlas_text_height
	app.ctx.style.font = mu.Font(uintptr(mu.DEFAULT_ATLAS_FONT))

	set_status(app, "status: started")
	log_event(app, "started")

	for !wind.window_should_close(win) {
		wind.poll_events()

		for {
			event, ok := wind.window_check_event(win)
			if !ok {break}
			handle_event(app, event)
		}
		if app.aux != nil {
			for {
				event, ok := wind.window_check_event(app.aux)
				if !ok {break}
				if _, closed := event.(wind.Window_Close_Event); closed {
					destroy_aux(app)
					break
				}
			}
		}

		if mx, my, ok := wind.window_mouse(win); ok {
			app.mouse_x, app.mouse_y = mx, my
		}
		mu.input_mouse_move(&app.ctx, app.mouse_x, app.mouse_y)

		if wind.window_is_key_pressed(win, .Escape) {
			destroy_aux(app)
			app.aux_flags = {}
			set_status(app, "auxiliary window destroyed, flags reset")
		}

		wind.window_make_current_opengl(win)
		width, height := wind.window_size(win)
		pixel_width, pixel_height, _ := wind.window_pixel_size(win)

		app.gl.Viewport(0, 0, pixel_width, pixel_height)
		app.gl.ClearColor(0.07, 0.07, 0.09, 1.0)
		app.gl.Clear(GL_COLOR_BUFFER_BIT)

		mu.begin(&app.ctx)
		build_ui(app)
		mu.end(&app.ctx)

		draw_microui(&app.gl, &app.ctx, app.atlas, width, height, pixel_width, pixel_height)
		wind.window_swap_buffers_opengl(win)

		if app.aux != nil {
			wind.window_make_current_opengl(app.aux)
			aux_w, aux_h := wind.window_size(app.aux)
			aux_pw, aux_ph, _ := wind.window_pixel_size(app.aux)
			if aux_w > 0 && aux_h > 0 && aux_pw > 0 && aux_ph > 0 {
				app.gl.Viewport(0, 0, aux_pw, aux_ph)
				app.gl.ClearColor(0.20, 0.06, 0.06, 1.0)
				app.gl.Clear(GL_COLOR_BUFFER_BIT)
				wind.window_swap_buffers_opengl(app.aux)
			}
			wind.window_make_current_opengl(win)
		}
	}
}

// ---------------------------------------------------------------------------
// UI
// ---------------------------------------------------------------------------

build_ui :: proc(app: ^App) {
	ctx := &app.ctx
	width, height := wind.window_size(app.window)
	window_rect := mu.Rect{0, 0, width, height}

	if container := mu.get_container(ctx, "Wind API playground"); container != nil {
		container.rect = window_rect
	}
	if mu.begin_window(ctx, "Wind API playground", window_rect, {.NO_RESIZE, .NO_CLOSE}) {
		if container := mu.get_current_container(ctx); container != nil {
			container.rect = window_rect
		}
		mu.text(ctx, string(app.status[:app.status_len]))
		window_section(app)
		aux_section(app)
		input_section(app)
		monitor_section(app)
		clipboard_section(app)
		events_section(app)
	}
	mu.end_window(ctx)
}

window_section :: proc(app: ^App) {
	ctx := &app.ctx
	win := app.window
	if .ACTIVE in mu.treenode(ctx, "Window") {

		x, y := wind.window_position(win)
		w, h := wind.window_size(win)
		pixel_w, pixel_h, _ := wind.window_pixel_size(win)
		monitor_name := "none"
		if monitor := wind.window_monitor(win); monitor != nil {
			monitor_name = wind.monitor_name(monitor)
		}

		mu.text(
			ctx,
			fmt.tprintf("pos %d,%d  size %dx%d  pixels %dx%d", x, y, w, h, pixel_w, pixel_h),
		)
		mu.text(
			ctx,
			fmt.tprintf(
				"focus %v  inside %v  maximized %v  minimized %v",
				wind.window_is_in_focus(win),
				wind.window_is_mouse_inside(win),
				wind.window_is_maximized(win),
				wind.window_is_minimized(win),
			),
		)
		mu.text(
			ctx,
			fmt.tprintf(
				"fullscreen %v  borderless %v  floating %v",
				wind.window_is_fullscreen(win),
				wind.window_borderless(win),
				wind.window_is_floating(win),
			),
		)
		mu.text(
			ctx,
			fmt.tprintf(
				"monitor %s  dnd %v  raw mouse %v  captured %v",
				monitor_name,
				wind.window_allows_dnd(win),
				wind.window_is_raw_mouse_mode(win),
				wind.window_is_captured(win),
			),
		)

		mu.layout_row(ctx, {110, 110, 110, -1})
		if .SUBMIT in mu.button(ctx, "Center") {
			wind.window_center(win)
			log_event(app, "center")
		}
		if .SUBMIT in mu.button(ctx, "Focus") {
			wind.window_focus(win)
			log_event(app, "focus")
		}
		if .SUBMIT in mu.button(ctx, "Raise") {
			wind.window_raise(win)
			log_event(app, "raise")
		}

		mu.layout_row(ctx, {120, 120, 120, -1})
		if .SUBMIT in mu.button(ctx, "Flash") {
			wind.window_flash(win, .UntilFocused)
			log_event(app, "flash until focused")
		}
		if .SUBMIT in mu.button(ctx, "Move +40") {
			wind.window_move(win, x + 40, y + 40)
			log_event(app, "move")
		}
		if .SUBMIT in mu.button(ctx, "Resize 900x600") {
			wind.window_resize(win, 900, 600)
			log_event(app, "resize")
		}

		mu.layout_row(ctx, {150, 150, 150, -1})
		if .SUBMIT in mu.button(ctx, "Maximize") {
			wind.window_maximize(win)
			log_event(app, "maximize")
		}
		if .SUBMIT in mu.button(ctx, "Restore") {
			wind.window_restore(win)
			log_event(app, "restore")
		}
		if .SUBMIT in mu.button(ctx, "Aspect 16:9") {
			wind.window_set_aspect_ratio(win, 16, 9)
			log_event(app, "aspect 16:9")
		}

		if .CHANGE in mu.slider(ctx, &app.opacity, 0, 255) {
			wind.window_set_opacity(win, u8(app.opacity))
		}
		mu.label(ctx, fmt.tprintf("opacity %d", int(app.opacity)))

		border := !wind.window_borderless(win)
		if .CHANGE in mu.checkbox(ctx, "Border", &border) {
			wind.window_set_border(win, border)
			log_event(app, "border %v", border)
		}
		dnd := wind.window_allows_dnd(win)
		if .CHANGE in mu.checkbox(ctx, "Drag and drop", &dnd) {
			wind.window_set_dnd(win, dnd)
			log_event(app, "dnd %v", dnd)
		}
		if .CHANGE in mu.checkbox(ctx, "Mouse passthrough", &app.passthrough) {
			wind.window_set_mouse_passthrough(win, app.passthrough)
			log_event(app, "passthrough %v", app.passthrough)
		}
		cursor_visible := !wind.window_is_cursor_hidden(win)
		if .CHANGE in mu.checkbox(ctx, "Cursor visible", &cursor_visible) {
			wind.window_set_cursor_visible(win, cursor_visible)
			log_event(app, "cursor visible %v", cursor_visible)
		}

		if .SUBMIT in
		   mu.button(ctx, fmt.tprintf("Cursor shape: %v", wind.Cursor_Shape(app.cursor_index))) {
			app.cursor_index = (app.cursor_index + 1) % int(wind.Cursor_Shape.Count)
			wind.window_set_cursor_shape(win, wind.Cursor_Shape(app.cursor_index))
			log_event(app, "cursor shape %v", wind.Cursor_Shape(app.cursor_index))
		}

		mu.layout_row(ctx, {-1})
		if .SUBMIT in mu.textbox(ctx, app.title_buf[:], &app.title_len) {
			wind.window_set_title(win, string(app.title_buf[:app.title_len]))
		}
		mu.layout_row(ctx, {140, 140, -1})
		if .SUBMIT in mu.button(ctx, "Apply title") {
			wind.window_set_title(win, string(app.title_buf[:app.title_len]))
			log_event(app, "title")
		}
		if .SUBMIT in mu.button(ctx, "Set icon") {
			ok := set_window_icon(win)
			set_status(app, "window_set_icon: %v", ok)
		}
		if .SUBMIT in mu.button(ctx, "Center cursor") {
			wind.window_move_cursor(win, w / 2, h / 2)
			log_event(app, "move cursor")
		}

		mu.layout_row(ctx, {110, 110, 110, -1})
		if .SUBMIT in mu.button(ctx, "Windowed") {
			wind.window_set_fullscreen(win, .None)
			log_event(app, "fullscreen none")
		}
		if .SUBMIT in mu.button(ctx, "Borderless FS") {
			wind.window_set_fullscreen(win, .Borderless)
			log_event(app, "fullscreen borderless")
		}
		if .SUBMIT in mu.button(ctx, "Exclusive FS") {
			wind.window_set_fullscreen(win, .Exclusive)
			log_event(app, "fullscreen exclusive")
		}

		mu.layout_row(ctx, {150, 150, -1})
		if .SUBMIT in mu.button(ctx, "Min size 400x300") {
			wind.window_set_min_size(win, 400, 300)
			log_event(app, "min size")
		}
		if .SUBMIT in mu.button(ctx, "Max size 1400x1000") {
			wind.window_set_max_size(win, 1400, 1000)
			log_event(app, "max size")
		}
	}
}

aux_section :: proc(app: ^App) {
	ctx := &app.ctx
	if .ACTIVE in mu.treenode(ctx, "Auxiliary window (all flags)") {

		for flag in AUX_FLAGS {
			enabled := flag in app.aux_flags
			if .CHANGE in mu.checkbox(ctx, fmt.tprintf("%v", flag), &enabled) {
				if enabled {
					app.aux_flags += {flag}
				} else {
					app.aux_flags -= {flag}
				}
			}
		}

		mu.layout_row(ctx, {180, 120, -1})
		if .SUBMIT in mu.button(ctx, "Create / recreate") {
			create_aux(app)
		}
		if .SUBMIT in mu.button(ctx, "Destroy") {
			destroy_aux(app)
		}
		mu.label(ctx, app.aux == nil ? "aux: none" : "aux: running")

		if app.aux == nil {return}
		aux := app.aux

		mu.layout_row(ctx, {110, 110, 110, 110})
		if .SUBMIT in mu.button(ctx, "Maximize") {
			wind.window_maximize(aux)
			log_event(app, "aux maximize")
		}
		if .SUBMIT in mu.button(ctx, "Minimize") {
			wind.window_minimize(aux)
			log_event(app, "aux minimize")
		}
		if .SUBMIT in mu.button(ctx, "Restore") {
			wind.window_restore(aux)
			log_event(app, "aux restore")
		}
		if .SUBMIT in mu.button(ctx, "Raise") {
			wind.window_raise(aux)
			log_event(app, "aux raise")
		}

		mu.layout_row(ctx, {110, 110, 110, 110})
		if .SUBMIT in mu.button(ctx, "Hide") {
			wind.window_hide(aux)
			log_event(app, "aux hide")
		}
		if .SUBMIT in mu.button(ctx, "Show") {
			wind.window_show(aux)
			log_event(app, "aux show")
		}
		if .SUBMIT in mu.button(ctx, "Resize 500x360") {
			wind.window_resize(aux, 500, 360)
			log_event(app, "aux resize")
		}
		if .SUBMIT in mu.button(ctx, "Move +60") {
			ax, ay := wind.window_position(aux)
			wind.window_move(aux, ax + 60, ay + 60)
			log_event(app, "aux move")
		}

		if .CHANGE in mu.slider(ctx, &app.aux_opacity, 0, 255) {
			wind.window_set_opacity(aux, u8(app.aux_opacity))
		}
		mu.label(ctx, fmt.tprintf("aux opacity %d", int(app.aux_opacity)))

		floating := wind.window_is_floating(aux)
		if .CHANGE in mu.checkbox(ctx, "Aux floating", &floating) {
			wind.window_set_floating(aux, floating)
			log_event(app, "aux floating %v", floating)
		}
		captured := wind.window_is_captured(aux)
		if .CHANGE in mu.checkbox(ctx, "Aux capture mouse", &captured) {
			wind.window_capture_mouse(aux, captured)
			log_event(app, "aux capture %v", captured)
		}
		raw := wind.window_is_raw_mouse_mode(aux)
		if .CHANGE in mu.checkbox(ctx, "Aux raw mouse", &raw) {
			wind.window_set_raw_mouse_mode(aux, raw)
			log_event(app, "aux raw mouse %v", raw)
		}
		visible := !wind.window_is_cursor_hidden(aux)
		if .CHANGE in mu.checkbox(ctx, "Aux cursor visible", &visible) {
			wind.window_set_cursor_visible(aux, visible)
			log_event(app, "aux cursor visible %v", visible)
		}

		if .SUBMIT in mu.button(ctx, "Aux fullscreen borderless") {
			wind.window_set_fullscreen(aux, .Borderless)
			log_event(app, "aux fullscreen borderless")
		}
		if .SUBMIT in mu.button(ctx, "Aux windowed") {
			wind.window_set_fullscreen(aux, .None)
			log_event(app, "aux fullscreen none")
		}
	}
}

input_section :: proc(app: ^App) {
	ctx := &app.ctx
	win := app.window
	if .ACTIVE in mu.treenode(ctx, "Input") {

		mu.text(
			ctx,
			fmt.tprintf(
				"mouse %d,%d  left %v  middle %v  right %v",
				app.mouse_x,
				app.mouse_y,
				wind.is_mouse_down(.Left),
				wind.is_mouse_down(.Middle),
				wind.is_mouse_down(.Right),
			),
		)
		scroll_x, scroll_y := wind.mouse_scroll()
		vector_x, vector_y := wind.mouse_vector()
		mu.text(
			ctx,
			fmt.tprintf(
				"last scroll %.1f,%.1f  frame scroll %.1f,%.1f  vector %.2f,%.2f",
				app.scroll_x,
				app.scroll_y,
				scroll_x,
				scroll_y,
				vector_x,
				vector_y,
			),
		)
		mu.text(
			ctx,
			fmt.tprintf(
				"last key %v  char %q  hidden cursor %v",
				app.last_key,
				app.last_char,
				wind.window_is_cursor_hidden(win),
			),
		)
		if gx, gy, ok := wind.global_mouse(); ok {
			mu.text(ctx, fmt.tprintf("global mouse %d,%d", gx, gy))
		}
		mu.text(
			ctx,
			fmt.tprintf(
				"modifiers ctrl %v shift %v alt %v super %v",
				wind.is_key_down(.ControlL) || wind.is_key_down(.ControlR),
				wind.is_key_down(.ShiftL) || wind.is_key_down(.ShiftR),
				wind.is_key_down(.AltL) || wind.is_key_down(.AltR),
				wind.is_key_down(.SuperL) || wind.is_key_down(.SuperR),
			),
		)
	}
}

monitor_section :: proc(app: ^App) {
	ctx := &app.ctx
	if .ACTIVE in mu.treenode(ctx, "Monitors") {

		mu.layout_row(ctx, {140, 180, -1})
		if .SUBMIT in mu.button(ctx, "Poll monitors") {
			wind.poll_monitors()
			log_event(app, "poll monitors")
		}
		if .SUBMIT in mu.button(ctx, "Move to primary") {
			if monitor := wind.primary_monitor(); monitor != nil {
				wind.window_move_to_monitor(app.window, monitor)
				log_event(app, "move to primary monitor")
			}
		}

		monitors := wind.monitors()
		defer if monitors != nil {delete(monitors)}
		if len(monitors) == 0 {
			mu.label(ctx, "no monitors reported")
			return
		}
		for monitor in monitors {
			x, y := wind.monitor_position(monitor)
			scale_x, scale_y := wind.monitor_scale(monitor)
			phys_w, phys_h := wind.monitor_physical_size(monitor)
			mu.text(
				ctx,
				fmt.tprintf(
					"%s  pos %d,%d  scale %.2f,%.2f  phys %.0fx%.0f mm",
					wind.monitor_name(monitor),
					x,
					y,
					scale_x,
					scale_y,
					phys_w,
					phys_h,
				),
			)
			if workarea, ok := wind.monitor_workarea(monitor); ok {
				mu.text(
					ctx,
					fmt.tprintf(
						"  workarea %d,%d %dx%d",
						workarea.x,
						workarea.y,
						workarea.w,
						workarea.h,
					),
				)
			}
			if mode, ok := wind.monitor_mode(monitor); ok {
				mu.text(
					ctx,
					fmt.tprintf("  mode %dx%d @ %.0f Hz", mode.w, mode.h, mode.refresh_rate),
				)
			}
		}
	}
}

clipboard_section :: proc(app: ^App) {
	ctx := &app.ctx
	if .ACTIVE in mu.treenode(ctx, "Clipboard") {

		mu.layout_row(ctx, {140, 140, -1})
		if .SUBMIT in mu.button(ctx, "Read") {
			data, ok := wind.read_clipboard(.Text)
			if ok {
				n := min(len(data.data), len(app.clip_buf))
				copy(app.clip_buf[:n], data.data[:n])
				app.clip_len = n
				set_status(app, "clipboard read: %d bytes", n)
				delete(data.data)
			} else {
				set_status(app, "clipboard is empty")
			}
		}
		if .SUBMIT in mu.button(ctx, "Write") {
			ok := wind.write_clipboard(
				wind.Transfer_Data{data = app.clip_buf[:app.clip_len], type = .Text},
			)
			set_status(app, "clipboard write: %v", ok)
		}
		mu.label(ctx, fmt.tprintf("%d bytes", app.clip_len))

		mu.layout_row(ctx, {-1})
	}
	_ = mu.textbox(ctx, app.clip_buf[:], &app.clip_len)
}

events_section :: proc(app: ^App) {
	ctx := &app.ctx
	if .ACTIVE in mu.treenode(ctx, "Recent events") {

		if app.log_count == 0 {
			mu.label(ctx, "(none)")
			return
		}
		for i in 0 ..< app.log_count {
			index := (app.log_next - 1 - i + len(app.log_buf)) % len(app.log_buf)
			mu.label(ctx, string(app.log_buf[index][:app.log_len[index]]))
		}
	}
}

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

handle_event :: proc(app: ^App, event: wind.Event) {
	#partial switch e in event {
	case wind.Window_Close_Event:
		if e.window == app.window {
			wind.window_set_should_close(app.window, true)
		}
	case wind.Window_Update_Event:
		if e.type == .Window_Resized {
			log_event(app, "resized %dx%d", e.rect.w, e.rect.h)
		} else if e.type == .Window_Moved {
			log_event(app, "moved %d,%d", e.rect.x, e.rect.y)
		} else if e.type == .Window_Maximized {
			log_event(app, "maximized")
		} else if e.type == .Window_Minimized {
			log_event(app, "minimized")
		} else if e.type == .Window_Restored {
			log_event(app, "restored")
		} else if e.type == .Window_Refresh {
			log_event(app, "refresh")
		}
	case wind.Key_Event:
		app.last_key = e.key
		if e.pressed {
			log_event(app, "key %v", e.key)
			if key, ok := to_microui_key(e.key); ok {
				mu.input_key_down(&app.ctx, key)
			}
		} else if key, ok := to_microui_key(e.key); ok {
			mu.input_key_up(&app.ctx, key)
		}
	case wind.Key_Char_Event:
		app.last_char = rune(e.codepoint)
		bytes, n := utf8.encode_rune(rune(e.codepoint))
		mu.input_text(&app.ctx, string(bytes[:n]))
		log_event(app, "char %q", app.last_char)
	case wind.Mouse_Button_Event:
		log_event(app, "mouse %v %v", e.button, e.pressed ? "down" : "up")
		if button, ok := to_microui_mouse(e.button); ok {
			if e.pressed {
				mu.input_mouse_down(&app.ctx, app.mouse_x, app.mouse_y, button)
			} else {
				mu.input_mouse_up(&app.ctx, app.mouse_x, app.mouse_y, button)
			}
		}
	case wind.Mouse_Scroll_Event:
		app.scroll_x, app.scroll_y = e.dx, e.dy
		mu.input_scroll(&app.ctx, i32(e.dx * 4), i32(-e.dy * 4))
		log_event(app, "scroll %.2f,%.2f", e.dx, e.dy)
	case wind.Mouse_Motion_Event:
		app.mouse_x, app.mouse_y = e.x, e.y
	case wind.Mouse_Enter_Event:
		app.mouse_x, app.mouse_y = e.x, e.y
		log_event(app, "mouse enter")
	case wind.Mouse_Leave_Event:
		log_event(app, "mouse leave")
	case wind.Mouse_Raw_Motion_Event:
		log_event(app, "raw motion %.2f,%.2f", e.dx, e.dy)
	case wind.Window_Focus_Event:
		log_event(app, "focus %v", e.focused)
	case wind.Data_Drag_Event:
		log_event(app, "drag %v at %d,%d", e.action, e.x, e.y)
	case wind.Data_Drop_Event:
		if e.data != nil {
			log_event(app, "drop type %v, %d bytes", e.data.type, len(e.data.data))
		}
	case wind.Scale_Event:
		log_event(app, "scale %.2f,%.2f", e.x, e.y)
	case wind.Monitor_Event:
		if e.monitor != nil {
			log_event(
				app,
				"monitor %v: %s",
				e.connected ? "connected" : "disconnected",
				wind.monitor_name(e.monitor),
			)
		}
	}
}

to_microui_key :: proc(key: wind.Key) -> (mu.Key, bool) {
	#partial switch key {
	case .ShiftL, .ShiftR:
		return .SHIFT, true
	case .ControlL, .ControlR:
		return .CTRL, true
	case .AltL, .AltR:
		return .ALT, true
	case .BackSpace:
		return .BACKSPACE, true
	case .Delete:
		return .DELETE, true
	case .Return:
		return .RETURN, true
	case .Left:
		return .LEFT, true
	case .Right:
		return .RIGHT, true
	case .Home:
		return .HOME, true
	case .End:
		return .END, true
	case .A:
		return .A, true
	case .C:
		return .C, true
	case .V:
		return .V, true
	case .X:
		return .X, true
	}
	return .A, false
}

to_microui_mouse :: proc(button: wind.Mouse_Button) -> (mu.Mouse, bool) {
	#partial switch button {
	case .Left:
		return .LEFT, true
	case .Right:
		return .RIGHT, true
	case .Middle:
		return .MIDDLE, true
	}
	return .LEFT, false
}

// ---------------------------------------------------------------------------
// Window helpers
// ---------------------------------------------------------------------------

create_aux :: proc(app: ^App) {
	destroy_aux(app)
	flags := app.aux_flags | {.OpenGL}
	aux, err := wind.create_window("Aux window", 120, 120, 480, 320, flags)
	if err != .None {
		set_status(app, "aux create failed: %v", err)
		log_event(app, "aux create failed")
		return
	}
	app.aux = aux
	set_status(app, "auxiliary window created with %d flags", card(app.aux_flags))
	log_event(app, "aux created")
}

destroy_aux :: proc(app: ^App) {
	if app.aux == nil {return}
	wind.window_capture_mouse(app.aux, false)
	wind.window_destroy(app.aux)
	app.aux = nil
	log_event(app, "aux destroyed")
}

set_window_icon :: proc(win: ^wind.Window) -> bool {
	icon := make([]u8, 32 * 32 * 4)
	defer delete(icon)
	for y in 0 ..< 32 {
		for x in 0 ..< 32 {
			index := (y * 32 + x) * 4
			light := ((x / 8) + (y / 8)) % 2 == 0
			icon[index + 0] = light ? 230 : 40
			icon[index + 1] = light ? 120 : 40
			icon[index + 2] = 40
			icon[index + 3] = 255
		}
	}
	return wind.window_set_icon(win, icon, 32, 32, .RGBA8)
}

// ---------------------------------------------------------------------------
// Logging
// ---------------------------------------------------------------------------

set_status :: proc(app: ^App, format: string, args: ..any) {
	text := fmt.bprintf(app.status[:], format, ..args)
	app.status_len = len(text)
}

log_event :: proc(app: ^App, format: string, args: ..any) {
	text := fmt.bprintf(app.log_buf[app.log_next][:], format, ..args)
	app.log_len[app.log_next] = len(text)
	app.log_next = (app.log_next + 1) % len(app.log_buf)
	if app.log_count < len(app.log_buf) {
		app.log_count += 1
	}
}
