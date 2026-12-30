# GTA V iOS A16 Performance Probe

A minimal Theos tweak scaffold for an iPhone 14 Pro Max (A16). It logs when the library is loaded and records the initial iOS thermal state.

## Important limitations

- This is a **diagnostic starter**, not an FPS booster.
- It does not change GTA V graphics, resolution, Metal rendering, frame pacing, or game memory.
- A standalone `.dylib` will not load merely because it is copied onto the phone. The target app must be configured to load it, and the IPA must be packaged and signed appropriately.
- ESign signs/installs an IPA; it does not inject a dylib into an IPA by itself.
- Do not expect a 15 FPS game to reach 20–30 FPS from this probe.

## Build on macOS/Linux with Theos

Install Theos and its iOS toolchain, then place this repository in a Theos project directory.

```sh
make clean
make
```

The built library is normally under:

```
.theos/obj/GTAVPerfProbe.dylib
```

To build a Debian package (not an IPA):

```sh
make package
```

## Next step for actual optimization

A real optimization requires profiling the game and identifying the bottleneck (GPU, CPU, thermal throttling, memory pressure, or frame pacing). This starter intentionally avoids unsupported/private game hooks and does not claim to improve FPS.
