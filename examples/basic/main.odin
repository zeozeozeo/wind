package main

import "core:fmt"
import wind "../.."

main :: proc() {
	if err := wind.init("odin-wind"); err != .None {
		fmt.eprintln("failed to initialize Wind")
		return
	}
	defer wind.destroy()

	win, err := wind.create_window("Odin Wind", 100, 100, 640, 480)
	if err != .None {
		fmt.eprintln("failed to create window")
		return
	}
	defer wind.window_destroy(win)

	fmt.println("window created:", win.w, "x", win.h)

	for !wind.window_should_close(win) {
		wind.poll_events()
		for {
			e, ok := wind.window_check_event(win)
			if !ok { break }
			#partial switch event in e {
			case wind.Key_Event:
				fmt.println("key:", event.key)
				if event.key == .Escape {
					wind.window_set_should_close(win, true)
				}
			case wind.Mouse_Button_Event:
				fmt.println("mouse:", event.button)
			case wind.Window_Update_Event:
				if event.type == .Window_Resized {
					fmt.println("resized:", event.rect.w, "x", event.rect.h)
				}
			case wind.Window_Close_Event:
				fmt.println("close requested")
			case:
			}
		}
	}
	fmt.println("done")
}
