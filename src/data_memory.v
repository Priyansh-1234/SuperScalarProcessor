// Module for data memory
// Uses the block memory with true dual port RAM
// Port A:
//      Width: 128 bits for vector reads / writes
//      Depth: 16384
// Port B:
//      Width: 32 bits for word and byte reads / writes
//      Depth: 65536
//
//  The bytes are stored in little endian format inside a word
//  so for word 0: it is stored as byte 0 byte 1 byte 2 byte 3
//
//  For writing a reading bytes, we must properly mask the other bytes
//  so they are not overwritten or don't get read.
//
// @params:
//      * clk             : clk at which data is accessed
//      * rst             : reset pins for the load control registers
//      * stall_mem       : stalls the MEM phase of the pipeline
//      * data_ram_en     : enable for the ram
//      * store_bar_load  : whether the instruction is load or store
//                        - 0: store
//                        - 1: load
//      * data_addr       : address of the data to be fetched
//      * vector_input    : vector value to be stored
//      * scalar_input    : word / byte value to be stored
//      * load_store_type :
//                        - 00: byte
//                        - 01: word
//                        - 10: vector
//      * vector_result   : vector value fetched from RAM (valid 1 cycle after read enable)
//      * scalar_result   : scalar value fetched from RAM (valid 1 cycle after read enable)

module data_memory (
    input  wire         clk,
    input  wire         rst,
    input  wire         stall_mem,
    input  wire         data_ram_en,
    input  wire         store_bar_load,
    input  wire [ 31:0] data_addr,
    input  wire [127:0] vector_input,
    input  wire [ 31:0] scalar_input,
    input  wire [  1:0] load_store_type,
    output reg  [127:0] vector_result,
    output reg  [ 31:0] scalar_result
);
  wire [ 1:0] byte_offset = data_addr[1:0];

  reg  [15:0] wea;
  reg  [ 3:0] web;
  wire [13:0] addra = data_addr[17:4];
  wire [15:0] addrb = data_addr[17:2];
  reg  [31:0] aligned_scalar_input;

  wire        ena = !stall_mem && data_ram_en && (load_store_type == 2'b10);
  wire        enb = !stall_mem && data_ram_en && (load_store_type != 2'b10);

  always @(*) begin
    wea = 16'd0;
    web = 4'd0;
    aligned_scalar_input = 32'd0;

    case (load_store_type)
      2'b00: begin
        if (store_bar_load == 1'b0) begin
          web = 4'b0001 << byte_offset;
          aligned_scalar_input = {24'd0, scalar_input[7:0]} << (byte_offset * 8);
        end
      end
      2'b01: begin
        if (store_bar_load == 1'b0) begin
          web = 4'b1111;
          aligned_scalar_input = scalar_input;
        end
      end
      2'b10: begin
        if (store_bar_load == 1'b0) begin
          wea = 16'hFFFF;
        end
      end
      default: begin
        wea = 16'd0;
        web = 4'd0;
      end
    endcase
  end

  wire [127:0] vector_wire;
  wire [ 31:0] scalar_wire;

  data_ram ram (
      .clka (clk),
      .ena  (ena),
      .wea  (wea),
      .addra(addra),
      .dina (vector_input),
      .douta(vector_wire),
      .clkb (clk),
      .enb  (enb),
      .web  (web),
      .addrb(addrb),
      .dinb (aligned_scalar_input),
      .doutb(scalar_wire)
  );

  reg [1:0] byte_offset_reg;
  reg [1:0] load_store_type_reg;

  always @(posedge clk or posedge rst) begin
    if (rst) begin
      byte_offset_reg <= 2'd0;
      load_store_type_reg <= 2'd0;
    end else if (!stall_mem && data_ram_en && store_bar_load) begin
      byte_offset_reg <= byte_offset;
      load_store_type_reg <= load_store_type;
    end
  end

  always @(*) begin
    vector_result = vector_wire;
    case (load_store_type_reg)
      2'b00:   scalar_result = {24'd0, scalar_wire[(8*byte_offset_reg)+:8]};
      2'b01:   scalar_result = scalar_wire;
      default: scalar_result = 32'd0;
    endcase
  end
endmodule
