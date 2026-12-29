# DEADLINE: SECTOR 09 — Native macOS Metal 3 Extraction Shooter

A pure native **Apple Silicon macOS** top-down 3D tactical extraction shooter built from the ground up in **Swift 6, Metal 3 (MSL + GPU Compute), CoreAudio (`AVAudioEngine`), Apple `GameController`, AppKit, and SwiftUI**—with zero browser, zero WebView, and zero Electron runtime.

Inspired by Alex Finn's top-down 3D extraction shooter showcase, reimagined natively for macOS with **Nano Banana 3** neo-noir graphic novel art plates driving stylistic transitions and a live **Noir-Crimson Overdrive** (*Kill Bill Vol. 1 — Crazy 88*) Metal 3 shader mode.

---

## Key Features & Cutting-Edge Native Tech

- **Direct Metal 3 PBR + Forward+ Pipeline** (`Sources/DeadlineCore/Metal/ShaderSource.swift`, `MetalRenderer.swift`):
  - **Dual Real-Time Shadow Maps**: `2048×2048` directional moonlight + `1024×1024` dynamic shadow-casting weapon-mounted tactical flashlight that sweeps across wet streets, barriers, vehicles, and enemies.
  - **Rain-Slicked Wet Asphalt & Puddle Reflections**: Cook-Torrance GGX PBR + clearcoat wet specular puddles with animated concentric raindrop ripple normals reflecting up to 32 simultaneous dynamic lights (sodium-vapor streetlamps, crimson/cyan neon, flashing SWAT strobes, extraction flares, and muzzle flashes).
  - **Metal 3 GPU Compute Shaders**: `compute_rain` (6,144 falling 3D rain streaks) and `compute_particles` (4,096 physics-driven arterial blood droplets, gibs, brass shell casings, ricochet sparks, and rising extraction flare smoke) simulated directly on the Apple Silicon GPU.
  - **HDR Bloom + ACES Filmic Tone Mapping + Live "Noir-Crimson Overdrive" Shader**: Smoothly crossfades live 3D gameplay between rain-slicked photorealistic night and stark graphic-novel monochrome ink with selective blazing crimson blood/neon, Sobel ink outlines, and tactical time dilation.
- **Nano Banana 3 Stylistic & Transitional Gameplay** (`Sources/DeadlineSector09/Views/TransitionPlateView.swift`):
  - Bespoke seamless PBR surface textures (`asphalt`, `concrete_wall`, `interior_floor`, `metal_industrial`) processed into Sobel normal & wet-puddle roughness maps.
  - Animated parallax + ink-slash graphic-novel transition plates triggered seamlessly across key gameplay beats: **Sector 09 Insertion**, **Kurogane Club Crazy 88 Breach**, **The Warden Boss Encounter**, **Extraction Confirmed**, and **Operator Flatlined (KIA)**.
  - Custom multi-resolution native macOS `.icns` application icon.
- **Complete Extraction Shooter Loop**:
  - **Sector 09 — Deadlock Avenue**: 4 enterable buildings with smooth roof cutaway (*Meridian Biotech Clinic*, *Kurogane Club // Crazy 88*, *Checkpoint Armory*, *Deadlock Reserve Vault*), jackknifed SWAT convoy, 4 decryptable lore terminals (*"What happened on Deadlock Avenue?"*), 10 loot containers, and 3 emerald-flare extraction zones.
  - **Gunplay, Crazy 88 Katana Deflect & Medical Trauma**: 5 firearms (`M4A1-S`, `MP7A2`, `SPAS-12`, `MK18 DMR`, `Kestrel .50 AE`), bouncing M67 frags, Katana Cleave (`V`/RMB) that **deflects incoming bullets** during the swing window, light/arterial bleeding with blood footprints, bandages, IFAK medkits, and V-88 Adrenaline stims.
  - **Native CoreAudio Synthesizer** (`SpatialAudioEngine.swift`) & **Apple `GameController`** support (DualSense / Xbox twin-stick + triggers alongside Keyboard & Mouse).
  - **Persistent macOS Progression**: Stash, Raid Backpack, Black Market Trader, 4 Hideout Upgrades, Contracts, and Lore saved natively to `~/Library/Application Support/DeadlineSector09/profile.json`.

---

## Build, Run & Test (macOS 14+ / Apple Silicon)

### 1. Run the Automated Simulation + Live Metal 3 GPU Verification Suite
Compiles all MSL shaders on your Mac's GPU, runs 7 simulation/persistence/combat/extraction tests, and renders live 1280×720 Photoreal + Noir-Crimson Metal 3 verification frames to `/tmp/`:
```bash
swift run DeadlineVerifier
```

### 2. Build & Package Native `DeadlineSector09.app`
Creates an optimized `arm64` release `.app` bundle with native `.icns` icon and bundled Nano Banana 3 art:
```bash
./scripts/bundle_macos_app.sh
open build/DeadlineSector09.app
```

### 3. Quick Dev Launch via SwiftPM
```bash
swift run DeadlineSector09
```

---

## Controls

| Input | Action |
| :--- | :--- |
| `WASD` + `Shift` | Move / Sprint |
| `Mouse` / `LMB` / `Scroll` | Aim / Shoot / Camera Zoom |
| `V` or `RMB` | Crazy 88 Katana Cleave (Deflects incoming bullets!) |
| `B` | Engage / Toggle **Noir-Crimson Overdrive** |
| `R` / `Q` / `F` / `G` | Reload / Swap Weapon / Shadow Flashlight / Frag Grenade |
| `4` / `5` / `6` | Bandage (Stop Bleed) / IFAK Medkit / V-88 Adrenaline Stim |
| `E` / `Tab` / `Esc` | Loot & Decrypt Lore / Backpack / Settings |
| `Cmd+F` | Native macOS Fullscreen |
| **DualSense / Xbox Controller** | Twin-stick Move/Aim, `RT` Shoot, `LT` Katana, `LB` Overdrive, `RB` Frag, `A` Loot, `X` Reload, `Y` Swap |
