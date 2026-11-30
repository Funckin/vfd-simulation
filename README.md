# Variable-Frequency Drive Simulation

A variable-frequency drive (VFD) lets an induction motor run at any speed by turning the fixed 50 Hz grid into DC and then back into AC at whatever frequency and voltage the motor needs. I built one in simulation, one stage at a time, to understand how it works and why real drives are designed the way they are.

Each stage of the drive raises one design question, and each phase of the project answers one of them with simulation results:

| Phase | Question | Answer |
|---|---|---|
| 1. Rectifier | What does a diode rectifier do to the grid current? | It draws narrow pulses with 152 % THD. A 1 mH choke brings that to 94 %. |
| 2. Choke sweep | How large should the line choke be? | About 3 % of base impedance: THD 42 %, and the DC bus only drops from 551 V to 528 V. |
| 3. Inverter leg | How does PWM make AC, and what does dead time cost? | The load current is within 0.4 % of the hand calculation. 7.5 µs of dead time costs about 20 V. |
| 4. Simulink drive | What does a drive do for a motor? | V/f control cuts the start-up current from about 69 A to 23 A compared with a direct start. |
| 5. PWM sweep | Which switching frequency and modulation? | 5 kHz (0.64 % current THD, 98.1 % efficiency). SVPWM gives 15 % more voltage than SPWM. |
| 6. GUI | Can the results be explored without the code? | A MATLAB app with one tab each for the rectifier, inverter and motor. |

## How it works

```
Grid (400 V, 50 Hz) → Rectifier → DC link → Inverter (PWM) → Motor
                      └─── Phases 1–2 ───┘   └ Phases 3, 5 ┘
                                             └──── Phase 4 ────┘
```

The circuits are simulated in LTspice or Simulink, and MATLAB scripts read the results, compute harmonics with an FFT and produce the tables and figures. Each phase isolates one part of the drive. From Phase 3 on, the rectifier is replaced by an ideal 540 V DC source, so the inverter results aren't mixed up with rectifier ripple.

### Phases 1–2: rectifier and line choke

A six-diode bridge feeds a 470 µF capacitor and a 100 Ω load (about 2.9 kW) from a 400 V, 50 Hz grid. The diodes only conduct near the voltage peaks, so the grid current comes in short pulses full of 5th, 7th, 11th and 13th harmonics. A series choke spreads the pulses out. Its impedance grows with frequency, so it removes the high harmonics well and the 5th poorly.

![Grid current with and without a choke](phase1_rectifier/figures/p1_rect_AB_iline.png)

Phase 2 sweeps the choke from 0.5 to 5 % of the load's base impedance (Z_base = V²/P ≈ 55 Ω, so 0.88–8.75 mH), which is how line chokes are rated in practice. THD drops quickly up to about 3 % and then levels off, while every extra millihenry lowers the DC voltage:

| Choke | 0 % | 1 % | 3 % | 5 % |
|---|---|---|---|---|
| THD | 152 % | 79 % | 42 % | 34 % |
| V<sub>dc</sub> | 551 V | 538 V | 528 V | 522 V |

![THD vs choke size](phase2_choke_sweep/figures/p2_sweep_thd.png)

What remains at 3 % is mostly the 5th harmonic. Removing it would take a different rectifier (12-pulse or active front end), not a bigger choke.

### Phase 3: one inverter leg

One leg switches a 5 Ω + 20 mH load (standing in for a motor phase) between +270 V and −270 V. A 50 Hz sine reference with m = 0.8 is compared with a triangle carrier. The carrier runs at only 750 Hz here so the individual pulses are visible in the plots. The inductance smooths the current into a sine, and its RMS value (19.09 A) is within 0.4 % of the hand calculation:

$$I_{rms} = \frac{0.8 \cdot 270 / \lvert 5 + j\,2\pi \cdot 50 \cdot 0.02 \rvert}{\sqrt{2}} \approx 19.02\ \text{A}$$

A second circuit adds dead time (0, 3 and 7.5 µs at 5 kHz) by delaying each switch's turn-on. At 7.5 µs the voltage error is about $t_d f_{sw} V_{dc} \approx 20$ V, the current drops by about 7 %, and 5th and 7th harmonics show up.

### Phase 4: three-phase drive and motor

The Simulink model uses three inverter legs on a 540 V DC link. With the same RL load as Phase 3 it gives the same 27 A peak currents, which checks the model against LTspice. Then the load is replaced by Simscape's 5 HP, 460 V, 60 Hz, 4-pole induction motor.

Switched straight onto 60 Hz, the motor reaches about 1797 rpm in 0.13 s, but the current peaks at about 69 A and the torque at about 75 N·m, nearly 4× the rated 20 N·m.

With V/f control, the frequency ramps from 0 to 60 Hz in 0.5 s and the modulation index follows it, m = 0.05 + 0.95 · f/60. Keeping V/f constant keeps the motor's flux constant, and the 0.05 is a small boost to cover the stator resistance at low speed. The reference angle is integrated from the frequency (θ = ∫2πf dt) because the frequency changes during the ramp. A 10 N·m load is applied at 1 s.

![Speed and torque with V/f control](phase4_simulink_drive/figures/p4_inv3_vf_speed_torque.png)

| | Direct start | V/f ramp |
|---|---|---|
| Peak current | ≈ 69 A | ≈ 23 A |
| Peak torque | ≈ 75 N·m | ≈ 33 N·m |
| Time to full speed | 0.13 s | 0.5 s (set by the ramp) |

Under load the motor settles at about 1755 rpm. The speed oscillates a little between 0.1 and 0.3 s, because open-loop V/f is lightly damped at low frequency.

### Phase 5: switching frequency and SVPWM

`p5_build_sweep_model.m` copies the Phase 4 RL model and makes the carrier frequency, modulation index and modulation type variables, and `p5_run_sweeps.m` runs 20 simulations. Current THD comes from an FFT of the last two cycles. Inverter losses are calculated from the simulated current with the standard conduction and switching loss formulas for a sinusoidally modulated IGBT bridge. The device values are assumed: a typical 1200 V / 50 A module with V<sub>CE0</sub> = 0.9 V, r<sub>CE</sub> = 20 mΩ, and 8 mJ switching energy at 600 V, 50 A.

| f<sub>sw</sub> | Current THD | Losses | Efficiency |
|---|---|---|---|
| 0.75 kHz | 4.33 % | 74 W | 98.7 % |
| 2 kHz | 1.60 % | 83 W | 98.5 % |
| **5 kHz** | **0.64 %** | **105 W** | **98.1 %** |
| 10 kHz | 0.35 % | 141 W | 97.4 % |
| 20 kHz | 0.37 % | 213 W | 96.1 % |

![Switching frequency trade-off](phase5_pwm_sweep/figures/p5_fsw_tradeoff.png)

I chose 5 kHz: THD is already below 1 %, and going to 10 kHz would add 35 % more losses to halve it. The THD flattening above 10 kHz is a numerical limit (a 1 µs step leaves only 50 points per switching period at 20 kHz), not a real effect.

SVPWM is implemented by adding −(max + min)/2 of the three references to each reference. The motor only sees line-to-line voltages, so this cancels out, but it flattens the reference peaks and lets m go up to 2/√3 ≈ 1.155. From the same 540 V bus, the line voltage goes from 330 V to 380 V (+15 %), close to the theoretical V<sub>dc</sub>/√2 = 382 V. SPWM at the same m overmodulates and its THD rises.

![Output voltage, SPWM vs SVPWM](phase5_pwm_sweep/figures/p5_svpwm_vll.png)

### Phase 6: GUI

`p6_vfd_explorer.m` opens a three-tab app built with `uifigure`:

- **Rectifier:** choose a choke size and see THD, DC voltage and harmonics, interpolated from the Phase 2 data (instant).
- **Inverter:** choose switching frequency, m and SPWM/SVPWM, then run the Phase 5 model (5–10 s).
- **Motor:** choose V/f ramp or direct start, ramp time and load torque, then run a copy of the V/f model (30–60 s).

Simulations only start when you press **Run simulation**. The defaults reproduce the Phase 4 and 5 results.

## Tools

- **LTspice** for the rectifier and the single inverter leg (Phases 1–3)
- **MATLAB** for the analysis scripts, the FFT and loss calculations, and the GUI
- **Simulink** with **Simscape Electrical** (Specialized Power Systems blocks: Universal Bridge, PWM Generator, Asynchronous Machine) for Phases 4–6

## Getting started

You need LTspice for Phases 1–3, and MATLAB with Simulink and Simscape Electrical for Phases 4–6.

```bash
git clone https://github.com/funckin/vfd-simulation.git
```

The LTspice exports for Phases 1–2 are included in `data/`, so the analysis scripts run without re-running LTspice. Run each script from MATLAB; they find their files relative to their own location.

| Phase | To reproduce |
|---|---|
| 1 | Run `phase1_rectifier/matlab/p1_analyze_rectifier.m`. To regenerate the data, run `p1_rect_A_no_choke.asc` and `p1_rect_B_choke.asc` in LTspice and export `V(dcp)`, `V(dcn)` and `I(V1)` to `data/p1_rect_A.txt` and `data/p1_rect_B.txt`. |
| 2 | Run `phase2_choke_sweep/matlab/p2_analyze_choke_sweep.m`. To regenerate, run `p2_choke_sweep.asc` and export the same traces to `data/p2_choke_sweep.txt`. |
| 3 | Open and run `p3_inv_leg.asc` (750 Hz) and `p3_inv_leg_deadtime.asc` (dead-time sweep) in LTspice. |
| 4 | Run `p4_inv3_rl_load.slx` and `p4_inv3_motor.slx`. For V/f control, run `matlab/p4_build_vf_model.m` once, then `p4_inv3_vf.slx`. |
| 5 | Run `phase5_pwm_sweep/matlab/p5_run_sweeps.m`. It builds the model if it is missing and writes the CSVs and figures. |
| 6 | Run `phase6_gui/matlab/p6_vfd_explorer.m`. The Motor tab builds its model the first time it runs. |

## Project structure

Each phase has its own folder, and every file starts with its phase number:

```
phase1_rectifier/       ltspice/ circuits, data/ LTspice exports, matlab/ analysis + result CSVs, figures/
phase2_choke_sweep/     same layout as Phase 1
phase3_inverter_leg/    ltspice/, figures/
phase4_simulink_drive/  simulink/ models, matlab/ V/f model builder, figures/
phase5_pwm_sweep/       simulink/, matlab/ build + sweep scripts, data/ result CSVs, figures/
phase6_gui/             simulink/, matlab/ app + model builder
```

## Limitations

- The DC link in Phases 3–6 is an ideal 540 V source. No simulation runs the full chain from grid to motor.
- Inverter losses are an analytical estimate from assumed datasheet values, not a thermal simulation.
- The library motor is a 460 V / 60 Hz model. With SPWM, the 540 V bus only gives it about 72 % of its rated voltage, which is why the load is limited to about half the rated torque.
- Speed control is open-loop V/f. Dead-time compensation, closed-loop speed control and field-oriented control are natural next steps.
