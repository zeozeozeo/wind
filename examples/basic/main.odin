package main

import "core:fmt"
import wind "../.."

main :: proc() {
	if wind.init("odin-wind") != 0 {
		fmt.eprintln("failed to initialize Wind")
		return
	}
	defer wind.deinit()

	win := wind.create_window("Odin Wind", 100, 100, 640, 480, {})
	if win == nil {
		fmt.eprintln("failed to create window")
		return
	}
	defer wind.window_close(win)

	fmt.println("window created:", win.w, "x", win.h)

	for !wind.window_should_close(win) {
		wind.poll_events()
		for {
			e: wind.Event
			if !wind.window_check_event(win, &e) { break }
			#partial switch e.type {
			case .Key_Pressed:
				fmt.println("key:", e.key.value)
				if e.key.value == .Escape {
					wind.window_set_should_close(win, true)
				}
			case .Mouse_Button_Pressed:
				fmt.println("mouse:", e.button.value)
			case .Window_Resized:
				fmt.println("resized:", e.update.w, "x", e.update.h)
			case .Window_Close:
				fmt.println("close requested")
			}
		}
	}
	fmt.println("done")
}
