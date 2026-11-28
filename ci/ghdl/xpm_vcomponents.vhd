-- Interface-only declaration for the Xilinx FIFO used by the camera RTL.
-- This supports GHDL analysis without Vivado; it has no simulation behavior.
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

package VCOMPONENTS is
    component xpm_fifo_async
        generic (
            FIFO_MEMORY_TYPE    : string  := "auto";
            ECC_MODE            : string  := "no_ecc";
            RELATED_CLOCKS      : integer := 0;
            SIM_ASSERT_CHK      : integer := 0;
            FIFO_WRITE_DEPTH    : integer := 2048;
            WRITE_DATA_WIDTH    : integer := 32;
            READ_DATA_WIDTH     : integer := 32;
            READ_MODE           : string  := "std";
            FIFO_READ_LATENCY   : integer := 1;
            CDC_SYNC_STAGES     : integer := 2;
            USE_ADV_FEATURES    : string  := "0707";
            WR_DATA_COUNT_WIDTH : integer := 1;
            RD_DATA_COUNT_WIDTH : integer := 1
        );
        port (
            sleep         : in  std_logic;
            rst           : in  std_logic;
            wr_clk        : in  std_logic;
            wr_en         : in  std_logic;
            din           : in  std_logic_vector(WRITE_DATA_WIDTH-1 downto 0);
            full          : out std_logic;
            prog_full     : out std_logic;
            wr_data_count : out std_logic_vector(WR_DATA_COUNT_WIDTH-1 downto 0);
            overflow      : out std_logic;
            wr_rst_busy   : out std_logic;
            almost_full   : out std_logic;
            wr_ack        : out std_logic;
            rd_clk        : in  std_logic;
            rd_en         : in  std_logic;
            dout          : out std_logic_vector(READ_DATA_WIDTH-1 downto 0);
            empty         : out std_logic;
            prog_empty    : out std_logic;
            rd_data_count : out std_logic_vector(RD_DATA_COUNT_WIDTH-1 downto 0);
            underflow     : out std_logic;
            rd_rst_busy   : out std_logic;
            almost_empty  : out std_logic;
            data_valid    : out std_logic;
            injectsbiterr : in  std_logic;
            injectdbiterr : in  std_logic;
            sbiterr       : out std_logic;
            dbiterr       : out std_logic
        );
    end component;
end package VCOMPONENTS;
