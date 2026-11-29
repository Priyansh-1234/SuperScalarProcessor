module fast_booth_datapath (
    input  wire               clk,
    input  wire               rst,
    input  wire               load_inputs,
    input  wire               load_output,
    input  wire signed [31:0] multiplicand,
    input  wire signed [31:0] multiplier,
    output reg signed  [31:0] result
);
  reg [31:0] multiplicand_register;
  reg [31:0] multiplier_register;

  always @(posedge clk or posedge rst) begin
    if (rst) begin
      multiplicand_register <= 32'd0;
      multiplier_register   <= 32'd0;
    end else if (load_inputs) begin
      multiplicand_register <= multiplicand;
      multiplier_register   <= multiplier;
    end
  end

  wire [32:0] Q = {multiplier_register, 1'b0};
  wire [15:0] zero;
  wire [15:0] negate;
  wire [15:0] double;

  genvar index;
  generate
    for (index = 0; index < 16; index = index + 1) begin : gen_radix4
      radix_4_encoder rad (
          .q2    (Q[2*index+2]),
          .q1    (Q[2*index+1]),
          .q0    (Q[2*index+0]),
          .zero  (zero[index]),
          .negate(negate[index]),
          .double(double[index])
      );
    end
  endgenerate
endmodule
