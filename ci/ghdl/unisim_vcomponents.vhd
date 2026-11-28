-- Interface-only declarations for the Xilinx primitives used by the camera
-- RTL. This lets GHDL analyze the surrounding VHDL without Vivado libraries.
-- It is not a simulation model and must not be used to build the FPGA design.
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

package VCOMPONENTS is
    component MMCME2_BASE
        generic (
            BANDWIDTH          : string  := "OPTIMIZED";
            CLKFBOUT_MULT_F    : real    := 5.0;
            CLKFBOUT_PHASE     : real    := 0.0;
            CLKIN1_PERIOD      : real    := 0.0;
            CLKOUT0_DIVIDE_F   : real    := 1.0;
            CLKOUT0_DUTY_CYCLE : real    := 0.5;
            CLKOUT0_PHASE      : real    := 0.0;
            DIVCLK_DIVIDE      : integer := 1;
            STARTUP_WAIT       : boolean := FALSE
        );
        port (
            CLKFBOUT  : out std_ulogic;
            CLKFBOUTB : out std_ulogic;
            CLKOUT0   : out std_ulogic;
            CLKOUT0B  : out std_ulogic;
            CLKOUT1   : out std_ulogic;
            CLKOUT1B  : out std_ulogic;
            CLKOUT2   : out std_ulogic;
            CLKOUT2B  : out std_ulogic;
            CLKOUT3   : out std_ulogic;
            CLKOUT3B  : out std_ulogic;
            CLKOUT4   : out std_ulogic;
            CLKOUT5   : out std_ulogic;
            CLKOUT6   : out std_ulogic;
            LOCKED    : out std_ulogic;
            CLKFBIN   : in  std_ulogic;
            CLKIN1    : in  std_ulogic;
            PWRDWN    : in  std_ulogic;
            RST       : in  std_ulogic
        );
    end component;

    component BUFG
        port (
            O : out std_ulogic;
            I : in  std_ulogic
        );
    end component;
end package VCOMPONENTS;
