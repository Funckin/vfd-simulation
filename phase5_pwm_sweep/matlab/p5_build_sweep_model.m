%% p5_build_sweep_model.m
% Builds phase5_pwm_sweep/simulink/p5_inv3_sweep.slx from the Phase 4 RL model.
% Changes:
%   - carrier frequency -> variable fsw, sine amplitude -> variable ma
%   - zero-sequence injection: u = sin - svpwm*(max+min)/2  (svpwm = 0 SPWM, 1 SVPWM)
%   - To Workspace logging of Vabc and Iabc

here  = fileparts(mfilename("fullpath"));
phase = fileparts(here);
root  = fileparts(phase);
src   = fullfile(root, "phase4_simulink_drive", "simulink", "p4_inv3_rl_load.slx");
dst   = fullfile(phase, "simulink", "p5_inv3_sweep.slx");

mdl = "p5_inv3_sweep";
if bdIsLoaded(mdl), close_system(mdl, 0); end
copyfile(src, dst, "f");
load_system(dst);

b   = @(n) char(mdl + "/" + n);
pwm = b("PWM Generator" + newline + "(2-Level)");
vim = b("Three-Phase" + newline + "V-I Measurement");

% Default values so the model also runs on its own
assignin("base", "fsw", 5e3); assignin("base", "ma", 0.8); assignin("base", "svpwm", 0);
set_param(mdl, "PreLoadFcn", "fsw = 5e3; ma = 0.8; svpwm = 0;");

% Parameters as variables
for s = ["Sine Wave", "Sine Wave1", "Sine Wave2"]
    set_param(b(s), "Amplitude", "ma");
end
set_param(pwm, "Fc", "fsw");

% Remove Mux -> PWM line
lh = get_param(b("Mux"), "LineHandles");
delete_line(lh.Outport(1));

% Zero-sequence injection blocks
mp = get_param(b("Mux"), "Position");
x = mp(3) + 40; y = mp(2);
add_block("simulink/Math Operations/MinMax", b("ref_max"), "Function", "max", "Inputs", "1", ...
    "Position", [x y+70 x+40 y+100]);
add_block("simulink/Math Operations/MinMax", b("ref_min"), "Function", "min", "Inputs", "1", ...
    "Position", [x y+120 x+40 y+150]);
add_block("simulink/Math Operations/Sum", b("max_plus_min"), "Inputs", "++", ...
    "Position", [x+80 y+90 x+110 y+130]);
add_block("simulink/Math Operations/Gain", b("zero_seq"), "Gain", "-0.5*svpwm", ...
    "Position", [x+150 y+95 x+210 y+125]);
add_block("simulink/Math Operations/Sum", b("add_zero_seq"), "Inputs", "++", ...
    "Position", [x+250 y x+280 y+40]);

ph = @(p) get_param(p, "PortHandles");
mux = ph(b("Mux")); mx = ph(b("ref_max")); mn = ph(b("ref_min"));
s1 = ph(b("max_plus_min")); g = ph(b("zero_seq")); s2 = ph(b("add_zero_seq")); pw = ph(pwm);
add_line(mdl, mux.Outport(1), s2.Inport(1), "autorouting", "on");
add_line(mdl, mux.Outport(1), mx.Inport(1), "autorouting", "on");
add_line(mdl, mux.Outport(1), mn.Inport(1), "autorouting", "on");
add_line(mdl, mx.Outport(1),  s1.Inport(1), "autorouting", "on");
add_line(mdl, mn.Outport(1),  s1.Inport(2), "autorouting", "on");
add_line(mdl, s1.Outport(1),  g.Inport(1),  "autorouting", "on");
add_line(mdl, g.Outport(1),   s2.Inport(2), "autorouting", "on");
add_line(mdl, s2.Outport(1),  pw.Inport(1), "autorouting", "on");

% Logging
vp = get_param(vim, "Position");
add_block("simulink/Sinks/To Workspace", b("log_vabc"), "VariableName", "v_abc", ...
    "SaveFormat", "Structure With Time", "MaxDataPoints", "inf", "SampleTime", "-1", ...
    "Position", [vp(3)+60 vp(4)+40 vp(3)+130 vp(4)+60]);
add_block("simulink/Sinks/To Workspace", b("log_iabc"), "VariableName", "i_abc", ...
    "SaveFormat", "Structure With Time", "MaxDataPoints", "inf", "SampleTime", "-1", ...
    "Position", [vp(3)+60 vp(4)+80 vp(3)+130 vp(4)+100]);
v = ph(vim); lv = ph(b("log_vabc")); li = ph(b("log_iabc"));
add_line(mdl, v.Outport(1), lv.Inport(1), "autorouting", "on");
add_line(mdl, v.Outport(2), li.Inport(1), "autorouting", "on");

set_param(mdl, "StopTime", "0.1", "ReturnWorkspaceOutputs", "on");
save_system(mdl);
fprintf("Built %s\n", dst);
