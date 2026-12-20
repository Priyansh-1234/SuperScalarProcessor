// Module for Instruction Memory
// Uses the block memory with single port ROM
//
// @params:
//      * clk             : clk at which instructions are fetched
//      * rst             : reset for the instruction register
//      * inst_addr       : address from where instruction is to be fetched
//      * stall_if        : stall input for IF stage (currently unused; stall_id gates ROM ena and if_id_pc_plus_4)
//      * stall_id           : stall the IF/ID stage (holds ROM output, valid bit, and IF/ID metadata)
//      * flush_if_id        : clear if_id_valid and if_id_pred_taken (forces NOP in ID)
//      * inst_addr          : address from where instruction is to be fetched
//      * if_pred_taken      : IF-stage branch predictor taken flag
//      * if_pred_target     : IF-stage branch predictor target PC
//      * if_gshare_index    : IF-stage gshare PHT index to latch for training
//      * id_instruction     : fetched instruction (opcode masked to 8'hC0 NOP when !if_id_valid)
//      * if_id_pc           : PC of the instruction currently in ID
//      * if_id_pc_plus_4    : pc plus 4 value for IF/ID latch
//      * if_id_pred_taken   : latched prediction direction for the instruction in ID
//      * if_id_pred_target  : latched predicted target PC for the instruction in ID
//      * if_id_gshare_index : latched gshare index for the instruction in ID

module instruction_memory (
    input  wire        clk,
    input  wire        rst,
    input  wire        stall_if,
    input  wire        stall_id,
    input  wire        flush_if_id,
    input  wire [31:0] inst_addr,
    input  wire        if_pred_taken,
    input  wire [31:0] if_pred_target,
    input  wire [ 9:0] if_gshare_index,
    output wire [31:0] id_instruction,
    output reg  [31:0] if_id_pc,
    output reg  [31:0] if_id_pc_plus_4,
    output reg         if_id_pred_taken,
    output reg  [31:0] if_id_pred_target,
    output reg  [ 9:0] if_id_gshare_index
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
      if_id_pc           <= 32'd0;
      if_id_pc_plus_4    <= 32'd4;
      if_id_pred_taken   <= 1'b0;
      if_id_pred_target  <= 32'd0;
      if_id_gshare_index <= 10'd0;
    end else if (!stall_id) begin
      if (flush_if_id) begin
        if_id_pred_taken <= 1'b0;
      end else begin
        if_id_pc           <= inst_addr;
        if_id_pc_plus_4    <= inst_addr + 4;
        if_id_pred_taken   <= if_pred_taken;
        if_id_pred_target  <= if_pred_target;
        if_id_gshare_index <= if_gshare_index;
      end
    end
  end

endmodule
