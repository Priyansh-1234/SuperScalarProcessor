## Nexys4 DDR Constraints for processor (src/processor.v)

## Currently creating my own 100 MHz clock
## If the constraints are not met by the design we might add a clocking wizard
set_property -dict { PACKAGE_PIN E3    IOSTANDARD LVCMOS33 } [get_ports { clk }];
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports { clk }];

## Center Push Button active high reset
set_property -dict { PACKAGE_PIN N17   IOSTANDARD LVCMOS33 } [get_ports { rst }];

## Setting the First LED H17 as the halt indication.
## This is also present so that the vivado optimizer doesn't optimize out
## the whole processor
set_property -dict { PACKAGE_PIN H17   IOSTANDARD LVCMOS33 } [get_ports { halt }];

## Setting a false path from reset to halt pins stopping vivado from optimizing
## the asynchronous path
set_false_path -from  [get_ports { rst }];
set_false_path -to    [get_ports { halt }];
