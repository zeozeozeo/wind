package main

import "core:fmt"
import wind "../.."

glClearColor: proc "c" (r, g, b, a: f32)
glClear:      proc "c" (mask: u32)
glViewport:   proc "c" (x, y: i32, w, h: i32)
glBegin:      proc "c" (mode: u32)
glColor3f:    proc "c" (r, g, b: f32)
glVertex2f:   proc "c" (x, y: f32)
glEnd:        proc "c" ()

GL_COLOR_BUFFER_BIT :: u32(0x00004000)
GL_TRIANGLES        :: u32(0x0004)

load :: proc(name: string, dst: ^$T) {
	dst^ = (T)(wind.get_proc_address_opengl(name))
}

main :: proc() {
	if wind.init("wind-triangle", {.OpenGL}) != 0 {
		fmt.eprintln("failed to initialize")
		return
	}
	defer wind.deinit()

	win := wind.create_window("OpenGL Triangle", 100, 100, 640, 480, {.OpenGL})
	if win == nil {
		fmt.eprintln("failed to create window")
		return
	}
	defer wind.window_close(win)

	wind.window_make_current_context_opengl(win)
	load("glClearColor", &glClearColor)
	load("glClear", &glClear)
	load("glViewport", &glViewport)
	load("glBegin", &glBegin)
	load("glColor3f", &glColor3f)
	load("glVertex2f", &glVertex2f)
	load("glEnd", &glEnd)

	for !wind.window_should_close(win) {
		wind.poll_events()
		for {
			e: wind.Event
			if !wind.window_check_event(win, &e) { break }
			if e.type == .Key_Pressed && e.key.value == .Escape {
				wind.window_set_should_close(win, true)
			}
		}

		w, h: i32
		wind.window_get_size(win, &w, &h)
		glViewport(0, 0, w, h)
		glClearColor(0.1, 0.1, 0.15, 1.0)
		glClear(GL_COLOR_BUFFER_BIT)

		glBegin(GL_TRIANGLES)
		glColor3f(1.0, 0.2, 0.2); glVertex2f( 0.0,  0.7)
		glColor3f(0.2, 1.0, 0.2); glVertex2f( 0.7, -0.6)
		glColor3f(0.2, 0.2, 1.0); glVertex2f(-0.7, -0.6)
		glEnd()

		wind.window_swap_buffers_opengl(win)
	}
}
