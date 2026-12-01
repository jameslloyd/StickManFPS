# StickManFPS — NEON STICK // DEATHMATCH

A 3D multiplayer first-person shooter built with **Godot 4.4** (Forward Plus) featuring glowing neon stick figures, AI bots, LAN multiplayer, and an arena with photorealistic lighting.

## Features

- **First-Person Arena Deathmatch**: Walk, sprint, crouch, jump, aim down sights (ADS), and reload with the Neon Pulse Rifle.
- **Glowing Neon Stick Figures**: Procedural stick-figure fighters with neon emission visuals.
- **AI Bots**: Built-in computer-controlled neon stick bots with strafing and combat AI.
- **LAN Multiplayer**: Host or join matches over UDP (default port `7777`, up to 8 players).
- **Spectator Mode**: Cycle through fighters or switch to a free-fly camera.

## Getting Started

### Prerequisites

- [Godot Engine 4.4+](https://godotengine.org/) (Forward Plus renderer)

### Running the Game

1. Clone the repository:
   ```bash
   git clone https://github.com/jameslloyd/StickManFPS.git
   cd StickManFPS
   ```
2. Open Godot 4.4 and import `app/project.godot`, or launch directly from the command line:
   ```bash
   godot --path app
   ```

## Controls

| Action | Input |
| :--- | :--- |
| Move | `W` / `A` / `S` / `D` or Arrow Keys |
| Sprint | `Shift` (hold) |
| Jump | `Space` |
| Crouch | `Ctrl` or `C` (hold) |
| Fire Rifle | `Left Mouse Button` or `F` |
| Aim Down Sights (ADS) | `Right Mouse Button` |
| Reload | `R` |
| Toggle Spectate Mode | `V` (`LMB`/`RMB`, `Q`/`E`, `[`/`]` to cycle; `F` for free-fly) |
| Scoreboard / Multiplayer Menu | `Tab` / `M` |
| Host LAN (`:7777`) / Join (`127.0.0.1:7777`) | `F5` / `F6` |
| Add Bot / Reset Match | `F7` / `F8` |

## Documentation

See [app/MECHANICS.md](app/MECHANICS.md) and [app/mechanics.json](app/mechanics.json) for full movement, weapon, health/armour, bot, and arena parameters.
