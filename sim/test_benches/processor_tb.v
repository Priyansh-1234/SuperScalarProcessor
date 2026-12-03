`timescale 1ns / 1ps
// This testbench is for the /sim/test_programs/test_all.asm

module processor_tb;
  reg  clk;
  reg  rst;
  wire halt;
  processor uut (
      .clk (clk),
      .rst (rst),
      .halt(halt)
  );

  initial begin
    clk = 1'b0;
    rst = 1'b1;
  end

  always #5 clk = ~clk;

  initial begin
    $dumpfile("processor.vcd");
    $dumpvars(0, processor_tb);
    rst = 1'b1;
    #50;
    rst = 1'b0;
    wait (halt == 1'b1);

    if (uut.datapath.rf32.registers[12] != 32'd0) begin
      $error("xxx %0d test FAILED xxx", 111 - uut.datapath.rf32.registers[14]);
      $error("r12 (fail mask)  = 0x%08h", uut.datapath.rf32.registers[12]);
    end else begin
      $display("-- ALL tests PASSED --");
    end
    $finish;
  end
endmodule
