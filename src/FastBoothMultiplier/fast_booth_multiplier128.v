// Top level module for SIMD multiplication
// multiplies 4 32 bit values at once
//
// @params:
//      * clk           : the clock at which the fast booth multipler runs
//      * rst           : reseting the values of fast booth multiplier
//      * start         : whether to start the computation
//      * multiplicand  : multiplicands of the multiplication
//      * multiplier    : multipliers of the multiplication
//      * lo            : low 32 bits of the all products
//      * hi            : hi 32 bits of the all product
//      * busy          : whether any of the booth multiplier is busy
//      * done          : whether all of the booth multiplier are done

module fast_booth_multiplier128 (
    input  wire                clk,
    input  wire                rst,
    input  wire                start,
    input  wire signed [127:0] multiplicand,
    input  wire signed [127:0] multiplier,
    output wire signed [127:0] lo,
    output wire signed [127:0] hi,
    output wire                busy,
    output wire                done
);
  wire [31:0] multiplicands[3:0];
  wire [31:0] multipliers  [3:0];

  assign multiplicands[0] = multiplicand[127:96];
  assign multiplicands[1] = multiplicand[95:64];
  assign multiplicands[2] = multiplicand[63:32];
  assign multiplicands[3] = multiplicand[31:0];

  assign multipliers[0]   = multiplier[127:96];
  assign multipliers[1]   = multiplier[95:64];
  assign multipliers[2]   = multiplier[63:32];
  assign multipliers[3]   = multiplier[31:0];

  wire [31:0] los[3:0];
  wire [31:0] his[3:0];
  wire [3:0] busys;
  wire [3:0] dones;

  genvar index;
  generate
    for (index = 0; index < 4; index = index + 1) begin : gen_fast_booth
      fast_booth_multiplier32 fbm32 (
          .clk         (clk),
          .rst         (rst),
          .start       (start),
          .multiplicand(multiplicands[index]),
          .multiplier  (multipliers[index]),
          .lo          (los[index]),
          .hi          (his[index]),
          .busy        (busys[index]),
          .done        (dones[index])
      );
    end
  endgenerate

  assign lo   = {los[0], los[1], los[2], los[3]};
  assign hi   = {his[0], his[1], his[2], his[3]};
  assign busy = |(busys);
  assign done = &(dones);

endmodule
