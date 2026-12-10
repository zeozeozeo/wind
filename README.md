# wind

Cross-platform windowing library for Odin.

## Platform support

- Windows
- X11 on Linux, FreeBSD, OpenBSD
- Wayland on Linux
- MacOS (Cocoa) (Not fully tested)
- Android (NativeActivity or GameActivity, can be switched with `WIND_GAME_ACTIVITY`)
- iOS (UIKit, mostly untested, WIP)
- WebAssembly

Graphics loaders:

- DirectX on Windows
- Vulkan on all platforms except WASM
- OpenGL (GL/EGL/WGL/WebGL) on all platforms
- WebGPU on all platforms
- Metal on MacOS, iOS

TODO:

- [ ] Gamepad support on OpenBSD (FreeBSD works)
- [ ] NetBSD support (Currently no Xlib bindings for it in Odin)

## Examples

Usage examples are available in [examples](./examples)

## License

Platform-specific code (which is the bulk of a windowing abstraction library) is derived from [RGFW](https://github.com/ColleagueRiley/RGFW) which follows the Zlib/libPNG license:

```
Permission is granted to anyone to use this software for any purpose,
including commercial applications, and to alter it and redistribute it
freely, subject to the following restrictions:

1. The origin of this software must not be misrepresented; you must not
   claim that you wrote the original software. If you use this software
   in a product, an acknowledgment in the product documentation would be
   appreciated but is not required.
2. Altered source versions must be plainly marked as such, and must not be
   misrepresented as being the original software.
3. This notice may not be removed or altered from any source distribution.
```
