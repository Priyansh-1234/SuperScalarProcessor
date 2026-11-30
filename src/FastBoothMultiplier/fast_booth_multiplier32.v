// Top level module for multiplication of 32 bit numbers
//
// @params:
//      * clk           : the clock at which the fast booth multipler runs
//      * rst           : reseting the values of fast booth multiplier
//      * start         : whether to start the computation
//      * multiplicand  : multiplicand of the multiplication
//      * multiplier    : multiplier of the multiplication
//      * lo            : low 32 bits of the product
//      * hi            : hi 32 bits of the product
//      * busy          : whether the booth multiplier is busy
//      * done          : whether the booth multiplier is done

module fast_booth_multiplier32 (
    input  wire               clk,
    input  wire               rst,
    input  wire               start,
    input  wire signed [31:0] multiplicand,
    input  wire signed [31:0] multiplier,
    output wire signed [31:0] lo,
    output wire signed [31:0] hi,
    output wire               busy,
    output wire               done
);
  wire load_inputs;
  wire load_product;
  fast_booth_controlpath controlpath (
      .clk         (clk),
      .rst         (rst),
      .start       (start),
      .load_inputs (load_inputs),
      .load_product(load_product),
      .busy        (busy),
      .done        (done)
  );

  fast_booth_datapath datapath (
      .clk         (clk),
      .rst         (rst),
      .load_inputs (load_inputs),
      .load_output (load_product),
      .multiplicand(multiplicand),
      .multiplier  (multiplier),
      .lo          (lo),
      .hi          (hi)
  );
endmodule
