# Verification plan and results provenance

## Historical report verification

The source report described a layered SystemVerilog testbench: bus request/response driver, shadow register model, independent CDC model, cycle-by-cycle monitor, targeted SVA, covergroups with address/direction/error crosses, and per-bit rise/fall coverage. Its stated result was 14 scenarios / 104 individual checks / no failures / no assertion violations / 100% functional and selected toggle coverage. Original simulator logs and coverage database are not included.

## Open reference regression

The reference checker models OUT and DIR independently of DUT error signaling, maintains a separate two-edge CDC reference, checks PRDATA and PSLVERR at ACCESS and SETUP, and compares pin data/direction and register values after clock edges. It records rising/falling transitions for every implemented DIR/OUT/IN and GPIO_OUT bit and fails if any bit lacks either edge.

Each of these 14 scenario categories runs in four configurations, covering both OUT_MASKED settings and GPIO widths of 1, 8 and 32.

| # | Scenario | Expected behavior |
|---|---|---|
| 1 | Reset and readback | All register and output values zero |
| 2 | All outputs | Written pattern drives all enabled pins |
| 3 | Output mask and stored state | Masked bits clamp; OUT remains unchanged; data reappears |
| 4 | Input CDC | Old value after first sampling edge, new after second |
| 5 | Write GPIO_IN | Error response, writable registers preserved |
| 6 | Unmapped / misaligned accesses | Error, deterministic zero read data |
| 7 | Boundary direction patterns | Direction transparency |
| 8 | Walking output bits | Independent per-bit output and readback |
| 9 | Adjacent APB transfers | WR→WR, WR→RD, RD→WR and RD→RD without idle |
| 10 | Reset during active transfer | Immediate register/pin clear; no retained invalid write |
| 11 | Walking input bits | Synchronized capture, reads and bit transitions |
| 12 | Asynchronous pin patterns with APB transfers | Continuous model agreement |
| 13 | Read after write / upstream-selected window | Readback; decode low 12 address bits only |
| 14 | Toggle closure | Each observed register/pin bit has at least one rise and fall |

Run the reference simulation with `make test`. The VCD is written to `build/apb_gpio.vcd`; in GTKWave inspect PCLK, PRESETn, PSEL, PENABLE, PADDR, PWRITE, PWDATA, PRDATA, PREADY, PSLVERR, gpio_in, gpio_out, gpio_dir and the two synchronizer stages.

The optional concurrent assertion module covers setup-to-access progression, stable control, PREADY, decoding, pin invariants and register stability. It is for a simulator supporting SVA and is not compiled by the Icarus workflow. No formal solver, native covergroup coverage computation, signoff CDC, synthesis, or hardware test claim is made by the open regression.

## Verified reference run — 20 December 2026

[GitHub Actions run](https://github.com/yagneswarg2005-ux/APB-GPIO-Slave/actions/runs/50626265811) completed successfully and uploaded the waveform.

| Width | OUT_MASKED | Scenarios | Transfers | Procedural checks |
|---:|---:|---:|---:|---:|
| 1 | 1 | 14 | 110 | 2,024 |
| 8 | 1 | 14 | 138 | 2,696 |
| 8 | 0 | 14 | 138 | 2,696 |
| 32 | 1 | 14 | 234 | 5,000 |
| **Total** | — | **56** | **620** | **12,416** |

These counts are from the reconstructed portable testbench, not the historical report's 104-check assertion/covergroup run.
