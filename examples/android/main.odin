package main

import wind "../.."
import "base:runtime"
import "core:fmt"
import "core:time"

GL_COLOR_BUFFER_BIT :: 0x0000_4000

@(export)
android_main :: proc "c" (app: ^wind.Android_App) {
	context = runtime.default_context()

	if wind.android_init(app) != .None {
		fmt.eprintln("failed to initialize wind")
		return
	}
	defer wind.destroy()

	win, err := wind.create_window("wind-android", 0, 0, 0, 0, {.EGL})
	if err != .None || win == nil {
		fmt.eprintln("failed to create window")
		return
	}
	defer wind.window_destroy(win)

	wind.window_set_exit_key(win, .Escape)

	clear_color := (proc "c" (r, g, b, a: f32))(wind.get_proc_address_opengl("glClearColor"))
	clear := (proc "c" (mask: u32))(wind.get_proc_address_opengl("glClear"))
	if clear_color == nil || clear == nil {
		fmt.eprintln("failed to load GLES entry points")
		return
	}

	for !wind.window_should_close(win) {
		wind.poll_events()

		for {
			e, ok := wind.window_check_event(win)
			if !ok {break}
			#partial switch event in e {
			case wind.Key_Event:
				fmt.println("key:", event.key, event.pressed)
			case wind.Touch_Event:
				fmt.println("touch:", event.id, event.action, event.x, event.y)
			case wind.Window_Update_Event:
				if event.type == .Window_Resized {
					fmt.println("resized:", event.rect.w, "x", event.rect.h)
				}
			case wind.Window_Close_Event:
				fmt.println("close requested")
			}
		}

		wind.window_make_current_opengl(win)
		clear_color(0.0, 0.7, 0.8, 1.0)
		clear(GL_COLOR_BUFFER_BIT)
		wind.window_swap_buffers_opengl(win)

		time.sleep(16 * time.Millisecond)
	}

	wind.android_finish()
}
