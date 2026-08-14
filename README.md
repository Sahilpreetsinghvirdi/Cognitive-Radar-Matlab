# Cognitive Radar System & Threat Interception Simulation (MATLAB)

An end-to-end cognitive radar and autonomous air-defense interception simulation in **MATLAB**. Features a live animated tactical PPI radar console, phased-array beamforming, matched-filter pulse compression, Range-Doppler processing, OS-CFAR target detection, cognitive waveform adaptation, and an automated surface-to-air interceptor missile system countering an evasive hostile drone.

---

## 🎯 Key Capabilities & Highlights

| Feature | Description |
| :--- | :--- |
| **Tactical PPI Console** | Real-time 360° rotating radar sweep with realistic phosphor decay trails and multi-target tracking. |
| **Hostile Drone Obstacle** | Inbound low-RCS combat drone (`HOSTILE-UAV`) performing evasive S-turns toward the defended base perimeter. |
| **Autonomous Interception** | Surface-to-Air Interceptor Missile (`INT-01`) utilizing **Proportional Navigation (PN)** lead guidance with real-time collision calculation, proximity fuse, and explosive blast shockwave effects. |
| **Cognitive Adaptation** | Dynamic Track-While-Scan (TWS) mode switching, energy dwell steering, sensitive threshold modulation, and waveform selection (Search Chirp vs. Threat Burst). |
| **Live Multi-Panel HUD** | Simultaneous PPI Scope, Range-Doppler signature heatmap, A-Scope range power profile with adaptive CFAR line, and Fire Control Intercept Telemetry HUD. |

---

## 📡 Radar Architecture & Parameters

```mermaid
graph TD
    A[Cognitive Waveform Engine] -->|LFM Chirp / High-Res Burst| B[Phased Array Transmitter 10 GHz]
    B -->|X-band EM Propagation| C[Airspace: Civilian Aircraft + Hostile Drone]
    C -->|Radar Echoes + Thermal Noise| D[8x8 Uniform Rectangular Array 64 Elements]
    D -->|True Time Delay Weights| E[Digital Beamformer]
    E -->|Matched Filter| F[Pulse Compression FFT]
    F -->|2D Windowed FFT| G[Range-Doppler Processing]
    G -->|Ordered-Statistics CFAR| H[Target Detection & Threat Classifier]
    H -->|Threat Geometry & Closing Velocity| I[Cognitive Resource Manager]
    I -->|Waveform / PRF / Dwell Feedback| A
    H -->|Lead Collision Triangle / LOS Rate| J[Fire Control & PN Missile Interceptor]
```

### Technical Specifications

- **Carrier Frequency ($f_c$):** $10.0\text{ GHz}$ (X-Band)
- **Peak Transmit Power ($P_t$):** $10\text{ kW}$
- **Phased Array Antenna:** $8 \times 8$ Uniform Rectangular Array (URA, 64 elements, $\lambda/2$ spacing)
- **Antenna Gain ($G_t$):** $52\text{ dBi}$
- **ADC Sampling Rate ($R_s$):** $2.0\text{ MHz}$
- **Chirp Bandwidth ($BW$):** $12.0\text{ MHz}$ (Range resolution: $\approx 12.5\text{ m}$)
- **Pulse Repetition Frequency ($PRF$):** $10\text{ kHz}$
- **Detection Algorithm:** 2D / 1D Ordered-Statistics Constant False Alarm Rate (OS-CFAR)
- **Interceptor Speed:** $420\text{ m/s}$ (Mach 1.3+) with $4.0\times$ PN guidance gain

---

## 🚀 How to Run

### 1. Interactive Live Radar & Drone Interception Console
Open MATLAB, navigate to the `Cognitive Radar` directory, and run:

```matlab
cognitive_radar_live
```

#### Controls:
- **`SPACEBAR` / Mouse Click:** Manually trigger missile interceptor launch at any time.
- **Auto-Defense Mode:** Interceptor will automatically launch when a hostile drone penetrates within the $16\text{ km}$ outer engagement envelope.
- **Close Window:** Safely terminates the animation loop and timer threads.

---

### 2. Static End-to-End Analysis Simulation
To run the full static Monte Carlo signal cube analysis and output diagnostic figures:

```matlab
cognitive_radar_simulation
```

This generates:
- Multi-channel radar signal cube ($N_{\text{fast}} \times N_{\text{slow}} \times N_{\text{ant}}$)
- 2D Range-Doppler contour map with CFAR detections
- Array beam pattern with azimuth/elevation cuts
- Range and velocity estimation error distributions

---

## 🖥️ Tactical Display Overview

```
+-------------------------------------------------------------------------------+
|                      PPI TACTICAL AIR SITUATION DISPLAY                       |
|                                                                               |
|      [000° N]                               Range-Doppler Signature Map       |
|         |                                  +--------------------------------+ |
|   \     |     /                            | (Live Doppler vs. Range Heat)  | |
|     \   |   /                              | Cyan (+) Civilian Detections   | |
|       \ | /                                | Red (★) Hostile Drone Spike    | |
| [270°]--+--[090° E]                        +--------------------------------+ |
|       / | \                                                                   |
|     /   |   \                              A-Scope (Range Power Profile)      |
|   /     |     \                            +--------------------------------+ |
|      [180° S]                              | Green: Echo Power (dB)         | |
|                                            | Red: Adaptive CFAR Threshold   | |
|   - 360° Rotating Sweep & Phosphor Decay   +--------------------------------+ |
|   - Green Squares: Civilian Air Tracks                                        |
|   - Flashing Red Star: Hostile Inbound UAV Fire Control & Interceptor HUD     |
|   - Cyan Diamond: Mach 1.3 Missile         +--------------------------------+ |
|   - Yellow Dashed: Predicted Intercept Lead| DIST-TO-TGT : 4,210 m          | |
|   - Expanding Ring: Detonation Splash Zone | TIME-TO-GO  : 3.8 s            | |
|                                            | KILL PROB   : 94 %             | |
|                                            | STATUS      : TERMINAL HOMING  | |
+-------------------------------------------------------------------------------+
```

---

## ⚔️ Interceptor Guidance: Proportional Navigation (PN)

The surface-to-air interceptor employs **True Proportional Navigation**:

$$\vec{a}_{\text{cmd}} = N \cdot V_c \cdot \dot{\lambda}_{\text{LOS}}$$

Where:
- $N = 4.0$ is the navigation constant.
- $V_c = -\dot{R}$ is the closing speed between interceptor and drone.
- $\dot{\lambda}_{\text{LOS}}$ is the Line-of-Sight rotation rate.

When the missile closes within the lethal proximity blast radius ($R_{\text{rel}} < 220\text{ m}$), a proximity detonation triggers with an expanding shockwave animation, neutralizing the threat.

---

## 📁 Repository Structure

```
Cognitive Radar/
├── cognitive_radar_live.m          # Live animated radar & drone interception system
├── cognitive_radar_simulation.m    # Static signal processing and evaluation script
├── cognitive_radar_results.png     # Static benchmark diagnostic figure
└── README.md                       # Complete documentation and system architecture
```

---

## 👨‍💻 Author
**Sahilpreet Singh Virdi**
GitHub: [@Sahilpreetsinghvirdi](https://github.com/Sahilpreetsinghvirdi)
