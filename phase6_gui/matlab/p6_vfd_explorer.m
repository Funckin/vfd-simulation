function p6_vfd_explorer
%P6_VFD_EXPLORER  Interactive front end for the VFD project.
%   Tab 1 Rectifier : line choke size -> THD, DC voltage (Phase 2 LTspice data)
%   Tab 2 Inverter  : fsw, m, SPWM/SVPWM -> voltage, THD, losses (Phase 5 model)
%   Tab 3 Motor     : V/f ramp or direct start, load torque (Phase 4 V/f model)

%% Paths
here  = fileparts(mfilename("fullpath"));
phase = fileparts(here);
root  = fileparts(phase);
P.p2csv   = fullfile(root, "phase2_choke_sweep", "matlab", "p2_choke_sweep.csv");
P.p5mdl   = fullfile(root, "phase5_pwm_sweep", "simulink", "p5_inv3_sweep.slx");
P.p5build = fullfile(root, "phase5_pwm_sweep", "matlab", "p5_build_sweep_model.m");
P.p6mdl   = fullfile(phase, "simulink", "p6_vf_app.slx");
P.p6build = fullfile(here, "p6_build_vf_app_model.m");

%% Constants (same as Phases 4-5)
Vdc = 540; R = 5; f1 = 50; Tw = 0.04; ns = 1800;
dev = struct("Vce0",0.9, "rce",20e-3, "Vf0",1.0, "rd",15e-3, ...
             "Eon",3.5e-3, "Eoff",2.5e-3, "Erec",2.0e-3, "Vref",600, "Iref",50);
C = lines(3);

%% Window
fig = uifigure("Name", "VFD Explorer", "Position", [80 80 1150 650]);
g0  = uigridlayout(fig, [1 1], "Padding", [0 0 0 0]);
tg  = uitabgroup(g0);

%% Tab 1: Rectifier
[c1, k1, a1, a2] = makeTab(tg, "1. Rectifier", ["Current THD", "DC voltage", "DC ripple", "Peak line current"]);
uilabel(c1, "Text", "Line choke (% of Z_base)", "FontWeight", "bold");
lblChoke = uilabel(c1, "Text", "3.0 %");
sChoke = uislider(c1, "Limits", [0 5], "Value", 3, "MajorTicks", 0:1:5);
uilabel(c1, "Text", "Values are interpolated between the LTspice sweep points 0, 0.5, 1, 2, 3 and 5 %.", ...
    "WordWrap", "on", "FontColor", [0.4 0.4 0.4]);
rect = readtable(P.p2csv);
sChoke.ValueChangingFcn = @(~, e) updateRect(e.Value);
sChoke.ValueChangedFcn  = @(s, ~) updateRect(s.Value);
updateRect(3);

%% Tab 2: Inverter
[c2, k2, b1, b2] = makeTab(tg, "2. Inverter", ["Line-line voltage", "Current THD", "Inverter losses", "Efficiency"]);
uilabel(c2, "Text", "Switching frequency", "FontWeight", "bold");
dFsw = uidropdown(c2, "Items", ["0.75 kHz","1 kHz","2 kHz","5 kHz","10 kHz","20 kHz"], ...
    "ItemsData", [750 1e3 2e3 5e3 10e3 20e3], "Value", 5e3);
uilabel(c2, "Text", "Modulation index m", "FontWeight", "bold");
lblM = uilabel(c2, "Text", "0.80");
sM = uislider(c2, "Limits", [0.1 1.15], "Value", 0.8, "MajorTicks", [0.1 0.4 0.7 1 1.15]);
sM.ValueChangingFcn = @(~, e) set(lblM, "Text", sprintf("%.2f", e.Value));
uilabel(c2, "Text", "Modulation", "FontWeight", "bold");
dMod = uidropdown(c2, "Items", ["SPWM","SVPWM"], "ItemsData", [0 1], "Value", 0);
uibutton(c2, "Text", "Run simulation", "ButtonPushedFcn", @(~, ~) runInverter());
stInv = uilabel(c2, "Text", "Press Run (about 5-10 s).", "WordWrap", "on", "FontColor", [0.4 0.4 0.4]);
uilabel(c2, "Text", "540 V DC, 5 Ω + 20 mH per phase, 50 Hz. Losses: analytical estimate for a typical 1200 V / 50 A IGBT.", ...
    "WordWrap", "on", "FontColor", [0.4 0.4 0.4]);

%% Tab 3: Motor
[c3, k3, m1, m2] = makeTab(tg, "3. Motor (V/f)", ["Peak current", "Final speed", "Slip", "Peak torque"]);
uilabel(c3, "Text", "Start mode", "FontWeight", "bold");
dStart = uidropdown(c3, "Items", ["V/f ramp","Direct start"], "Value", "V/f ramp");
uilabel(c3, "Text", "Ramp time 0 to 60 Hz", "FontWeight", "bold");
lblRamp = uilabel(c3, "Text", "0.50 s");
sRamp = uislider(c3, "Limits", [0.1 2], "Value", 0.5, "MajorTicks", [0.1 0.5 1 1.5 2]);
sRamp.ValueChangingFcn = @(~, e) set(lblRamp, "Text", sprintf("%.2f s", e.Value));
uilabel(c3, "Text", "Load torque", "FontWeight", "bold");
lblLoad = uilabel(c3, "Text", "10 N·m");
sLoad = uislider(c3, "Limits", [0 20], "Value", 10, "MajorTicks", 0:5:20);
sLoad.ValueChangingFcn = @(~, e) set(lblLoad, "Text", sprintf("%.0f N·m", e.Value));
dStart.ValueChangedFcn = @(d, ~) set(sRamp, "Enable", d.Value == "V/f ramp");
uibutton(c3, "Text", "Run simulation", "ButtonPushedFcn", @(~, ~) runMotor());
stMot = uilabel(c3, "Text", "Press Run (about 30-60 s).", "WordWrap", "on", "FontColor", [0.4 0.4 0.4]);
uilabel(c3, "Text", "5 HP, 460 V, 60 Hz, 4-pole motor. The load is applied 0.5 s after the ramp ends.", ...
    "WordWrap", "on", "FontColor", [0.4 0.4 0.4]);

%% ---------------- Callbacks ----------------
    function updateRect(x)
        lblChoke.Text = sprintf("%.1f %%", x);
        ip = @(col) interp1(rect.Choke_pct, rect.(col), x, "pchip");
        k1(1).Text = sprintf("%.0f %%", ip("THD_pct"));
        k1(2).Text = sprintf("%.0f V",  ip("Vavg_V"));
        k1(3).Text = sprintf("%.1f V",  ip("Ripple_V"));
        k1(4).Text = sprintf("%.1f A",  ip("Ipk_A"));

        H = [ip("H5_pct") ip("H7_pct") ip("H11_pct") ip("H13_pct")];
        bar(a1, categorical(["5th","7th","11th","13th"], ["5th","7th","11th","13th"]), H, "FaceColor", C(1,:));
        ylim(a1, [0 100]); ylabel(a1, "% of fundamental"); grid(a1, "on");
        title(a1, "Line current harmonics");

        xs = linspace(0, 5, 200);
        plot(a2, xs, interp1(rect.Choke_pct, rect.THD_pct, xs, "pchip"), "Color", C(1,:), "LineWidth", 1.5);
        hold(a2, "on");
        plot(a2, rect.Choke_pct, rect.THD_pct, "o", "Color", C(1,:));
        plot(a2, x, ip("THD_pct"), "o", "MarkerFaceColor", C(2,:), "MarkerEdgeColor", C(2,:), "MarkerSize", 9);
        hold(a2, "off");
        xlabel(a2, "Choke (%)"); ylabel(a2, "Current THD (%)"); grid(a2, "on");
        title(a2, "THD vs choke size"); ylim(a2, [0 160]);
    end

    function runInverter()
        fsw = dFsw.Value; m = sM.Value; sv = dMod.Value;
        try
            stInv.Text = "Running..."; drawnow;
            mdl = ensureModel(P.p5mdl, P.p5build);
            assignin("base", "fsw", fsw); assignin("base", "ma", m); assignin("base", "svpwm", sv);
            tic; out = sim(mdl); t_run = toc;
            tend = str2double(get_param(mdl, "StopTime"));
            [tq, ig] = lastWindow(out.i_abc, tend);
            [~,  vg] = lastWindow(out.v_abc, tend);
            N = numel(tq); kf = round(f1*Tw) + 1;
            Fi = fft(ig); Fv = fft(vg);
            A = 2*abs(Fi(1:floor(N/2), :))/N;
            I1 = mean(A(kf,:)); h = A; h([1 kf],:) = 0;
            thd = 100*mean(sqrt(sum(h.^2)) ./ A(kf,:));
            V1  = mean(2*abs(Fv(kf,:))/N);
            c   = cos(abs(angle(Fv(kf,1)/Fi(kf,1))));
            mm  = min(m, 1);
            Pt = dev.Vce0*I1*(1/(2*pi) + mm*c/8) + dev.rce*I1^2*(1/8 + mm*c/(3*pi));
            Pd = dev.Vf0*I1*(1/(2*pi) - mm*c/8) + dev.rd*I1^2*(1/8 - mm*c/(3*pi));
            Ploss = 6*(Pt + Pd) + 6*fsw/pi*(dev.Eon+dev.Eoff+dev.Erec)*(I1/dev.Iref)*(Vdc/dev.Vref);
            Pout  = 3*(I1/sqrt(2))^2*R;

            k2(1).Text = sprintf("%.0f V", sqrt(3)*V1/sqrt(2));
            k2(2).Text = sprintf("%.2f %%", thd);
            k2(3).Text = sprintf("%.0f W", Ploss);
            k2(4).Text = sprintf("%.1f %%", 100*Pout/(Pout + Ploss));

            idx = tq >= tq(end) - 1/f1;
            tt = (tq(idx) - tq(find(idx, 1)))*1e3;
            plot(b1, tt, ig(idx,:), "LineWidth", 1.2);
            xlabel(b1, "Time (ms)"); ylabel(b1, "Current (A)"); grid(b1, "on");
            title(b1, "Phase currents, last cycle"); xlim(b1, [0 20]); ylim(b1, [-40 40]);

            f = (0:floor(N/2)-1)'/Tw;
            hp = 100*mean(h, 2)/I1;
            stem(b2, f/1e3, hp, "Marker", "none", "Color", C(1,:), "LineWidth", 1);
            xlabel(b2, "Frequency (kHz)"); ylabel(b2, "% of fundamental"); grid(b2, "on");
            title(b2, "Current harmonics"); xlim(b2, [0 3*fsw/1e3 + 0.5]);
            ylim(b2, [0 max(0.5, 1.1*max(hp))]);

            stInv.Text = sprintf("Done in %.0f s.", t_run);
        catch ME
            stInv.Text = "Failed.";
            uialert(fig, ME.message, "Simulation failed");
        end
    end

    function runMotor()
        if dStart.Value == "Direct start", t_ramp = 1e-3; else, t_ramp = sRamp.Value; end
        t_load = max(t_ramp, 0.3) + 0.5; t_stop = t_load + 0.5;
        try
            stMot.Text = "Running..."; drawnow;
            mdl = ensureModel(P.p6mdl, P.p6build);
            assignin("base", "t_ramp", t_ramp); assignin("base", "T_load", sLoad.Value);
            assignin("base", "t_load", t_load); assignin("base", "t_stop", t_stop);
            tic; out = sim(mdl); t_run = toc;
            t  = out.n_rpm.time; n = out.n_rpm.signals.values;
            Te = out.Te.signals.values;
            ti = out.i_abc.time; i = out.i_abc.signals.values;
            nEnd = mean(n(t > t_stop - 0.1));

            k3(1).Text = sprintf("%.0f A", max(abs(i(:))));
            k3(2).Text = sprintf("%.0f rpm", nEnd);
            k3(3).Text = sprintf("%.1f %%", 100*(ns - nEnd)/ns);
            k3(4).Text = sprintf("%.0f N·m", max(abs(Te)));

            yyaxis(m1, "left");  plot(m1, t, n, "LineWidth", 1.3); ylabel(m1, "Speed (rpm)"); ylim(m1, [0 2000]);
            yyaxis(m1, "right"); plot(m1, out.Te.time, Te, "LineWidth", 1); ylabel(m1, "Torque (N·m)");
            xlabel(m1, "Time (s)"); grid(m1, "on"); title(m1, "Speed and torque"); xlim(m1, [0 t_stop]);

            plot(m2, ti, i, "LineWidth", 0.8);
            xlabel(m2, "Time (s)"); ylabel(m2, "Current (A)"); grid(m2, "on");
            title(m2, "Phase currents"); xlim(m2, [0 t_stop]);

            stMot.Text = sprintf("Done in %.0f s.", t_run);
        catch ME
            stMot.Text = "Failed.";
            uialert(fig, ME.message, "Simulation failed");
        end
    end

    function [tq, xg] = lastWindow(s, tend)
        tq = (tend - Tw : 1e-6 : tend - 1e-6)';
        [tu, u] = unique(s.time, "last");
        xg = interp1(tu, s.signals.values(u,:), tq);
    end
end

%% ---------------- Local functions ----------------
function [ctrl, cards, ax1, ax2] = makeTab(tg, name, cardNames)
    t = uitab(tg, "Title", name);
    g = uigridlayout(t, [2 2]);
    g.ColumnWidth = {230, "1x"};
    g.RowHeight   = {80, "1x"};

    ctrl = uigridlayout(g, [14 1]);
    ctrl.Layout.Row = [1 2]; ctrl.Layout.Column = 1;
    ctrl.RowHeight = repmat({"fit"}, 1, 14);
    ctrl.RowSpacing = 8;

    cg = uigridlayout(g, [1 numel(cardNames)], "Padding", [0 0 0 0]);
    cg.Layout.Row = 1; cg.Layout.Column = 2;
    for k = 1:numel(cardNames)
        p  = uipanel(cg, "Title", cardNames(k));
        pg = uigridlayout(p, [1 1], "Padding", [4 2 4 2]);
        cards(k) = uilabel(pg, "Text", "-", "FontSize", 22, "FontWeight", "bold", ...
            "HorizontalAlignment", "center"); %#ok<AGROW>
    end

    pg2 = uigridlayout(g, [1 2], "Padding", [0 0 0 0]);
    pg2.Layout.Row = 2; pg2.Layout.Column = 2;
    ax1 = uiaxes(pg2); ax2 = uiaxes(pg2);
end

function mdl = ensureModel(file, buildScript)
    [~, mdl] = fileparts(file);
    if ~isfile(file), run(buildScript); end
    if ~bdIsLoaded(mdl), load_system(file); end
end
