// 10-bit Global Branch History Register (GBHR) for gshare prediction
// Shifts in the resolved outcome of each conditional branch on update.
//
// @params:
//      * clk              : system clock
//      * rst              : asynchronous active-high reset
//      * update           : shift enable (asserted when a conditional branch resolves)
//      * update_direction : resolved branch direction (1: taken, 0: not taken)
//      * branch_history   : current 10-bit global branch history

module branch_history_register #(
    parameter HISTORY_BITS = 10
) (
    input  wire                    clk,
    input  wire                    rst,
    input  wire                    update,
    input  wire                    update_direction,
    output wire [HISTORY_BITS-1:0] branch_history
);
  reg [HISTORY_BITS-1:0] gbhr;

  always @(posedge clk or posedge rst) begin
    if (rst) begin
      gbhr <= {HISTORY_BITS{1'b0}};
    end else if (update) begin
      gbhr <= {gbhr[HISTORY_BITS-2:0], update_direction};
    end
  end

  assign branch_history = gbhr;
endmodule
