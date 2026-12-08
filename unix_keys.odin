// Keycode tables shared by the X11/Wayland Linux backends and BSD/X11.
#+build linux, freebsd, openbsd

package wind

// ---------------------------------------------------------------------------
// Keycodes (Linux evdev keycodes as used by X11 + 8)
// ---------------------------------------------------------------------------

key_table := [?]struct{ code: u8, key: Key }{
	{49, .Backtick}, {19, .Num_0}, {10, .Num_1}, {11, .Num_2}, {12, .Num_3},
	{13, .Num_4}, {14, .Num_5}, {15, .Num_6}, {16, .Num_7}, {17, .Num_8},
	{18, .Num_9}, {65, .Space},
	{38, .A}, {56, .B}, {54, .C}, {40, .D}, {26, .E}, {41, .F}, {42, .G},
	{43, .H}, {31, .I}, {44, .J}, {45, .K}, {46, .L}, {58, .M}, {57, .N},
	{32, .O}, {33, .P}, {24, .Q}, {27, .R}, {39, .S}, {28, .T}, {30, .U},
	{55, .V}, {25, .W}, {53, .X}, {29, .Y}, {52, .Z},
	{60, .Period}, {59, .Comma}, {61, .Slash}, {34, .Bracket},
	{35, .CloseBracket}, {47, .Semicolon}, {48, .Apostrophe}, {51, .BackSlash},
	{36, .Return}, {119, .Delete},
	{77, .NumLock}, {106, .PadSlash}, {63, .PadMultiply}, {86, .PadPlus},
	{82, .PadMinus}, {87, .Pad1}, {88, .Pad2}, {89, .Pad3}, {83, .Pad4},
	{84, .Pad5}, {85, .Pad6}, {79, .Pad7}, {80, .Pad8}, {81, .Pad9},
	{90, .Pad0}, {91, .PadPeriod}, {104, .PadReturn},
	{20, .Minus}, {21, .Equal}, {22, .BackSpace}, {23, .Tab},
	{66, .CapsLock}, {50, .ShiftL}, {37, .ControlL}, {64, .AltL},
	{133, .SuperL}, {105, .ControlR}, {134, .SuperR}, {62, .ShiftR},
	{108, .AltR},
	{67, .F1}, {68, .F2}, {69, .F3}, {70, .F4}, {71, .F5}, {72, .F6},
	{73, .F7}, {74, .F8}, {75, .F9}, {76, .F10}, {95, .F11}, {96, .F12},
	{111, .Up}, {116, .Down}, {113, .Left}, {114, .Right},
	{118, .Insert}, {115, .End}, {112, .PageUp}, {117, .PageDown},
	{9, .Escape}, {110, .Home}, {78, .ScrollLock}, {107, .PrintScreen},
	{128, .Pause},
	{191, .F13}, {192, .F14}, {193, .F15}, {194, .F16}, {195, .F17},
	{196, .F18}, {197, .F19}, {198, .F20}, {199, .F21}, {200, .F22},
	{201, .F23}, {202, .F24}, {203, .F25},
	{142, .PadEqual}, {161, .World1}, {162, .World2}, {135, .Menu},
}

init_keycodes :: proc() {
	for i in 0 ..< 256 { info.keycodes[i] = .Null }
	for entry in key_table { info.keycodes[entry.code] = entry.key }

	for i in int(Key.Space) ..< int(Key.Count) {
		for y in 0 ..< 256 {
			if info.keycodes[y] == Key(i) {
				info.api_keycodes[i] = u32(y)
				break
			}
		}
	}
	reset_key()
}

