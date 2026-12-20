// 1024-entry Pattern History Table (PHT) for 10-bit gshare branch predictor
// Stores 2-bit saturating counters (reset to weakly not taken, 2'b01).
// Supports combinational lookup via gshare_index and synchronous update via
// update_index (the gshare index latched when the branch was fetched in IF).
//
// @params:
//      * clk              : system clock
//      * rst              : asynchronous active-high reset
//      * gshare_index     : lookup index (if_pc[11:2] ^ branch_history)
//      * update           : write enable when a conditional branch resolves in ID
//      * update_index     : latched gshare_index of the resolving branch
//      * update_direction : resolved branch outcome (1: taken, 0: not taken)
//      * prediction       : predicted direction MSB (1: taken, 0: not taken)

module pattern_history_table #(
    parameter HISTORY_BITS = 10
) (
    input  wire                    clk,
    input  wire                    rst,
    input  wire [HISTORY_BITS-1:0] gshare_index,
    input  wire                    update,
    input  wire [HISTORY_BITS-1:0] update_index,
    input  wire                    update_direction,
    output wire                    prediction
);
  localparam ENTRIES = (1 << HISTORY_BITS);

  reg [1:0] pht[0:ENTRIES-1];

  integer index;
  always @(posedge clk or posedge rst) begin
    if (rst) begin
      for (index = 0; index < ENTRIES; index = index + 1) begin
        pht[index] <= 2'b01;  // Weakly not taken
      end
    end else if (update) begin
      if (update_direction) begin
        if (pht[update_index] != 2'd3) begin
          pht[update_index] <= pht[update_index] + 2'd1;
        end
      end else begin
        if (pht[update_index] != 2'd0) begin
          pht[update_index] <= pht[update_index] - 2'd1;
        end
      end
    end
  end

  assign prediction = pht[gshare_index][1];
endmodule
