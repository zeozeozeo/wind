#+build !js

// Native GL entry points are loaded dynamically (the same pattern as
// examples/triangle). On WebAssembly get_proc_address_opengl returns
// nil by design; see gl_wasm.odin instead.

package main

import wind "../.."

// No-op on desktop: the window keeps the size requested at creation.
fill_viewport :: proc(win: ^wind.Window) {
	_ = win
}

load_all_gl :: proc() {
	load("glClearColor", &glClearColor)
	load("glClear", &glClear)
	load("glViewport", &glViewport)
	load("glEnable", &glEnable)
	load("glDepthFunc", &glDepthFunc)
	load("glGenBuffers", &glGenBuffers)
	load("glBindBuffer", &glBindBuffer)
	load("glBufferData", &glBufferData)
	load("glDeleteBuffers", &glDeleteBuffers)
	load("glGenTextures", &glGenTextures)
	load("glBindTexture", &glBindTexture)
	load("glDeleteTextures", &glDeleteTextures)
	load("glTexImage2D", &glTexImage2D)
	load("glTexParameteri", &glTexParameteri)
	load("glGenerateMipmap", &glGenerateMipmap)
	load("glActiveTexture", &glActiveTexture)
	load("glCreateShader", &glCreateShader)
	load("glShaderSource", &glShaderSource)
	load("glCompileShader", &glCompileShader)
	load("glGetShaderiv", &glGetShaderiv)
	load("glGetShaderInfoLog", &glGetShaderInfoLog)
	load("glDeleteShader", &glDeleteShader)
	load("glCreateProgram", &glCreateProgram)
	load("glAttachShader", &glAttachShader)
	load("glLinkProgram", &glLinkProgram)
	load("glGetProgramiv", &glGetProgramiv)
	load("glDeleteProgram", &glDeleteProgram)
	load("glUseProgram", &glUseProgram)
	load("glGetUniformLocation", &glGetUniformLocation)
	load("glGetAttribLocation", &glGetAttribLocation)
	load("glUniformMatrix4fv", &glUniformMatrix4fv)
	load("glUniform1i", &glUniform1i)
	load("glUniform3f", &glUniform3f)
	load("glEnableVertexAttribArray", &glEnableVertexAttribArray)
	load("glDisableVertexAttribArray", &glDisableVertexAttribArray)
	load("glVertexAttribPointer", &glVertexAttribPointer)
	load("glDrawElements", &glDrawElements)
}

sync_backing_store :: proc(win: ^wind.Window) {
	_ = win
}

framebuffer_size :: proc(win: ^wind.Window) -> (w, h: i32) {
	return wind.window_size(win)
}
