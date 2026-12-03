# SuperScalar 5-Stage Pipelining Plan

This document captures the target 5-stage pipeline architecture (`IF → ID → EX → MEM → WB`) for `processor`, grounded in the Vivado implementation timing reports and designed for **100 MHz (`10.000 ns`) timing closure** and future **branch prediction** in `IF`.

---

## 1. Why the Multi-Cycle FSM Fails 100 MHz Timing

From `build/SuperScalar.runs/impl_1/processor_timing_summary_postroute_physopted.rpt` and `processor_timing_summary_routed.rpt`:
- **Pre-physopt**: `WNS = -2.340 ns`, `TNS = -2656.957 ns` (`2,633` failing endpoints)
- **Post-route physopt**: `WNS = -1.493 ns`, `TNS = -1581.258 ns` (`2,408` failing endpoints)

### Observed Critical Paths & Bottlenecks
1. **RF Read → ALU32 → `data_memory` → `data_ram` BRAM (`-1.493 ns` WNS, `-1.483 ns`, `-1.481 ns`)**
   - In `S_MEM_ACCESS`, `rf32` read (`LUT5 + MUXF7 + MUXF8`), `alu32` address addition, `data_memory` byte-lane alignment/enable decode, and `data_ram` (`64` `RAMB36E1` tiles) bank-decode routing all run in a single clock cycle (`10.629 ns` data delay + `0.737 ns` BRAM setup).
2. **Vector RF Read → Two-Stage `reds` Adder Tree → `write32_data` → `rf32` (`-1.486 ns`, `-1.484 ns`, `-2.340 ns` pre-physopt)**
   - In `S_EX_SIMD`, `rf128` feeds two cascaded 32-bit `CARRY4` adder chains (`subalu[0]`/`subalu[2]` → `subalu[1]`) plus the 6:1 `write32_data` mux and 15-register `rf32` fanout (`15–16` logic levels, `11.30–12.00 ns` data delay).
3. **Combinational FSM Control Decode + Half-Cycle ROM Clock**
   - `curr_state` decode sits in front of datapath muxes, and `instruction_rom` clocks on `~clk` (`5.000 ns` half-cycle fetch budget).
4. **Raw External `rst` Routing (`12.822 ns` recovery delay)**
   - External button `rst` (`N17` / `BTNC`) routes directly across the chip to `1,648` asynchronous `CLR` pins.
5. *(Already Fixed)* **Booth Multiplier Latches**: `result <= 64'd0;` inside `always @(*)` in `src/FastBoothMultiplier/partial_product_generator.v` previously inferred `1,360` `LDCE` latches and `10` LUT-gated `BUFGCTRL`s (fixed by using blocking `=`).

---

## 2. Target 5-Stage Pipeline Architecture

```mermaid
flowchart LR
    IF["IF: PC + Sync ROM"] -->|"IF/ID"| ID["ID: Decode + RF Read + Branch/Jump + 2-uOp AutoInc"]
    ID -->|"ID/EX"| EX["EX: Fwd Muxes + ALU32 + ALU128 Stg1 + FBM MUL/MAC"]
    EX -->|"EX/MEM"| MEM["MEM: Data RAM + Reduction Stg2"]
    MEM -->|"MEM/WB + BRAM dout"| WB["WB: 2:1 Mux + RF Write + Halt"]
    ID -.->|"1-Cycle Redirect + Flush IF/ID"| IF
    EX -.->|"EX/MEM Fwd to EX & ID"| ID
    MEM -.->|"MEM/WB Fwd to EX"| EX
    WB -.->|"WB-to-ID Bypass"| ID
```

### Stage Responsibilities
| Stage | Main Operations | Cycle Budget (10 ns target) |
|---|---|---|
| **IF** | `PC` register, `PC + 4`, synchronous `instruction_rom` read (`clka(clk)`) | ~2.5 ns (`PC` → `ROM` setup) |
| **ID** | Decode instruction, 2-micro-op auto-increment split, 3-port RF read (`rf32`, `rf128` + `WB` bypass), resolve all branches/jumps (`j`, `jal`, `jr`, `bz`/`bn`/`bg`/`bl`, `decj`) | ~4–6 ns (`RF`/`EX-MEM` bypass → `ID/EX` or `PC`) |
| **EX** | `3:1` forwarding muxes, `alu32` + `flags`, `cmov*` write-enable gating, `alu128` (`valign`, `splat`, `addv`..`norv`, Reduction Stage 1), multi-cycle `fbm32`/`fbm128` (`mul`/`mac`/`mulv`/`macv`) | ~6.0–6.5 ns (`ID/EX` → `alu32` → `EX/MEM`) |
| **MEM** | `data_memory` (`data_ram` driven strictly from `EX/MEM` flops), Reduction Stage 2 (combines `red_pair0` and `red_pair1`), pre-mux non-load scalar result | ~4.7–5.5 ns (`EX/MEM` → `RAMB36E1` setup) |
| **WB** | 2:1 `is_load ? mem_data : pipe_data` mux, writeback to `rf32`/`rf128`, sticky `halt` assertion | ~5.0–5.8 ns (`RAMB36E1` read → `rf32`/`rf128`) |

---

## 3. Detailed Design by Stage & Module

### 3.1 `IF` Stage & `instruction_memory.v`
- **Clocking**: Change `instruction_rom` from `.clka(~clk)` to `.clka(clk)` so fetch gets a full `10 ns` cycle.
- **ROM Output as `IF/ID` Instruction Register**: Since `instruction_rom` has `READ_LATENCY = 1` and `ena`, `rom.douta` is already registered on `posedge clk`:
  - Wire `.ena(~stall_if)` so `rom.douta` holds its current instruction across stalls.
  - Maintain a 1-bit `if_id_valid` FF (`rst` clears to `0`; otherwise on `!stall_id`, `if_id_valid <= ~flush_if_id`).
  - Gate output: `id_instruction = if_id_valid ? instruction_wire : 32'hC0000000` (`NOP`).
  - Register `if_id_pc_plus_4` alongside `if_id_valid` (updated when `!stall_id`) so `jal` and relative branches (`bz`/`bn`/`bg`/`bl`/`decj`) have the exact `pc + 4` of the instruction currently in `ID`.
- **Future Branch Predictor Hook**: When adding a branch predictor later in `IF`, `IF` drives `next_pc = pred_taken ? pred_target : pc_plus_4` and passes `if_id_pred_taken` / `if_id_pred_target` down `IF/ID`. `ID` then computes `mispredict = (if_id_pred_taken != id_branch_taken) || (id_branch_taken && (if_id_pred_target != id_target_pc))` and redirects `PC` on misprediction with only a **1-cycle penalty** (0 cycles on correct prediction).

### 3.2 `ID` Stage: Branch/Jump Resolution (1-Cycle Flush)
All 8 control-flow instructions resolve in **`ID`**, flushing only `IF/ID` (`flush_if_id = 1`) when taken:

| Instruction | Condition Check in `ID` | Target Calculation in `ID` | Hazard / Stall Rule |
|---|---|---|---|
| `j`, `jal` | Always taken | `{if_id_pc_plus_4[31:26], jta, 2'b00}` | None (`jal` sends `if_id_pc_plus_4` down `EX → MEM → WB` to `r15`) |
| `bz`, `bn`, `bg`, `bl` | Evaluated from registered `flags` (`zero`, `sign`) | `{if_id_pc_plus_4[31:2] + se_word_offset, 2'b00}` | **1-cycle stall** if `ID/EX` is valid and `id_ex_arithmetic == 1` (`add`, `sub`, `cmp`, `addi`, `decj` currently in `EX`) so `flags` latches cleanly first |
| `jr` | Always taken | `rs_id_val` (with `EX/MEM → ID` bypass) | **Stall** if `ID/EX` writes `rs` or `EX/MEM` is a load/reduction writing `rs` |
| `decj` | Taken if **`rs_id_val != 32'd1`** (fast equality compare, no adder!) | `{if_id_pc_plus_4[31:2] + se_word_offset, 2'b00}` | Same `rs` hazard/bypass as `jr`; still sends `rs - 1` down `EX → MEM → WB` to write `rf32[rs]` and update `flags` |

> **Why stall 1 cycle instead of forwarding `EX` ALU flags/results straight into `ID`?**
> Forwarding `EX` 32-bit subtraction + zero-detect NOR into `ID` branch compare + `PC` mux would rebuild a ~8.5–9 ns path. Using registered `flags` and `EX/MEM → ID` bypass keeps every stage comfortably under `6.5 ns`. When branch prediction is added later, `cmp → bz` stalls also disappear whenever predicted properly or scheduled with 1 instruction between `cmp` and `bz`.

### 3.3 `ID` Stage: 2-Micro-Op Auto-Increment Sequencer
For `lbi`, `lwi`, `lvi`, `sbi`, `swi`, `svi` (`opcode[7:6] == 2'b01`, `opcode[5:4] == 2'b11`, `opcode[3] == 1'b1`):
- **Why 2 micro-ops in `ID`**: `lbi`/`lwi` write both `rt` and `rs` in `rf32`, and keeping `rf32` single-write-port avoids adding a second write-port mux across all `15 × 32 = 480` scalar register flip-flops.
- **Sequencing with 1-bit `id_autoinc_pending` FF**:
  - **Beat 1 (`id_autoinc_pending == 0`)**:
    - Issues the normal load/store (`lb`/`lw`/`lv`/`sb`/`sw`/`sv`, with `increment` suppressed) into `ID/EX`.
    - Drives `stall_if = 1` (keeps the auto-increment instruction pinned in `IF/ID` for one more cycle).
    - Once Beat 1 actually advances (`!stall_id`, i.e., no upstream load-use/EX stall), sets `id_autoinc_pending <= 1'b1`.
  - **Beat 2 (`id_autoinc_pending == 1`)**:
    - Overrides decoded controls in `ID` to emit **`rs <- rs + {1, 4, 16}`** (`write32_en = 1`, `write_addr = rs_addr`, `alu32_src = incr_value`, `arithmetic = 0` so `flags` are NOT clobbered!).
    - Lets `stall_if` release (`0`) so the next instruction advances cleanly, and clears `id_autoinc_pending <= 1'b0` once Beat 2 enters `ID/EX`.
  - **Reset / Flush safety**: Clear `id_autoinc_pending <= 1'b0` on `rst` or `flush_id_ex` (note an instruction behind a taken branch cannot reach Beat 1 if `flush_if_id` is active).

### 3.4 Register Files (`register_file16x32.v` & `register_file4x128.v`)
- **3rd Read Port for `mac` / `macv`**:
  - Remove the `mac` mux on `rs_addr`/`rd_addr` (`vs_addr`/`vd_addr`).
  - Add a dedicated combinational `register3` output reading `rd_addr` (`vd_addr`) so `ID` reads all 3 source operands (`rs`/`rt`/`rd` or `vs`/`vt`/`vd`) simultaneously.
- **`WB → ID` Write-Through Bypass**:
  - Since RF writes occur on `posedge clk`, bypass `write_data` onto `register1`/`register2`/`register3` when `write_en && (write_addr == r_addr)` (preserving `r0 == 0` via `write_addr != 4'd0` in `rf32`; `v0` is writable in `rf128`).

### 3.5 `EX` Stage, Forwarding, `cmov*`, & Multi-Cycle Multipliers
- **Operand Forwarding (`3:1` Muxes)**:
  - Each of `rs`, `rt`, `rd` (`rf32`) and `vs`, `vt`, `vd` (`rf128`) selects from:
    1. `EX/MEM` (`ex_mem_write_en && !ex_mem_is_load && !ex_mem_is_reduction && ex_mem_dest == src` — and `dest != 0` for scalar)
    2. `MEM/WB` (`mem_wb_write_en && mem_wb_dest == src` — `mem_wb` already has BRAM load data or Stage-2 reduction result!)
    3. `ID/EX` registered operand
- **`cmovz` / `cmovn` / `cmovg` / `cmovl`**:
  - Evaluate `cmov_condition` from latched `flags` (`zero`, `sign`) in **`EX`**.
  - Gate write enable right in `EX`: `ex_write32_en_eff = id_ex_is_cmov ? cmov_condition : id_ex_write32_en`, and set `ex_scalar_result = rs_fwd`.
  - Untaken `cmov*` thus passes `write32_en = 0` into `EX/MEM`, preventing false forwarding to downstream instructions!
- **2-Stage SIMD Reduction (`alu128.v` + `MEM`)**:
  - Instantiate `alu128 #(.PIPELINED_REDUCTION(1))` in `EX` (`reduction = 1'b1` on `reds`/`reda`/`redo`/`redx` so `subalu[0]` computes `lane3 op lane2` → `red_pair0` and `subalu[2]` computes `lane1 op lane0` → `red_pair1`, while `PIPELINED_REDUCTION = 1` prevents `subalu[1]` from cascading combinatorially in the same cycle).
  - Register `red_pair0`, `red_pair1`, `red_func_class`, `red_logic_func`, and `is_reduction` into `EX/MEM`.
- **Multi-Cycle `MUL` / `MAC` / `MULV` / `MACV` in `EX`**:
  - Keep `fast_booth_multiplier32` and `fast_booth_multiplier128` as a multi-cycle unit inside `EX`:
    - Mini-FSM (`EX_IDLE → EX_MUL_WAIT → EX_MAC_ADD`):
      - On `EX_IDLE` when `id_ex_is_mul`: assert `mul32_start`/`mul128_start` for 1 cycle, stall `IF`/`ID`/`EX`, and **capture `rd_fwd` (or `vd_fwd`) into an accumulator holding register `ex_mac_acc`** (`32`-bit / `128`-bit) on the transition into `EX_MUL_WAIT`!
      - *Sanity Check Note*: Capturing `rd_fwd`/`vd_fwd` into `ex_mac_acc` (and letting `fbm` capture `rs_fwd`/`rt_fwd` via `load_inputs`) on that first cycle is **essential**, because downstream `MEM` and `WB` keep draining during the `EX` stall—otherwise forwarding from `EX/MEM` or `MEM/WB` into `rd_fwd` would disappear before `EX_MAC_ADD`!
      - While in `EX_MUL_WAIT` (and `EX_MAC_ADD` for `mac`/`macv`), drive `stall_if = 1`, `stall_id = 1`, `stall_ex = 1`, and `flush_ex_mem = 1` (inserting `NOP` bubbles into `EX/MEM`).
      - When `mul_done` asserts: `mul`/`mulv` commits `mul_result` into `EX/MEM`; `mac`/`macv` transitions to `EX_MAC_ADD`, computes `ex_mac_acc + mul_result` (`32`-bit or 4-lane `128`-bit adder), and commits into `EX/MEM`.

### 3.6 `MEM` & `WB` Stages (`data_memory.v`, Reduction Stage 2)
- **`MEM` Stage**:
  - `data_memory` inputs (`data_ram_en`, `store_bar_load`, `load_store_type`, `data_addr = ex_mem_alu_result[17:0]`, `scalar_input = ex_mem_store_scalar`, `vector_input = ex_mem_store_vector`) come directly from **`EX/MEM` flip-flops**—eliminating the `-1.493 ns` `rf32 → alu32 → data_ram` chain.
  - **Reduction Stage 2**: One 32-bit `adder32` (`ex_mem_red_pair0 + ex_mem_red_pair1`) and one 32-bit `logic_unit32` (`&`, `|`, `^`) compute the final scalar reduction result in `MEM` (~2.5 ns).
  - Pre-mux non-load scalar result before `MEM/WB`: `mem_scalar_result = ex_mem_is_reduction ? red_stage2_result : ex_mem_scalar_data`.
- **`WB` Stage**:
  - `data_ram` (`READ_LATENCY = 1`) outputs valid `scalar_result` / `vector_result` right after the `MEM → WB` clock edge (matching `byte_offset_reg` and `load_store_type_reg` in `data_memory.v`).
  - Fast 2:1 final writeback mux:
    - `write32_data = mem_wb_is_load ? scalar_result : mem_wb_scalar_data`
    - `write_data128 = mem_wb_is_load ? vector_result : mem_wb_vector_data`
  - **Precise `halt`**: Propagate `is_halt` through `ID/EX → EX/MEM → MEM/WB`. Latch sticky `halted <= 1'b1` when `mem_wb_is_halt` reaches `WB` (and freeze `IF`/`ID` once `halt` is decoded in `ID`), guaranteeing every older instruction finishes `MEM` and `WB` before `halt` goes high.

---

## 4. Hazard & Control Priority Summary

| Hazard / Event | Trigger Condition | Action |
|---|---|---|
| **Multi-cycle `EX` stall** *(highest)* | `mul`/`mac`/`mulv`/`macv` active in `EX` (`stall_ex == 1`) | `stall_if = 1`, `stall_id = 1`, `stall_ex = 1`, `flush_ex_mem = 1` *(suppresses `ID` branch redirects until `EX` un-stalls)* |
| **Load-use / Reduction-use** | `ID/EX` is load or reduction (`writes_dest`) & `ID` reads `dest` | `stall_if = 1`, `stall_id = 1`, `flush_id_ex = 1` |
| **`ID` Branch Flag Hazard** | `ID` is `bz`/`bn`/`bg`/`bl` & `ID/EX.arithmetic == 1` | `stall_if = 1`, `stall_id = 1`, `flush_id_ex = 1` |
| **`ID` `jr`/`decj` Reg Hazard** | `ID` is `jr`/`decj` reading `rs` & (`ID/EX` writes `rs` OR `EX/MEM` load/red writes `rs`) | `stall_if = 1`, `stall_id = 1`, `flush_id_ex = 1` |
| **Auto-increment Beat 1** | `ID` is `lbi`/`lwi`/`lvi`/`sbi`/`swi`/`svi` (`!id_autoinc_pending` & `!stall_id`) | `stall_if = 1`, `id_autoinc_pending <= 1` |
| **Taken Branch / Jump** | `id_branch_taken && !stall_id && if_id_valid` | `PC <= id_target_pc`, `flush_if_id = 1` |
| **`halt` in `ID`** | `id_is_halt && !stall_id` | Freeze `IF` (`stall_if = 1`), let `halt` drain to `WB` |

---

## 5. Reset Synchronizer & Timing Constraints

### 2-FF Async-Assert / Sync-Deassert Reset (`processor.v`)
```verilog
reg rst_sync1, rst_sync2;
always @(posedge clk or posedge rst) begin
  if (rst) begin
    rst_sync1 <= 1'b1;
    rst_sync2 <= 1'b1;
  end else begin
    rst_sync1 <= 1'b0;
    rst_sync2 <= rst_sync1;
  end
end
wire rst_sys = rst_sync2;
```
- **Why**: Pressing `BTNC` asserts reset immediately (even at `t = 0` in simulation). Releasing `BTNC` synchronizes de-assertion over 2 clock edges so every pipeline stage exits reset cleanly on the exact same `posedge clk`.

### XDC Additions (`constraints/timing.xdc`)
```tcl
set_false_path -from [get_ports rst]
set_false_path -to   [get_ports halt]
```

---

## 6. Suggested Implementation & Sanity-Check Order

1. **Fetch & RF Prep**: Update `instruction_memory.v` (`clka(clk)` + `stall`/`flush`), `register_file16x32.v`, and `register_file4x128.v` (3rd read port + `WB` bypass).
2. **Decode, Hazard & Forwarding (`hazard_unit.v`, `processor_controlpath.v`)**: Implement combinational `ID` decode, `id_autoinc_pending`, `EX` `MUL` mini-FSM, forwarding mux selects, and stall/flush equations.
3. **Datapath Pipeline (`processor_datapath.v`, `processor.v`)**: Wire `IF/ID`, `ID/EX`, `EX/MEM`, `MEM/WB`, `ID` branch unit, `EX` `cmov*` + `ex_mac_acc`, `MEM` Reduction Stage 2, and `rst_sys` synchronizer.
4. **Verify**:
   - Re-run existing module testbenches (`mul32_tb.v`, `mul128_tb.v`, `alu128_*.v`).
   - Run `sim/test_benches/processor_tb.v` on `sim/test_programs/test_all.asm` (`111 / 111` pass).
   - Write a dedicated pipeline hazard test (`test_hazards.asm`: RAW chains, load-use, `reds`→`cmp`→`bz`, `lw`→`jr`, tight `decj`, `lwi`/`swi` pointer reuse, `mul`/`mac` stalls + prior stores, speculative `halt`/stores behind taken branches).
   - Run Vivado synthesis + implementation and confirm `WNS >= 0.000 ns`, `TNS = 0.000 ns`, `0` latches, and `1` `BUFGCTRL`.
