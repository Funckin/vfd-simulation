%% p6_build_vf_app_model.m
% Builds phase6_gui/simulink/p6_vf_app.slx from the Phase 4 V/f model.
% Changes:
%   - ramp time, load torque, load time and stop time -> variables
%     (t_ramp, T_load, t_load, t_stop)
%   - To Workspace logging of speed (rpm), torque and phase currents

here  = fileparts(mfilename("fullpath"));
phase = fileparts(here);
root  = fileparts(phase);
src   = fullfile(root, "phase4_simulink_drive", "simulink", "p4_inv3_vf.slx");
dst   = fullfile(phase, "simulink", "p6_vf_app.slx");

mdl = "p6_vf_app";
if bdIsLoaded(mdl), close_system(mdl, 0); end
copyfile(src, dst, "f");
load_system(dst);
b = @(n) char(mdl + "/" + n);

defaults = "t_ramp = 0.5; T_load = 10; t_load = 1; t_stop = 1.5;";
evalin("base", defaults);
set_param(mdl, "PreLoadFcn", defaults);

set_param(b("f_ramp"),  "Slope", "60/t_ramp");
set_param(b("Tm_step"), "Time", "t_load", "After", "T_load");
set_param(mdl, "StopTime", "t_stop", "ReturnWorkspaceOutputs", "on");

% Logging (every 4th sample is enough for plotting)
logs = { "Gain",                                   1, "n_rpm";
         "Bus" + newline + "Selector",             2, "Te";
         "Three-Phase" + newline + "V-I Measurement", 2, "i_abc" };
for k = 1:size(logs, 1)
    srcBlk = b(logs{k,1});
    p = get_param(srcBlk, "Position");
    name = b("log_" + logs{k,3});
    add_block("simulink/Sinks/To Workspace", name, "VariableName", logs{k,3}, ...
        "SaveFormat", "Structure With Time", "MaxDataPoints", "inf", ...
        "Decimation", "4", "SampleTime", "-1", ...
        "Position", [p(3)+80, p(4)+20+30*k, p(3)+150, p(4)+40+30*k]);
    sp = get_param(srcBlk, "PortHandles");
    dp = get_param(name, "PortHandles");
    add_line(mdl, sp.Outport(logs{k,2}), dp.Inport(1), "autorouting", "on");
end

save_system(mdl);
fprintf("Built %s\n", dst);
