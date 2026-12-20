// Top-level Branch Predictor: 10-bit gshare + 256-entry 4-way set-associative BHT/BTB
// Predicts taken/not-taken and target PC combinationally in IF:
//   - BTB miss                     -> predict not taken
//   - BTB hit, unconditional jump  -> predict taken to btb_target
//   - BTB hit, conditional branch  -> predict taken iff gshare PHT MSB == 1
// Updates BHT on taken branches/jumps, and updates GBHR + PHT on every resolved
// conditional branch (bz, bn, bg, bl, decj) using the latched gshare_index.
//
// @params:
//      * clk                 : system clock
//      * rst                 : asynchronous active-high reset
//      * if_pc               : IF-stage PC for prediction lookup
//      * update_pht          : update enable for GBHR and PHT (conditional branches)
//      * update_direction    : actual branch direction (1: taken, 0: not taken)
//      * update_gshare_index : gshare index latched in IF/ID for the resolving branch
//      * update_btb          : update/allocate enable for BHT (taken branches/jumps)
//      * update_is_uncond    : 1 for unconditional jumps (j/jal/jr), 0 for conditional
//      * update_pc           : PC of the resolving branch/jump (from IF/ID)
//      * update_target       : resolved target PC of the branch/jump
//      * pred_taken          : 1 when IF predicts a taken branch/jump
//      * pred_target         : predicted target PC (valid when pred_taken == 1)
//      * gshare_index        : computed IF-stage gshare index to latch into IF/ID

module branch_predictor #(
    parameter HISTORY_BITS = 10,
    parameter ADDR_BITS    = 32,
    parameter NUM_SETS     = 64,
    parameter SET_BITS     = 6,
    parameter OFFSET_BITS  = 2
) (
    input  wire                    clk,
    input  wire                    rst,
    input  wire [ADDR_BITS-1:0]    if_pc,

    input  wire                    update_pht,
    input  wire                    update_direction,
    input  wire [HISTORY_BITS-1:0] update_gshare_index,

    input  wire                    update_btb,
    input  wire                    update_is_uncond,
    input  wire [ADDR_BITS-1:0]    update_pc,
    input  wire [ADDR_BITS-1:0]    update_target,

    output wire                    pred_taken,
    output wire [ADDR_BITS-1:0]    pred_target,
    output wire [HISTORY_BITS-1:0] gshare_index
);
  wire [HISTORY_BITS-1:0] branch_history;
  branch_history_register #(
      .HISTORY_BITS(HISTORY_BITS)
  ) gbhr (
      .clk             (clk),
      .rst             (rst),
      .update          (update_pht),
      .update_direction(update_direction),
      .branch_history  (branch_history)
  );

  // Use word-aligned PC bits [11:2] XORed with 10-bit global history
  assign gshare_index = if_pc[HISTORY_BITS+OFFSET_BITS-1 : OFFSET_BITS] ^ branch_history;

  wire gshare_pred;
  pattern_history_table #(
      .HISTORY_BITS(HISTORY_BITS)
  ) pht (
      .clk             (clk),
      .rst             (rst),
      .gshare_index    (gshare_index),
      .update          (update_pht),
      .update_index    (update_gshare_index),
      .update_direction(update_direction),
      .prediction      (gshare_pred)
  );

  wire btb_hit;
  wire btb_is_uncond;
  wire [ADDR_BITS-1:0] btb_target;
  branch_history_table #(
      .ADDR_BITS  (ADDR_BITS),
      .NUM_SETS   (NUM_SETS),
      .SET_BITS   (SET_BITS),
      .OFFSET_BITS(OFFSET_BITS)
  ) bht (
      .clk          (clk),
      .rst          (rst),
      .if_pc        (if_pc),
      .btb_hit      (btb_hit),
      .btb_is_uncond(btb_is_uncond),
      .btb_target   (btb_target),
      .upd_en       (update_btb),
      .upd_pc       (update_pc),
      .upd_target   (update_target),
      .upd_is_uncond(update_is_uncond)
  );

  assign pred_taken  = btb_hit && (btb_is_uncond || gshare_pred);
  assign pred_target = btb_target;
endmodule
