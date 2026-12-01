// Partial product generator
// Based on the index and the values of
// zero, double, negate generates the partial product
//
// @params:
//      * zero          : whether to zero out the partial product
//      * negate        : whether to negate (sign) the partial product
//      * double        : whether to double the partial product
//      * index         : the index of the partial product
//      * multiplicand  : multiplicand for the multiplication used for partial
//                        product
//      * result        : partial product generated

module partial_product_generator (
    input  wire               zero,
    input  wire               negate,
    input  wire               double,
    input  wire        [ 3:0] index,
    input  wire signed [31:0] multiplicand,
    output reg signed  [63:0] result
);
  wire [63:0] sign_extended = {{32{multiplicand[31]}}, multiplicand[31:0]};
  wire [ 4:0] shift_amt = {index, 1'b0};

  always @(*) begin
    if (zero) begin
      result <= 64'd0;
    end else begin
      case ({
        double, negate
      })
        2'b00:   result = sign_extended << shift_amt;
        2'b01:   result = (~sign_extended) << shift_amt;
        2'b10:   result = (sign_extended << 1) << shift_amt;
        2'b11:   result = (~(sign_extended << 1)) << shift_amt;
        default: result = 64'd0;
      endcase
    end
  end
endmodule
