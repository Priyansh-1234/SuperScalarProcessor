`timescale 1ns / 1ps

module reg_file16x32_tb;
  reg         clk;
  reg         rst;
  reg  [ 3:0] rs_addr;
  reg  [ 3:0] rt_addr;
  reg  [ 3:0] rd_addr;
  reg  [ 3:0] write_addr;
  reg         write_en;
  reg  [31:0] write_data;
  wire [31:0] rs_data;
  wire [31:0] rt_data;
  wire [31:0] rd_data;

  register_file16x32 uut (
      .clk       (clk),
      .rst       (rst),
      .rs_addr   (rs_addr),
      .rt_addr   (rt_addr),
      .rd_addr   (rd_addr),
      .write_addr(write_addr),
      .write_en  (write_en),
      .write_data(write_data),
      .rs_data   (rs_data),
      .rt_data   (rt_data),
      .rd_data   (rd_data)
  );
  integer fail_count = 0;

  initial begin
    clk = 1'b0;
  rs_addr = 4'd0;
  rt_addr = 4'd0;
  rd_addr = 4'd0;
  write_addr = 4'd0;
  write_en = 1'b0;
  write_data = 32'd0;
  end

  always #5 clk = ~clk;

  task check;
    input [3:0] rs_a;
    input [3:0] rt_a;
    input [3:0] rd_a;
    input [31:0] rs_d;
    input [31:0] rt_d;
    input [31:0] rd_d;
    begin
      rs_addr = rs_a;
      rt_addr = rt_a;
      rd_addr = rd_a;
      @(posedge clk);
      #1;
      write_en = 1'b0;
      if (rs_data !== rs_d || rt_data !== rt_data || rd_data !== rd_d) begin
        $error("rs_data = %d, rs_d = %d", rs_data, rs_d);
        $error("rt_data = %d, rt_d = %d", rt_data, rt_d);
        $error("rd_data = %d, rd_d = %d", rd_data, rd_d);
        $error("[FAIL]: Register file did not match the expected values");
        fail_count = fail_count + 1;
      end else begin
        $display("[PASS]: Register values check out");
      end
      #1;
    end
  endtask

  task write;
    input [3:0] write_a;
    input [31:0] write_d;
    begin
      write_addr = write_a;
      write_data = write_d;
      write_en   = 1'b1;
    end
  endtask

  task commit;
    begin
      #1;
      @(posedge clk);
      #1;
      write_en = 1'b0;
    end
  endtask

  task write_c;
    input [3:0] write_a;
    input [31:0] write_d;
    begin
      write_addr = write_a;
      write_data = write_d;
      write_en   = 1'b1;
      #1;
      @(posedge clk);
      #1;
      write_en = 1'b0;
    end
  endtask

  initial begin
    $dumpfile("reg_file16x32.vcd");
    $dumpvars(0, reg_file16x32_tb);
    rst = 1'b1;
    #50;
    rst = 1'b0;
    #1;
    @(posedge clk);

    // Zeroed out at the start
    check(4'd0, 4'd1, 4'd2, 32'd0, 32'd0, 32'd0);

    // r0 is hardwired to 0
    write_c(4'd0, 32'd67);
    check(4'd0, 4'd1, 4'd2, 32'd0, 32'd0, 32'd0);

    // normal writes to other registers
    write_c(4'd1, 32'd67);
    check(4'd0, 4'd1, 4'd2, 32'd0, 32'd67, 32'd0);

    write_c(4'd2, 32'd69);
    check(4'd0, 4'd1, 4'd2, 32'd0, 32'd67, 32'd69);

    // overwriting
    write_c(4'd1, 32'd42);
    check(4'd0, 4'd1, 4'd2, 32'd0, 32'd42, 32'd69);

    // WB -> ID forwarding
    // WB -> RS
    write(4'd1, 32'd127);
    check(4'd1, 4'd2, 4'd3, 32'd127, 32'd69, 32'd0);

    // WB -> RT
    write(4'd2, 32'd890);
    check(4'd1, 4'd2, 4'd3, 32'd127, 32'd890, 32'd0);

    // WB -> RD
    write(4'd3, 32'd567);
    check(4'd1, 4'd2, 4'd3, 32'd127, 32'd890, 32'd567);

    // Forwarding on r0 doesn't happen
    write(4'd0, 32'd123);
    check(4'd0, 4'd1, 4'd2, 32'd0, 32'd127, 32'd890);

    write(4'd0, 32'd123);
    check(4'd1, 4'd0, 4'd2, 32'd127, 32'd0, 32'd890);

    write(4'd0, 32'd123);
    check(4'd2, 4'd1, 4'd0, 32'd890, 32'd127, 32'd0);

    if (fail_count !== 0) begin
      $error("xxx %d tests failed xxx", fail_count);
    end else begin
      $display("--- All tests PASSED ---");
    end
    $finish;
  end
endmodule

