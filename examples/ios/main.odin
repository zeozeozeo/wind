package main

import wind "../.."
import "core:fmt"
import "core:time"

GL_COLOR_BUFFER_BIT :: 0x0000_4000

user_main :: proc() {
	if err := wind.init("wind-ios", {.OpenGL}); err != .None {
		fmt.eprintln("failed to initialize wind")
		return
	}
	defer wind.destroy()

	win, err := wind.create_window("wind-ios", 0, 0, 0, 0, {.OpenGL})
	if err != .None || win == nil {
		fmt.eprintln("failed to create window")
		return
	}
	defer wind.window_destroy(win)

	wind.window_set_exit_key(win, .Escape)
	fmt.println("WIND IOS START", win.w, win.h)

	clear_color := (proc "c" (r, g, b, a: f32))(wind.get_proc_address_opengl("glClearColor"))
	clear := (proc "c" (mask: u32))(wind.get_proc_address_opengl("glClear"))
	if clear_color == nil || clear == nil {
		fmt.eprintln("failed to load GLES entry points")
		return
	}
	fmt.println("WIND IOS GLES OK")

	for !wind.window_should_close(win) {
		wind.poll_events()

		for {
			e, ok := wind.window_check_event(win)
			if !ok {break}
			#partial switch event in e {
			case wind.Key_Event:
				fmt.println("WIND IOS KEY", event.key, event.pressed)
			case wind.Key_Char_Event:
				fmt.println("WIND IOS CHAR", event.codepoint)
			case wind.Touch_Event:
				fmt.println("WIND IOS TOUCH", event.id, event.action, event.x, event.y)
			case wind.Mouse_Button_Event:
				fmt.println("WIND IOS MOUSE", event.button, event.pressed)
			case wind.Window_Update_Event:
				if event.type == .Window_Resized {
					fmt.println("WIND IOS SIZE", event.rect.w, event.rect.h)
				}
			case wind.Window_Focus_Event:
				fmt.println("WIND IOS FOCUS", event.focused)
			case wind.Low_Memory_Event:
				fmt.println("WIND IOS LOWMEM")
			case wind.Window_Close_Event:
				fmt.println("WIND IOS CLOSE")
			}
		}

		wind.window_make_current_opengl(win)
		clear_color(0.0, 0.7, 0.8, 1.0)
		clear(GL_COLOR_BUFFER_BIT)
		wind.window_swap_buffers_opengl(win)

		time.sleep(16 * time.Millisecond)
	}

	wind.ios_finish()
}

main :: proc() {
	wind.ios_run(user_main)
}
