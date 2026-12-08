// Image format conversion helpers.
package wind

convert_image_data :: proc(
	dest: []u8,
	w, h: i32,
	dest_format: Format,
	src: []u8,
	src_format: Format,
	convert: Image_Convert_Func,
) {
	if len(dest) == 0 || len(src) == 0 {return}
	count := uint(w * h)
	if convert != nil {
		sl := layout(src_format)
		dl := layout(dest_format)
		convert(dest, src, sl, dl, count)
		return
	}
	for i in 0 ..< int(count) {
		px: [4]u8
		read_pixel(raw_data(src), i, src_format, &px)
		write_pixel(raw_data(dest), i, dest_format, px)
	}
}

@(private)
layout :: proc(f: Format) -> Color_Layout {
	switch f {
	case .RGB8:
		return {0, 1, 2, -1, 3}
	case .BGR8:
		return {2, 1, 0, -1, 3}
	case .RGBA8:
		return {0, 1, 2, 3, 4}
	case .ARGB8:
		return {1, 2, 3, 0, 4}
	case .BGRA8:
		return {2, 1, 0, 3, 4}
	case .ABGR8:
		return {3, 2, 1, 0, 4}
	case .Count:
		return {0, 0, 0, 0, 0}
	}
	return {0, 0, 0, 0, 0}
}

@(private)
write_pixel :: proc(dest: [^]u8, i: int, format: Format, px: [4]u8) {
	switch format {
	case .RGB8:
		dest[i * 3], dest[i * 3 + 1], dest[i * 3 + 2] = px[0], px[1], px[2]
	case .BGR8:
		dest[i * 3], dest[i * 3 + 1], dest[i * 3 + 2] = px[2], px[1], px[0]
	case .RGBA8:
		dest[i * 4], dest[i * 4 + 1], dest[i * 4 + 2], dest[i * 4 + 3] = px[0], px[1], px[2], px[3]
	case .ARGB8:
		dest[i * 4], dest[i * 4 + 1], dest[i * 4 + 2], dest[i * 4 + 3] = px[3], px[0], px[1], px[2]
	case .BGRA8:
		dest[i * 4], dest[i * 4 + 1], dest[i * 4 + 2], dest[i * 4 + 3] = px[2], px[1], px[0], px[3]
	case .ABGR8:
		dest[i * 4], dest[i * 4 + 1], dest[i * 4 + 2], dest[i * 4 + 3] = px[3], px[2], px[1], px[0]
	case .Count:
	}
}

@(private)
read_pixel :: proc(data: [^]u8, i: int, format: Format, out: ^[4]u8) {
	switch format {
	case .RGB8:
		out[0], out[1], out[2], out[3] = data[i * 3], data[i * 3 + 1], data[i * 3 + 2], 255
	case .BGR8:
		out[0], out[1], out[2], out[3] = data[i * 3 + 2], data[i * 3 + 1], data[i * 3], 255
	case .RGBA8:
		out[0], out[1], out[2], out[3] =
			data[i * 4], data[i * 4 + 1], data[i * 4 + 2], data[i * 4 + 3]
	case .ARGB8:
		out[0], out[1], out[2], out[3] =
			data[i * 4 + 1], data[i * 4 + 2], data[i * 4 + 3], data[i * 4]
	case .BGRA8:
		out[0], out[1], out[2], out[3] =
			data[i * 4 + 2], data[i * 4 + 1], data[i * 4], data[i * 4 + 3]
	case .ABGR8:
		out[0], out[1], out[2], out[3] =
			data[i * 4 + 3], data[i * 4 + 2], data[i * 4 + 1], data[i * 4]
	case .Count:
		out^ = {0, 0, 0, 0}
	}
}
