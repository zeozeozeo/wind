package main

import wind "../.."
import "core:fmt"

GL_COLOR_BUFFER_BIT :: u32(0x00004000)
GL_DEPTH_BUFFER_BIT :: u32(0x00000100)
GL_TRIANGLES :: u32(0x0004)
GL_TEXTURE_2D :: u32(0x0DE1)
GL_BLEND :: u32(0x0BE2)
GL_SRC_ALPHA :: u32(0x0302)
GL_ONE_MINUS_SRC_ALPHA :: u32(0x0303)
GL_DEPTH_TEST :: u32(0x0B71)
GL_SCISSOR_TEST :: u32(0x0C11)
GL_TEXTURE_ENV :: u32(0x2300)
GL_TEXTURE_ENV_MODE :: u32(0x2200)
GL_MODULATE :: u32(0x2100)
GL_TEXTURE_MIN_FILTER :: u32(0x2801)
GL_TEXTURE_MAG_FILTER :: u32(0x2800)
GL_NEAREST :: u32(0x2600)
GL_TEXTURE_WRAP_S :: u32(0x2802)
GL_TEXTURE_WRAP_T :: u32(0x2803)
GL_CLAMP_TO_EDGE :: u32(0x812F)
GL_RGBA :: u32(0x1908)
GL_UNSIGNED_BYTE :: u32(0x1401)
GL_PROJECTION :: u32(0x1701)
GL_MODELVIEW :: u32(0x1700)
GL_UNPACK_ALIGNMENT :: u32(0x0CF5)

GL_Functions :: struct {
	ClearColor:     proc "system" (r, g, b, a: f32),
	Clear:          proc "system" (mask: u32),
	Viewport:       proc "system" (x, y, w, h: i32),
	Enable:         proc "system" (cap: u32),
	Disable:        proc "system" (cap: u32),
	BlendFunc:      proc "system" (sfactor, dfactor: u32),
	Scissor:        proc "system" (x, y, w, h: i32),
	MatrixMode:     proc "system" (mode: u32),
	LoadIdentity:   proc "system" (),
	Ortho:          proc "system" (left, right, bottom, top, near, far: f64),
	Begin:          proc "system" (mode: u32),
	End:            proc "system" (),
	TexCoord2f:     proc "system" (s, t: f32),
	Color4ub:       proc "system" (r, g, b, a: u8),
	Vertex2f:       proc "system" (x, y: f32),
	GenTextures:    proc "system" (n: i32, textures: ^u32),
	DeleteTextures: proc "system" (n: i32, textures: ^u32),
	BindTexture:    proc "system" (target: u32, texture: u32),
	TexParameteri:  proc "system" (target, pname: u32, param: i32),
	TexImage2D:     proc "system" (
		target: u32,
		level, internalformat: i32,
		width, height, border: i32,
		format, type: u32,
		pixels: rawptr,
	),
	TexEnvi:        proc "system" (target, pname: u32, param: i32),
	PixelStorei:    proc "system" (pname: u32, param: i32),
}

gl_load :: proc(gl: ^GL_Functions) -> bool {
	load :: proc(name: string, dst: ^$T) -> bool {
		ptr := wind.get_proc_address_opengl(name)
		if ptr == nil {
			fmt.eprintln("missing OpenGL entry point:", name)
			return false
		}
		dst^ = (T)(ptr)
		return true
	}

	if !load("glClearColor", &gl.ClearColor) {return false}
	if !load("glClear", &gl.Clear) {return false}
	if !load("glViewport", &gl.Viewport) {return false}
	if !load("glEnable", &gl.Enable) {return false}
	if !load("glDisable", &gl.Disable) {return false}
	if !load("glBlendFunc", &gl.BlendFunc) {return false}
	if !load("glScissor", &gl.Scissor) {return false}
	if !load("glMatrixMode", &gl.MatrixMode) {return false}
	if !load("glLoadIdentity", &gl.LoadIdentity) {return false}
	if !load("glOrtho", &gl.Ortho) {return false}
	if !load("glBegin", &gl.Begin) {return false}
	if !load("glEnd", &gl.End) {return false}
	if !load("glTexCoord2f", &gl.TexCoord2f) {return false}
	if !load("glColor4ub", &gl.Color4ub) {return false}
	if !load("glVertex2f", &gl.Vertex2f) {return false}
	if !load("glGenTextures", &gl.GenTextures) {return false}
	if !load("glDeleteTextures", &gl.DeleteTextures) {return false}
	if !load("glBindTexture", &gl.BindTexture) {return false}
	if !load("glTexParameteri", &gl.TexParameteri) {return false}
	if !load("glTexImage2D", &gl.TexImage2D) {return false}
	if !load("glTexEnvi", &gl.TexEnvi) {return false}
	if !load("glPixelStorei", &gl.PixelStorei) {return false}
	return true
}
