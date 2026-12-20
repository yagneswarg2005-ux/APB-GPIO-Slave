# APB-controlled GPIO peripheral — technical report summary

**Source:** Mini_Project_Report_v3_Final_updated.docx (24-page academic mini-project report). Course: 21ECE469J VLSI Design and Verification using System Verilog, Semester VII, 2026–2027 (odd semester), SRM Institute of Science and Technology.

## Abstract

The project designs a register-programmed GPIO peripheral as an AMBA APB slave. It occupies one selected 4 KB memory window, exposes a 32-bit register interface with configurable GPIO width from 1 to 32 bits, and completes ACCESS transfers without wait states. The architecture combines an address decoder, direction and output registers, direction-aware data masking, and a two-stage input synchronizer.

The original report documents verification through self-checking golden models, 14 directed and corner-case scenarios, protocol/design assertions, functional coverage and bit-toggle coverage. This repository summarizes those original results and provides a separate reproducible reference implementation from the documented behavior.

## Problem and design objectives

- Synchronous bus logic must interact with asynchronous external pins without directly using metastable sampling nodes in the bus read path.
- Software should independently configure pin direction and output data. Switching a pin temporarily to input must preserve its output register value.
- Invalid address, misalignment and write-to-read-only errors should be observable and must not modify writable registers.
- A lightweight register-mapped peripheral should avoid unnecessary high-throughput bus machinery.
- Verification should check protocol timing, internal state, input sampling, pin behavior, error rejection and coverage.

## Design blocks

1. APB interface: combinational response and access-qualified writes. PREADY = 1.
2. GPIO_OUT: independent writable storage for output data.
3. GPIO_DIR: independent writable direction bits; drives output-enable data for pad integration.
4. Directional mask: gpio_out = OUT_MASKED ? (reg_out & reg_dir) : reg_out.
5. Input synchronizer: each input bit passes through two flip-flops clocked by PCLK; GPIO_IN reads the second stage.
6. Error decode: only exact offsets 0x000, 0x004 and 0x008 are recognized. GPIO_IN cannot be written.

The design follows the report's 32-bit, word-aligned interface and 1..32 GPIO_WIDTH parameter. OUT_MASKED selects the clamp behavior. The upstream interconnect decodes the peripheral's window; only PADDR[11:0] selects an internal register.

## APB protocol

A standard transfer consists of setup (PSEL = 1, PENABLE = 0) followed by access (PSEL = 1, PENABLE = 1). For this zero-wait design, completion occurs at the next clock edge with PREADY high. Consecutive transfers can use adjacent setup/access pairs without an idle cycle. They are not pipelined or simultaneous transactions.

| Register | Offset | Access | Reset | Semantics |
|---|---:|---|---:|---|
| GPIO_OUT | 0x000 | Read/write | 0 | Low GPIO_WIDTH bits stored, zero-extension on read |
| GPIO_DIR | 0x004 | Read/write | 0 | 1 means output / 0 means input |
| GPIO_IN | 0x008 | Read-only | 0 | Read the synchronized input stage |
| Other offset | — | Invalid | — | PSLVERR asserted, PRDATA = 0 |

The reference implementation uses access-phase-only PSLVERR and zero read data for setup/idle, writes and errors. This resolves inconsistent excerpts in the source report (one snippet used PSEL-only error decoding, while the test plan expected error deasserted during setup; another passage mentioned DEADBEEF, whereas the register map and observations used zero). It follows the latter observation-table behavior. This choice is explicitly recorded rather than pretending to reproduce the unavailable original source byte-for-byte.

The report lists APB4; the reproduced full-word subset does not implement PSTRB or PPROT. Standard integration requires appropriate bridging or a further wrapper for masters that use those fields.

## CDC and pad control

The synchronizer updates sync_1 from gpio_in and reg_in from the previous sync_1. In digital simulation, a stable transition applied before the first sampling edge reaches reg_in at the second sampling edge. Absolute time from an asynchronous transition depends on the phase relative to PCLK; metastability can also alter effective latency. The two-stage structure reduces metastability propagation probability; simulation alone does not prove MTBF, physically safe CDC or coherent capture of unrelated multi-bit asynchronous data.

GPIO direction and data remain independent. Masked gpio_out is zero for input-configured pins and the intended value reappears when the direction bit is set again. This is a logic-level behavior; physical pad contention requires use of gpio_dir as the I/O output-enable. No actual pad cell or high-impedance driver is modeled here.

## Original report results and observations

The report records 14 passing targeted scenarios, 104 checks, zero testbench failures and zero SVA violations, and 100% functional plus selected bit-toggle coverage. These are historical project-reported simulation figures, not new synthesis, physical signoff or formal proof results.

| Example | Reported expected and observed result |
|---|---|
| Reset | OUT, DIR, IN zero |
| DIR = FF, OUT = A5 (8-bit) | gpio_out = A5 |
| DIR = 0F, OUT remains A5 | gpio_out = 05 |
| Invert input | first sampling edge old; second edge new |
| Read synchronized input 3C | PRDATA = 0000003C |
| Write GPIO_IN | PSLVERR high, register state preserved |
| Access offset 00C or 001 | PSLVERR high, PRDATA zero |
| Back-to-back accesses / async changes | scoreboard match |

## Applications and trade-offs

APB fits low-bandwidth control-plane GPIO because it requires a simple decoder/read mux/register bank. Compared with AXI or AHB, it avoids burst and outstanding-transaction machinery unnecessary for basic register access. An SoC interconnect can place the GPIO behind a high-speed bus bridge, allowing normal software memory-mapped requests. Common use cases include LED outputs, switches, status lines and simple digital sensor control.

Future work includes interrupt generation, input filtering/debounce, physical pad control, wake-up logic, and actual synthesis/CDC/timing characterization.

## References cited by the original report

- Arm AMBA APB Protocol Specification (IHI 0024).
- IEEE SystemVerilog standard (IEEE 1800).
- SystemVerilog design and verification texts by Stuart Sutherland, Chris Spear and Greg Tumbush.
- Clifford E. Cummings, CDC design and verification techniques.

This Markdown report is a technical extraction; the original university template, certificate/evaluation sheets, and unavailable artifact files are not represented as submitted deliverables.
