%% Phase 1: rectifier analysis, circuit A (no choke) vs circuit B (1 mH choke)
% Reads the LTspice text exports, computes DC-link and grid-current
% metrics, harmonics and THD, and saves comparison figures.
%
% Folder layout (paths are relative to this script):
%   phase1_rectifier/data/p1_rect_A.txt   export of p1_rect_A_no_choke.asc
%   phase1_rectifier/data/p1_rect_B.txt   export of p1_rect_B_choke.asc
%   phase1_rectifier/figures/             output figures
%   phase1_rectifier/matlab/              output tables

clear; close all; clc;

%% Settings
phase  = fileparts(fileparts(mfilename("fullpath")));   % phase1_rectifier
files  = fullfile(phase, "data", ["p1_rect_A.txt", "p1_rect_B.txt"]);
labels = ["A: no choke", "B: 1 mH choke"];
colors = [0.55 0.55 0.55; 0.10 0.40 0.80];   % grey for A, blue for B

f1     = 50;          % grid frequency (Hz)
fs     = 200e3;       % resampling frequency (Hz)
Twin   = 5 / f1;      % analysis window: exactly 5 periods = 100 ms
Hmax   = 50;          % highest harmonic included in THD

figDir = fullfile(phase, "figures");
outDir = fullfile(phase, "matlab");
if ~isfolder(figDir), mkdir(figDir); end
if ~isfolder(outDir), mkdir(outDir); end

%% Load, resample and analyse both circuits
R = struct();
for k = 1:2
    d = readtable(files(k), "Delimiter", "\t", "VariableNamingRule", "preserve");
    names = string(d.Properties.VariableNames);

    % LTspice can repeat time points; keep unique ones
    [t, iu] = unique(d{:, 1});

    % DC-link voltage from the two rail voltages
    vdc = d{iu, "V(dcp)"} - d{iu, "V(dcn)"};

    % Grid current: first exported current trace, I(Va) or I(V1)
    icol = names(startsWith(names, "I("));
    ia   = d{iu, icol(1)};

    % LTspice uses a variable time step, so resample onto a uniform grid
    tu = (t(1) : 1/fs : t(1) + Twin - 1/fs)';
    v  = interp1(t, vdc, tu);
    i  = interp1(t, ia,  tu);

    % Time-domain metrics
    R(k).t      = tu - tu(1);
    R(k).v      = v;
    R(k).i      = i;
    R(k).Vavg   = mean(v);
    R(k).Vmax   = max(v);
    R(k).Vmin   = min(v);
    R(k).Ripple = R(k).Vmax - R(k).Vmin;
    R(k).Ipk    = max(abs(i));
    R(k).Irms   = sqrt(mean(i.^2));

    % Single-sided amplitude spectrum, then RMS value of each harmonic
    N    = numel(i);
    X    = fft(i) / N;
    amp  = 2 * abs(X(1 : floor(N/2) + 1));
    df   = fs / N;                          % bin width = 10 Hz here
    bins = round((1:Hmax) * f1 / df) + 1;   % bin index of each harmonic
    Ih   = amp(bins) / sqrt(2);             % RMS per harmonic

    R(k).Ih  = Ih;
    R(k).THD = sqrt(sum(Ih(2:end).^2)) / Ih(1);
end

%% Results table
T = table(labels', [R.Vavg]', [R.Vmax]', [R.Vmin]', [R.Ripple]', ...
          [R.Ipk]', [R.Irms]', 100*[R.THD]', ...
          'VariableNames', ["Circuit", "Vavg_V", "Vmax_V", "Vmin_V", ...
                            "Ripple_V", "Ipk_A", "Irms_A", "THD_pct"]);
disp(T)
writetable(T, fullfile(outDir, "p1_results.csv"));

orders = [1 5 7 11 13 17 19];
H = table(orders', R(1).Ih(orders), R(2).Ih(orders), ...
          100*R(1).Ih(orders)/R(1).Ih(1), 100*R(2).Ih(orders)/R(2).Ih(1), ...
          'VariableNames', ["Order", "A_Irms_A", "B_Irms_A", "A_pct", "B_pct"]);
disp(H)
writetable(H, fullfile(outDir, "p1_harmonics.csv"));

%% Figure 1: DC-link voltage, A vs B
fig1 = figure("Color", "w", "Position", [100 100 820 380]);
hold on
for k = 1:2
    plot(1e3*R(k).t, R(k).v, "LineWidth", 1.6, "Color", colors(k,:));
end
xlim([0 40]); grid on; box on
xlabel("Time (ms)"); ylabel("V_{dc} (V)");
title("DC-link voltage with and without line chokes");
legend(labels, "Location", "southoutside", "Orientation", "horizontal");
if exist("theme", "file"), theme(fig1, "light"); end
exportgraphics(fig1, fullfile(figDir, "p1_rect_AB_vdc.png"), "Resolution", 200);

%% Figure 2: grid current, A vs B
fig2 = figure("Color", "w", "Position", [100 100 820 380]);
hold on
for k = 1:2
    plot(1e3*R(k).t, R(k).i, "LineWidth", 1.6, "Color", colors(k,:));
end
xlim([0 40]); grid on; box on
xlabel("Time (ms)"); ylabel("i_a (A)");
title("Grid current, phase a, with and without line chokes");
legend(labels, "Location", "southoutside", "Orientation", "horizontal");
if exist("theme", "file"), theme(fig2, "light"); end
exportgraphics(fig2, fullfile(figDir, "p1_rect_AB_iline.png"), "Resolution", 200);

%% Figure 3: harmonics as % of fundamental, A vs B
ord = [5 7 11 13 17 19 23 25];
pct = [100*R(1).Ih(ord)/R(1).Ih(1), 100*R(2).Ih(ord)/R(2).Ih(1)];
fig3 = figure("Color", "w", "Position", [100 100 820 400]);
b = bar(categorical(string(ord), string(ord)), pct, "grouped");
b(1).FaceColor = colors(1,:);
b(2).FaceColor = colors(2,:);
grid on; box on
xlabel("Harmonic order"); ylabel("% of fundamental");
title(sprintf("Grid current harmonics (THD: A = %.0f %%, B = %.0f %%)", ...
      100*R(1).THD, 100*R(2).THD));
legend(labels, "Location", "northeast");
if exist("theme", "file"), theme(fig3, "light"); end
exportgraphics(fig3, fullfile(figDir, "p1_rect_AB_harmonics.png"), "Resolution", 200);

%% Optional cross-check with MATLAB's thd (Signal Processing Toolbox)
if exist("thd", "file") == 2
    for k = 1:2
        thd_dB = thd(R(k).i, fs, Hmax);
        fprintf("%s: THD own = %.1f %%, thd() = %.1f %%\n", labels(k), ...
                100*R(k).THD, 100*10^(thd_dB/20));
    end
end