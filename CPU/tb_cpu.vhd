library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_ARITH.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;

entity tb_cpu is
end tb_cpu;

architecture behavior of tb_cpu is 

    -- Component Declaration for the Unit Under Test (UUT)
    component cpu_top
    Port ( CLK : in STD_LOGIC;
           RST : in STD_LOGIC;
           clk0 : in STD_LOGIC;
           RAM1_EN : out STD_LOGIC;
           RAM1_OE : out STD_LOGIC;
           RAM1_RW : out STD_LOGIC;
           RAM1DATA : inout STD_LOGIC_VECTOR(15 downto 0);
           RAM1ADDR : out STD_LOGIC_VECTOR(17 downto 0);
           light : out STD_LOGIC_VECTOR(15 downto 0);
           stateCnt : out STD_LOGIC_VECTOR(6 downto 0);
           showCnt : out STD_LOGIC_VECTOR(6 downto 0));
    end component;

    --Inputs
    signal CLK : std_logic := '0';
    signal RST : std_logic := '0';
    signal clk0 : std_logic := '0';

    --BiDirs
    signal RAM1DATA : std_logic_vector(15 downto 0);

    --Outputs
    signal RAM1_EN : std_logic;
    signal RAM1_OE : std_logic;
    signal RAM1_RW : std_logic;
    signal RAM1ADDR : std_logic_vector(17 downto 0);
    signal light : std_logic_vector(15 downto 0);
    signal stateCnt : std_logic_vector(6 downto 0);
    signal showCnt : std_logic_vector(6 downto 0);

    -- Clock period definitions
    constant CLK_period : time := 20 ns;
    
    -- SRAM Simulation Model
    type ram_type is array (0 to 1023) of std_logic_vector(15 downto 0);
    signal sram_array : ram_type := (others => x"0000");

begin

    -- Instantiate the Unit Under Test (UUT)
    uut: cpu_top PORT MAP (
          CLK => CLK,
          RST => RST,
          clk0 => clk0,
          RAM1_EN => RAM1_EN,
          RAM1_OE => RAM1_OE,
          RAM1_RW => RAM1_RW,
          RAM1DATA => RAM1DATA,
          RAM1ADDR => RAM1ADDR,
          light => light,
          stateCnt => stateCnt,
          showCnt => showCnt
        );

    -- Clock process definitions
    CLK_process :process
    begin
        CLK <= '0';
        wait for CLK_period/2;
        CLK <= '1';
        wait for CLK_period/2;
    end process;
    
    -- SRAM Simulation Logic
    process(RAM1_EN, RAM1_RW, RAM1_OE, RAM1ADDR, RAM1DATA)
    begin
        if RAM1_EN = '0' then
            -- Write cycle
            if RAM1_RW = '0' then
                sram_array(conv_integer(RAM1ADDR)) <= RAM1DATA;
            end if;
        end if;
    end process;
    
    -- SRAM Read Data driving the bus
    RAM1DATA <= sram_array(conv_integer(RAM1ADDR)) when (RAM1_EN = '0' and RAM1_OE = '0' and RAM1_RW = '1') else (others => 'Z');

    -- Stimulus process
    stim_proc: process
    begin        
        -- hold reset state for 100 ns.
        RST <= '1';
        wait for 100 ns;    
        RST <= '0';

        -- Wait for bootloader to finish writing 10 words (each takes 2-3 clock cycles)
        wait for 1000 ns;

        -- Now manually pulse the CPU clock `clk0` to execute the program
        -- The 1~10 sum program takes about 10 cycles per loop, 10 loops = ~100 cycles
        -- We pulse clk0 enough times to see the entire execution.
        -- One IF-ID-EX-MEM-WB sequence = 5 pulses
        for i in 1 to 500 loop
            clk0 <= '1';
            wait for 200 ns;
            clk0 <= '0';
            wait for 200 ns;
        end loop;

        wait;
    end process;

end behavior;
