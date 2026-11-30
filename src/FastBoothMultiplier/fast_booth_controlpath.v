// Control path for the fast booth multiplier
// Uses 3 states
//    * Idle    : the multiplier is currently idle
//    * Compute : the multiplier is computing the result
//    * Done    : the multiplier is done with the result
// State machine:
//             -------> Idle  -------
//             |                    | start
//             |                    v
//            Done <------------ Compute
//             |                    ^
//             |                    | start
//             |                    |
//             ----------------------
//
// @params:
//      * clk           : the clock at which the booth multiplier runs
//      * rst           : reseting the state of the booth multiplier
//      * start         : whether to start the computation
//      * load_inputs   : load the values of the multiplicand and multiplier
//                        into a register
//      * load_product  : load the product computed
//      * busy          : whether the booth multiplier is busy
//      * done          : whether the booth multiplier is done

module fast_booth_controlpath (
    input  wire clk,
    input  wire rst,
    input  wire start,
    output wire load_inputs,
    output wire load_product,
    output wire busy,
    output wire done
);
  localparam S_IDLE = 2'b00;
  localparam S_COMPUTE = 2'b01;
  localparam S_DONE = 2'b10;

  reg [1:0] curr_state;
  reg [1:0] next_state;

  always @(posedge clk or posedge rst) begin
    if (rst) begin
      curr_state <= S_IDLE;
    end else begin
      curr_state <= next_state;
    end
  end


  always @(*) begin
    load_inputs = 1'b0;
    load_product = 1'b0;
    busy = 1'b0;
    done = 1'b0;

    case (curr_state)
      S_IDLE: begin
        if (start) begin
          load_inputs = 1'b1;
          busy = 1'b1;
        end
      end
      S_COMPUTE: begin
        busy = 1'b1;
        load_product = 1'b1;
      end
      S_DONE: begin
        done = 1'b1;
        if (start) begin
          busy = 1;
          load_inputs = 1;
        end
      end
    endcase
  end

  always @(*) begin
    next_state = curr_state;
    case (curr_state)
      S_IDLE: begin
        if (start) begin
          next_state <= S_COMPUTE;
        end
      end
      S_COMPUTE: begin
        next_state <= S_DONE;
      end
      S_DONE: begin
        if (start) begin
          next_state <= S_COMPUTE;
        end else begin
          next_state <= S_IDLE;
        end
      end
    endcase
  end
endmodule
