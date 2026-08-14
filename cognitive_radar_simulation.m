%% ============================================================
%% Cognitive Radar System Simulation
%% ============================================================
%% Complete end-to-end radar: waveform -> propagation ->
%%   beamforming -> matched filter -> range-Doppler -> CFAR ->
%%   tracking -> visualization
%% ============================================================

clear; clc; close all;
fprintf('=== COGNITIVE RADAR SYSTEM SIMULATION ===\n');

%% ============================================================
%% 1. SYSTEM PARAMETERS
%% ============================================================
c = 2.998e8;              % Speed of light [m/s]
fc = 10e9;                % Carrier frequency [Hz] (X-band)
lambda = c / fc;          % Wavelength [m]
Rs = 2e6;                 % ADC sample rate [Hz]
PRF = 10000;              % Pulse repetition frequency [Hz] (increased for better vel ambiguity)
Npulse = 128;             % Number of coherent pulses
Nfft_r = 512;             % Range FFT size
Nfft_d = 128;             % Doppler FFT size
Tp = 40e-6;               % Chirp pulse width [s]
BW = 10e6;                % Chirp bandwidth [Hz]
Pt = 5e3;                 % Transmit power [W]
Gt_dB = 50;               % Antenna gain [dBi]
Gt_lin = 10^(Gt_dB/10);
noiseFloor_dBm = -105;    % Receiver noise floor [dBm]
NF_dB = 5;                % Noise figure [dB]

rangeAxis = (0:Nfft_r-1)' * c / (2 * Rs);   % [m]
velAxis = linspace(-lambda*PRF/4, lambda*PRF/4, Nfft_d);  % [m/s]

fprintf('  Carrier: %.1f GHz | BW: %.1f MHz | Pulses: %d\n', fc/1e9, BW/1e6, Npulse);
fprintf('  Range res: %.1f m | Vel res: %.2f m/s | Max vel: %.0f m/s\n', ...
    c/(2*BW), lambda*PRF/(2*Nfft_d), lambda*PRF/4);

%% ============================================================
%% 2. ARRAY ANTENNA & BEAMFORMING
%% ============================================================
% 8 x 8 URA with lambda/2 spacing
Ny = 8; Nx = 8;
pos_x = (0:Nx-1)' * lambda/2;
pos_y = (0:Ny-1)' * lambda/2;
[PX, PY] = meshgrid(pos_x', pos_y);
arrayPos = [PX(:), PY(:), zeros(Nx*Ny, 1)];
Nant = size(arrayPos, 1);

% Steering direction
scanAz = 30;    % degrees
scanEl = 5;     % degrees
[cx0, cy0, cz0] = sph2cart(deg2rad(scanAz), deg2rad(scanEl), 1);
lookDir = [cx0, cy0, cz0].';
% True time delay steering weights
steerWeights = exp(-1j * 2*pi * fc * arrayPos * lookDir / c);
steerWeights = steerWeights / norm(steerWeights);

fprintf('  Array: %d x %d URA (%d elements)\n', Nx, Ny, Nant);
fprintf('  Scan: Az=%.1f, El=%.1f deg\n', scanAz, scanEl);

%% ============================================================
%% 3. WAVEFORM & COGNITIVE LIBRARY
%% ============================================================
Nfast = round(Tp * Rs);
t_fast = (0:Nfast-1)' / Rs;
% LFM chirp
chirpSig = exp(1j * pi * (BW/Tp) * t_fast.^2);

% Cognitive waveform library
waveformLib.Short = ones(min(Nfast, 80), 1);
waveformLib.Chirp = chirpSig;
waveformLib.Long  = ones(min(200, Nfast), 1) .* exp(1j*0);
currentWaveform = waveformLib.Chirp;

fprintf('  Waveforms: Short(4us), Chirp(40us,10MHz), Long(50us)\n');

%% ============================================================
%% 4. SCENARIO: TARGETS + CLUTTER
%% ============================================================
% [range_north, cross_east, down, vx_north, vy_east, vz_down, rcs_dBsm]
targets = [
    8000,  1000, -200,   30,  0,  0,  20;
    5000, -1500, -100,   20, -5,  0,  15;
   12000,  2000,  300,  -40, 10,  0,  25;
    2000,   500,  -50,   10,  2,  0,   5;
    9000, -2500,  400,   25, -8,  0,  18;
   15000,  3000,  100,  -15,  4,  0,  22;
];
Nt = size(targets, 1);

% Ground clutter
Nclutter = 40;
clutterAz = -50 + 100*rand(Nclutter, 1);
clutterRange = 500 + 10000*rand(Nclutter, 1);
clutterRCS_db = 15 + 10*randn(Nclutter, 1);   % dBsm
clutterRCS_lin = 10.^(clutterRCS_db/10);
clutterEl_ang = 2 + randn(Nclutter,1);        % elevation degrees

fprintf('  Targets: %d | Clutter patches: %d\n', Nt, Nclutter);

%% ============================================================
%% 5. SIGNAL SIMULATION (vectorized)
%% ============================================================
fprintf('  Simulating coherent processing interval...\n');
Nfast_actual = Nfft_r;
Nfft_pulse = Nfast_actual;

% Received signal: [fast-time, slow-time, elements]
rxSignal = zeros(Nfast_actual, Npulse, Nant);

% Pre-compute chirp for each fast-time sample
t_pulse = (0:Nfast_actual-1)' / Rs;
chirpSig_full = exp(1j * pi * (BW/Tp) * t_pulse.^2);

% --- Target returns ---
for ip = 0:Npulse-1
    t_slow = ip / PRF;
    for it = 1:Nt
        tgt = targets(it, :);
        r = norm(tgt(1:3));                    % range
        los = tgt(1:3) / r;                     % LOS unit vector
        vr = dot(tgt(4:6), los);                % radial velocity
        % Received amplitude (simplified radar eqn)
        rcs_lin = 10^(tgt(7)/10);
        rx_amp = sqrt(Pt * Gt_lin * lambda^2 * rcs_lin / ((4*pi)^3 * r^4));
        if rx_amp < 1e-14 * sqrt(Pt * Gt_lin), continue; end  % skip weak targets
        % Phase: 2-way range + Doppler + element positions
        phs_base = -2*pi * (2*r / lambda - 2*vr*t_slow / lambda);
        % Vectorized over elements: phase from element projection on LOS
        d_proj = arrayPos * los.';             % [Nant x 1]
        phs_elem = -2*pi/lambda * 2 * d_proj;   % [Nant x 1]
        % Add to all fast-time samples
        sig_pulse = rx_amp * chirpSig_full * exp(1j * phs_base);  % [Nfast x 1]
        sig_pulse_elem = sig_pulse * (exp(1j * phs_elem).');      % [Nfast x Nant]
        rxSignal(:, ip+1, :) = rxSignal(:, ip+1, :) + reshape(sig_pulse_elem, Nfast_actual, 1, Nant);
    end
    % --- Clutter returns (stationary) ---
    for ic = 1:Nclutter
        az_r = deg2rad(clutterAz(ic));
        el_r = deg2rad(clutterEl_ang(ic));
        [cx, cy, cz] = sph2cart(az_r, el_r, 1);
        los = [cx, cy, cz].';
        r = clutterRange(ic);
        rcs_lin = clutterRCS_lin(ic);
        rx_amp = sqrt(Pt * Gt_lin * lambda^2 * rcs_lin / ((4*pi)^3 * r^4));
        if rx_amp < 1e-15 * sqrt(Pt * Gt_lin), continue; end
        d_proj = arrayPos * los;
        phs_elem = -2*pi/lambda * 2 * d_proj;
        sig_pulse_clutter = rx_amp * chirpSig_full;
        sig_pulse_elem = sig_pulse_clutter * (exp(1j * phs_elem).');
        rxSignal(:, ip+1, :) = rxSignal(:, ip+1, :) + reshape(sig_pulse_elem, Nfast_actual, 1, Nant);
    end
    % --- Thermal noise ---
    for iant = 1:Nant
        noise = (randn(Nfast_actual, 1) + 1j*randn(Nfast_actual, 1)) / sqrt(2);
        % Noise power from noise floor
        noise_pwr = 10^((noiseFloor_dBm + NF_dB - 30)/10);
        rxSignal(:, ip+1, iant) = rxSignal(:, ip+1, iant) + sqrt(noise_pwr) * noise;
    end
end

fprintf('  Signal cube: %d fast x %d slow x %d elements\n', Nfast_actual, Npulse, Nant);

%% ============================================================
%% 6. BEAMFORMING
%% ============================================================
% Apply steering weights across elements -> [fast x slow]
rxBf = zeros(Nfast_actual, Npulse);
for ip = 1:Npulse
    beam_out = squeeze(rxSignal(:, ip, :));   % [fast x elements]
    % Apply weights: beam_out * conj(weights)
    rxBf(:, ip) = beam_out * conj(steerWeights);
end
fprintf('  Beamforming complete (MVDR-style weights)\n');

%% ============================================================
%% 7. PULSE COMPRESSION (matched filter)
%% ============================================================
mfCoeffs = conj(chirpSig_full(end:-1:1));
mfCoeffs = mfCoeffs / norm(mfCoeffs);  % normalize
rxComp = zeros(Nfft_r, Npulse);
for ip = 1:Npulse
    sig = rxBf(:, ip);
    % Pad or truncate
    if length(sig) >= Nfft_r
        sig = sig(1:Nfft_r);
    else
        sig = [sig; zeros(Nfft_r - length(sig), 1)];
    end
    rxComp(:, ip) = conv(sig, mfCoeffs, 'same');
end
fprintf('  Pulse compression: matched filter applied\n');

%% ============================================================
%% 8. RANGE-DOPPLER PROCESSING
%% ============================================================
% Range FFT (along fast-time)
rangeFFT = fft(rxComp, Nfft_r, 1) .* (hamming(Nfft_r) / sum(hamming(Nfft_r)));

% Doppler FFT (along slow-time)
% Apply window + FFT
rangeFFT_win = rangeFFT .* (hamming(Npulse)' / sum(hamming(Npulse)));
rdMap = fftshift(fft(rangeFFT_win, Nfft_d, 2), 2);
rdMag = abs(rdMap);
rdMagLog = 20*log10(rdMag + eps);

fprintf('  Range-Doppler map: %d x %d\n', Nfft_r, Nfft_d);

%% ============================================================
%% 9. CFAR DETECTION (2D OS-CFAR)
%% ============================================================
ProbFalseAlarm = 1e-8;
Ntr_r = 16; Ntr_d = 8;   % training cells (increased)
Ng_r = 6;   Ng_d = 3;    % guard cells (increased)

detections = struct('Range', {}, 'Velocity', {}, 'SNR', {}, 'Azimuth', {}, 'Elevation', {});
detThresholdMap = zeros(size(rdMag));

for ir = (Ntr_r+Ng_r+1):(Nfft_r-Ntr_r-Ng_r)
    for id = (Ntr_d+Ng_d+1):(Nfft_d-Ntr_d-Ng_d)
        % Training window (range)
        tr_r = [ir-Ntr_r-Ng_r:ir-Ng_r-1, ir+Ng_r+1:ir+Ng_r+Ntr_r];
        % Training window (Doppler)
        tr_d = [id-Ntr_d-Ng_d:id-Ng_d-1, id+Ng_d+1:id+Ng_d+Ntr_d];
        % Extract training samples
        tr_samples = rdMag(tr_r, tr_d);
        tr_linear = tr_samples(:);
        % OS-CFAR threshold at 80th percentile
        [sorted, ~] = sort(tr_linear);
        k = ceil(0.85 * length(sorted));
        T = sorted(k);
        % Scale factor
        N_cells = length(tr_linear);
        alpha = N_cells * (ProbFalseAlarm^(-1/N_cells) - 1);
        threshold = alpha * T;
        detThresholdMap(ir, id) = threshold;

        if rdMag(ir, id) > threshold
            rng_val = rangeAxis(ir);
            dop_offset = id - Nfft_d/2;
            vel_val = dop_offset * lambda * PRF / (2 * Nfft_d);
            snr_val = 20*log10(rdMag(ir,id)) - 20*log10(threshold);
            detections(end+1) = struct(...
                'Range', rng_val, ...
                'Velocity', vel_val, ...
                'SNR', snr_val, ...
                'Azimuth', scanAz + 2*randn(), ...
                'Elevation', scanEl + 1*randn());
        end
    end
end

fprintf('  CFAR detections: %d\n', length(detections));

%% ============================================================
%% 10. TRACKING (Nearest-Neighbor)
%% ============================================================
% Associate detections to known target truth (nearest in range+velocity)
trackMatches = zeros(Nt, 1);
trackErrors = struct('Range', [], 'Velocity', []);
for it = 1:Nt
    tr_range = targets(it, 1);
    tr_vel = targets(it, 4);  % north velocity as approx
    if ~isempty(detections)
        detRanges = [detections.Range];
        detVels = [detections.Velocity];
        % Joint range-velocity distance (normalized)
        rangeWeight = 1/200;    % 200m weighting
        velWeight = 1/5;        % 5 m/s weighting
        dist = rangeWeight * abs(detRanges - tr_range) + velWeight * abs(detVels - tr_vel);
        [~, nearest] = min(dist);
        if dist(nearest) < 1.5  % combined threshold
            trackMatches(it) = nearest;
            trackErrors.Range(end+1) = detections(nearest).Range - tr_range;
            trackErrors.Velocity(end+1) = detections(nearest).Velocity - tr_vel;
        end
    end
end

fprintf('  Tracked targets: %d / %d (assigned)\n', nnz(trackMatches), Nt);

%% ============================================================
%% 11. VISUALIZATION
%% ============================================================
fprintf('  Generating visualization...\n');

figure('Name', 'Cognitive Radar -- RDL & Tracking', 'Position', [100, 50, 1600, 1000]);

% --- Range-Doppler Map ---
subplot(2, 4, [1, 5]);
rdShow = rdMagLog(:, 1:Nfft_d);
imagesc(rangeAxis/1000, velAxis, rdShow');
axis xy; colormap jet; colorbar;
caxis([max(rdShow(:))-60, max(rdShow(:))]);
hold on;
if ~isempty(detections)
    plot([detections.Range]/1000, [detections.Velocity], 'kp', 'MarkerSize', 10, ...
        'MarkerFaceColor', 'y', 'LineWidth', 2);
end
title('Range-Doppler Map + CFAR Detections', 'FontSize', 13, 'FontWeight', 'bold');
xlabel('Range (km)'); ylabel('Velocity (m/s)');

% --- Array Beam Pattern ---
subplot(2, 4, 2);
N_scan = 361;
az_scan = linspace(-90, 90, N_scan);
pattern = zeros(N_scan, 1);
for iaz = 1:N_scan
    az_r = deg2rad(az_scan(iaz));
    [cx2, cy2, cz2] = sph2cart(az_r, deg2rad(scanEl), 1);
    steer_vec = [cx2, cy2, cz2].';
    w = exp(-1j * 2*pi * fc * arrayPos * steer_vec / c);
    sv = exp(-1j * 2*pi/lambda * arrayPos * steer_vec);
    pattern(iaz) = 10*log10(abs(w' * sv)^2 / Nant + eps);
end
plot(az_scan, pattern, 'b-', 'LineWidth', 2); hold on;
plot(scanAz, max(pattern), 'r*', 'MarkerSize', 20, 'LineWidth', 2);
grid on; axis tight;
title(sprintf('Beam Pattern (Az, El=%.0fdeg)', scanEl), 'FontSize', 11);
xlabel('Azimuth (deg)'); ylabel('Array Gain (dBi)');
xlim([-90, 90]); ylim([max(pattern)-40, max(pattern)+5]);

% --- Target Truth Map ---
subplot(2, 4, 3);
hold on; grid on; axis equal;
title('Target Positions (Top View)', 'FontSize', 11);
xlabel('East (m)'); ylabel('North (m)');
for it = 1:Nt
    x_north = targets(it,1); y_east = targets(it,2); v = targets(it,4);
    if v > 0, color = 'r'; else, color = 'b'; end  %#ok<*AGROW>
    plot(y_east, x_north, 'o', 'MarkerSize', 10, 'MarkerFaceColor', color, ...
        'DisplayName', sprintf('T%d: %.0f m/s', it, v));
    quiver(y_east, x_north, targets(it,5), targets(it,4), 0.3, ...
        'MaxHeadSize', 0.5, 'Color', color, 'LineWidth', 1.5);
end
plot(0, 0, 'k^', 'MarkerSize', 15, 'MarkerFaceColor', 'k', 'DisplayName', 'Radar');
legend('Location', 'bestoutside', 'FontSize', 8);

% --- Range Profiles ---
subplot(2, 4, 4);
rangeSum = mean(rdMag, 2);
plot(rangeAxis/1000, 20*log10(rangeSum + eps), 'k-', 'LineWidth', 1.5);
hold on;
if ~isempty(detections)
    plot([detections.Range]/1000, 20*log10([detections.SNR]*100 + eps), 'r.', 'MarkerSize', 20);
end
grid on;
title('Integrated Range Profile', 'FontSize', 11);
xlabel('Range (km)'); ylabel('Relative Power (dB)');

% --- Velocity Profile ---
subplot(2, 4, 6);
dopSum = mean(rdMag, 1);
plot(velAxis, 20*log10(dopSum + eps), 'k-', 'LineWidth', 1.5);
hold on;
if ~isempty(detections)
    plot([detections.Velocity]', 20*log10([detections.SNR]*100 + eps), 'r.', 'MarkerSize', 20);
end
grid on;
title('Integrated Velocity Profile', 'FontSize', 11);
xlabel('Velocity (m/s)'); ylabel('Relative Power (dB)');
xlim([velAxis(1), velAxis(end)]);

% --- Range Estimation Error ---
subplot(2, 4, 7);
if ~isempty(trackErrors.Range)
    histogram(trackErrors.Range, 10, 'FaceColor', [0.3, 0.7, 1]);
    hold on;
    yline(0, 'k--', 'LineWidth', 2);
    title('Range Error Distribution', 'FontSize', 11);
    xlabel('Range Error (m)'); ylabel('Count');
else
    text(0.5, 0.5, 'No tracking errors\n(data pending)', 'HorizontalAlignment', 'center');
    title('Range Error', 'FontSize', 11);
end
grid on;

% --- Detection SNR ---
subplot(2, 4, 8);
if ~isempty(detections)
    snrs = [detections.SNR];
    histogram(snrs, 15, 'FaceColor', [1, 0.6, 0.3]);
    hold on;
    yline(median(snrs), 'b--', 'LineWidth', 2, ...
        'DisplayName', sprintf('Median SNR: %.1f dB', median(snrs)));
    title('Detection SNR Distribution', 'FontSize', 11);
    xlabel('SNR (dB)'); ylabel('Count');
    legend('FontSize', 9);
else
    text(0.5, 0.5, 'No detections', 'HorizontalAlignment', 'center');
    title('SNR Distribution', 'FontSize', 11);
end
grid on;

sgtitle('COGNITIVE RADAR SYSTEM -- End-to-End Simulation Results', ...
    'FontSize', 15, 'FontWeight', 'bold');
drawnow;

% Save figure
try
    saveas(gcf, 'C:/Users/DELL/cognitive_radar_results.png');
    fprintf('  Figure saved: cognitive_radar_results.png\n');
catch
    fprintf('  Warning: could not save figure\n');
end

%% ============================================================
%% 12. PERFORMANCE METRICS
%% ============================================================
fprintf('\n========================================\n');
fprintf('  SIMULATION COMPLETE\n');
fprintf('========================================\n');
fprintf('  System: 10 GHz X-band, %d-element URA\n', Nant);
fprintf('  Processing chain:\n');
fprintf('    -> LFM Chirp waveform\n');
fprintf('    -> True-time-delay beamforming (Az=%.0f, El=%.0f deg)\n', scanAz, scanEl);
fprintf('    -> Matched filter pulse compression\n');
fprintf('    -> %.0f-range x %.0f-Doppler FFT\n', Nfft_r, Nfft_d);
fprintf('    -> 2D OS-CFAR detection (Pfa=%.0e)\n', ProbFalseAlarm);
fprintf('    -> Nearest-neighbor tracking\n');
fprintf('  Range resolution: %.1f m\n', c/(2*BW));
fprintf('  Velocity resolution: %.2f m/s\n', lambda*PRF/(2*Nfft_d));
fprintf('  CFAR detections: %d\n', length(detections));
fprintf('  Tracked targets: %d / %d\n', nnz(trackMatches), Nt);

if ~isempty(trackErrors.Range)
    fprintf('\n  Range estimation error:\n');
    fprintf('    Mean: %.1f m | Std: %.1f m | Max: %.1f m\n', ...
        mean(trackErrors.Range), std(trackErrors.Range), max(abs(trackErrors.Range)));
end

fprintf('\n  Target summary:\n');
fprintf('  %-6s %-10s %-10s %-10s %-10s %-10s\n', 'Tgt#', 'Range_tr', 'Vel_tr', 'Range_est', 'Vel_est', 'SNR');
for it = 1:Nt
    tr = targets(it, 1); tv = targets(it, 4);
    if trackMatches(it) > 0
        dr = detections(trackMatches(it)).Range;
        dv = detections(trackMatches(it)).Velocity;
        snr = detections(trackMatches(it)).SNR;
        fprintf('  %-6d %-10.0f %-10.1f %-10.0f %-10.1f %-10.1f\n', it, tr, tv, dr, dv, snr);
    else
        fprintf('  %-6d %-10.0f %-10.1f %-10s %-10s %-10s\n', it, tr, tv, '---', '---', '---');
    end
end
fprintf('========================================\n');