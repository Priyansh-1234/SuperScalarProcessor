// Module for Instruction Memory
// Uses the block memory with single port ROM
//
// @params:
//      * clk             : clk at which instructions are fetched
//      * rst             : reset for the instruction register
//      * inst_addr       : address from where instruction is to be fetched
//      * stall_if        : stall the IF stage
//      * stall_id        : stall the ID stage
//      * flush_if_id     : flush the IF/ID latch
//      * id_instruction  : instruction fetched
//      * if_id_pc_plus_4 : pc plus 4 value for IF/ID latch

module instruction_memory (
    input  wire        clk,
    input  wire        rst,
    input  wire        stall_if,
    input  wire        stall_id,
    input  wire        flush_if_id,
    input  wire [31:0] inst_addr,
    output wire [31:0] id_instruction,
    output reg  [31:0] if_id_pc_plus_4
);
  reg if_id_valid;
  always @(posedge clk or posedge rst) begin
    if (rst) begin
      if_id_valid = 1'b0;
    end else begin
      casez ({
        flush_if_id, stall_id
      })
        2'b1?: if_id_valid = 1'b0;
        2'b01: if_id_valid = 1'b0;
        2'b00: if_id_valid = 1'b1;
      endcase
    end
  end

  instruction_rom rom (
      .clka (clk),
      .ena  (~stall_if),
      .addra(inst_addr[13:2]),
      .douta(instruction_wire)
  );
  localparam [31:0] NOP_INST = 32'hC0000000;

  assign id_instruction = if_id_valid ? instruction_wire : NOP_INST;

  always @(posedge clk or posedge rst) begin
    if (rst) begin
      if_id_pc_plus_4 <= 32'd4;
    end else if (!stall_if) begin
      if_id_pc_plus_4 <= inst_addr + 4;
    end
  end

endmodule
