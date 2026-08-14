function cognitive_radar_live()
%COGNITIVE_RADAR_LIVE  Real-Time Animated Cognitive Radar & Drone Interception System
%   Launches a military-grade animated tactical radar console in MATLAB with:
%     - 360-degree rotating PPI sweep with phosphor-glow decay
%     - Hostile incoming drone threat (UAV-INTRUDER) with evasive trajectory
%     - Automated Surface-to-Air Interceptor Missile (INT-01) with Proportional Navigation
%     - Cognitive radar adaptation (threat-priority tracking, dynamic dwell & waveform switching)
%     - Real-time Range-Doppler map, A-Scope, and Fire Control Intercept Telemetry HUD
%     - High-explosive intercept detonation & neutralization blast animation
%
%   Controls:
%     - Press 'SPACE' or click to manually force-launch an interceptor missile.
%     - Close figure window to safely shutdown the radar.
%
%   Sahilpreet Singh Virdi

%% ================================================================
%% 1. RADAR & INTERCEPTOR SYSTEM PARAMETERS
%% ================================================================
c        = 2.998e8;           % Speed of light [m/s]
fc       = 10e9;              % Carrier frequency — X-band (10 GHz)
lambda   = c / fc;            % Wavelength [m] (0.03 m)
Rs       = 2e6;               % ADC sample rate [Hz]
PRF      = 10000;             % Pulse Repetition Frequency [Hz]
Npulse   = 32;                % Pulses per coherent processing interval
BW       = 12e6;              % Chirp bandwidth [Hz]
Tp       = 40e-6;             % Pulse width [s]
Pt       = 10e3;              % Peak transmit power [W] (10 kW)
Gt_dB    = 52;                % Phased array gain [dBi]
Gt_lin   = 10^(Gt_dB/10);
nfFloor  = -108;              % Noise floor [dBm]
NF_dB    = 4.5;               % Receiver noise figure [dB]
noisePwr = 10^((nfFloor + NF_dB - 30)/10);

maxRange  = 20000;            % Max radar display range [m] (20 km)
dangerRng = 6000;             % Inner defense alert perimeter [m]
Nfft_r    = 512;              % Range FFT bins
Nfft_d    = 32;               % Doppler FFT bins
rangeAxis = (0:Nfft_r-1)' * c / (2*Rs);
velAxis   = linspace(-lambda*PRF/4, lambda*PRF/4, Nfft_d);

beamwidth  = 9.0;             % 3-dB beamwidth [deg]
scanRate   = 6.5;             % Sweep rotation rate [deg/frame]
dt_frame   = 0.08;            % Animation frame time [s] (~12.5 FPS)
fadeTime   = 8.0;             % Phosphor decay lifetime [s]

fprintf('=================================================================\n');
fprintf('       COGNITIVE RADAR & THREAT INTERCEPTION SYSTEM (LIVE)      \n');
fprintf('=================================================================\n');
fprintf('  Carrier     : %.1f GHz (X-band) | Transmit Power: %.1f kW\n', fc/1e9, Pt/1e3);
fprintf('  Bandwidth   : %.1f MHz          | Pulse Width   : %.1f us\n', BW/1e6, Tp*1e6);
fprintf('  Max Range   : %.1f km           | Defense Zone  : %.1f km\n', maxRange/1000, dangerRng/1000);
fprintf('  Interception: Autonomous Surface-to-Air Proportional Nav (PN)\n');
fprintf('=================================================================\n\n');

%% ================================================================
%% 2. WAVEFORM LIBRARY
%% ================================================================
Nfast    = round(Tp * Rs);
t_fast   = (0:Nfast-1)' / Rs;
lfmChirp = exp(1j * pi * (BW/Tp) * t_fast.^2);

wfNames      = {'WIDE SEARCH CHIRP', 'HIGH-RES THREAT BURST', 'ENERGY LONG PULSE'};
currentWfIdx = 1;

% Pre-compute frequency-domain matched filter
refSig = zeros(Nfft_r, 1);
refSig(1:Nfast) = lfmChirp;
mfFreqResp = conj(fft(refSig, Nfft_r));

%% ================================================================
%% 3. TARGET SCENARIO & HOSTILE DRONE OBSTACLE
%% ================================================================
% Standard Civilian / Commercial Air Traffic (background targets)
tgt.x   = [ 11000;   6500;  -8500;   14000;  -4500];   % North [m]
tgt.y   = [  4000;  -6000;   8000;   -3500;   9000];   % East [m]
tgt.vx  = [   -15;     25;    -30;     -35;     12];   % North Vel [m/s]
tgt.vy  = [   -20;     15;     10;       8;    -22];   % East Vel [m/s]
tgt.rcs = [    20;     15;     22;      12;     18];   % dBsm
tgt.id  = {'AIR-101','COM-242','CARGO-7','MED-04','AIR-88'};
Ntgt    = numel(tgt.x);

% HOSTILE DRONE / OBSTACLE (Low-RCS Inbound Threat)
drone.active    = true;
drone.x         = 16500;            % Inbound North [m]
drone.y         = -11000;           % Inbound East [m]
drone.speed     = 180;              % Fast combat drone speed (~650 km/h) [m/s]
drone.heading   = 145;              % Heading towards radar base [deg CW from N]
drone.vx        = -drone.speed * cosd(drone.heading - 180);
drone.vy        = -drone.speed * sind(drone.heading - 180);
drone.rcs       = 2.5;              % Stealth drone small RCS [dBsm]
drone.id        = 'HOSTILE-UAV';
drone.threatLvl = 'CRITICAL';
drone.destroyed = false;
drone.respawnT  = 0;

% SURFACE-TO-AIR INTERCEPTOR MISSILE (INT-01)
interceptor.active    = false;
interceptor.x         = 0;          % Launch from radar origin [m]
interceptor.y         = 0;
interceptor.vx        = 0;
interceptor.vy        = 0;
interceptor.speed     = 420;        % Mach 1.3+ interceptor [m/s]
interceptor.N_pn      = 4.0;        % Proportional navigation guidance gain
interceptor.maxG      = 25 * 9.81;  % Max lateral acceleration (25G)
interceptor.status    = 'STANDBY';
interceptor.leadX     = nan;
interceptor.leadY     = nan;
interceptor.ttg       = nan;
interceptor.pk        = 0;
interceptor.trailX    = [];
interceptor.trailY    = [];

% Detonation Shockwave Animation Buffer
blast.active    = false;
blast.x         = 0;
blast.y         = 0;
blast.radius    = 0;
blast.maxRadius = 1400;
blast.alpha     = 1.0;

% Target & Drone History
maxHist = 350;
histX   = nan(maxHist, Ntgt);
histY   = nan(maxHist, Ntgt);
droneHistX = nan(maxHist, 1);
droneHistY = nan(maxHist, 1);
histPtr    = 1;

%% ================================================================
%% 4. BLIP & PHOSPHOR BUFFER
%% ================================================================
maxBlips = 7000;
blipAz   = zeros(maxBlips, 1);
blipRng  = zeros(maxBlips, 1);
blipSnr  = zeros(maxBlips, 1);
blipType = zeros(maxBlips, 1);      % 0=Normal, 1=Hostile, 2=Interceptor
blipTime = -1e6 * ones(maxBlips, 1);
blipPtr  = 1;

%% ================================================================
%% 5. SYSTEM STATE
%% ================================================================
scanAz        = 0;
frameNum      = 0;
simTime       = 0;
revCount      = 0;
totalDets     = 0;
droneTracked  = false;
droneTrackCnt = 0;
lastDroneRng  = 0;
lastDroneBrg  = 0;
lastDroneVel  = 0;
cogMode       = 'WIDE SURVEILLANCE';
cogReason     = 'Normal patrol scan active.';

%% ================================================================
%% 6. GUI SETUP (Military Tactical Dark HUD Theme)
%% ================================================================
screenSz = get(0, 'ScreenSize');
figW = min(1680, screenSz(3) - 60);
figH = min(960,  screenSz(4) - 60);
figX = max(20, (screenSz(3) - figW)/2);
figY = max(20, (screenSz(4) - figH)/2);

fig = figure('Name', 'COGNITIVE RADAR DEFENSE CONSOLE — Tactical Drone Interception', ...
    'NumberTitle', 'off', ...
    'Color', [0.015 0.025 0.035], ...
    'Position', [figX, figY, figW, figH], ...
    'MenuBar', 'none', ...
    'ToolBar', 'none', ...
    'KeyPressFcn', @keyPressCallback, ...
    'WindowButtonDownFcn', @mouseClickCallback);

% Top Tactical Header Banner
annotation(fig, 'textbox', [0.0 0.955 1.0 0.045], ...
    'String', '  [AIR DEFENSE COGNITIVE RADAR]   SECTOR: NORTH-EAST   |   THREAT STATUS: ACTIVE   |   INTERCEPTOR: AUTO-DEFENSE ARMED   |   SPACE/CLICK: MANUAL FIRE', ...
    'Color', [0.35 0.95 0.65], 'FontSize', 10.5, 'FontWeight', 'bold', ...
    'FontName', 'Consolas', 'EdgeColor', 'none', ...
    'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
    'BackgroundColor', [0.02 0.07 0.05]);

%% --- 6A. MAIN PPI SCOPE (Left) ---
axPPI = axes('Parent', fig, 'Position', [0.02 0.03 0.52 0.91]);
set(axPPI, 'Color', [0.005 0.018 0.010], ...
    'XColor', 'none', 'YColor', 'none', ...
    'DataAspectRatio', [1 1 1], ...
    'XLim', [-1.15 1.15]*maxRange, ...
    'YLim', [-1.15 1.15]*maxRange);
hold(axPPI, 'on');

title(axPPI, 'PPI TACTICAL AIR SITUATION DISPLAY', ...
    'Color', [0.20 0.90 0.40], 'FontSize', 13, ...
    'FontWeight', 'bold', 'FontName', 'Consolas');

% Range Rings & Danger Zone Ring
th = linspace(0, 2*pi, 360);
for rkm = [5 10 15 20]
    rr = rkm * 1000;
    plot(axPPI, rr*cos(th), rr*sin(th), '-', 'Color', [0.05 0.18 0.10], 'LineWidth', 0.6);
    text(axPPI, 300, rr + 350, sprintf('%d KM', rkm), ...
        'Color', [0.15 0.45 0.25], 'FontSize', 7.5, 'FontName', 'Consolas');
end

% Inner Red Alert Defense Perimeter
plot(axPPI, dangerRng*cos(th), dangerRng*sin(th), '--', ...
    'Color', [0.85 0.20 0.20], 'LineWidth', 1.0);
text(axPPI, 200, dangerRng - 400, 'CRITICAL DEFENSE PERIMETER (6KM)', ...
    'Color', [0.85 0.30 0.30], 'FontSize', 7.5, 'FontName', 'Consolas', 'FontWeight', 'bold');

% Azimuth Spoke Lines
for az = 0:30:330
    plot(axPPI, [0 maxRange*sind(az)], [0 maxRange*cosd(az)], ...
        '-', 'Color', [0.04 0.12 0.07], 'LineWidth', 0.4);
end

% Cardinal Angle Labels
cardLabels = {'N  000°','030°','060°','E  090°','120°','150°','S  180°','210°','240°','W  270°','300°','330°'};
cardAngs   = 0:30:330;
for ci = 1:numel(cardLabels)
    a = cardAngs(ci);
    tx = (maxRange + 1200) * sind(a);
    ty = (maxRange + 1200) * cosd(a);
    isCard = ismember(a, [0 90 180 270]);
    clr = [0.20 0.80 0.35];
    if ~isCard, clr = [0.15 0.45 0.25]; end
    text(axPPI, tx, ty, cardLabels{ci}, 'Color', clr, ...
        'FontSize', 8, 'FontWeight', 'bold', 'FontName', 'Consolas', ...
        'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle');
end

% Radar Station Icon (Center)
plot(axPPI, 0, 0, '^', 'Color', [0.3 0.9 0.4], 'MarkerFaceColor', [0.1 0.4 0.2], 'MarkerSize', 10);
text(axPPI, 300, -500, 'HQ-RADAR', 'Color', [0.3 0.9 0.4], 'FontSize', 7.5, 'FontName', 'Consolas');

% Trailing Afterglow & Active Beam Patches
hGlowFan = patch(axPPI, [0 0 0], [0 0 0], [0.03 0.25 0.08], ...
    'FaceAlpha', 0.08, 'EdgeColor', 'none');
hBeamFan = patch(axPPI, [0 0 0], [0 0 0], [0.08 0.55 0.18], ...
    'FaceAlpha', 0.22, 'EdgeColor', 'none');
hSweepLine = plot(axPPI, [0 0], [0 maxRange], '-', ...
    'Color', [0.25 1.0 0.45], 'LineWidth', 2.2);

% Blip Scatter Layers
hBlipsNorm   = scatter(axPPI, [], [], [], [0 1 0], 'filled');
hBlipsThreat = scatter(axPPI, [], [], [], [1 0.2 0.2], 'filled');

% Standard Target Markers & Trails
tgtColors = [
    0.30 0.85 0.40;
    0.30 0.65 1.00;
    0.95 0.65 0.20;
    0.40 0.90 0.95;
    0.80 0.45 0.95
];
hTrails = gobjects(Ntgt, 1);
hTgtMk  = gobjects(Ntgt, 1);
hTgtLbl = gobjects(Ntgt, 1);
for it = 1:Ntgt
    hTrails(it) = plot(axPPI, nan, nan, ':', 'Color', [tgtColors(it,:) 0.35], 'LineWidth', 1);
    hTgtMk(it)  = plot(axPPI, nan, nan, 's', 'Color', tgtColors(it,:), ...
        'MarkerFaceColor', tgtColors(it,:), 'MarkerSize', 6);
    hTgtLbl(it) = text(axPPI, nan, nan, tgt.id{it}, 'Color', tgtColors(it,:), ...
        'FontSize', 7.5, 'FontName', 'Consolas', 'FontWeight', 'bold');
end

% Hostile Drone Threat Graphics (Red Reticle + Prediction Lead Line)
hDroneTrail = plot(axPPI, nan, nan, '-.', 'Color', [1.0 0.25 0.25 0.6], 'LineWidth', 1.3);
hDroneMk    = plot(axPPI, nan, nan, 'p', 'Color', [1.0 0.15 0.15], ...
    'MarkerFaceColor', [1.0 0.2 0.2], 'MarkerSize', 11, 'LineWidth', 1.5);
hDroneRing  = plot(axPPI, nan, nan, 'o', 'Color', [1.0 0.2 0.2], 'MarkerSize', 18, 'LineWidth', 1.2);
hDroneLbl   = text(axPPI, nan, nan, '', 'Color', [1.0 0.3 0.3], ...
    'FontSize', 8.5, 'FontName', 'Consolas', 'FontWeight', 'bold');

% Interceptor Missile Graphics (Cyan Diamond + Thrust Plume Trail + Intercept Vector)
hIntTrail = plot(axPPI, nan, nan, '-', 'Color', [0.15 0.90 1.00 0.8], 'LineWidth', 2.0);
hIntMk    = plot(axPPI, nan, nan, 'd', 'Color', [0.10 0.95 1.00], ...
    'MarkerFaceColor', [0.20 1.00 1.00], 'MarkerSize', 9, 'LineWidth', 1.5);
hIntLead  = plot(axPPI, nan, nan, 'x--', 'Color', [1.0 0.9 0.2 0.7], 'LineWidth', 1.2);
hIntLbl   = text(axPPI, nan, nan, '', 'Color', [0.20 0.95 1.00], ...
    'FontSize', 8, 'FontName', 'Consolas', 'FontWeight', 'bold');

% Detonation Shockwave Ring
hBlastRing = plot(axPPI, nan, nan, '-', 'Color', [1.0 0.8 0.1], 'LineWidth', 3);
hBlastFill = patch(axPPI, [0 0], [0 0], [1.0 0.4 0.1], 'FaceAlpha', 0, 'EdgeColor', 'none');

%% --- 6B. RANGE-DOPPLER HEATMAP (Top Right) ---
axRD = axes('Parent', fig, 'Position', [0.57 0.54 0.41 0.39]);
set(axRD, 'Color', [0.02 0.02 0.04], ...
    'XColor', [0.45 0.60 0.70], 'YColor', [0.45 0.60 0.70], ...
    'GridColor', [0.15 0.20 0.30], 'FontName', 'Consolas', 'FontSize', 8);
rdInit = -85 * ones(Nfft_r, Nfft_d);
hRDImg = imagesc(axRD, velAxis, rangeAxis/1000, rdInit);
axis(axRD, 'xy');
colormap(axRD, hot);
caxis(axRD, [-80 0]);
ylim(axRD, [0 maxRange/1000]);
cb = colorbar(axRD);
cb.Color = [0.45 0.60 0.70];
cb.Label.String = 'SNR (dB)';
cb.Label.Color = [0.45 0.60 0.70];
title(axRD, 'COGNITIVE RANGE-DOPPLER SIGNATURE MAP', 'Color', [0.40 0.85 1.0], ...
    'FontSize', 10.5, 'FontWeight', 'bold', 'FontName', 'Consolas');
xlabel(axRD, 'Doppler Velocity (m/s)', 'Color', [0.5 0.65 0.75]);
ylabel(axRD, 'Slant Range (km)', 'Color', [0.5 0.65 0.75]);
hold(axRD, 'on');
hRDDetsNorm   = plot(axRD, nan, nan, 'c+', 'MarkerSize', 9, 'LineWidth', 1.8);
hRDDetsThreat = plot(axRD, nan, nan, 'rp', 'MarkerFaceColor', 'y', 'MarkerSize', 12, 'LineWidth', 1.8);

%% --- 6C. A-SCOPE / POWER RETURN (Bottom Middle) ---
axAS = axes('Parent', fig, 'Position', [0.57 0.06 0.20 0.40]);
set(axAS, 'Color', [0.015 0.025 0.035], ...
    'XColor', [0.45 0.60 0.70], 'YColor', [0.45 0.60 0.70], ...
    'GridColor', [0.10 0.20 0.25], 'GridAlpha', 0.6, ...
    'FontName', 'Consolas', 'FontSize', 7.5);
hold(axAS, 'on'); grid(axAS, 'on');
xlim(axAS, [0 maxRange/1000]);
ylim(axAS, [-75 25]);
hASig = plot(axAS, rangeAxis/1000, -75*ones(Nfft_r,1), '-', ...
    'Color', [0.20 0.95 0.45], 'LineWidth', 1.3);
hAThr = plot(axAS, rangeAxis/1000, -75*ones(Nfft_r,1), '--', ...
    'Color', [1.0 0.35 0.30], 'LineWidth', 1.0);
hADroneEcho = plot(axAS, nan, nan, 'rv', 'MarkerFaceColor', 'r', 'MarkerSize', 8);
title(axAS, 'A-SCOPE (RANGE PROFILE)', 'Color', [0.40 0.85 1.0], ...
    'FontSize', 9.5, 'FontWeight', 'bold', 'FontName', 'Consolas');
xlabel(axAS, 'Range (km)'); ylabel(axAS, 'Power (dB)');
legend(axAS, {'Echo Signal', 'Adaptive CFAR', 'Hostile Drone'}, ...
    'TextColor', [0.6 0.7 0.8], 'Color', [0.02 0.04 0.06], ...
    'EdgeColor', [0.15 0.25 0.35], 'FontSize', 6.5, 'Location', 'northeast');

%% --- 6D. FIRE CONTROL & INTERCEPTION TELEMETRY HUD (Bottom Right) ---
axHUD = axes('Parent', fig, 'Position', [0.785 0.06 0.195 0.40]);
set(axHUD, 'Color', [0.015 0.030 0.040], ...
    'XTick', [], 'YTick', [], 'Box', 'on', ...
    'XColor', [0.15 0.35 0.45], 'YColor', [0.15 0.35 0.45], ...
    'XLim', [0 1], 'YLim', [0 1]);
title(axHUD, 'INTERCEPTOR FIRE CONTROL HUD', 'Color', [1.0 0.80 0.20], ...
    'FontSize', 9.5, 'FontWeight', 'bold', 'FontName', 'Consolas');

hudLines = {
    '=== RADAR COGNITIVE STATUS ==='      % 1
    'MODE    : WIDE SURVEILLANCE'          % 2
    'WAVEFORM: WIDE SEARCH CHIRP'          % 3
    'SWEEP   : 000.0 deg | REV: 0'         % 4
    '------------------------------'      % 5
    '=== THREAT ACQUISITION ==='           % 6
    'TARGET  : UAV-INTRUDER [HOSTILE]'     % 7
    'RANGE   : 18.5 km | BRG: 145.0°'      % 8
    'VELOCITY: -180 m/s (CLOSING)'         % 9
    'THREAT  : STANDBY'                    % 10
    '------------------------------'      % 11
    '=== INTERCEPTOR (INT-01) ==='         % 12
    'STATE   : READY ON LAUNCHER'          % 13
    'MISSILE : MACH 1.3 | PN GAIN 4.0'     % 14
    'GUIDANCE: PROPORTIONAL NAV'           % 15
    'DIST-TO-TGT : ---- m'                 % 16
    'TIME-TO-GO  : --.- s'                 % 17
    'KILL PROB   : -- %'                   % 18
    '------------------------------'      % 19
    '[SPACE / CLICK] MANUAL LAUNCH'        % 20
};

hHUD = gobjects(numel(hudLines), 1);
for hi = 1:numel(hudLines)
    yp = 0.97 - (hi-1)*0.048;
    clr = [0.35 0.85 0.55];
    if ismember(hi, [1 6 12])
        clr = [1.00 0.78 0.20];  % Section Headers
    elseif hi == 7 || hi == 10
        clr = [1.00 0.35 0.35];  % Threat info
    elseif ismember(hi, [13 16 17 18])
        clr = [0.25 0.90 1.00];  % Interceptor dynamic
    elseif ismember(hi, [5 11 19])
        clr = [0.15 0.25 0.35];  % Separators
    elseif hi == 20
        clr = [0.95 0.95 0.40];  % Action prompt
    end
    hHUD(hi) = text(axHUD, 0.03, yp, hudLines{hi}, ...
        'Color', clr, 'FontSize', 6.8, 'FontName', 'Consolas', ...
        'VerticalAlignment', 'top', 'Interpreter', 'none');
end

drawnow;

%% ================================================================
%% 7. PRE-COMPUTED WINDOWS
%% ================================================================
winR = hamming(Nfft_r); winR = winR / sum(winR);
winD = hamming(Npulse)'; winD = winD / sum(winD);

%% ================================================================
%% 8. ANIMATION TIMER
%% ================================================================
tmr = timer('ExecutionMode', 'fixedRate', ...
    'Period', dt_frame, ...
    'TimerFcn', @(~,~) radarCycle(), ...
    'ErrorFcn', @(~,e) fprintf('Timer notice: %s\n', e.Data.message));

set(fig, 'CloseRequestFcn', @(~,~) safeShutdown());
start(tmr);
fprintf('  Radar & Defense System ACTIVE. Press SPACE in figure to launch missile.\n\n');

%% ================================================================
%% MAIN RADAR CYCLE (Called @ ~12.5 Hz)
%% ================================================================
    function radarCycle()
        if ~isvalid(fig), return; end
        
        frameNum = frameNum + 1;
        simTime  = frameNum * dt_frame;

        % -------------------------------------------------------------
        % A. ADVANCE SCAN BEAM
        % -------------------------------------------------------------
        prevAz = scanAz;
        scanAz = mod(scanAz + scanRate, 360);
        if scanAz < prevAz
            revCount = revCount + 1;
        end

        % -------------------------------------------------------------
        % B. UPDATE BACKGROUND CIVILIAN TARGETS
        % -------------------------------------------------------------
        for it = 1:Ntgt
            tgt.x(it) = tgt.x(it) + tgt.vx(it) * dt_frame;
            tgt.y(it) = tgt.y(it) + tgt.vy(it) * dt_frame;
            if sqrt(tgt.x(it)^2 + tgt.y(it)^2) > maxRange * 1.3
                tgt.x(it) = -tgt.x(it) * 0.6;
                tgt.y(it) = -tgt.y(it) * 0.6;
            end
        end
        hi = mod(histPtr - 1, maxHist) + 1;
        histX(hi, :) = tgt.y';
        histY(hi, :) = tgt.x';

        % -------------------------------------------------------------
        % C. UPDATE HOSTILE DRONE (OBSTACLE / THREAT)
        % -------------------------------------------------------------
        if drone.active && ~drone.destroyed
            % Inbound motion with evasive weaving
            evasiveWeave = 18 * sin(2*pi*simTime * 0.25);
            currentDroneHdg = drone.heading + evasiveWeave;
            drone.vx = -drone.speed * cosd(currentDroneHdg - 180);
            drone.vy = -drone.speed * sind(currentDroneHdg - 180);

            drone.x = drone.x + drone.vx * dt_frame;
            drone.y = drone.y + drone.vy * dt_frame;
            droneHistX(hi) = drone.y;
            droneHistY(hi) = drone.x;

            droneRng = sqrt(drone.x^2 + drone.y^2);
            droneBrg = mod(atan2d(drone.y, drone.x), 360);

            % If drone penetrates base without interception -> reset
            if droneRng < 800
                drone.destroyed = true;
                drone.respawnT  = simTime + 3.0;
                triggerBlast(drone.x, drone.y);
            end
        else
            % Respawn drone after neutralization for continuous live simulation
            if simTime > drone.respawnT
                drone.destroyed = false;
                drone.active    = true;
                % Spawn at random outer perimeter position
                spawnAngle      = randi([30, 150]);
                drone.x         = (maxRange * 0.90) * cosd(spawnAngle);
                drone.y         = -(maxRange * 0.90) * sind(spawnAngle);
                drone.heading   = mod(atan2d(-drone.y, -drone.x), 360);
                droneHistX(:)   = nan;
                droneHistY(:)   = nan;
                interceptor.active = false;
                interceptor.status = 'STANDBY';
            end
            droneRng = nan; droneBrg = nan;
        end

        histPtr = histPtr + 1;

        % -------------------------------------------------------------
        % D. RADAR BEAM CONE & GEOMETRY
        % -------------------------------------------------------------
        tgtBrg = mod(atan2d(tgt.y, tgt.x), 360);
        tgtRng = sqrt(tgt.x.^2 + tgt.y.^2);
        azDiff = abs(mod(tgtBrg - scanAz + 180, 360) - 180);
        inBeam = (azDiff < beamwidth/2) & (tgtRng < maxRange);

        % Check if drone is painted by current beam
        droneInBeam = false;
        if drone.active && ~drone.destroyed
            dAzDiff = abs(mod(droneBrg - scanAz + 180, 360) - 180);
            droneInBeam = (dAzDiff < beamwidth/2) && (droneRng < maxRange);
            if droneInBeam
                droneTracked  = true;
                droneTrackCnt = 15;   % Keep track state for several frames
                lastDroneRng  = droneRng;
                lastDroneBrg  = droneBrg;
                lastDroneVel  = (drone.x*drone.vx + drone.y*drone.vy) / droneRng;
            end
        end
        if droneTrackCnt > 0
            droneTrackCnt = droneTrackCnt - 1;
        else
            droneTracked = false;
        end

        % -------------------------------------------------------------
        % E. COGNITIVE RADAR ADAPTATION (Threat Priority Loop)
        % -------------------------------------------------------------
        if droneTracked && ~drone.destroyed
            % Target acquisition of hostile drone -> shift to high-res priority mode
            cogMode       = 'THREAT ENGAGEMENT (TWS)';
            currentWfIdx  = 2;   % HIGH-RES THREAT BURST
            cfarAlphaMult = 0.85; % Sensitive detection threshold
            cogReason     = sprintf('Hostile Drone Lock at %.1f km! Directing energy & guidance link.', lastDroneRng/1000);

            % AUTO-LAUNCH INTERCEPTOR if threat enters 16 km engagement envelope
            if ~interceptor.active && lastDroneRng < 16500 && ~drone.destroyed
                launchInterceptor();
            end
        else
            cogMode       = 'WIDE SURVEILLANCE';
            currentWfIdx  = 1;   % WIDE SEARCH CHIRP
            cfarAlphaMult = 1.05;
            cogReason     = 'Routine perimeter scan. All airspace normal.';
        end

        % -------------------------------------------------------------
        % F. INTERCEPTOR GUIDANCE (Proportional Navigation - PN)
        % -------------------------------------------------------------
        if interceptor.active
            updateInterceptorGuidance();
        end

        % -------------------------------------------------------------
        % G. RADAR SIGNAL SYNTHESIS & PULSE COMPRESSION
        % -------------------------------------------------------------
        rxSig = zeros(Nfft_r, Npulse);
        for ip = 1:Npulse
            rxSig(:, ip) = sqrt(noisePwr) * (randn(Nfft_r, 1) + 1j*randn(Nfft_r, 1)) / sqrt(2);

            % Standard targets in beam
            for it = 1:Ntgt
                if ~inBeam(it), continue; end
                r = tgtRng(it);
                rcs_lin = 10^(tgt.rcs(it)/10);
                rx_amp = sqrt(Pt * Gt_lin * lambda^2 * rcs_lin / ((4*pi)^3 * r^4));
                vr = (tgt.x(it)*tgt.vx(it) + tgt.y(it)*tgt.vy(it)) / r;
                dSamp = round(2 * r / c * Rs);
                dopPhs = exp(1j * 2*pi * (2*vr/lambda) * (ip-1)/PRF);
                if dSamp >= 0 && dSamp < Nfft_r - 10
                    nS = min(Nfast, Nfft_r - dSamp);
                    rxSig(dSamp+1:dSamp+nS, ip) = rxSig(dSamp+1:dSamp+nS, ip) + ...
                        rx_amp * lfmChirp(1:nS) * dopPhs;
                end
            end

            % Hostile Drone Return (Low-RCS with distinct Doppler signature)
            if droneInBeam && ~drone.destroyed
                r_d = droneRng;
                rcs_d = 10^(drone.rcs/10);
                rx_amp_d = sqrt(Pt * Gt_lin * lambda^2 * rcs_d / ((4*pi)^3 * r_d^4));
                vr_d = (drone.x*drone.vx + drone.y*drone.vy) / r_d;
                dSamp_d = round(2 * r_d / c * Rs);
                dopPhs_d = exp(1j * 2*pi * (2*vr_d/lambda) * (ip-1)/PRF);
                if dSamp_d >= 0 && dSamp_d < Nfft_r - 10
                    nS = min(Nfast, Nfft_r - dSamp_d);
                    rxSig(dSamp_d+1:dSamp_d+nS, ip) = rxSig(dSamp_d+1:dSamp_d+nS, ip) + ...
                        rx_amp_d * 2.5 * lfmChirp(1:nS) * dopPhs_d;
                end
            end
        end

        % Matched Filter (Pulse Compression)
        rxComp = zeros(Nfft_r, Npulse);
        for ip = 1:Npulse
            rxComp(:, ip) = ifft(fft(rxSig(:, ip)) .* mfFreqResp);
        end

        % Range-Doppler 2D FFT
        rangeFFT = fft(rxComp, Nfft_r, 1) .* winR;
        rdMap    = fftshift(fft(rangeFFT .* winD, Nfft_d, 2), 2);
        rdMag    = abs(rdMap);
        rdLog    = 20*log10(rdMag + eps);

        % CFAR Detection along integrated range profile
        rangeProf    = mean(rdMag, 2);
        rangeProfLog = 20*log10(rangeProf + eps);
        Ntr = 12; Ng = 4;
        threshold = -95 * ones(Nfft_r, 1);
        normDets  = [];
        threatDet = [];

        for ir = (Ntr+Ng+1):(Nfft_r-Ntr-Ng)
            tCells = [rangeProf(ir-Ntr-Ng : ir-Ng-1); rangeProf(ir+Ng+1 : ir+Ng+Ntr)];
            srt    = sort(tCells);
            T      = srt(ceil(0.80 * length(srt)));
            Nc     = length(tCells);
            alpha  = Nc * (1e-6^(-1/Nc) - 1) * cfarAlphaMult;
            thr    = alpha * T;
            threshold(ir) = 20*log10(thr + eps);

            if rangeProf(ir) > thr
                detR = rangeAxis(ir);
                if detR > maxRange, continue; end
                [~, dBin] = max(rdMag(ir, :));
                detV = velAxis(dBin);
                detSNR = rangeProfLog(ir) - threshold(ir);

                % Distinguish threat detection
                isThreatBin = (droneInBeam && abs(detR - droneRng) < 500);
                if isThreatBin
                    threatDet = [threatDet; detR, detV, detSNR]; %#ok<AGROW>
                    blipTypeVal = 1;
                else
                    normDets = [normDets; detR, detV, detSNR]; %#ok<AGROW>
                    blipTypeVal = 0;
                end

                blipAz(blipPtr)   = scanAz;
                blipRng(blipPtr)  = detR;
                blipSnr(blipPtr)  = max(detSNR, 1);
                blipType(blipPtr) = blipTypeVal;
                blipTime(blipPtr) = simTime;
                blipPtr = mod(blipPtr, maxBlips) + 1;
                totalDets = totalDets + 1;
            end
        end

        % -------------------------------------------------------------
        % H. UPDATE PPI DISPLAY & RADAR VISUALS
        % -------------------------------------------------------------
        % Sweep beam & fans
        sx = maxRange * sind(scanAz); sy = maxRange * cosd(scanAz);
        set(hSweepLine, 'XData', [0 sx], 'YData', [0 sy]);

        arcB = linspace(scanAz - beamwidth/2, scanAz + beamwidth/2, 16);
        set(hBeamFan, 'XData', [0, maxRange*sind(arcB), 0], 'YData', [0, maxRange*cosd(arcB), 0]);

        arcG = linspace(scanAz - 38, scanAz - beamwidth/2, 28);
        set(hGlowFan, 'XData', [0, maxRange*sind(arcG), 0], 'YData', [0, maxRange*cosd(arcG), 0]);

        % Phosphor Fading Blips (Green for Normal, Red for Hostile)
        ages  = simTime - blipTime;
        alive = (ages >= 0) & (ages < fadeTime);
        if any(alive)
            aAz   = blipAz(alive);
            aRng  = blipRng(alive);
            aAge  = ages(alive);
            aType = blipType(alive);

            bx = aRng .* sind(aAz);
            by = aRng .* cosd(aAz);
            fade = max(0, 1 - aAge / fadeTime);

            % Normal blips
            maskN = (aType == 0);
            if any(maskN)
                clrsN = zeros(sum(maskN), 3);
                clrsN(:, 2) = fade(maskN);
                clrsN(:, 1) = 0.15 * fade(maskN);
                set(hBlipsNorm, 'XData', bx(maskN), 'YData', by(maskN), ...
                    'SizeData', 5 + 30*fade(maskN), 'CData', clrsN);
            else
                set(hBlipsNorm, 'XData', [], 'YData', []);
            end

            % Hostile drone blips (flashing red-amber)
            maskT = (aType == 1);
            if any(maskT)
                clrsT = zeros(sum(maskT), 3);
                clrsT(:, 1) = fade(maskT);
                clrsT(:, 2) = 0.25 * fade(maskT);
                set(hBlipsThreat, 'XData', bx(maskT), 'YData', by(maskT), ...
                    'SizeData', 14 + 50*fade(maskT), 'CData', clrsT);
            else
                set(hBlipsThreat, 'XData', [], 'YData', []);
            end
        else
            set(hBlipsNorm, 'XData', [], 'YData', []);
            set(hBlipsThreat, 'XData', [], 'YData', []);
        end

        % Standard target markers & history trails
        for it = 1:Ntgt
            set(hTgtMk(it), 'XData', tgt.y(it), 'YData', tgt.x(it));
            set(hTgtLbl(it), 'Position', [tgt.y(it) + 350, tgt.x(it) + 350, 0]);
        end
        nH = min(histPtr - 1, maxHist);
        if nH > 3
            idxOrd = 1:nH;
            for it = 1:Ntgt
                set(hTrails(it), 'XData', histX(idxOrd, it), 'YData', histY(idxOrd, it));
            end
        end

        % Hostile Drone Graphics
        if drone.active && ~drone.destroyed
            set(hDroneMk, 'XData', drone.y, 'YData', drone.x);
            set(hDroneRing, 'XData', drone.y, 'YData', drone.x);
            set(hDroneLbl, 'Position', [drone.y + 500, drone.x + 500, 0], ...
                'String', sprintf('! %s [%.1fkm]', drone.id, droneRng/1000));
            set(hDroneTrail, 'XData', droneHistX(1:nH), 'YData', droneHistY(1:nH));
        else
            set(hDroneMk, 'XData', nan, 'YData', nan);
            set(hDroneRing, 'XData', nan, 'YData', nan);
            set(hDroneLbl, 'String', '');
            set(hDroneTrail, 'XData', nan, 'YData', nan);
        end

        % Interceptor Missile Graphics
        if interceptor.active
            set(hIntMk, 'XData', interceptor.y, 'YData', interceptor.x);
            set(hIntLbl, 'Position', [interceptor.y + 400, interceptor.x - 500, 0], ...
                'String', sprintf('INT-01 [TTG: %.1fs]', interceptor.ttg));
            set(hIntTrail, 'XData', interceptor.trailY, 'YData', interceptor.trailX);
            set(hIntLead, 'XData', [interceptor.y, interceptor.leadY], ...
                'YData', [interceptor.x, interceptor.leadX]);
        else
            set(hIntMk, 'XData', nan, 'YData', nan);
            set(hIntLbl, 'String', '');
            set(hIntTrail, 'XData', nan, 'YData', nan);
            set(hIntLead, 'XData', nan, 'YData', nan);
        end

        % Blast Animation Update
        if blast.active
            blast.radius = blast.radius + 120;
            blast.alpha  = max(0, 1 - blast.radius / blast.maxRadius);
            if blast.alpha <= 0.05
                blast.active = false;
                set(hBlastRing, 'XData', nan, 'YData', nan);
                set(hBlastFill, 'XData', [0 0], 'YData', [0 0], 'FaceAlpha', 0);
            else
                bxArc = blast.y + blast.radius * sin(th);
                byArc = blast.x + blast.radius * cos(th);
                set(hBlastRing, 'XData', bxArc, 'YData', byArc, ...
                    'Color', [1.0, 0.8*blast.alpha, 0.2*blast.alpha]);
                set(hBlastFill, 'XData', bxArc, 'YData', byArc, ...
                    'FaceAlpha', 0.25 * blast.alpha);
            end
        end

        % -------------------------------------------------------------
        % I. UPDATE RANGE-DOPPLER & A-SCOPE
        % -------------------------------------------------------------
        set(hRDImg, 'CData', rdLog);
        pkRD = max(rdLog(:));
        if isfinite(pkRD), caxis(axRD, [pkRD - 50, pkRD + 3]); end

        if ~isempty(normDets)
            set(hRDDetsNorm, 'XData', normDets(:,2), 'YData', normDets(:,1)/1000);
        else
            set(hRDDetsNorm, 'XData', nan, 'YData', nan);
        end
        if ~isempty(threatDet)
            set(hRDDetsThreat, 'XData', threatDet(:,2), 'YData', threatDet(:,1)/1000);
        else
            set(hRDDetsThreat, 'XData', nan, 'YData', nan);
        end

        set(hASig, 'YData', rangeProfLog);
        set(hAThr, 'YData', threshold);
        if droneInBeam && ~drone.destroyed
            set(hADroneEcho, 'XData', droneRng/1000, 'YData', max(rangeProfLog));
        else
            set(hADroneEcho, 'XData', nan, 'YData', nan);
        end

        % -------------------------------------------------------------
        % J. UPDATE FIRE CONTROL HUD
        % -------------------------------------------------------------
        set(hHUD(2), 'String', sprintf('MODE    : %s', cogMode));
        set(hHUD(3), 'String', sprintf('WAVEFORM: %s', wfNames{currentWfIdx}));
        set(hHUD(4), 'String', sprintf('SWEEP   : %05.1f° | REV: %d', scanAz, revCount));

        if drone.active && ~drone.destroyed
            set(hHUD(7), 'String', sprintf('TARGET  : %s [%s]', drone.id, drone.threatLvl));
            set(hHUD(8), 'String', sprintf('RANGE   : %5.1f km | BRG: %05.1f°', droneRng/1000, droneBrg));
            vrClosing = (drone.x*drone.vx + drone.y*drone.vy) / droneRng;
            set(hHUD(9), 'String', sprintf('CLOSING : %+5.0f m/s (%d km/h)', vrClosing, round(drone.speed*3.6)));
            if droneRng < dangerRng
                set(hHUD(10), 'String', 'STATUS  : ** IN DEFENSE ZONE **', 'Color', [1.0 0.2 0.2]);
            else
                set(hHUD(10), 'String', 'STATUS  : INBOUND THREAT LOCKED', 'Color', [1.0 0.6 0.2]);
            end
        else
            set(hHUD(7), 'String', 'TARGET  : AIRSPACE CLEAR');
            set(hHUD(8), 'String', 'RANGE   : ---- km | BRG: ---.-°');
            set(hHUD(9), 'String', 'CLOSING : ---- m/s');
            set(hHUD(10), 'String', 'STATUS  : STANDBY (PATROL)', 'Color', [0.3 0.8 0.5]);
        end

        if interceptor.active
            set(hHUD(13), 'String', sprintf('STATE   : %s', interceptor.status), 'Color', [0.2 1.0 0.8]);
            dToTgt = sqrt((interceptor.x - drone.x)^2 + (interceptor.y - drone.y)^2);
            set(hHUD(16), 'String', sprintf('DIST-TO-TGT : %5.0f m', dToTgt));
            set(hHUD(17), 'String', sprintf('TIME-TO-GO  : %4.1f s', interceptor.ttg));
            set(hHUD(18), 'String', sprintf('KILL PROB   : %2.0f %%', interceptor.pk));
        else
            set(hHUD(13), 'String', 'STATE   : READY ON LAUNCHER', 'Color', [0.4 0.7 0.9]);
            set(hHUD(16), 'String', 'DIST-TO-TGT : ---- m');
            set(hHUD(17), 'String', 'TIME-TO-GO  : --.- s');
            set(hHUD(18), 'String', 'KILL PROB   : -- %');
        end

        drawnow limitrate;
    end

%% ================================================================
%% INTERCEPTOR LAUNCH & GUIDANCE LOGIC
%% ================================================================
    function launchInterceptor()
        if interceptor.active || drone.destroyed || ~drone.active, return; end
        
        interceptor.active  = true;
        interceptor.x       = 0;
        interceptor.y       = 0;
        interceptor.trailX  = 0;
        interceptor.trailY  = 0;
        interceptor.status  = 'LAUNCHED — BOOST PHASE';
        
        % Initial lead launch angle aimed towards predicted collision point
        R_vec = [drone.x; drone.y];
        V_tgt = [drone.vx; drone.vy];
        t_est = norm(R_vec) / (interceptor.speed + norm(V_tgt)*0.5);
        predX = drone.x + drone.vx * t_est;
        predY = drone.y + drone.vy * t_est;
        
        initHdg = atan2d(predY, predX);
        interceptor.vx = interceptor.speed * cosd(initHdg);
        interceptor.vy = interceptor.speed * sind(initHdg);
        
        fprintf('>>> [FIRE CONTROL] INTERCEPTOR MISSILE LAUNCHED! Engaging %s at R=%.1f km\n', ...
            drone.id, sqrt(drone.x^2+drone.y^2)/1000);
    end

    function updateInterceptorGuidance()
        if drone.destroyed || ~drone.active
            interceptor.active = false;
            interceptor.status = 'TARGET NEUTRALIZED';
            return;
        end

        % Relative kinematics (Missile -> Target)
        rx = drone.x - interceptor.x;
        ry = drone.y - interceptor.y;
        R_rel = sqrt(rx^2 + ry^2);
        
        % Closing velocity vector
        vx_rel = drone.vx - interceptor.vx;
        vy_rel = drone.vy - interceptor.vy;
        
        % Line-of-Sight (LOS) angle and rate
        lambda_los = atan2(ry, rx);
        los_rate   = (rx * vy_rel - ry * vx_rel) / (R_rel^2 + eps);
        closing_vel = -(rx * vx_rel + ry * vy_rel) / (R_rel + eps);

        % Proportional Navigation (PN) acceleration command
        % a_cmd = N * Vc * lambda_dot
        a_cmd = interceptor.N_pn * max(closing_vel, 100) * los_rate;
        a_cmd = max(min(a_cmd, interceptor.maxG), -interceptor.maxG);

        % Apply lateral acceleration perpendicular to missile velocity vector
        curHdg = atan2(interceptor.vy, interceptor.vx);
        newHdg = curHdg + (a_cmd / interceptor.speed) * dt_frame;
        
        interceptor.vx = interceptor.speed * cos(newHdg);
        interceptor.vy = interceptor.speed * sin(newHdg);

        % Advance missile position
        interceptor.x = interceptor.x + interceptor.vx * dt_frame;
        interceptor.y = interceptor.y + interceptor.vy * dt_frame;

        % Store trail for HUD
        interceptor.trailX = [interceptor.trailX; interceptor.x];
        interceptor.trailY = [interceptor.trailY; interceptor.y];
        if numel(interceptor.trailX) > 120
            interceptor.trailX(1) = [];
            interceptor.trailY(1) = [];
        end

        % Compute predicted intercept point for HUD projection
        interceptor.ttg = max(0, R_rel / (max(closing_vel, 50) + eps));
        interceptor.leadX = drone.x + drone.vx * interceptor.ttg;
        interceptor.leadY = drone.y + drone.vy * interceptor.ttg;
        interceptor.pk    = min(99, max(60, round(95 - 0.001*R_rel)));

        if R_rel < 1800
            interceptor.status = 'TERMINAL HOMING — PROXIMITY';
        else
            interceptor.status = 'MIDCOURSE PN GUIDANCE';
        end

        % Lethal Proximity Blast Radius (< 220 m)
        if R_rel < 220
            fprintf('>>> [FIRE CONTROL] DIRECT HIT! Target %s destroyed at [%.0f, %.0f] m!\n', ...
                drone.id, drone.x, drone.y);
            triggerBlast(drone.x, drone.y);
            drone.destroyed = true;
            drone.active    = false;
            drone.respawnT  = simTime + 4.5;
            interceptor.active = false;
            interceptor.status = 'SPLASH / CONFIRMED KILL';
        end
    end

    function triggerBlast(bx, by)
        blast.active = true;
        blast.x      = bx;
        blast.y      = by;
        blast.radius = 80;
        blast.alpha  = 1.0;
    end

%% ================================================================
%% USER INTERACTION CALLBACKS
%% ================================================================
    function keyPressCallback(~, evt)
        if strcmp(evt.Key, 'space')
            launchInterceptor();
        end
    end

    function mouseClickCallback(~, ~)
        launchInterceptor();
    end

%% ================================================================
%% CLEAN SHUTDOWN
%% ================================================================
    function safeShutdown()
        try
            stop(tmr);
            delete(tmr);
        catch
        end
        delete(fig);
        fprintf('\n=== Radar & Defense System Offline ===\n');
        fprintf('  Simulation run completed safely.\n\n');
    end

end  % function cognitive_radar_live
