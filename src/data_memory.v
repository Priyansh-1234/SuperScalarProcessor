module data_memory (
    input  wire         clk,
    input  wire         rst,
    input  wire         data_ram_en,
    input  wire         store_bar_load,
    input  wire [ 17:0] data_addr,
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
  reg  [31:0] alinged_scalar_input;

  always @(*) begin
    wea = 16'd0;
    web = 4'd0;
    aligned_scalar_input = 32'd0;

    case (load_store_type)
      2'b00: begin
        if (store_bar_load == 1'b0) begin
          web = 4'b1000 >> byte_offset;
          aligned_scalar_input = {24'd0, scalar_input[7:0]} << byte_offset * 8;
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
    endcase
  end

  wire [127:0] vector_wire;
  wire [ 31:0] scalar_wire;

  data_ram ram (
      .clka (clk),
      .ena  (data_ram_en),
      .wea  (wea),
      .addra(data_addr[17:4]),
      .dina (vector_input),
      .douta(vector_wire),
      .clkb (clk),
      .enb  (data_ram_en),
      .web  (web),
      .addrb(data_addr[17:2]),
      .dinb (scalar_input),
      .doutb(scalar_wire)
  );

  always @(posedge clk or posedge rst) begin
    if (rst) begin
      vector_result <= 128'd0;
      scalar_result <= 32'd0;
    end else if (data_ram_en && store_bar_load == 1'b1) begin
      case (load_store_type)
        2'b00: begin
          scalar_result <= {24'd0, scalar_wire[(8*byte_offset)+:8]};
        end
        2'b01: begin
          scalar_result <= scalar_wire;
        end
        2'b10: begin
          vector_result <= vector_wire;
        end
      endcase
    end
  end

endmodule
