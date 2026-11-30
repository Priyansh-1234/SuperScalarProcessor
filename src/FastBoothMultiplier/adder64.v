// Adder for 64 bit values
// Does not take carry
//
// @params:
//      * A   : first value to be summed
//      * B   : second value to be summed
//      * Sum : result of the summation

module adder64 (
    input  wire signed [63:0] A,
    input  wire signed [63:0] B,
    output wire signed [63:0] Sum
);
  assign Sum = A + B;
endmodule
