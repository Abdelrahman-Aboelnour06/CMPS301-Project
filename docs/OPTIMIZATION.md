# Area / CPI optimisation and dynamic prediction

Starting point: `main` at `73bff10`. Documents: the project PDF and the Q&A sheet (numbers below are Q&A row numbers).

## 1. Status of the numbers

| Quantity | How it was obtained |
|---|---|
| Correctness, CPI | Simulated with GHDL 4.1 |
| ALMs, registers from Quartus | Measured by the team with `quartus/compare.tcl`, see section 5 |
| Area proxy | Yosys Cyclone V mapping plus an ALM packing model. Only useful for comparing versions |

## 2. CPI

Counted as in Q&A 46, 47 and 53: clocks from reset release until the correct-path HLT is on the instruction-memory port; SWAP is one instruction; NOPs and the HLT count; flushed instructions do not.

| Program | Instructions | Original | Static | Dynamic |
|---|---|---|---|---|
| test1 | 62 | 105 (1.694) | 86 (1.387) | 86 (1.387) |
| test2 | 33 | 52 (1.576) | 41 (1.242) | 41 (1.242) |
| demo | 140 | 259 (1.850) | 208 (1.486) | 186 (1.329) |
| bubble | 325 | 539 (1.658) | 448 (1.378) | 414 (1.274) |
| calls | 80 | 168 (2.100) | 133 (1.663) | 119 (1.488) |
| bp_demo | 616 | 1283 (2.083) | 1015 (1.648) | 731 (1.187) |
| **total** | 1256 | 2406 (1.916) | 1931 (1.537) | 1577 (1.256) |

Reproduce with `python3 verify/cpi.py`. Lost cycles per event:

| Event | Original | Now |
|---|---|---|
| JMP, CALL, Jcc correctly predicted taken | 1 | 0 |
| Mispredicted Jcc | 3 | 2 |
| RET / RTI | 4 | 3 |
| Load-use | 1 | 1 |
| SWAP | 0 | 1 |

## 3. What changed

**Fetch address bypass (CPI).** A redirect target drives the RAM address in the cycle in which it is known, and PC becomes target + 1. Before, it was written to PC first. The select mux and the incrementer are the same hardware in a different order. As a consequence the wrong path can be one instruction longer, so a mispredict now also kills X1 and undoes a wrong-path HLT or RET.

**SWAP as two register moves (area).** The rename map (24 flip-flops, three 8:1 read muxes and two write muxes) is gone. SWAP issues `Rd <- Rs`, then `Rs <- old Rd`, and nothing can come between the two halves. Q&A 26 allows this. `R_values` now shows the architectural R0–R7; with renaming it showed wrong registers after a SWAP.

**Logic functions inside the carry chain (area).** An ALM in arithmetic mode has two 4-input functions in front of each adder bit. All ALU functions are written as F0(a,b) + F1(a,b) + cin, so AND, NOT and pass-through need no logic unit and no result mux.

**Rotate and mask instead of a two-way shifter (area).** Shift amounts are always immediates, so D decodes them completely and puts the mask on operand B, where the ALU's AND applies it. X1 only rotates, in three mux levels. The last bit shifted out is bit 0 or bit 31 of the rotated word.

**Register read and forwarding in X1 (area).** The two 32-bit operand registers are replaced by one 32-bit immediate / link register. The 4:1 read muxes of the two ports share their data inputs, which is the 4x2 crossbar that fits one ALM.

**One adder for all data-memory addresses (area).** Base + offset, SP and SP + 1 share a 12-bit adder in X2, as Q&A 8 requires.

**Interrupt without a full drain.** The micro-op enters the first empty D slot that has no unresolved jump ahead of it. Instructions already fetched still finish first, because the pipeline is in order.

**Five-bit decoder.** Opcode bit 3 only separates IADD from MOV. Undefined opcodes now alias to defined ones; the assembler cannot produce them.

## 4. Requirements check

| Requirement | State |
|---|---|
| PC and SP are 32 bits (Q&A 7) | Full 32-bit registers and arithmetic. **On main the upper 20 bits are tied to 0**. The processor never reads SP[31:12], so Quartus may remove those bits when `sp_out` is not connected to pins, as in the 72-pin wrapper |
| R0–R7 are flip-flops and visible (6, 27) | Yes |
| Load/store address in X2 (8), Jcc resolved in X2 (9) | Yes |
| RAM on the rising edge, one-cycle latency (41) | Yes, `data_mem.vhd` is unchanged |
| SHL/SHR update C, shift by 0 keeps C (3, 32, 51) | Yes |
| C is the borrow for SUB/CMP (14, 17) | Yes |
| LDM zero-extends, IADD sign-extends (36) | Yes |
| Taken Jcc clears the tested flag (35) | Yes |
| Flags kept in a shadow register for INT (4) | Yes |
| Return address after a branch resolved during an interrupt (37) | Yes, checked at every interrupt cycle |
| Wrong-path HLT has no effect (53); interrupt while halted ignored (39) | Yes |
| Static build selectable, same RTL (PDF, 43) | `DYNAMIC_PREDICTION = false` is the default |
| Assembler unchanged (28, 40) | Yes |
| Reset clears R0–R7 with everything else | Yes, for any pulse that covers a rising clock edge, in both register-file versions |

### To ask the TA

1. **Falling-edge register write.** Taken over from main, where the commit message already says "Needs TA OK". Q&A 41 forbids the falling edge for the memory and does not mention the register file. If it is refused, set `RF_FALLING_WRITE => false`: same cycle counts, about 36 more ALMs on the proxy.
2. **DSP blocks.** The documents do not mention them, so `USE_DSP_SHIFT` is off. The proxy shows a saving of only about 13 ALMs.

## 5. Area

Proxy, 72-pin wrapper. The range is ideal to loose flip-flop packing.

| Build | Flip-flops | ALM proxy |
|---|---|---|
| Original | 578 | 514–605 |
| **Static (ranked)** | 561 | **374–464** |
| Static, DSP rotator | 561 | 361–451 |
| Static, rising-edge register file | 563 | 410–500 |
| Dynamic (bonus) | 603 | 405–504 |

Quartus Prime Lite 25.1std, 5CSEMA5F31C6, 72 pins, default settings:

| Build | ALMs | Registers | RAM bits | DSP blocks | CPI (total above) | Correctness |
|---|---|---|---|---|---|---|
| Original | 618 | 598 | 131,072 | 0 | 1.916 | pass |
| Static | 556 | 568 | 131,072 | 0 | 1.537 | pass |
| Dynamic (bonus) | to be measured | | | | 1.256 | pass |

The 556 was measured before the short-reset fix, which changes one control signal. Keeping SP[31:12] in hardware would cost about 20 registers and 10 ALMs (proxy).

`cpu_pkg.vhd` also has two constants for the multiplexer structure, `KEEP_LEVELS` and `READ_MUX4`. The proxy gain depends on the mux levels staying separate, which is what `KEEP_LEVELS` asks for. Without it the proxy shows almost no gain, so run `compare.tcl sweep` and keep the constants of the best build.

## 6. Dynamic prediction (bonus)

`branch_predictor.vhd`: 16 two-bit saturating counters, indexed by the low PC bits, starting at "weakly taken". The target is the instruction's immediate as it leaves the RAM, which Q&A 43 accepts as "in fetch". The jump carries its prediction and the address of the other path to X2, where a wrong prediction is flushed.

## 7. Verification

| Run | Result |
|---|---|
| 10 unit / smoke benches, `tb_hazards`, `tb_system` | 12 of 12 pass |
| demo, test1 (also with an interrupt), test2, poll2, isr_pulse, bubble, calls, bp_demo | Pass in static and dynamic mode |
| Random programs + random interrupt, static | 960 programs, 127,744 instructions, 923 interrupts: no mismatch |
| Same, dynamic | 960 programs, 125,306 instructions, 894 interrupts: no mismatch |
| Interrupt at every possible cycle, static | 616 runs: no mismatch |
| Same, dynamic | 691 runs: no mismatch |
| Rising-edge register file / DSP rotator | 200 programs each: no mismatch |

`verify/stress.py` compares registers, SP, PC, flags, OUT.PORT, all 4096 memory words and the number of committed instructions with `verify/isa.py`, an ISA model written from the project documents. Programs contain HLT, RET, RTI, PUSH, STD, SWAP, INT and CALL on wrong paths. During development it found two bugs that the directed benches had missed (wrong return address pushed by an interrupt; a 32-bit vector word decoded as INT); both are fixed.

Not run here: Questa and Quartus. The scripts for both are included; the Quartus script was tested with a stand-in for the compiler.

## 8. Limitations

* **Clock rate.** X1 now contains register read, rotator, adder and zero detect, and with the falling-edge register write a value written in W has half a period to pass through all of it. Fmax will be lower than before. Neither document sets a minimum clock rate; `compare.tcl` reports Fmax.
* Fetching a word in the same cycle in which a store writes it returns the old word (code is not writable, Q&A 22 and 25).
* Nested interrupts overwrite the shadow flags (Q&A 13, 20).
