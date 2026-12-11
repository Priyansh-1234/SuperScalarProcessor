// Module for Instruction Memory
// Uses the block memory with single port ROM
//
// @params:
//      * clk             : clk at which instructions are fetched
//      * rst             : reset for the instruction register
//      * inst_addr       : address from where instruction is to be fetched
//      * stall_if        : stall input for IF stage (currently unused; stall_id gates ROM ena and if_id_pc_plus_4)
//      * stall_id        : stall the IF/ID stage (holds ROM output, valid bit, and if_id_pc_plus_4)
//      * flush_if_id     : clear if_id_valid (forces id_instruction[31:24] opcode to NOP 8'hC0)
//      * id_instruction  : fetched instruction (opcode masked to 8'hC0 NOP when !if_id_valid)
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
      if_id_valid <= 1'b0;
    end else if (stall_id) begin
      if_id_valid <= if_id_valid;
    end else if (flush_if_id) begin
      if_id_valid <= 1'b0;
    end else begin
      if_id_valid <= 1'b1;
    end
  end

  wire [31:0] instruction_wire;
  instruction_rom rom (
      .clka (clk),
      .ena  (~stall_id),
      .addra(inst_addr[13:2]),
      .douta(instruction_wire)
  );
  localparam [31:0] NOP_INST = 32'hC0000000;

  assign id_instruction = {if_id_valid ? instruction_wire[31:24] : 8'hC0, instruction_wire[23:0]};

  always @(posedge clk or posedge rst) begin
    if (rst) begin
      if_id_pc_plus_4 <= 32'd4;
    end else if (!stall_id) begin
      if_id_pc_plus_4 <= inst_addr + 4;
    end
  end

endmodule
