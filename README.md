# CMPS 301 — Six-Stage Pipelined Processor (VHDL)

A synthesizable 32-bit, six-stage (F / D / X1 / X2 / M / W) pipelined
processor for the CMPS 301 ISA.

```
rtl/        RTL, VHDL-93 (cpu_pkg.vhd + 15 modules, top.vhd = integrator)
tb/         self-checking testbenches, VHDL-2008
verify/     ISA model, randomised co-simulation, CPI comparison (Python + GHDL)
programs/   assembled programs (.mem), expected final states (.golden), .mif
quartus/    72-pin wrapper and the area-comparison script
scripts/    Questa scripts
docs/       OPTIMIZATION.md: design changes, measurements, open points
Assembler/  assembler (unchanged)
```

| generic of `top`     | default | meaning                                         |
|----------------------|---------|-------------------------------------------------|
| `DYNAMIC_PREDICTION` | `false` | `false` = static predict-taken (ranked build), `true` = 2-bit dynamic predictor (bonus) |
| `USE_DSP_SHIFT`      | `false` | one DSP block in the rotator                    |
| `RF_FALLING_WRITE`   | `true`  | R0–R7 written mid-W; `false` = rising edge plus a W bypass |

## 1. Running the tests with GHDL

Requirements: GHDL ≥ 1.0 (mcode, LLVM or GCC back end) and GNU make.

```sh
make all          # analyse everything, run all testbenches, exit 0 only if all PASS
make alu          # one module: runs tb/tb_alu.vhd  (any name from the manifest)
make top          # full-pipeline smoke test
make hazards      # load-use / mispredict / CALL-INT / hardware-IRQ programs
make system       # programs/demo.mem vs programs/demo.golden
make spec         # rebuild doc/spec.pdf
make clean
```

Each target runs exactly

```sh
ghdl -a --std=08 --workdir=build <all rtl and tb files, in dependency order>
ghdl -e --std=08 --workdir=build tb_<module>
ghdl -r --std=08 --workdir=build tb_<module> --assert-level=error --ieee-asserts=disable-at-0
```

A passing testbench prints `PASS tb_<module>` and ends through `std.env.finish`.
Any failed check reports `CHECK FAILED: ...` with `severity error`, which stops
GHDL with a non-zero exit code.

## 2. Running a program from a .mem file

`tb_system` loads a program image, releases reset, runs until the core halts
(HLT reached and older instructions drained), and compares the final state with
a golden file.

```sh
make system                                            # defaults below
make system MEM=programs/foo.mem GOLDEN=programs/foo.golden IN=00000000 IRQ=-1
```

| make var | generic       | meaning                                             | default               |
|----------|---------------|-----------------------------------------------------|-----------------------|
| `MEM`    | `MEM_FILE`    | program image                                       | `programs/demo.mem`   |
| `GOLDEN` | `GOLDEN_FILE` | expected final state                                | `programs/demo.golden`|
| `IN`     | `IN_VALUE`    | constant IN.PORT value (8 hex digits)               | `00000000`            |
| `IRQ`    | `IRQ_CYCLE`   | cycle of a 1-cycle INTR.IN pulse, `-1` = none      | `-1`                  |
| `DYNAMIC`| `DYNAMIC`     | `true` = dynamic predictor                          | `false`               |

The bundled golden file assumes these defaults.

### .mem format

```
# comment lines start with #, / or ;
@000                 # set the load address (hex)
00000010             # one 32-bit hex word per line, address auto-increments
00000100    # text after the word is ignored
@010
88800200    # 010: LDM R1, 0x200
```

Memory map conventions: `M[0]` reset vector, `M[1]` hardware-interrupt vector,
`M[2]`/`M[3]` vectors of `INT 0`/`INT 1`. The stack starts at 4095 and grows
down.

### Adding your own program

1. Hand-assemble the instructions with the encoding below. Lay them out in a
   new `programs/foo.mem`.
2. Write `programs/foo.golden` with any subset of
   `R0..R7`, `SP`, `CCR`, `OUT`, `PC`, one `NAME HEXVALUE` per line.
3. Run `make system MEM=programs/foo.mem GOLDEN=programs/foo.golden IRQ=-1`.

Instruction word: `[31:26] opcode | [25:23] Rdst | [22:20] Rsrc1 | [19:17] Rsrc2 | [16] index | [15:0] imm`.
Operand fields used by each instruction:

| form                          | fields                                              |
|-------------------------------|-----------------------------------------------------|
| `NOT/INC/IN/POP Rd`           | Rdst                                                |
| `OUT/PUSH Rs`                 | Rsrc1                                               |
| `MOV/SWAP Rd, Rs`             | Rdst, Rsrc1                                         |
| `ADD/SUB/AND Rd, Rs1, Rs2`    | Rdst, Rsrc1, Rsrc2                                  |
| `CMP Rs1, Rs2`                | Rsrc1, Rsrc2                                        |
| `SHL/SHR Rd, imm`             | Rdst, imm[4:0]                                      |
| `IADD Rd, Rs, imm`            | Rdst, Rsrc1, imm (sign-extended)                    |
| `LDM Rd, imm`                 | Rdst, imm (sign-extended)                           |
| `LDD Rd, off(Rs)`             | Rdst, Rsrc1 (base), imm (sign-extended offset)      |
| `STD Rs1, off(Rs2)`           | Rsrc1 (data), Rsrc2 (base), imm                     |
| `JMP/JZ/JN/JC/CALL target`    | imm (zero-extended)                                 |
| `INT i`                       | index bit 16                                        |

Random co-simulation against the ISA model, and the CPI table:

```sh
python3 verify/stress.py --irq --batches 50              # random programs + interrupts
python3 verify/stress.py --sweep --batches 5 --dynamic   # an interrupt at every cycle
python3 verify/cpi.py                                    # original vs static vs dynamic
```

## 3. Questa / ModelSim

`vsim -c -do scripts/questa_all.do` runs everything. More commands are in
`questa_test_commands.txt`; `scripts/ta_wave.do` sets up the demo waveform.

## 4. Quartus Prime Lite (Cyclone V 5CSEMA5F31C6)

```
quartus_sh -t quartus/compare.tcl          # original, static, DSP, dynamic
quartus_sh -t quartus/compare.tcl sweep    # plus structural variants
```

For a project of your own: add `rtl/*.vhd` (VHDL-93) and `quartus/top72.vhd`,
top-level entity `top72`, and copy the program's `.mif` to the project folder
as `program.mif`.

## 5. Top-level ports

| port       | dir | width        | description                         |
|------------|-----|--------------|-------------------------------------|
| `clk`      | in  | 1            | clock (rising edge)                 |
| `reset`    | in  | 1            | synchronous, active high            |
| `intr_in`  | in  | 1            | hardware interrupt request (edge)   |
| `in_port`  | in  | 32           | IN.PORT                             |
| `out_port` | out | 32           | OUT.PORT (registered)               |
| `R_values` | out | 8 × 32       | R0..R7 (`reg_array_t`), architectural values |
| `pc_out`   | out | 32           | PC: next address not yet fetched     |
| `sp_out`   | out | 32           | SP                                  |
| `ccr_out`  | out | 4            | CCR (bit0 Z, bit1 N, bit2 C)        |
| `halted`   | out | 1            | HLT reached (added for testbenches) |

Generic `PROG : mem_t` gives the initial memory image for simulation.
