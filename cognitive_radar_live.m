function cognitive_radar_live()
%COGNITIVE_RADAR_LIVE  Real-time animated cognitive radar display
%   Launches a live PPI radar scope with a rotating sweep beam, moving
%   targets, real-time range-Doppler processing, CFAR detection, and
%   cognitive waveform adaptation.
%
%   The display has four panels:
%     - PPI Radar Scope (rotating sweep with fading phosphor blips)
%     - Range-Doppler Map (live heatmap with detection markers)
%     - A-Scope (range profile with CFAR threshold)
%     - System Status (waveform, detections, tracks, cognitive state)
%
%   Close the figure window to stop the simulation.
%
%   Usage:  cognitive_radar_live

%% ================================================================
%% 1. RADAR SYSTEM PARAMETERS
%% ================================================================
c        = 2.998e8;           % speed of light [m/s]
fc       = 10e9;              % carrier frequency — X-band [Hz]
lambda   = c / fc;            % wavelength [m]
Rs       = 2e6;               % ADC sample rate [Hz]
PRF      = 10000;             % pulse repetition frequency [Hz]
Npulse   = 32;                % pulses per dwell (fewer for real-time speed)
BW       = 10e6;              % chirp bandwidth [Hz]
Tp       = 40e-6;             % pulse width [s]
Pt       = 5e3;               % transmit power [W]
Gt_dB    = 50;                % antenna gain [dBi]
Gt_lin   = 10^(Gt_dB/10);
nfFloor  = -105;              % noise floor [dBm]
NF_dB    = 5;                 % receiver noise figure [dB]
noisePwr = 10^((nfFloor + NF_dB - 30)/10);

maxRange = 20000;             % maximum display range [m]
Nfft_r   = 512;               % range FFT bins
Nfft_d   = 32;                % Doppler FFT bins
rangeAxis = (0:Nfft_r-1)' * c / (2*Rs);     % [m]
velAxis   = linspace(-lambda*PRF/4, lambda*PRF/4, Nfft_d);  % [m/s]
rangeSamp = c / (2*Rs);       % meters per range sample

% Antenna parameters (8x8 URA)
beamwidth = 10;               % approximate 3-dB beamwidth [deg]

% Animation timing
scanRate   = 6;               % degrees per animation frame
dt_frame   = 0.10;            % frame interval [s]  (~10 FPS)
fadeTime   = 10;              % blip phosphor fade duration [s]

fprintf('=== COGNITIVE RADAR — LIVE SIMULATION ===\n');
fprintf('  Carrier  : %.1f GHz (X-band)\n', fc/1e9);
fprintf('  Bandwidth: %.0f MHz  |  Pulse: %.0f us\n', BW/1e6, Tp*1e6);
fprintf('  Range res: %.1f m   |  Max range: %.0f km\n', c/(2*BW), maxRange/1000);
fprintf('  Vel res  : %.2f m/s |  Max vel  : %.0f m/s\n', ...
    lambda*PRF/(2*Nfft_d), lambda*PRF/4);

%% ================================================================
%% 2. WAVEFORM LIBRARY & MATCHED FILTER
%% ================================================================
Nfast  = round(Tp * Rs);                     % chirp samples (80)
t_fast = (0:Nfast-1)' / Rs;
lfmChirp = exp(1j * pi * (BW/Tp) * t_fast.^2);

% Waveform names (for cognitive display)
wfNames = {'SHORT PULSE', 'LFM CHIRP', 'LONG PULSE'};
currentWfIdx = 2;   % start with LFM chirp

% FFT-based matched filter reference (zero-padded to Nfft_r)
refSig = zeros(Nfft_r, 1);
refSig(1:Nfast) = lfmChirp;
mfFreqResp = conj(fft(refSig, Nfft_r));     % frequency-domain MF

fprintf('  Waveform : LFM Chirp (%d samples)\n', Nfast);

%% ================================================================
%% 3. TARGET SCENARIO (6 moving targets)
%% ================================================================
%   x = North [m], y = East [m]
%   vx = North velocity [m/s], vy = East velocity [m/s]
%   rcs = radar cross section [dBsm]
tgt.x   = [ 8000;   5000;  -6000;  12000;  -3000;   9500];
tgt.y   = [ 3000;  -4000;   7000;  -2000;   8000;  -7000];
tgt.vx  = [   30;     20;    -25;    -40;     15;     10];
tgt.vy  = [  -10;     15;     10;      5;    -20;      8];
tgt.rcs = [   20;     15;     25;     10;     18;     22];   % dBsm
tgt.id  = {'TGT-1','TGT-2','TGT-3','TGT-4','TGT-5','TGT-6'};
Ntgt = numel(tgt.x);

% Track history (for trail lines on PPI)
maxHist = 400;
histX = nan(maxHist, Ntgt);   % stores display-X (East)
histY = nan(maxHist, Ntgt);   % stores display-Y (North)
histPtr = 1;

fprintf('  Targets  : %d\n', Ntgt);
for it = 1:Ntgt
    fprintf('    %s  R=%.0fm  RCS=%d dBsm  V=[%.0f,%.0f] m/s\n', ...
        tgt.id{it}, sqrt(tgt.x(it)^2+tgt.y(it)^2), tgt.rcs(it), ...
        tgt.vx(it), tgt.vy(it));
end

%% ================================================================
%% 4. BLIP BUFFER (circular, for PPI phosphor fading)
%% ================================================================
maxBlips = 6000;
blipAz   = zeros(maxBlips, 1);
blipRng  = zeros(maxBlips, 1);
blipSnr  = zeros(maxBlips, 1);
blipTime = -1e6 * ones(maxBlips, 1);   % -1e6 = unused slot
blipPtr  = 1;

%% ================================================================
%% 5. STATE VARIABLES
%% ================================================================
scanAz      = 0;          % current beam azimuth [deg from North, CW]
frameNum    = 0;
simTime     = 0;           % simulation clock [s]
revCount    = 0;           % full 360-degree revolutions
detsThisRev = 0;           % CFAR detections in current revolution
totalDets   = 0;           % cumulative detection count
cogReason   = 'Initializing...';
cfarAlpha   = 1.0;         % cognitive threshold scaling factor

%% ================================================================
%% 6. CREATE FIGURE (Dark Radar Theme)
%% ================================================================
fprintf('  Building display...\n');
screenSz = get(0, 'ScreenSize');
figW = min(1600, screenSz(3) - 80);
figH = min(920,  screenSz(4) - 80);
figX = max(30, (screenSz(3) - figW) / 2);
figY = max(30, (screenSz(4) - figH) / 2);

fig = figure('Name', 'COGNITIVE RADAR  —  Live Simulation', ...
    'NumberTitle', 'off', ...
    'Color', [0.03 0.03 0.05], ...
    'Position', [figX, figY, figW, figH], ...
    'MenuBar', 'none', ...
    'ToolBar', 'none', ...
    'Resize', 'on');

% ---- TITLE BAR ----
annotation(fig, 'textbox', [0.0 0.955 1.0 0.045], ...
    'String', '  COGNITIVE RADAR SYSTEM   |   LIVE SIMULATION   |   X-BAND 10 GHz   |   8x8 URA (64 ELEMENTS)', ...
    'Color', [0.20 0.80 0.20], 'FontSize', 11, 'FontWeight', 'bold', ...
    'FontName', 'Consolas', 'EdgeColor', 'none', ...
    'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
    'BackgroundColor', [0.02 0.05 0.02]);

%% ================================================================
%% 6a. PPI RADAR SCOPE (left, large)
%% ================================================================
axPPI = axes('Parent', fig, 'Position', [0.02 0.04 0.52 0.90]);
set(axPPI, 'Color', [0.008 0.030 0.008], ...
    'XColor', 'none', 'YColor', 'none', ...
    'DataAspectRatio', [1 1 1], ...
    'XLim', [-1.13 1.13]*maxRange, ...
    'YLim', [-1.13 1.13]*maxRange, ...
    'XTick', [], 'YTick', []);
hold(axPPI, 'on');

title(axPPI, 'PPI  RADAR  SCOPE', ...
    'Color', [0.22 0.80 0.22], 'FontSize', 14, ...
    'FontWeight', 'bold', 'FontName', 'Consolas');

% Range rings (every 5 km)
thRing = linspace(0, 2*pi, 360);
for rkm = 5:5:(maxRange/1000)
    rr = rkm * 1000;
    plot(axPPI, rr*cos(thRing), rr*sin(thRing), '-', ...
        'Color', [0.06 0.18 0.06], 'LineWidth', 0.5);
    % Label each ring
    text(axPPI, 250, rr + 400, sprintf('%d km', rkm), ...
        'Color', [0.15 0.40 0.15], 'FontSize', 7, 'FontName', 'Consolas');
end

% Azimuth spoke lines (every 30 degrees)
for az = 0:30:330
    xe = maxRange * sind(az);
    ye = maxRange * cosd(az);
    plot(axPPI, [0 xe], [0 ye], '-', ...
        'Color', [0.04 0.12 0.04], 'LineWidth', 0.3);
end

% Cardinal / intercardinal labels
cardLabels = {'N','030','060','E','120','150','S','210','240','W','300','330'};
cardAngles = 0:30:330;
for ci = 1:length(cardLabels)
    a = cardAngles(ci);
    tx = (maxRange + 1000) * sind(a);
    ty = (maxRange + 1000) * cosd(a);
    if ismember(a, [0 90 180 270])
        fsz = 12; fw = 'bold'; clr = [0.28 0.75 0.28];
    else
        fsz = 8;  fw = 'normal'; clr = [0.18 0.45 0.18];
    end
    text(axPPI, tx, ty, cardLabels{ci}, 'Color', clr, ...
        'FontSize', fsz, 'FontWeight', fw, 'FontName', 'Consolas', ...
        'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle');
end

% Center radar marker
plot(axPPI, 0, 0, '+', 'Color', [0.30 0.70 0.30], ...
    'MarkerSize', 15, 'LineWidth', 1.5);

% Sweep afterglow fan (wide, dim — trails behind the beam)
hGlowFan = patch(axPPI, [0 0 0], [0 0 0], [0.04 0.28 0.04], ...
    'FaceAlpha', 0.07, 'EdgeColor', 'none');

% Active beam fan (narrow, brighter)
hBeamFan = patch(axPPI, [0 0 0], [0 0 0], [0.08 0.50 0.08], ...
    'FaceAlpha', 0.20, 'EdgeColor', 'none');

% Sweep line
hSweepLine = plot(axPPI, [0 0], [0 maxRange], '-', ...
    'Color', [0.10 0.92 0.10], 'LineWidth', 2.5);

% Blip scatter layer (radar returns with phosphor fade)
hBlips = scatter(axPPI, [], [], [], [0 1 0], 'filled');

% Per-target trail lines and position markers
tgtColors = [
    0.20 0.90 0.30;    % green
    0.30 0.60 1.00;    % blue
    1.00 0.55 0.20;    % orange
    1.00 0.25 0.25;    % red
    0.90 0.90 0.20;    % yellow
    0.70 0.35 0.90     % purple
];
hTrails = gobjects(Ntgt, 1);
hTgtMk  = gobjects(Ntgt, 1);
for it = 1:Ntgt
    hTrails(it) = plot(axPPI, nan, nan, ':', ...
        'Color', [tgtColors(it,:) 0.30], 'LineWidth', 1);
    hTgtMk(it) = plot(axPPI, nan, nan, 's', ...
        'Color', tgtColors(it,:), 'MarkerSize', 7, ...
        'MarkerFaceColor', tgtColors(it,:), 'LineWidth', 1);
end

% Target ID labels on PPI
hTgtLabels = gobjects(Ntgt, 1);
for it = 1:Ntgt
    hTgtLabels(it) = text(axPPI, nan, nan, tgt.id{it}, ...
        'Color', tgtColors(it,:), 'FontSize', 7, 'FontName', 'Consolas', ...
        'FontWeight', 'bold', 'VerticalAlignment', 'bottom');
end

%% ================================================================
%% 6b. RANGE-DOPPLER MAP (top right)
%% ================================================================
axRD = axes('Parent', fig, 'Position', [0.58 0.55 0.39 0.38]);
set(axRD, 'Color', [0.03 0.03 0.05], ...
    'XColor', [0.45 0.45 0.55], 'YColor', [0.45 0.45 0.55]);
rdInit = -80 * ones(Nfft_r, Nfft_d);
hRDImg = imagesc(axRD, velAxis, rangeAxis/1000, rdInit);
axis(axRD, 'xy');
colormap(axRD, hot);
caxis(axRD, [-80 0]);
ylim(axRD, [0 maxRange/1000]);
cb = colorbar(axRD);
cb.Color = [0.45 0.45 0.55];
cb.Label.String = 'dB';
cb.Label.Color = [0.45 0.45 0.55];
title(axRD, 'RANGE-DOPPLER MAP', 'Color', [0.65 0.75 0.95], ...
    'FontSize', 11, 'FontWeight', 'bold', 'FontName', 'Consolas');
xlabel(axRD, 'Velocity (m/s)', 'Color', [0.45 0.45 0.55], ...
    'FontSize', 9, 'FontName', 'Consolas');
ylabel(axRD, 'Range (km)', 'Color', [0.45 0.45 0.55], ...
    'FontSize', 9, 'FontName', 'Consolas');
hold(axRD, 'on');
hRDDets = plot(axRD, nan, nan, 'c+', 'MarkerSize', 10, 'LineWidth', 2);

%% ================================================================
%% 6c. A-SCOPE — Range Profile (bottom center-right)
%% ================================================================
axAS = axes('Parent', fig, 'Position', [0.58 0.06 0.19 0.39]);
set(axAS, 'Color', [0.03 0.03 0.05], ...
    'XColor', [0.45 0.45 0.55], 'YColor', [0.45 0.45 0.55], ...
    'GridColor', [0.12 0.12 0.18], 'GridAlpha', 0.5);
hold(axAS, 'on'); grid(axAS, 'on');
xlim(axAS, [0 maxRange/1000]);
ylim(axAS, [-80 10]);
hASig = plot(axAS, rangeAxis/1000, -80*ones(Nfft_r,1), '-', ...
    'Color', [0.15 0.95 0.25], 'LineWidth', 1.2);
hAThr = plot(axAS, rangeAxis/1000, -80*ones(Nfft_r,1), '--', ...
    'Color', [1.0 0.30 0.20], 'LineWidth', 0.8);
title(axAS, 'A-SCOPE', 'Color', [0.65 0.75 0.95], ...
    'FontSize', 11, 'FontWeight', 'bold', 'FontName', 'Consolas');
xlabel(axAS, 'Range (km)', 'Color', [0.45 0.45 0.55], ...
    'FontSize', 9, 'FontName', 'Consolas');
ylabel(axAS, 'Power (dB)', 'Color', [0.45 0.45 0.55], ...
    'FontSize', 9, 'FontName', 'Consolas');
% Legend
legend(axAS, {'Signal', 'CFAR Threshold'}, ...
    'TextColor', [0.5 0.5 0.6], 'Color', [0.06 0.06 0.08], ...
    'EdgeColor', [0.15 0.15 0.2], 'FontSize', 7, ...
    'Location', 'northeast');

%% ================================================================
%% 6d. SYSTEM STATUS PANEL (bottom right)
%% ================================================================
axST = axes('Parent', fig, 'Position', [0.80 0.06 0.18 0.39]);
set(axST, 'Color', [0.04 0.04 0.06], ...
    'XTick', [], 'YTick', [], 'Box', 'on', ...
    'XColor', [0.15 0.15 0.20], 'YColor', [0.15 0.15 0.20], ...
    'XLim', [0 1], 'YLim', [0 1]);
title(axST, 'SYSTEM STATUS', 'Color', [1.0 0.75 0.15], ...
    'FontSize', 11, 'FontWeight', 'bold', 'FontName', 'Consolas');

% Status line definitions
nLines = 20;
initLines = {
    'SYSTEM  X-Band 10 GHz';          % 1  static
    'ARRAY   8x8 URA (64 el)';        % 2  static
    'PRF     10,000 Hz';              % 3  static
    '________________________';        % 4  separator
    'SCAN    000.0 deg';              % 5  dynamic
    'WFORM   LFM CHIRP';             % 6  dynamic
    'DETS    0 this scan';           % 7  dynamic
    'TOTAL   0 cumulative';          % 8  dynamic
    'REV     0';                      % 9  dynamic
    'TIME    0.0 s';                  % 10 dynamic
    'COGN    Initializing';          % 11 dynamic
    '________________________';        % 12 separator
    '--- TRACK TABLE ---';            % 13 header
    'ID     RNG   VEL   BRG';        % 14 header
    '';  % 15  target 1
    '';  % 16  target 2
    '';  % 17  target 3
    '';  % 18  target 4
    '';  % 19  target 5
    '';  % 20  target 6
};
hStat = gobjects(nLines, 1);
for si = 1:nLines
    yp = 0.96 - (si-1) * 0.047;
    % Color coding by line type
    if si <= 3
        clr = [0.40 0.60 0.85];       % static info → blue-gray
    elseif si == 4 || si == 12
        clr = [0.12 0.12 0.15];       % separators → very dim
    elseif si == 13 || si == 14
        clr = [1.00 0.75 0.15];       % headers → amber
    elseif si >= 15
        clr = [0.25 0.80 0.25];       % track entries → green
    else
        clr = [0.30 0.90 0.30];       % dynamic status → bright green
    end
    hStat(si) = text(axST, 0.04, yp, initLines{si}, ...
        'Color', clr, 'FontSize', 7, 'FontName', 'Consolas', ...
        'VerticalAlignment', 'top', 'Interpreter', 'none');
end

drawnow;

%% ================================================================
%% 7. PRECOMPUTE WINDOWS
%% ================================================================
winR = hamming(Nfft_r);
winR = winR / sum(winR);
winD = hamming(Npulse)';
winD = winD / sum(winD);

%% ================================================================
%% 8. CREATE TIMER & START SIMULATION
%% ================================================================
tmr = timer('ExecutionMode', 'fixedRate', ...
    'Period', dt_frame, ...
    'TimerFcn', @(~,~) updateRadar(), ...
    'ErrorFcn', @(~,e) fprintf('Timer error: %s\n', e.Data.message));

set(fig, 'CloseRequestFcn', @(~,~) shutDown());

start(tmr);
fprintf('  Simulation RUNNING — close window to stop.\n');
fprintf('================================================\n\n');

%% ================================================================
%% MAIN UPDATE FUNCTION (called by timer at ~10 Hz)
%% ================================================================
    function updateRadar()
        if ~isvalid(fig), return; end

        frameNum = frameNum + 1;
        simTime  = frameNum * dt_frame;

        % ============================================================
        % A. ADVANCE SCAN AZIMUTH
        % ============================================================
        prevAz = scanAz;
        scanAz = mod(scanAz + scanRate, 360);
        if scanAz < prevAz                    % completed a full revolution
            revCount = revCount + 1;
            cognitiveDecision();               % adapt waveform
            detsThisRev = 0;
        end

        % ============================================================
        % B. MOVE TARGETS
        % ============================================================
        for it = 1:Ntgt
            tgt.x(it) = tgt.x(it) + tgt.vx(it) * dt_frame;
            tgt.y(it) = tgt.y(it) + tgt.vy(it) * dt_frame;

            % Wrap targets that drift too far out
            if sqrt(tgt.x(it)^2 + tgt.y(it)^2) > maxRange * 1.5
                tgt.x(it) = -tgt.x(it) * 0.5;
                tgt.y(it) = -tgt.y(it) * 0.5;
            end
        end

        % Store history (circular buffer)
        hi = mod(histPtr - 1, maxHist) + 1;
        histX(hi, :) = tgt.y';                % East  -> display X
        histY(hi, :) = tgt.x';                % North -> display Y
        histPtr = histPtr + 1;

        % ============================================================
        % C. COMPUTE TARGET GEOMETRY
        % ============================================================
        %   Bearing from North, clockwise: atan2(East, North)
        tgtBrg = mod(atan2d(tgt.y, tgt.x), 360);
        tgtRng = sqrt(tgt.x.^2 + tgt.y.^2);

        % Targets within the current beam cone
        azDiff = abs(mod(tgtBrg - scanAz + 180, 360) - 180);
        inBeam = (azDiff < beamwidth/2) & (tgtRng < maxRange) & (tgtRng > 300);

        % ============================================================
        % D. SIMULATE RECEIVED SIGNAL
        % ============================================================
        rxSig = zeros(Nfft_r, Npulse);

        for ip = 1:Npulse
            % Thermal noise floor
            rxSig(:, ip) = sqrt(noisePwr) * ...
                (randn(Nfft_r, 1) + 1j*randn(Nfft_r, 1)) / sqrt(2);

            % Target echoes
            for it = 1:Ntgt
                if ~inBeam(it), continue; end

                r = tgtRng(it);
                rcs_lin = 10^(tgt.rcs(it) / 10);

                % Radar equation -> received amplitude
                rx_amp = sqrt(Pt * Gt_lin * lambda^2 * rcs_lin / ...
                    ((4*pi)^3 * r^4));

                % Radial velocity (positive = receding)
                vr = (tgt.x(it)*tgt.vx(it) + tgt.y(it)*tgt.vy(it)) / r;

                % Range delay in samples
                delaySamp = round(2 * r / c * Rs);

                % Doppler shift
                fd      = 2 * vr / lambda;
                t_slow  = (ip - 1) / PRF;
                dopPhs  = exp(1j * 2*pi * fd * t_slow);

                % Insert delayed chirp echo
                if delaySamp >= 0 && delaySamp < Nfft_r - 10
                    nSamp = min(Nfast, Nfft_r - delaySamp);
                    rxSig(delaySamp+1 : delaySamp+nSamp, ip) = ...
                        rxSig(delaySamp+1 : delaySamp+nSamp, ip) + ...
                        rx_amp * lfmChirp(1:nSamp) * dopPhs;
                end
            end
        end

        % ============================================================
        % E. PULSE COMPRESSION (FFT matched filter)
        % ============================================================
        rxComp = zeros(Nfft_r, Npulse);
        for ip = 1:Npulse
            rxComp(:, ip) = ifft(fft(rxSig(:,ip)) .* mfFreqResp);
        end

        % ============================================================
        % F. RANGE-DOPPLER MAP
        % ============================================================
        rangeFFT  = fft(rxComp, Nfft_r, 1) .* winR;
        rdMap     = fftshift(fft(rangeFFT .* winD, Nfft_d, 2), 2);
        rdMag     = abs(rdMap);
        rdLog     = 20*log10(rdMag + eps);

        % ============================================================
        % G. CFAR DETECTION (1-D along range, OS-CFAR)
        % ============================================================
        rangeProf    = mean(rdMag, 2);               % integrated profile
        rangeProfLog = 20*log10(rangeProf + eps);
        Ntr = 12;  Ng = 4;                           % training / guard cells
        threshold    = -100 * ones(Nfft_r, 1);
        frameDets    = [];

        for ir = (Ntr+Ng+1) : (Nfft_r-Ntr-Ng)
            trainCells = [rangeProf(ir-Ntr-Ng : ir-Ng-1); ...
                          rangeProf(ir+Ng+1   : ir+Ng+Ntr)];
            srt   = sort(trainCells);
            kIdx  = ceil(0.80 * length(srt));
            T     = srt(kIdx);
            Nc    = length(trainCells);
            alpha = Nc * (1e-6^(-1/Nc) - 1) * cfarAlpha;
            thr   = alpha * T;
            threshold(ir) = 20*log10(thr + eps);

            if rangeProf(ir) > thr
                detR = rangeAxis(ir);
                if detR > maxRange, continue; end
                [~, dBin] = max(rdMag(ir, :));
                detV = velAxis(dBin);
                detSNR = rangeProfLog(ir) - threshold(ir);

                frameDets = [frameDets; detR, detV, detSNR]; %#ok<AGROW>

                % Store blip in circular buffer
                blipAz(blipPtr)   = scanAz;
                blipRng(blipPtr)  = detR;
                blipSnr(blipPtr)  = max(detSNR, 1);
                blipTime(blipPtr) = simTime;
                blipPtr = mod(blipPtr, maxBlips) + 1;

                detsThisRev = detsThisRev + 1;
                totalDets   = totalDets + 1;
            end
        end

        % ---- Add cosmetic ground clutter blips (short range) ----
        nClutter = randi([2, 5]);
        for ci = 1:nClutter
            cAz  = scanAz + (rand - 0.5) * beamwidth * 1.5;
            cRng = 400 + rand * 3500;
            blipAz(blipPtr)   = cAz;
            blipRng(blipPtr)  = cRng;
            blipSnr(blipPtr)  = 1 + 3*rand;
            blipTime(blipPtr) = simTime;
            blipPtr = mod(blipPtr, maxBlips) + 1;
        end

        % ============================================================
        % H. UPDATE PPI DISPLAY
        % ============================================================

        % --- Sweep line ---
        sx = maxRange * sind(scanAz);
        sy = maxRange * cosd(scanAz);
        set(hSweepLine, 'XData', [0 sx], 'YData', [0 sy]);

        % --- Active beam fan ---
        bAz1 = scanAz - beamwidth/2;
        bAz2 = scanAz + beamwidth/2;
        arcB = linspace(bAz1, bAz2, 15);
        set(hBeamFan, ...
            'XData', [0, maxRange*sind(arcB), 0], ...
            'YData', [0, maxRange*cosd(arcB), 0]);

        % --- Afterglow fan (wider trailing arc) ---
        gAz1 = scanAz - 40;
        gAz2 = scanAz - beamwidth/2;
        arcG = linspace(gAz1, gAz2, 30);
        set(hGlowFan, ...
            'XData', [0, maxRange*sind(arcG), 0], ...
            'YData', [0, maxRange*cosd(arcG), 0]);

        % --- Blips with phosphor fading ---
        ages  = simTime - blipTime;
        alive = (ages >= 0) & (ages < fadeTime);
        if any(alive)
            aAz  = blipAz(alive);
            aRng = blipRng(alive);
            aAge = ages(alive);

            bx = aRng .* sind(aAz);
            by = aRng .* cosd(aAz);

            % Fade factor: 1 (fresh) -> 0 (gone)
            fade = max(0, 1 - aAge / fadeTime);
            clrs = zeros(length(fade), 3);
            clrs(:,2) = fade;                 % green channel
            clrs(:,1) = 0.08 * fade;          % slight red tint
            szs = 4 + 28 * fade;              % shrink as they fade

            set(hBlips, 'XData', bx, 'YData', by, ...
                'SizeData', szs, 'CData', clrs);
        else
            set(hBlips, 'XData', [], 'YData', []);
        end

        % --- Target true-position markers ---
        for it = 1:Ntgt
            dispX = tgt.y(it);                % East  -> screen X
            dispY = tgt.x(it);                % North -> screen Y
            set(hTgtMk(it), 'XData', dispX, 'YData', dispY);
            set(hTgtLabels(it), 'Position', [dispX + 400, dispY + 400, 0]);
        end

        % --- Track history trails ---
        nH = min(histPtr - 1, maxHist);
        if nH > 3
            if histPtr - 1 <= maxHist
                for it = 1:Ntgt
                    set(hTrails(it), ...
                        'XData', histX(1:nH, it), ...
                        'YData', histY(1:nH, it));
                end
            else
                si = mod(histPtr - 1, maxHist) + 1;
                order = [si:maxHist, 1:si-1];
                for it = 1:Ntgt
                    set(hTrails(it), ...
                        'XData', histX(order, it), ...
                        'YData', histY(order, it));
                end
            end
        end

        % ============================================================
        % I. UPDATE RANGE-DOPPLER MAP
        % ============================================================
        set(hRDImg, 'CData', rdLog);
        pk = max(rdLog(:));
        if isfinite(pk)
            caxis(axRD, [pk - 55, pk + 3]);
        end
        if ~isempty(frameDets)
            set(hRDDets, 'XData', frameDets(:,2), ...
                'YData', frameDets(:,1) / 1000);
        else
            set(hRDDets, 'XData', nan, 'YData', nan);
        end

        % ============================================================
        % J. UPDATE A-SCOPE
        % ============================================================
        set(hASig, 'YData', rangeProfLog);
        set(hAThr, 'YData', threshold);
        pkAS = max(rangeProfLog);
        if isfinite(pkAS)
            ylim(axAS, [pkAS - 60, pkAS + 12]);
        end

        % ============================================================
        % K. UPDATE STATUS PANEL
        % ============================================================
        set(hStat(5),  'String', sprintf('SCAN    %05.1f deg', scanAz));
        set(hStat(6),  'String', sprintf('WFORM   %s', wfNames{currentWfIdx}));
        set(hStat(7),  'String', sprintf('DETS    %d this scan', size(frameDets,1)));
        set(hStat(8),  'String', sprintf('TOTAL   %d cumulative', totalDets));
        set(hStat(9),  'String', sprintf('REV     %d', revCount));
        set(hStat(10), 'String', sprintf('TIME    %.1f s', simTime));
        set(hStat(11), 'String', sprintf('COGN    %s', cogReason));

        % Track table: one target per line
        for it = 1:Ntgt
            vr_it = 0;
            if tgtRng(it) > 0
                vr_it = (tgt.x(it)*tgt.vx(it) + tgt.y(it)*tgt.vy(it)) / tgtRng(it);
            end
            entry = sprintf('%-6s %5.1f %+5.0f %05.1f', ...
                tgt.id{it}, tgtRng(it)/1000, vr_it, tgtBrg(it));
            set(hStat(14 + it), 'String', entry);
        end

        % ============================================================
        % FLUSH GRAPHICS
        % ============================================================
        drawnow limitrate;
    end

%% ================================================================
%% COGNITIVE DECISION ENGINE
%% ================================================================
    function cognitiveDecision()
        % Runs once per full revolution — adapts waveform & threshold
        if detsThisRev < 8
            % Few detections: switch to Long Pulse for more energy on target
            currentWfIdx = 3;
            cfarAlpha = 0.8;        % relax threshold slightly
            cogReason = 'Low dets -> LONG PULSE';
        elseif detsThisRev > 120
            % Excessive detections (clutter): switch to Short Pulse
            currentWfIdx = 1;
            cfarAlpha = 1.3;        % tighten threshold
            cogReason = 'Clutter -> SHORT PULSE';
        else
            % Normal conditions: LFM Chirp (best resolution)
            currentWfIdx = 2;
            cfarAlpha = 1.0;
            cogReason = 'Normal -> LFM CHIRP';
        end
    end

%% ================================================================
%% CLEAN SHUTDOWN
%% ================================================================
    function shutDown()
        try
            stop(tmr);
            delete(tmr);
        catch
            % timer may already be invalid
        end
        delete(fig);
        fprintf('\n=== Simulation stopped ===\n');
        fprintf('  Frames: %d  |  Time: %.1f s  |  Revolutions: %d\n', ...
            frameNum, simTime, revCount);
        fprintf('  Total detections: %d\n', totalDets);
        fprintf('===========================\n');
    end

end  % function cognitive_radar_live
