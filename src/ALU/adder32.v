// Adder module for 32 bit ALU
// @params:
//    * input1      : first input to be added
//    * input2      : second input to be added
//    * add_bar_sub : whether to add or subtract. 0 for add, 1 for sub
//    * result      : result of the adder module

module adder32 (
    input  wire        [31:0] input1,
    input  wire        [31:0] input2,
    input  wire               add_bar_sub,
    output wire signed [31:0] result
);
  wire [31:0] b = (add_bar_sub == 1'b1) ? ~input2 : input2;
  assign result = input1 + b + add_bar_sub;
endmodule
