%% Phase 4, step 3: build the V/f model from the direct-on-line model
% Opens p4_inv3_motor.slx, saves a copy as p4_inv3_vf.slx, replaces the
% three fixed 60 Hz sine references with a V/f ramp, replaces the constant
% load torque with a load step, and saves the new model.
%
% Run this file once from MATLAB (it lives in phase4_simulink_drive/matlab).
% The original p4_inv3_motor.slx is not changed.

%% Paths and names
here    = fileparts(mfilename("fullpath"));            % .../phase4_simulink_drive/matlab
simDir  = fullfile(here, "..", "simulink");
srcName = "p4_inv3_motor";
mdl     = "p4_inv3_vf";

if bdIsLoaded(srcName) || bdIsLoaded(mdl)
    error("Close %s.slx and %s.slx in Simulink first, then run this script again.", srcName, mdl);
end

load_system(fullfile(simDir, srcName + ".slx"));
save_system(srcName, fullfile(simDir, mdl + ".slx"));   % in-memory model is now p4_inv3_vf

pwm   = mdl + "/" + sprintf("PWM Generator\n(2-Level)");
motor = mdl + "/" + sprintf("Asynchronous Machine\nSI Units");

%% 1. Remove the fixed references and the constant load torque
for b = ["Sine Wave", "Sine Wave1", "Sine Wave2", "Mux", "Constant"]
    removeBlock(mdl + "/" + b);
end

%% 2. Add the V/f reference blocks
% Positions are placed to the left of the PWM Generator.
p  = get_param(pwm, "Position");          % [left top right bottom]
x0 = p(1) - 1050;  dx = 140;              % column spacing
y1 = p(2) - 130;                          % row 1: frequency -> sines
y2 = p(2) + 10;                           % row 2: V/f amplitude
w  = 80;  h = 40;
pos = @(col, y) [x0 + col*dx, y, x0 + col*dx + w, y + h];

addBlock("simulink/Sources/Ramp",                       mdl+"/f_ramp",        pos(0, y1), ...
         "Slope", "120", "start", "0", "InitialOutput", "0");                  % 0 -> 60 Hz in 0.5 s
addBlock("simulink/Discontinuities/Saturation",         mdl+"/f_limit",       pos(1, y1), ...
         "UpperLimit", "60", "LowerLimit", "0");                               % stop at 60 Hz
addBlock("simulink/Math Operations/Gain",               mdl+"/to_rad_per_s",  pos(2, y1), ...
         "Gain", "2*pi");                                                      % Hz -> rad/s
addBlock("simulink/Discrete/Discrete-Time Integrator",  mdl+"/theta",         pos(3, y1), ...
         "InitialCondition", "0", "SampleTime", "5e-6");                       % angle = integral of omega
addBlock("simulink/Sources/Constant",                   mdl+"/phase_offsets", pos(3, y1 + 70), ...
         "Value", "[0 -2*pi/3 2*pi/3]");                                       % 0, -120, +120 degrees
addBlock("simulink/Math Operations/Sum",                mdl+"/angles",        pos(4, y1), ...
         "Inputs", "++");
addBlock("simulink/Math Operations/Trigonometric Function", mdl+"/sines",     pos(5, y1), ...
         "Operator", "sin");
addBlock("simulink/User-Defined Functions/Fcn",         mdl+"/V_f_law",       pos(2, y2), ...
         "Expr", "0.05+0.95*u(1)/60");                                         % m = 0.05 at 0 Hz, 1.0 at 60 Hz
addBlock("simulink/Discontinuities/Saturation",         mdl+"/m_limit",       pos(3, y2), ...
         "UpperLimit", "1", "LowerLimit", "0");                                % stay in linear PWM
addBlock("simulink/Math Operations/Product",            mdl+"/Uref",          pos(5, y2), ...
         "Inputs", "2");                                                       % m * three sines

%% 3. Wire the reference chain
connect(mdl, "f_ramp/1",        "f_limit/1");
connect(mdl, "f_limit/1",       "to_rad_per_s/1");
connect(mdl, "to_rad_per_s/1",  "theta/1");
connect(mdl, "theta/1",         "angles/1");
connect(mdl, "phase_offsets/1", "angles/2");
connect(mdl, "angles/1",        "sines/1");
connect(mdl, "sines/1",         "Uref/1");
connect(mdl, "f_limit/1",       "V_f_law/1");      % branch of the frequency signal
connect(mdl, "V_f_law/1",       "m_limit/1");
connect(mdl, "m_limit/1",       "Uref/2");
add_line(mdl, "Uref/1", extractAfter(pwm, mdl + "/") + "/1", "autorouting", "smart");

%% 4. Load torque step: 0 -> 10 N*m at t = 1 s
q = get_param(motor, "Position");
addBlock("simulink/Sources/Step", mdl+"/Tm_step", [q(1)-160, q(2)-10, q(1)-100, q(2)+30], ...
         "Time", "1", "Before", "0", "After", "10");
add_line(mdl, "Tm_step/1", extractAfter(motor, mdl + "/") + "/1", "autorouting", "smart");

%% 5. Simulation settings and save
set_param(mdl, "StopTime", "1.5");
set_param(mdl + "/powergui", "SampleTime", "5e-6");
save_system(mdl);
open_system(mdl);
fprintf("Built %s.slx: V/f ramp 0-60 Hz in 0.5 s, load step 10 N*m at 1 s.\n", mdl);

%% Local functions
function removeBlock(blk)
% Delete a block together with all lines connected to it.
    if getSimulinkBlockHandle(blk) == -1
        warning("Block not found, skipped: %s", blk);
        return
    end
    lh = get_param(blk, "LineHandles");
    for f = fieldnames(lh)'
        for l = lh.(f{1})
            if l ~= -1, delete_line(l); end
        end
    end
    delete_block(blk);
end

function addBlock(lib, dst, position, varargin)
% Add a library block at a position and set its parameters.
    add_block(lib, dst, "Position", position);
    if ~isempty(varargin), set_param(dst, varargin{:}); end
end

function connect(mdl, src, dst)
    add_line(mdl, src, dst, "autorouting", "smart");
end
