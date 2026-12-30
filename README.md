# GTA V iOS A16 Performance Probe

A Theos diagnostic tweak scaffold for an iPhone 14 Pro Max (A16).

## What it records

- Dylib load event, process name and PID.
- A five-second CADisplayLink callback-rate sample.
- Process resident memory (MB).
- iOS thermal state.
- Log file: `$HOME/Documents/GTAVPerfProbe.log` inside the process app container.

## Important limitations

- This is a diagnostic monitor, **not an FPS booster**.
- The CADisplayLink callback rate is only a run-loop/display callback proxy. It is not a guaranteed count of GTA V frames actually presented by Metal.
- It does not hook or modify GTA V's Metal renderer, graphics settings, resolution, game memory, ENB, SSR or MetalFX.
- It does not lower any graphics setting.
- A standalone `.dylib` will not load merely because it is copied onto the phone. The target app must be configured to load it, and the IPA must be packaged and signed appropriately. ESign does not inject an arbitrary dylib by itself.
- Do not expect this monitor alone to improve FPS or guarantee 20–30 FPS.

## Build

The GitHub Actions workflow builds the dylib and uploads universal, arm64 and arm64e outputs as an artifact.

## Next step

Use measurements from an actual GTA V session and profile the BlackPort renderer to identify the GPU, CPU, thermal, memory or frame-pacing bottleneck before implementing graphics hooks. Do not guess private function addresses or modify unknown render passes.
