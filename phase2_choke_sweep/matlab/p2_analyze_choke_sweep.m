%% Phase 2: grid-current THD and DC-link behaviour vs choke size
% Reads the LTspice export of p2_choke_sweep.asc (several .step runs in one
% file) plus Phase 1 circuit A (no choke) as the 0 % reference, and plots how
% the harmonics, THD and DC-link voltage change with choke size.
%
% Folder layout (paths are relative to this script):
%   phase1_rectifier/data/p1_rect_A.txt       circuit A export (0 % choke)
%   phase2_choke_sweep/data/p2_choke_sweep.txt sweep export (all steps)
%   phase2_choke_sweep/figures/                output figures
%   phase2_choke_sweep/matlab/                 output table

clear; close all; clc;

%% Settings
phase  = fileparts(fileparts(mfilename("fullpath")));   % phase2_choke_sweep
root   = fileparts(phase);                               % project folder
fileA  = fullfile(root, "phase1_rectifier", "data", "p1_rect_A.txt");
fileS  = fullfile(phase, "data", "p2_choke_sweep.txt");
figDir = fullfile(phase, "figures");
outDir = fullfile(phase, "matlab");
if ~isfolder(figDir), mkdir(figDir); end
if ~isfolder(outDir), mkdir(outDir); end

f1   = 50;       % grid frequency (Hz)
fs   = 200e3;    % resampling frequency (Hz)
Twin = 5 / f1;   % analysis window: 5 periods
Hmax = 50;       % highest harmonic in THD
Zb   = 55;       % base impedance of the load (ohm), V^2/P = 400^2/2.9 kW

%% Read the sweep file: one block of numbers per .step run
txt   = splitlines(string(fileread(fileS)));
txt   = txt(strlength(strtrim(txt)) > 0);
isHdr = startsWith(txt, "time", "IgnoreCase", true);
isStp = startsWith(txt, "Step Information", "IgnoreCase", true);

header = split(strtrim(txt(find(isHdr, 1))), sprintf("\t"))';
iV1 = find(header == "V(dcp)");
iV2 = find(header == "V(dcn)");
iI  = find(startsWith(header, "I("), 1);

stepRows = find(isStp);
nSteps   = numel(stepRows);
pct      = zeros(nSteps, 1);
blocks   = cell(nSteps, 1);
for s = 1:nSteps
    % LTspice prints step values with SPICE suffixes, e.g. pct=500m for 0.5
    tok    = regexp(txt(stepRows(s)), "=\s*([-+0-9.eE]+)\s*([a-zA-Z]*)", "tokens", "once");
    pct(s) = str2double(tok(1)) * spiceScale(tok(2));
    last   = numel(txt);
    if s < nSteps, last = stepRows(s + 1) - 1; end
    rows      = txt(stepRows(s) + 1 : last);
    blocks{s} = str2num(strjoin(rows, newline)); %#ok<ST2NM>
end

%% Add circuit A as the 0 % point
dA = readtable(fileA, "Delimiter", "\t", "VariableNamingRule", "preserve");
nA = string(dA.Properties.VariableNames);
blockA = [dA{:,1}, dA{:, "V(dcp)"}, dA{:, "V(dcn)"}, ...
          dA{:, find(startsWith(nA, "I("), 1)}];

pct    = [0; pct];
blocks = [{blockA}; blocks];
isA    = [true; false(nSteps, 1)];
cols   = {[1 2 3 4], [1 iV1 iV2 iI]};   % column map: A file vs sweep file

% Sort by choke size so the lines are drawn left to right
[pct, order] = sort(pct);
blocks = blocks(order);
isA    = isA(order);

%% Analyse every step
n = numel(pct);
res = struct("THD", zeros(n,1), "H", zeros(n,4), "Vavg", zeros(n,1), ...
             "Ripple", zeros(n,1), "Ipk", zeros(n,1));
ord = [5 7 11 13];
for s = 1:n
    c = cols{1 + ~isA(s)};
    B = blocks{s};
    [t, iu] = unique(B(:, c(1)));
    vdc = B(iu, c(2)) - B(iu, c(3));
    ia  = B(iu, c(4));

    tu = (t(1) : 1/fs : t(1) + Twin - 1/fs)';
    v  = interp1(t, vdc, tu);
    i  = interp1(t, ia,  tu);

    N    = numel(i);
    X    = fft(i) / N;
    amp  = 2 * abs(X(1 : floor(N/2) + 1));
    bins = round((1:Hmax) * f1 / (fs/N)) + 1;
    Ih   = amp(bins) / sqrt(2);

    res.THD(s)    = 100 * sqrt(sum(Ih(2:end).^2)) / Ih(1);
    res.H(s, :)   = 100 * Ih(ord) / Ih(1);
    res.Vavg(s)   = mean(v);
    res.Ripple(s) = max(v) - min(v);
    res.Ipk(s)    = max(abs(i));
end

Lmh = pct/100 * Zb / (2*pi*f1) * 1e3;   % choke inductance in mH
T = table(pct, Lmh, res.THD, res.H(:,1), res.H(:,2), res.H(:,3), res.H(:,4), ...
          res.Vavg, res.Ripple, res.Ipk, ...
          'VariableNames', ["Choke_pct", "L_mH", "THD_pct", "H5_pct", "H7_pct", ...
                            "H11_pct", "H13_pct", "Vavg_V", "Ripple_V", "Ipk_A"]);
disp(T)
writetable(T, fullfile(outDir, "p2_choke_sweep.csv"));

%% Figure 1: THD and main harmonics vs choke size
blue = [0.10 0.40 0.80]; grey = [0.55 0.55 0.55];
fig1 = figure("Color", "w", "Position", [100 100 820 420]);
hold on
plot(pct, res.THD, "-o", "LineWidth", 2.2, "Color", blue, "MarkerFaceColor", blue);
plot(pct, res.H(:,1), "--s", "LineWidth", 1.2, "Color", grey);
plot(pct, res.H(:,2), ":^",  "LineWidth", 1.2, "Color", grey);
grid on; box on
xlabel("Choke size (% of base impedance)");
ylabel("% of fundamental");
title("Grid-current THD falls quickly with the first few percent of choke");
legend(["THD", "5th harmonic", "7th harmonic"], "Location", "northeast");
if exist("theme", "file"), theme(fig1, "light"); end
exportgraphics(fig1, fullfile(figDir, "p2_sweep_thd.png"), "Resolution", 200);

%% Figure 2: DC-link voltage vs choke size
fig2 = figure("Color", "w", "Position", [100 100 820 420]);
yyaxis left
plot(pct, res.Vavg, "-o", "LineWidth", 2, "Color", blue, "MarkerFaceColor", blue);
ylabel("Average DC-link voltage (V)");
yyaxis right
plot(pct, res.Ripple, "-s", "LineWidth", 2, "Color", grey, "MarkerFaceColor", grey);
ylabel("DC-link ripple, peak-to-peak (V)");
ax = gca; ax.YAxis(1).Color = blue; ax.YAxis(2).Color = grey;
grid on; box on
xlabel("Choke size (% of base impedance)");
title("A larger choke smooths the DC link but lowers its voltage");
if exist("theme", "file"), theme(fig2, "light"); end
exportgraphics(fig2, fullfile(figDir, "p2_sweep_vdc.png"), "Resolution", 200);

%% Local function
function k = spiceScale(suffix)
% Multiplier for a SPICE number suffix (case-insensitive, "meg" = 1e6)
    switch lower(string(suffix))
        case "f",   k = 1e-15;
        case "p",   k = 1e-12;
        case "n",   k = 1e-9;
        case "u",   k = 1e-6;
        case "m",   k = 1e-3;
        case "k",   k = 1e3;
        case "meg", k = 1e6;
        case "g",   k = 1e9;
        otherwise,  k = 1;
    end
end