# Neon Stick FPS — Game Mechanics Sheet

Since this game is built from an original user request with no existing binary or reference target, every numeric value is marked as **estimated** to deliver a crisp, responsive 3D arena deathmatch first-person shooter.

## 1. Movement & Physics
| Parameter | Value | Unit | Source |
| :--- | :--- | :--- | :--- |
| Walk Speed | 6.5 | m/s | estimated |
| Sprint Speed | 9.5 | m/s | estimated |
| Crouch Speed | 3.6 | m/s | estimated |
| Ground Acceleration | 42.0 | m/s² | estimated |
| Ground Friction | 36.0 | m/s² | estimated |
| Air Acceleration | 14.0 | m/s² | estimated |
| Air Control Factor | 0.35 | ratio | estimated |
| Jump Velocity | 6.4 | m/s | estimated |
| Jump Height | 1.48 | m | estimated |
| Gravity | 18.0 | m/s² | estimated |
| Standing Height | 1.8 | m | estimated |
| Crouch Height | 1.1 | m | estimated |
| Crouch Mode | hold | mode | estimated |

## 2. Camera & Controls
| Parameter | Value | Unit | Source |
| :--- | :--- | :--- | :--- |
| Field of View | 82.0 | deg | estimated |
| Rifle Sight Zoom | 1.5 | x | specified |
| Aim Down Sights FOV (1.5×) | 54.67 | deg | derived |
| Mouse Sensitivity | 0.0022 | rad/px | estimated |
| Pitch Min | -85.0 | deg | estimated |
| Pitch Max | 85.0 | deg | estimated |

### Key Bindings
- **Move Forward / Back / Strafe Left / Strafe Right**: `W` / `S` / `A` / `D` (or Arrow Keys)
- **Sprint**: `Shift` (hold)
- **Jump**: `Space`
- **Crouch**: `Ctrl` or `C` (hold)
- **Fire Rifle**: `Left Mouse Button` (or `F`)
- **Aim Down Sights (ADS)**: `Right Mouse Button`
- **Reload**: `R`
- **Spectate Mode Toggle**: `V` (while spectating: `LMB`/`RMB` or `Q`/`E` or `[`/`]` cycles followed fighter, `F` toggles Free-Fly Camera)
- **Scoreboard / Multiplayer Menu**: `Tab` / `M`
- **Host / Join / Add Bot Quick Keys**: `F5` (Host LAN port 7777), `F6` (Join 127.0.0.1:7777), `F7` (Add Bot), `F8` (Reset Match)

## 3. Weapon: Neon Pulse Rifle
| Parameter | Value | Unit | Source |
| :--- | :--- | :--- | :--- |
| Rifle Damage (Body) | 25 | hp | estimated |
| Rifle Headshot Multiplier | 1.6 | multiplier | estimated |
| Rifle Fire Rate | 8.0 | rounds/s | estimated |
| Rifle Magazine Size | 30 | rounds | estimated |
| Rifle Reserve Ammo | 120 | rounds | estimated |
| Rifle Reload Time | 1.6 | s | estimated |
| Rifle Base Spread | 0.45 | deg | estimated |
| Rifle ADS Spread | 0.12 | deg | estimated |
| Rifle Recoil Pitch | 0.65 | deg/shot | estimated |
| Rifle Range | 120.0 | m | estimated |

## 4. Health, Armour & Respawn
| Parameter | Value | Unit | Source |
| :--- | :--- | :--- | :--- |
| Max Health | 100 | hp | estimated |
| Starting Armour | 50 | ap | estimated |
| Max Armour | 100 | ap | estimated |
| Armour Absorption | 0.4 | ratio | estimated |
| Respawn Delay | 2.5 | s | estimated |
| Spawn Invulnerability | 1.2 | s | estimated |

## 5. Deathmatch Mode, Scoring & Timers
| Parameter | Value | Unit | Source |
| :--- | :--- | :--- | :--- |
| Game Mode | deathmatch | mode | estimated |
| Frag Limit | 15 | kills | estimated |
| Match Time Limit | 300 | s | estimated |
| Kill Score | 1 | point | estimated |
| Suicide Penalty | -1 | point | estimated |
| Default Network Port | 7777 | port | estimated |
| Max Players | 8 | players | estimated |

## 6. Computer Players (Neon Stick Bots)
| Parameter | Value | Unit | Source |
| :--- | :--- | :--- | :--- |
| Default Bot Count | 4 | bots | estimated |
| Bot Move Speed | 5.8 | m/s | estimated |
| Bot Reaction Time | 0.28 | s | estimated |
| Bot Aim Spread | 2.4 | deg | estimated |
| Bot Engage Range | 38.0 | m | estimated |
| Bot Strafe Interval | 1.4 | s | estimated |

## 7. Arena & Photorealistic Lighting
| Parameter | Value | Unit | Source |
| :--- | :--- | :--- | :--- |
| Arena Length | 36.0 | m | estimated |
| Arena Width | 28.0 | m | estimated |
| Arena Ceiling Height | 8.0 | m | estimated |
| Ceiling Neon Strip Count | 15 | lights | estimated |
| Neon Strip Emission Energy | 5.5 | multiplier | estimated |
| Floor Roughness | 0.16 | pbr | estimated |
| Floor Metallic | 0.35 | pbr | estimated |
