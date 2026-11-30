// Radix 4 encoder for fast booth multiplier
// Generates the signals for generating partial products
//
// @params:
//      * q2      : second bit of the multiplier for this index
//      * q1      : first bit of the multiplier for this index
//      * q0      : zeroth bit of the multiplier for this index
//      * zero    : whether to zero out the partial product
//      * negate  : whether to negate the partial product
//      * double  : whether to double the partial product

module radix_4_encoder (
    input  wire q2,
    input  wire q1,
    input  wire q0,
    output reg  zero,
    output reg  negate,
    output reg  double
);
  always @(*) begin
    case ({
      q2, q1, q0
    })
      3'b000: begin  // booth encoding (0, 0)  -> (., 0)
        zero = 1'b1;
      end
      3'b011: begin  // booth encoding (1, 0)  -> (., 2)
        double = 1'b1;
      end
      3'b100: begin  // booth encoding (-1, 0) -> (., -2)
        double = 1'b1;
        negate = 1'b1;
      end
      3'b101: begin  // booth encoding (-1, 1) -> (., -1)
        negate = 1'b1;
      end
      3'b110: begin  // booth encoding (0, -1) -> (., -1)
        negate = 1'b1;
      end
      3'b111: begin  // booth encoding (0, 0)  -> (., 0)
        zero = 1'b1;
      end
      default: begin  // Rest of the {q2, q1, q0} have all three as 0
        zero   = 1'b0;
        negate = 1'b0;
        double = 1'b0;
      end
    endcase
  end
endmodule
