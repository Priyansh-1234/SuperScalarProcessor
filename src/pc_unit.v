module pc_unit (
    input  wire        clk,
    input  wire        rst,
    input  wire        pc_en,
    input  wire [31:0] next_pc,
    output reg  [31:0] curr_pc
);
  always @(posedge clk or posedge rst) begin
    if (rst) begin
      curr_pc <= 32'd0;
    end else if (pc_en) begin
      curr_pc <= next_pc;
    end
  end
endmodule
