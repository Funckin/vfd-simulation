%% p5_run_sweeps.m
% Phase 5: (1) switching-frequency sweep: current THD vs inverter losses
%          (2) SPWM vs SVPWM: output voltage range and THD
% Runs p5_inv3_sweep.slx (builds it first if missing). Saves PNGs and CSVs.

here  = fileparts(mfilename("fullpath"));
phase = fileparts(here);
mdl   = "p5_inv3_sweep";
mfile = fullfile(phase, "simulink", mdl + ".slx");
figdir = fullfile(phase, "figures"); datdir = fullfile(phase, "data");
if ~isfile(mfile), run(fullfile(here, "p5_build_sweep_model.m")); end
if ~bdIsLoaded(mdl), load_system(mfile); end

Vdc = 540; R = 5; f1 = 50; Tw = 0.04;   % analysis window = last 2 cycles

%% 1) Switching-frequency sweep (SPWM, m = 0.8)
fsw_list = [0.75 1 2 5 10 20] * 1e3;
m = 0.8;
n = numel(fsw_list);
THD = zeros(n,1); Ip = THD; phi = THD; Pcond = THD; Psw = THD; Pout = THD;

% Representative 1200 V / 50 A IGBT module (datasheet-style values, assumed)
dev = struct("Vce0",0.9, "rce",20e-3, "Vf0",1.0, "rd",15e-3, ...
             "Eon",3.5e-3, "Eoff",2.5e-3, "Erec",2.0e-3, "Vref",600, "Iref",50);
wave = struct();

for k = 1:n
    r = runCase(mdl, fsw_list(k), m, 0, f1, Tw);
    THD(k) = r.thd; Ip(k) = r.I1; phi(k) = r.phi;
    c = cos(phi(k)); I = Ip(k);
    % Conduction (per IGBT + diode pair, sinusoidal PWM), x6 devices
    Pt = dev.Vce0*I*(1/(2*pi) + m*c/8) + dev.rce*I^2*(1/8 + m*c/(3*pi));
    Pd = dev.Vf0*I*(1/(2*pi) - m*c/8) + dev.rd*I^2*(1/8 - m*c/(3*pi));
    Pcond(k) = 6*(Pt + Pd);
    % Switching: energy scaled linearly with current and voltage, averaged over a sine
    Psw(k) = 6 * fsw_list(k)/pi * (dev.Eon + dev.Eoff + dev.Erec) * (I/dev.Iref) * (Vdc/dev.Vref);
    Pout(k) = 3 * (I/sqrt(2))^2 * R;
    if fsw_list(k) == 1e3,  wave.lo = r; end
    if fsw_list(k) == 10e3, wave.hi = r; end
    fprintf("fsw = %5.0f Hz   THD = %5.2f %%   Ploss = %5.1f W\n", fsw_list(k), THD(k), Pcond(k)+Psw(k));
end
Ploss = Pcond + Psw;
eff = 100 * Pout ./ (Pout + Ploss);
T1 = table(fsw_list', THD, Ip, Pcond, Psw, Ploss, eff, ...
    'VariableNames', ["fsw_Hz","I_THD_pct","I1_peak_A","P_cond_W","P_sw_W","P_loss_W","efficiency_pct"]);
writetable(T1, fullfile(datdir, "p5_fsw_sweep.csv"));

% Figure: THD and losses vs fsw
f = figure("Position",[100 100 720 400]);
yyaxis left;  semilogx(fsw_list/1e3, THD, "-o", "LineWidth",1.5); ylabel("Current THD (%)");
yyaxis right; semilogx(fsw_list/1e3, Ploss, "-s", "LineWidth",1.5); ylabel("Inverter losses (W)");
xlabel("Switching frequency (kHz)"); grid on;
title("Switching frequency trade-off (SPWM, m = 0.8, 5 \Omega + 20 mH)");
exportgraphics(f, fullfile(figdir, "p5_fsw_tradeoff.png"), "Resolution", 200); close(f);

% Figure: loss breakdown
f = figure("Position",[100 100 720 400]);
bar(categorical(string(fsw_list/1e3) + " kHz", string(fsw_list/1e3) + " kHz"), [Pcond Psw], "stacked");
legend("Conduction","Switching","Location","northwest"); ylabel("Losses (W)"); grid on;
title("Inverter loss breakdown");
exportgraphics(f, fullfile(figdir, "p5_fsw_losses.png"), "Resolution", 200); close(f);

% Figure: phase current at 1 kHz vs 10 kHz (last cycle)
f = figure("Position",[100 100 720 400]);
idx = wave.lo.t >= wave.lo.t(end) - 1/f1;
plot((wave.lo.t(idx)-wave.lo.t(find(idx,1)))*1e3, wave.lo.ia(idx), "LineWidth",1); hold on;
plot((wave.hi.t(idx)-wave.hi.t(find(idx,1)))*1e3, wave.hi.ia(idx), "LineWidth",1.2);
xlabel("Time (ms)"); ylabel("i_a (A)"); grid on; legend("1 kHz","10 kHz");
title("Phase current ripple vs switching frequency");
exportgraphics(f, fullfile(figdir, "p5_fsw_iabc.png"), "Resolution", 200); close(f);

%% 2) SPWM vs SVPWM (fsw = 5 kHz)
m_list = [0.2 0.4 0.6 0.8 1.0 1.1 1.15];
Vll = zeros(numel(m_list), 2); THDm = Vll;
modes = ["SPWM", "SVPWM"];
for j = 1:2
    for k = 1:numel(m_list)
        r = runCase(mdl, 5e3, m_list(k), j-1, f1, Tw);
        Vll(k,j)  = sqrt(3) * r.V1 / sqrt(2);   % line-line RMS of the fundamental
        THDm(k,j) = r.thd;
        fprintf("%-5s m = %.2f   Vll = %5.1f V   THD = %5.2f %%\n", ...
            modes(j), m_list(k), Vll(k,j), THDm(k,j));
    end
end
T2 = table(m_list', Vll(:,1), Vll(:,2), THDm(:,1), THDm(:,2), 'VariableNames', ...
    ["m","Vll_rms_SPWM_V","Vll_rms_SVPWM_V","I_THD_SPWM_pct","I_THD_SVPWM_pct"]);
writetable(T2, fullfile(datdir, "p5_svpwm.csv"));

% Figure: references over one cycle (m = 1.0)
th = linspace(0, 2*pi, 1000)';
s  = [sin(th) sin(th-2*pi/3) sin(th+2*pi/3)];
zs = -(max(s,[],2) + min(s,[],2))/2;
f = figure("Position",[100 100 720 400]);
plot(th*180/pi, s(:,1), "LineWidth",1.5); hold on;
plot(th*180/pi, s(:,1)+zs, "LineWidth",1.5);
plot(th*180/pi, zs, "--", "LineWidth",1);
yline([1 -1], ":k"); xlim([0 360]); ylim([-1.2 1.2]); grid on;
xlabel("Angle (deg)"); ylabel("Reference (p.u. of carrier)");
legend("SPWM reference","SVPWM reference","Zero-sequence","Carrier limits","Location","southwest");
title("SPWM vs SVPWM reference, m = 1.0");
exportgraphics(f, fullfile(figdir, "p5_svpwm_refs.png"), "Resolution", 200); close(f);

% Figure: output voltage vs m
f = figure("Position",[100 100 720 400]);
plot(m_list, Vll(:,1), "-o", "LineWidth",1.5); hold on;
plot(m_list, Vll(:,2), "-s", "LineWidth",1.5);
plot(m_list, 0.612*m_list*Vdc, "--k");
xline([1 2/sqrt(3)], ":", ["SPWM limit","SVPWM limit"]);
xlabel("Modulation index m"); ylabel("Line-line voltage, fundamental (V rms)"); grid on;
legend("SPWM","SVPWM","0.612 m V_{dc} (linear)","Location","northwest");
title("Output voltage range, V_{dc} = 540 V");
exportgraphics(f, fullfile(figdir, "p5_svpwm_vll.png"), "Resolution", 200); close(f);

disp(T1); disp(T2);

%% Helper
function r = runCase(mdl, fsw, ma, svpwm, f1, Tw)
    assignin("base", "fsw", fsw); assignin("base", "ma", ma); assignin("base", "svpwm", svpwm);
    out = sim(mdl);
    tend = str2double(get_param(mdl, "StopTime"));
    tg = (tend - Tw : 1e-6 : tend - 1e-6)';
    [ti, u] = unique(out.i_abc.time, "last");
    [tv, w] = unique(out.v_abc.time, "last");
    ig = interp1(ti, out.i_abc.signals.values(u,:), tg);
    vg = interp1(tv, out.v_abc.signals.values(w,:), tg);
    N = numel(tg); k1 = round(f1*Tw) + 1;
    Fi = fft(ig); Fv = fft(vg);
    A = 2*abs(Fi(1:floor(N/2),:))/N;
    I1 = A(k1,:); h = A; h([1 k1],:) = 0;
    r.thd = 100 * mean(sqrt(sum(h.^2)) ./ I1);
    r.I1  = mean(I1);
    r.V1  = mean(2*abs(Fv(k1,:))/N);
    r.phi = abs(angle(Fv(k1,1) / Fi(k1,1)));
    r.t = tg; r.ia = ig(:,1);
end
