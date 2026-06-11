library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_ARITH.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;

entity RegFile is
    Port ( 
           clk       : in  STD_LOGIC;
           rst       : in  STD_LOGIC;
           RegWrite  : in  STD_LOGIC;
           ReadAddr1 : in  STD_LOGIC_VECTOR (2 downto 0);
           ReadAddr2 : in  STD_LOGIC_VECTOR (2 downto 0);
           WriteAddr : in  STD_LOGIC_VECTOR (2 downto 0);
           WriteData : in  STD_LOGIC_VECTOR (15 downto 0);
           ReadData1 : out STD_LOGIC_VECTOR (15 downto 0);
           ReadData2 : out STD_LOGIC_VECTOR (15 downto 0);
           DebugReg  : in  STD_LOGIC_VECTOR (2 downto 0);
           Debug_R1  : out STD_LOGIC_VECTOR (15 downto 0)
         );
end RegFile;

architecture Behavioral of RegFile is
    type reg_array is array(0 to 7) of STD_LOGIC_VECTOR(15 downto 0);
    signal regs : reg_array;
begin
    
    -- Synchronous write & asynchronous read
    -- R0 is hardwired to 0 (MIPS convention), writes to R0 are ignored
    process(clk, rst)
    begin
        if rst = '1' then
            -- Reset all registers to 0
            for i in 0 to 7 loop
                regs(i) <= (others => '0');
            end loop;
        elsif rising_edge(clk) then
            if RegWrite = '1' and WriteAddr /= "000" then
                regs(conv_integer(WriteAddr)) <= WriteData;
            end if;
        end if;
    end process;
    
    -- Asynchronous read: R0 always reads as 0
    ReadData1 <= (others => '0') when ReadAddr1 = "000" else regs(conv_integer(ReadAddr1));
    ReadData2 <= (others => '0') when ReadAddr2 = "000" else regs(conv_integer(ReadAddr2));
    
    -- Output selected register for LED display
    Debug_R1 <= regs(conv_integer(DebugReg));

end Behavioral;
