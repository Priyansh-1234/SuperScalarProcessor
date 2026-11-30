// Datapath of the fast booth multiplier
//
// Uses the fast booth encoding to generate only 16
// partial products instead of 32 partial products
//
// Utilizes a wallace tree for reduction of the sum of 17 values
// (16 partial products + 1 negate vector)
//
// @pararms:
//      * clk           : the clock at which the fast booth multipler runs
//      * rst           : reseting the values of fast booth multiplier
//      * load_inputs   : load the multiplicand and the multiplier into
//                        registers
//      * load_product  : load the product computed by the multiplier 
//      * multiplicand  : multiplicand of the multiplication
//      * multiplier    : multiplier of the multiplication
//      * lo            : low 32 bits of the product
//      * hi            : hi 32 bits of the product

module fast_booth_datapath (
    input  wire               clk,
    input  wire               rst,
    input  wire               load_inputs,
    input  wire               load_product,
    input  wire signed [31:0] multiplicand,
    input  wire signed [31:0] multiplier,
    output reg signed  [31:0] lo,
    output reg signed  [31:0] hi
);
  reg signed [31:0] multiplicand_register;
  reg signed [31:0] multiplier_register;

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

  wire signed [63:0] partial_product[15:0];
  generate
    for (index = 0; index < 16; index = index + 1) begin : gen_partial_products
      partial_product_generator ppg (
          .zero        (zero[index]),
          .negate      (negate[index]),
          .double      (double[index]),
          .index       (index[3:0]),
          .multiplicand(multiplicand_register),
          .result      (partial_product[index])
      );
    end
  endgenerate

  // for negation we only flipped the bits but we need to add 1
  // aswell for the 2's complement notation

  wire signed [63:0] negate_vector = {
    32'd0,
    1'b0,
    negate[15],
    1'b0,
    negate[14],
    1'b0,
    negate[13],
    1'b0,
    negate[12],
    1'b0,
    negate[11],
    1'b0,
    negate[10],
    1'b0,
    negate[9],
    1'b0,
    negate[8],
    1'b0,
    negate[7],
    1'b0,
    negate[6],
    1'b0,
    negate[5],
    1'b0,
    negate[4],
    1'b0,
    negate[3],
    1'b0,
    negate[2],
    1'b0,
    negate[1],
    1'b0,
    negate[0]
  };

  // Wire declarations for the wallace tree implementation
  wire signed [63:0] sum0[4:0];
  wire signed [63:0] carry0[4:0];

  wire signed [63:0] sum1[2:0];
  wire signed [63:0] carry1[2:0];

  wire signed [63:0] sum2[2:0];
  wire signed [63:0] carry2[2:0];

  wire signed [63:0] sum3[1:0];
  wire signed [63:0] carry3[1:0];

  wire signed [63:0] sum4;
  wire signed [63:0] carry4;

  wire signed [63:0] sum5;
  wire signed [63:0] carry5;

  // First level of carry save adders
  carry_save_adder64 csa00 (
      .A   (partial_product[0]),
      .B   (partial_product[1]),
      .C   (partial_product[2]),
      .Cout(carry0[0]),
      .Sum (sum0[0])
  );
  carry_save_adder64 csa01 (
      .A   (partial_product[3]),
      .B   (partial_product[4]),
      .C   (partial_product[5]),
      .Cout(carry0[1]),
      .Sum (sum0[1])
  );
  carry_save_adder64 csa02 (
      .A   (partial_product[6]),
      .B   (partial_product[7]),
      .C   (partial_product[8]),
      .Cout(carry0[2]),
      .Sum (sum0[2])
  );
  carry_save_adder64 csa03 (
      .A   (partial_product[9]),
      .B   (partial_product[10]),
      .C   (partial_product[11]),
      .Cout(carry0[3]),
      .Sum (sum0[3])
  );
  carry_save_adder64 csa04 (
      .A   (partial_product[12]),
      .B   (partial_product[13]),
      .C   (partial_product[14]),
      .Cout(carry0[4]),
      .Sum (sum0[4])
  );

  // Second level of carry save adders
  carry_save_adder64 csa10 (
      .A   (sum0[0]),
      .B   (carry0[0] << 1),
      .C   (sum0[1]),
      .Cout(carry1[0]),
      .Sum (sum1[0])
  );
  carry_save_adder64 csa11 (
      .A   (sum0[2]),
      .B   (carry0[1] << 1),
      .C   (carry0[2] << 1),
      .Cout(carry1[1]),
      .Sum (sum1[1])
  );
  carry_save_adder64 csa12 (
      .A   (sum0[3]),
      .B   (carry0[3] << 1),
      .C   (sum0[4] << 1),
      .Cout(carry1[2]),
      .Sum (sum1[2])
  );

  // Third level of carry save adders
  carry_save_adder64 csa20 (
      .A   (sum1[0]),
      .B   (carry1[0] << 1),
      .C   (sum1[1]),
      .Cout(carry2[0]),
      .Sum (sum2[0])
  );
  carry_save_adder64 csa21 (
      .A   (sum1[2]),
      .B   (carry1[1] << 1),
      .C   (carry1[2] << 1),
      .Cout(carry2[1]),
      .Sum (sum2[1])
  );
  carry_save_adder64 csa22 (
      .A   (carry0[4] << 1),
      .B   (partial_product[15]),
      .C   (negate_vector),
      .Cout(carry2[2]),
      .Sum (sum2[2])
  );

  // Fourth level of carry save adders
  carry_save_adder64 csa30 (
      .A   (sum2[0]),
      .B   (carry2[0] << 1),
      .C   (sum2[1]),
      .Cout(carry3[0]),
      .Sum (sum3[0])
  );
  carry_save_adder64 csa31 (
      .A   (carry2[1] << 1),
      .B   (sum2[2]),
      .C   (carry2[2] << 1),
      .Cout(carry3[1]),
      .Sum (sum3[1])
  );

  // Fifth level of carry save adders
  carry_save_adder64 csa40 (
      .A   (sum3[0]),
      .B   (carry3[0] << 1),
      .C   (sum3[1]),
      .Cout(carry4),
      .Sum (sum4)
  );

  // Sixth level of carry save adders
  carry_save_adder64 csa50 (
      .A   (sum4[1]),
      .B   (carry4 << 1),
      .C   (carry3[1] << 1),
      .Cout(carry5),
      .Sum (sum5)
  );

  wire [63:0] result;
  adder64 a (
      .A  (sum5),
      .B  (carry5 << 1),
      .Sum(result)
  );

  always @(posedge clk or posedge rst) begin
    if (rst) begin
      lo <= 32'd0;
      hi <= 32'd0;
    end else if (load_product) begin
      lo <= result[31:0];
      hi <= result[63:32];
    end
  end
endmodule
