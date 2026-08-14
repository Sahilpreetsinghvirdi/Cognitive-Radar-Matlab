<div align="center">

# 🛰️ Cognitive Radar & Autonomous Threat Interception System
### *Real-Time Phased-Array Radar Processing, Cognitive Resource Allocation & Surface-to-Air Proportional Navigation Interception in MATLAB*

[![MATLAB](https://img.shields.io/badge/Platform-MATLAB%20R2020a+-blue.svg?logo=mathworks&logoColor=white)](https://www.mathworks.com/products/matlab.html)
[![Signal Processing](https://img.shields.io/badge/Domain-Signal%20Processing%20%26%20Radar-green.svg)](https://en.wikipedia.org/wiki/Radar_signal_characteristics)
[![License](https://img.shields.io/badge/License-MIT-amber.svg)](LICENSE)
[![Maintenance](https://img.shields.io/badge/Maintained%3F-Yes-emerald.svg)](https://github.com/Sahilpreetsinghvirdi/Cognitive-Radar-Matlab)
[![Author](https://img.shields.io/badge/Author-Sahilpreet%20Singh%20Virdi-cyan.svg)](https://github.com/Sahilpreetsinghvirdi)

[Overview](#-overview) • [Key Capabilities](#-key-capabilities) • [System Architecture](#-system-architecture) • [Mathematical Formulations](#-mathematical-formulations) • [Console Layout](#-tactical-console-layout) • [Quick Start](#-quick-start) • [Specifications](#-technical-specifications)

---

</div>

## 📌 Overview

**Cognitive-Radar-Matlab** is a comprehensive, military-grade radar signal processing and autonomous air-defense interception simulation developed in **MATLAB**. 

Unlike conventional static simulations, this framework features a **live, fully interactive Plan Position Indicator (PPI) tactical radar console** operating at ~12.5 FPS. It incorporates full physical-layer simulation — from **phased-array true-time-delay beamforming**, **matched-filter pulse compression**, and **2D Range-Doppler FFTs** to **Ordered-Statistics Constant False Alarm Rate (OS-CFAR)** detection, **cognitive closed-loop waveform adaptation**, and an autonomous **Mach 1.3+ Surface-to-Air Interceptor Missile (`INT-01`)** utilizing **Proportional Navigation (PN)** to neutralize evasive, low-RCS hostile drone threats.

```
                          ┌───────────────────────────┐
                          │  COGNITIVE RADAR SYSTEM   │
                          │   10 GHz Phased-Array     │
                          └─────────────┬─────────────┘
                                        │  X-Band LFM Chirps
                                        ▼
      [ AIRSPACE TARGETS ] ◄─────────────────────────► [ HOSTILE DRONE ]
      Civilian & Commercial                             Low-RCS Inbound (180 m/s)
               │                                                │
               │ Echoes + Clutter + Thermal Noise               │
               ▼                                                │
     ┌──────────────────┐                                       │
     │ DIGITAL RECEIVER │                                       │
     │ 8x8 Phased Array │                                       │
     └─────────┬────────┘                                       │
               │                                                │
               ▼                                                │
     ┌──────────────────┐                                       │
     │ SIGNAL PROCESSOR │                                       │
     │ • Matched Filter │                                       │
     │ • Range-Doppler  │                                       │
     │ • OS-CFAR Engine │                                       │
     └─────────┬────────┘                                       │
               │ Threat Acquisition                             │
               ▼                                                │
     ┌──────────────────┐        Telemetry & Lead Intercept     │
     │  COGNITIVE LOOP  ├──────────────────────────────────┐    │
     │ Waveform & Dwell │                                  │    │
     └──────────────────┘                                  ▼    ▼
                                                   ┌──────────────────┐
                                                   │  SAM INTERCEPTOR │
                                                   │   Mach 1.3+ PN   │
                                                   │ (Lethal Proximity)│
                                                   └──────────────────┘
```

---

## ✨ Key Capabilities

- **🖥️ Real-Time Animated PPI Display:** 
  - Dynamic 360° rotating radar sweep line with realistic multi-layer phosphor-decay afterglow.
  - Range rings (5 km to 20 km), 30° azimuth spokes, and a 6 km inner critical defense perimeter ring.
  - Multi-target tracking with color-coded classification tags and historical track trail vectors.

- **🛸 Evasive Hostile Drone Obstacle (`HOSTILE-UAV`):**
  - High-speed combat drone ($v = 180\text{ m/s} \approx 650\text{ km/h}$) with low radar cross-section ($\sigma = 2.5\text{ dBsm}$).
  - Executes sinusoidal evasive maneuvers and S-turns as it approaches the defended asset zone.

- **🚀 Autonomous Surface-to-Air Interception (`INT-01`):**
  - Mach 1.3+ ($420\text{ m/s}$) interceptor missile with **True Proportional Navigation (PN)** guidance ($N = 4.0$, max lateral acceleration $25G$).
  - Real-time **Predicted Intercept Point (PIP)** calculation and dynamic Time-To-Go ($TTG$) estimation.
  - Proximity detonation fuse ($R_{\text{rel}} < 220\text{ m}$) triggering an expanding blast shockwave animation.

- **🧠 Cognitive Closed-Loop Adaptation:**
  - **Surveillance Mode:** Transmits wide search chirps during routine airspace patrol.
  - **Threat Engagement Mode (TWS):** Upon hostile detection, the radar autonomously shifts energy dwell, sharpens CFAR threshold sensitivity, and switches to high-resolution pulse bursts while linking continuous tracking telemetry to the missile guidance datalink.

- **📊 Comprehensive Multi-Panel Telemetry:**
  - **Range-Doppler Heatmap:** Live 2D signature map separating stationary clutter, civilian air traffic, and high-Doppler threat spikes.
  - **A-Scope:** Oscilloscope-style fast-time power profile with dynamic CFAR threshold overlay.
  - **Fire Control HUD:** Real-time distance-to-target countdown, closing velocity ($V_c$), time-to-intercept, and Kill Probability ($P_k$).

---

## 📐 Mathematical Formulations

### 1. Radar Range Equation (Signal Power)
The peak power received from a target of Radar Cross Section (RCS) $\sigma$ at range $R$ is modeled as:

$$P_r = \frac{P_t \cdot G_t^2 \cdot \lambda^2 \cdot \sigma}{(4\pi)^3 \cdot R^4 \cdot L}$$

Where:
- $P_t = 10\text{ kW}$ (Peak Transmit Power)
- $G_t = 52\text{ dBi}$ (Array Directivity Gain)
- $\lambda = \frac{c}{f_c} = 0.02998\text{ m}$ (Wavelength at $10\text{ GHz}$)
- $R$ = Slant range from antenna to target

### 2. Linear Frequency Modulated (LFM) Chirp & Matched Filtering
The transmitted baseband waveform is:

$$s(t) = \text{rect}\left(\frac{t}{T_p}\right) \exp\left(j \pi \frac{B}{T_p} t^2\right)$$

Matched filtering is performed in the frequency domain for fast real-time convolution:

$$y[n] = \mathcal{F}^{-1} \left\{ \mathcal{F}\{x[n]\} \cdot H_{\text{MF}}(f) \right\}, \quad \text{where } H_{\text{MF}}(f) = S^*(f)$$

### 3. Ordered-Statistics CFAR (OS-CFAR)
To avoid target masking in dense multi-target environments, the detection threshold $T$ is computed from sorted reference cells:

$$x_{(1)} \le x_{(2)} \le \dots \le x_{(k)} \le \dots \le x_{(N)}$$

$$\text{Threshold} = \alpha_{\text{CFAR}} \cdot x_{(k)}, \quad \text{where } k = \lceil 0.80 \cdot N \rceil$$

### 4. Proportional Navigation (PN) Missile Guidance
The missile guidance computer generates lateral acceleration commands perpendicular to the instantaneous missile-target Line of Sight (LOS):

$$\vec{a}_{\text{cmd}} = N \cdot V_c \cdot \dot{\lambda}_{\text{LOS}}$$

Where:
- $N = 4.0$ is the navigation ratio.
- $V_c = -\frac{d R_{\text{rel}}}{dt}$ is the closing velocity.
- $\dot{\lambda}_{\text{LOS}} = \frac{r_x v_{y,\text{rel}} - r_y v_{x,\text{rel}}}{R_{\text{rel}}^2}$ is the LOS rotation rate.

---

## 🎛️ Tactical Console Layout

```
========================================================================================================
[ AIR DEFENSE COGNITIVE RADAR ]  SECTOR: NORTH-EAST  |  THREAT: ACTIVE  |  INTERCEPTOR: AUTO-DEFENSE
========================================================================================================

+------------------------------------------------------+-----------------------------------------------+
|                                                      |         RANGE-DOPPLER SIGNATURE MAP           |
|                PPI TACTICAL SCOPE                    |  +-----------------------------------------+  |
|                                                      |  |  (Live Doppler vs. Range Heatmap)       |  |
|                    [000° N]                          |  |  Hot Colormap / CFAR Detections         |  |
|                       |                              |  |  Cyan (+): Civilian Air Traffic         |  |
|            \          |          /                   |  |  Red (★): Hostile UAV Doppler Spike     |  |
|               \       |       /                      |  +-----------------------------------------+  |
|                  \    |    /                         +-----------------------+-----------------------+
|   [270° W] -----------+----------- [090° E]          |   A-SCOPE (RANGE)     |   FIRE CONTROL HUD    |
|                  /    |    \                         |  +-----------------+  |  +-----------------+  |
|               /       |       \                      |  | Green: Echo Pwr |  |  | MODE: TWS THREAT|  |
|            /          |          \                   |  | Red: CFAR Thresh|  |  | TARGET: HOSTILE |  |
|                    [180° S]                          |  | Red V: Drone Echo|  |  | RNG: 12.4 km    |  |
|                                                      |  +-----------------+  |  | TTG: 4.2 s      |  |
|  - Green Sweep with Phosphor Afterglow Decay         |  Power (dB) vs. Range |  | DIST: 2,150 m   |  |
|  - Squares: Tracked Civilian Aircraft                |  Profile with Noise   |  | P_k: 96 %       |  |
|  - Red Star: Hostile Inbound Combat Drone            |  Floor Identification |  | STATE: TERMINAL |  |
|  - Cyan Diamond: Mach 1.3 SAM Interceptor            |                       |  | [SPACE] FIRE    |  |
|  - Yellow Line: Predicted Intercept Point (PIP)      |                       |  +-----------------+  |
|  - Expanding Orange Shockwave: Target Kill Blast     |                       |                       |
+------------------------------------------------------+-----------------------+-----------------------+
```

---

## ⚡ Quick Start

### Prerequisites
- **MATLAB R2020a or later**
- *Signal Processing Toolbox* (recommended)

### Installation
Clone the repository and open the workspace in MATLAB:

```bash
git clone https://github.com/Sahilpreetsinghvirdi/Cognitive-Radar-Matlab.git
cd Cognitive-Radar-Matlab
```

### Running the Live Tactical Console
Inside the MATLAB command window, execute:

```matlab
cognitive_radar_live
```

#### Interactive Controls
| Key / Action | Function |
| :--- | :--- |
| **`SPACEBAR`** | Manually launch an interceptor missile immediately |
| **`Left Mouse Click`** | Manually launch an interceptor missile |
| **Automatic Mode** | Fire control auto-engages threat within $16.5\text{ km}$ envelope |
| **Close Figure** | Safely terminates animation loop and cleans up timers |

---

### Running the Static End-to-End Analysis
To execute the comprehensive static signal processing benchmark:

```matlab
cognitive_radar_simulation
```

Generates diagnostic figures detailing:
- True-time-delay phased array beam pattern (Azimuth / Elevation)
- Coherent pulse compression signal cube
- 2D OS-CFAR detection map and threshold evaluation
- Tracking residuals and range/velocity estimation error histograms

---

## ⚙️ Technical Specifications

| Parameter | Value | Description |
| :--- | :--- | :--- |
| **Operating Band** | X-Band ($10.0\text{ GHz}$) | Airborne and tactical air defense standard |
| **Wavelength ($\lambda$)** | $0.02998\text{ m}$ ($3.0\text{ cm}$) | High spatial resolution |
| **Phased Array** | $8 \times 8$ URA (64 Elements) | $\lambda/2$ element spacing |
| **Antenna Directivity** | $52\text{ dBi}$ | Narrow beam high-gain pencil beam |
| **Peak Power ($P_t$)** | $10\text{ kW}$ | Long-range tactical coverage |
| **Chirp Bandwidth ($BW$)** | $12\text{ MHz}$ | Range resolution $\Delta R \approx 12.5\text{ m}$ |
| **Pulse Width ($T_p$)** | $40\text{ \mu s}$ | Uncompressed pulse duration |
| **PRF** | $10\text{ kHz}$ | Unambiguous velocity $\pm 37.5\text{ m/s}$ |
| **Display Range** | $20.0\text{ km}$ | Tactical air surveillance perimeter |
| **Critical Defense Ring** | $6.0\text{ km}$ | Inner red alert defense perimeter |
| **Interceptor Speed** | $420\text{ m/s}$ (Mach 1.3+) | Surface-to-Air high-acceleration missile |
| **Guidance Law** | True Proportional Nav ($N=4.0$) | Optimal non-maneuvering and evasive interception |

---

## 📁 Repository Structure

```
Cognitive-Radar-Matlab/
├── cognitive_radar_live.m          # Real-time animated tactical radar & drone interception console
├── cognitive_radar_simulation.m    # Static signal processing and evaluation benchmark script
├── cognitive_radar_results.png     # Benchmark diagnostic and tracking error analysis figure
└── README.md                       # Comprehensive documentation and system manual
```

---

## 📜 License

This project is licensed under the **MIT License** — see the [LICENSE](LICENSE) file for details.

---

<div align="center">

**Developed with precision by [Sahilpreet Singh Virdi](https://github.com/Sahilpreetsinghvirdi)**  
*Contributions, feature requests, and discussions are welcome! If you find this simulation useful, please consider giving it a ⭐!*

</div>
