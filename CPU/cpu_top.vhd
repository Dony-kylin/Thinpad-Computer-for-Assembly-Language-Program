library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_ARITH.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;

entity cpu_top is
    Port ( 
           CLK         : in  STD_LOGIC;  -- System high-speed clock
           RST         : in  STD_LOGIC;  -- Active low reset (RST=0 to reset)
           clk0        : in  STD_LOGIC;  -- Manual clock for CPU stepping
           KEY0        : in  STD_LOGIC;  -- Micro-switch 0 ¡ú switch LED register
           KEY1        : in  STD_LOGIC;  -- Micro-switch 1 ¡ú Program 1
           KEY2        : in  STD_LOGIC;  -- Micro-switch 2 ¡ú Program 2
           KEY3        : in  STD_LOGIC;  -- Micro-switch 3 ¡ú Program 3
           SW          : in  STD_LOGIC_VECTOR(15 downto 0);  -- DIP switches (address)
           -- RAM1 Interface (SRAM)
           RAM1_EN     : out STD_LOGIC;
           RAM1_OE     : out STD_LOGIC;
           RAM1_RW     : out STD_LOGIC;
           RAM1DATA    : inout STD_LOGIC_VECTOR(15 downto 0);
           RAM1ADDR    : out STD_LOGIC_VECTOR(17 downto 0);
           -- Outputs
           light       : out STD_LOGIC_VECTOR(15 downto 0);
           stateCnt    : out STD_LOGIC_VECTOR(6 downto 0);
           showCnt     : out STD_LOGIC_VECTOR(6 downto 0)
         );
end cpu_top;

architecture Behavioral of cpu_top is

    component Datapath
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           BootAddr : in STD_LOGIC_VECTOR(15 downto 0);
           DebugReg : in STD_LOGIC_VECTOR(2 downto 0);
           PCWrite : in STD_LOGIC;
           PCWriteCond : in STD_LOGIC;
           IorD : in STD_LOGIC;
           IRWrite : in STD_LOGIC;
           MemtoReg : in STD_LOGIC_VECTOR(1 downto 0);
           RegDst : in STD_LOGIC_VECTOR(1 downto 0);
           RegWrite : in STD_LOGIC;
           ALUSrcA : in STD_LOGIC;
           ALUSrcB : in STD_LOGIC_VECTOR(1 downto 0);
           ALUOp : in STD_LOGIC_VECTOR(1 downto 0);
           PCSource : in STD_LOGIC_VECTOR(1 downto 0);
           MemDataIn : in STD_LOGIC_VECTOR(15 downto 0);
           MemAddrOut : out STD_LOGIC_VECTOR(15 downto 0);
           MemDataOut : out STD_LOGIC_VECTOR(15 downto 0);
           Opcode : out STD_LOGIC_VECTOR(4 downto 0);
           Funct : out STD_LOGIC_VECTOR(7 downto 0);
           Debug_R1 : out STD_LOGIC_VECTOR(15 downto 0);
           Debug_PC : out STD_LOGIC_VECTOR(15 downto 0));
    end component;

    component Controller
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           Opcode : in STD_LOGIC_VECTOR(4 downto 0);
           Funct : in STD_LOGIC_VECTOR(7 downto 0);
           Zero : in STD_LOGIC;
           PCWrite : out STD_LOGIC;
           PCWriteCond : out STD_LOGIC;
           IorD : out STD_LOGIC;
           MemRead : out STD_LOGIC;
           MemWrite : out STD_LOGIC;
           IRWrite : out STD_LOGIC;
           MemtoReg : out STD_LOGIC_VECTOR(1 downto 0);
           RegDst : out STD_LOGIC_VECTOR(1 downto 0);
           RegWrite : out STD_LOGIC;
           ALUSrcA : out STD_LOGIC;
           ALUSrcB : out STD_LOGIC_VECTOR(1 downto 0);
           ALUOp : out STD_LOGIC_VECTOR(1 downto 0);
           PCSource : out STD_LOGIC_VECTOR(1 downto 0);
           StateOut : out STD_LOGIC_VECTOR(3 downto 0));
    end component;

    -- CPU Internal Signals
    signal PCWrite, PCWriteCond, IorD, MemRead, MemWrite, IRWrite, RegWrite : STD_LOGIC;
    signal MemtoReg, RegDst, ALUSrcB, ALUOp, PCSource : STD_LOGIC_VECTOR(1 downto 0);
    signal ALUSrcA : STD_LOGIC;
    signal MemAddrOut, MemDataOut, MemDataIn : STD_LOGIC_VECTOR(15 downto 0);
    signal Opcode : STD_LOGIC_VECTOR(4 downto 0);
    signal Funct : STD_LOGIC_VECTOR(7 downto 0);
    signal Debug_R1, Debug_PC : STD_LOGIC_VECTOR(15 downto 0);
    signal StateOut : STD_LOGIC_VECTOR(3 downto 0);
    signal CPU_rst : STD_LOGIC;
    signal sel      : STD_LOGIC_VECTOR(1 downto 0) := "00";
    signal BootAddr : STD_LOGIC_VECTOR(15 downto 0);
    signal prog_num : STD_LOGIC_VECTOR(3 downto 0);
    signal sw_addr  : STD_LOGIC_VECTOR(15 downto 0);
    signal debug_reg : STD_LOGIC_VECTOR(2 downto 0) := "001";  -- R1 default
    signal key0_sync, key0_prev : STD_LOGIC := '1';
    signal key0_debounced : STD_LOGIC := '1';  -- debounced KEY0
    signal key0_db_cnt    : integer range 0 to 500000 := 0;  -- debounce counter
    signal cpu_clk_gated : STD_LOGIC;  -- gated clock (off in MEM_VIEW)
    
    -- Bootloader FSM Signals
    type boot_state_type is (IDLE, WR_START, WR_WAIT, WR_END, SELECT_PROG, MEM_VIEW, RUN);
    signal boot_state : boot_state_type := IDLE;
    signal boot_index : integer range 0 to 80 := 0;
    signal wr_cnt    : integer range 0 to 3 := 0;   -- write pulse extender
    
    -- ============================================================
    -- ROM: 3 programs, switch-selectable
    --   KEY1 ¡ú Program 1 at 0x00 (XOR Encryption)
    --   KEY2 ¡ú Program 2 at 0x20 (Data Block Move)
    --   KEY3 ¡ú Program 3 at 0x40 (Loop Count)
    -- ============================================================
    type ROM_ARRAY is array (0 to 79) of STD_LOGIC_VECTOR(15 downto 0);
    constant PROGRAM_ROM : ROM_ARRAY := (
        -- Program 1: XOR Encryption (base 0x00, 23 words)
        x"490E", -- 00: ADDIU R1,14  (A base)
        x"4A11", -- 01: ADDIU R2,17  (B base)
        x"4B14", -- 02: ADDIU R3,20  (C base)
        x"4C03", -- 03: ADDIU R4,3   (count)
        x"99A0", -- 04: LW R5,R1,0   (R5=A[i])
        x"9AC0", -- 05: LW R6,R2,0   (R6=B[i])
        x"EDCE", -- 06: XOR R5,R6    (R5^=R6)
        x"DBA0", -- 07: SW R3,R5,0   (C[i]=R5)
        x"4901", -- 08: ADDIU R1,1
        x"4A01", -- 09: ADDIU R2,1
        x"4B01", -- 0A: ADDIU R3,1
        x"4CFF", -- 0B: ADDIU R4,-1
        x"2CF7", -- 0C: BNEZ R4,-9
        x"29FF", -- 0D: BNEZ R1,-1   (halt: R1=17¡Ù0, infinite loop)
        x"0001", -- 0E: A[0]
        x"0002", -- 0F: A[1]
        x"0004", -- 10: A[2]
        x"00F0", -- 11: B[0]
        x"00F0", -- 12: B[1]
        x"00F0", -- 13: B[2]
        x"0000", -- 14: C[0]¡úF1
        x"0000", -- 15: C[1]¡úF2
        x"0000", -- 16: C[2]¡úF4
        -- padding to 0x20
        x"0000", x"0000", x"0000", x"0000", x"0000", x"0000", x"0000", x"0000", x"0000",

        -- Program 2: Data Block Move (base 0x20, 15 words)
        x"492A", -- 20: ADDIU R1,42  (src=0x2A)
        x"4A2F", -- 21: ADDIU R2,47  (dst=0x2F)
        x"4B05", -- 22: ADDIU R3,5   (count)
        x"9980", -- 23: LW R4,R1,0
        x"DA80", -- 24: SW R2,R4,0
        x"4901", -- 25: ADDIU R1,1
        x"4A01", -- 26: ADDIU R2,1
        x"4BFF", -- 27: ADDIU R3,-1
        x"2BFA", -- 28: BNEZ R3,-6
        x"29FF", -- 29: BNEZ R1,-1   (halt: R1=47¡Ù0, infinite loop)
        x"0001", -- 2A: src[0]
        x"0002", -- 2B: src[1]
        x"0004", -- 2C: src[2]
        x"0008", -- 2D: src[3]
        x"0010", -- 2E: src[4]
        -- padding to 0x40
        x"0000", x"0000", x"0000", x"0000", x"0000", x"0000", x"0000", x"0000",
        x"0000", x"0000", x"0000", x"0000", x"0000", x"0000", x"0000", x"0000", x"0000",

        -- Program 3: Loop Count (base 0x40, 8 words)
        x"4900", -- 40: ADDIU R1,0   (counter)
        x"4A0A", -- 41: ADDIU R2,10  (limit)
        x"4901", -- 42: ADDIU R1,1
        x"4AFF", -- 43: ADDIU R2,-1
        x"2AFD", -- 44: BNEZ R2,-3
        x"D820", -- 45: SW R0,R1,0   (MEM[0]=10)
        x"9820", -- 46: LW R1,R0,0   (R1=MEM[0]=10 ¡û proof!)
        x"29FF", -- 47: BNEZ R1,-1   (halt: R1=10¡Ù0)
        others => x"0000"
    );

    -- Manual Clock debouncer/edge detector
    signal clk0_sync1, clk0_sync2 : STD_LOGIC := '1';
    signal clk0_debounced : STD_LOGIC := '1';
    signal debounce_cnt : integer range 0 to 500000 := 0;
    signal clk0_debounced_d : STD_LOGIC := '1';
    signal cpu_clk_pulse : STD_LOGIC := '0';

    -- Hex to 7-segment display helper (Active Low)
    function hex2seg(hex : STD_LOGIC_VECTOR(3 downto 0)) return STD_LOGIC_VECTOR is
        variable seg : STD_LOGIC_VECTOR(6 downto 0);
    begin
        case hex is
            when x"0" => seg := "1000000";
            when x"1" => seg := "1111001";
            when x"2" => seg := "0100100";
            when x"3" => seg := "0110000";
            when x"4" => seg := "0011001";
            when x"5" => seg := "0010010";
            when x"6" => seg := "0000010";
            when x"7" => seg := "1111000";
            when x"8" => seg := "0000000";
            when x"9" => seg := "0010000";
            when x"A" => seg := "0001000";
            when x"B" => seg := "0000011";
            when x"C" => seg := "1000110";
            when x"D" => seg := "0100001";
            when x"E" => seg := "0000110";
            when x"F" => seg := "0001110";
            when others => seg := "1111111";
        end case;
        return seg;
    end function;

begin

    -- Proper Debouncer for Manual Clock `clk0` (Active Low Button)
    process(CLK)
    begin
        if rising_edge(CLK) then
            clk0_sync1 <= clk0;
            clk0_sync2 <= clk0_sync1;
            
            if clk0_sync2 = clk0_debounced then
                debounce_cnt <= 0;
            else
                if debounce_cnt = 500000 then
                    clk0_debounced <= clk0_sync2;
                    debounce_cnt <= 0;
                else
                    debounce_cnt <= debounce_cnt + 1;
                end if;
            end if;
            
            clk0_debounced_d <= clk0_debounced;
        end if;
    end process;
    
    -- Falling edge detection on the debounced button signal (button press)
    cpu_clk_pulse <= clk0_debounced_d and not clk0_debounced;

    -- Dedicated KEY¡úsel latch (separate from complex FSM for reliable synthesis)
    process(CLK, RST)
    begin
        if RST = '0' then
            sel <= "00";
        elsif rising_edge(CLK) then
            if boot_state = SELECT_PROG then
                if KEY1 = '0' then
                    sel <= "01";
                elsif KEY2 = '0' then
                    sel <= "10";
                elsif KEY3 = '0' then
                    sel <= "11";
                end if;
            end if;
        end if;
    end process;

    -- Combinational: BootAddr and prog_num from sel
    BootAddr <= x"0000" when sel = "01" else
                x"0020" when sel = "10" else
                x"0040" when sel = "11" else
                x"0000";
    prog_num <= x"1" when sel = "01" else
                x"2" when sel = "10" else
                x"3" when sel = "11" else
                x"1";

    -- Bootloader FSM (writes instructions to RAM1 upon reset)
    process(CLK, RST)
    begin
        if RST = '0' then -- Active Low reset for Thinpad
            boot_state <= IDLE;
            boot_index <= 0;
            wr_cnt <= 0;
            CPU_rst <= '1';
            debug_reg <= "001";
            key0_debounced <= '1';
            key0_sync <= '1';
            key0_prev <= '1';
            key0_db_cnt <= 0;
        elsif rising_edge(CLK) then
            -- KEY0 debounce (same as clk0, 10ms @ 50MHz)
            if KEY0 = key0_debounced then
                key0_db_cnt <= 0;
            else
                if key0_db_cnt = 500000 then
                    key0_debounced <= KEY0;
                    key0_db_cnt <= 0;
                else
                    key0_db_cnt <= key0_db_cnt + 1;
                end if;
            end if;
            -- KEY0 edge detect on debounced signal
            key0_sync <= key0_debounced;
            key0_prev <= key0_sync;
            if key0_prev = '1' and key0_sync = '0' then
                if boot_state = RUN or boot_state = MEM_VIEW then
                    case debug_reg is
                        when "001" => debug_reg <= "010";
                        when "010" => debug_reg <= "011";
                        when "011" => debug_reg <= "100";
                        when "100" => debug_reg <= "101";
                        when "101" => debug_reg <= "110";
                        when others => debug_reg <= "001";
                    end case;
                end if;
            end if;
            -- MEM_VIEW enter/exit by debug_reg
            if debug_reg = "110" and boot_state = RUN then
                boot_state <= MEM_VIEW;
            elsif debug_reg /= "110" and boot_state = MEM_VIEW then
                debug_reg <= "001";
                boot_state <= RUN;  -- resume CPU, registers preserved
            end if;
            case boot_state is
                when IDLE =>
                    boot_index <= 0;
                    boot_state <= WR_START;
                    CPU_rst <= '1';
                when WR_START =>
                    wr_cnt <= 0;
                    if boot_index < 80 then
                        boot_state <= WR_WAIT;
                    else
                        boot_state <= SELECT_PROG;
                    end if;
                when WR_WAIT =>
                    if wr_cnt = 2 then
                        boot_state <= WR_END;
                    else
                        wr_cnt <= wr_cnt + 1;
                    end if;
                when WR_END =>
                    boot_index <= boot_index + 1;
                    boot_state <= WR_START;
                when SELECT_PROG =>
                    CPU_rst <= '1';
                    if sel /= "00" then
                        boot_state <= RUN;
                    end if;
                when MEM_VIEW =>
                    CPU_rst <= '0';  -- CPU NOT reset, clock gated instead
                when RUN =>
                    CPU_rst <= '0';
            end case;
        end if;
    end process;

    -- RAM1 Interface Logic
    process(boot_state, boot_index, MemAddrOut, MemDataOut, MemRead, MemWrite, sw_addr)
    begin
        if boot_state = RUN then
            -- CPU controls RAM1
            RAM1_EN <= '0';
            RAM1_OE <= not MemRead;
            RAM1_RW <= not MemWrite;
            RAM1ADDR <= "00" & MemAddrOut;
            if MemWrite = '1' then
                RAM1DATA <= MemDataOut;
            else
                RAM1DATA <= (others => 'Z');
            end if;
        elsif boot_state = SELECT_PROG then
            -- Selection phase: RAM1 idle
            RAM1_EN <= '1';
            RAM1_OE <= '1';
            RAM1_RW <= '1';
            RAM1ADDR <= (others => '0');
            RAM1DATA <= (others => 'Z');
        elsif boot_state = MEM_VIEW then
            -- Memory viewer: read SRAM at SW-selected address
            RAM1_EN <= '0';
            RAM1_OE <= '0';   -- read
            RAM1_RW <= '1';
            RAM1ADDR <= "00" & sw_addr;
            RAM1DATA <= (others => 'Z');
        else
            -- Bootloader writes to RAM1
            RAM1_EN <= '0';
            RAM1_OE <= '1';
            if boot_state = WR_WAIT then
                RAM1_RW <= '0';
            else
                RAM1_RW <= '1';
            end if;
            RAM1ADDR <= "00" & conv_std_logic_vector(boot_index, 16);
            RAM1DATA <= PROGRAM_ROM(boot_index);
        end if;
    end process;
    
    MemDataIn <= RAM1DATA;

    -- Gated CPU clock: freezes CPU during MEM_VIEW (preserves registers)
    cpu_clk_gated <= cpu_clk_pulse when boot_state = RUN else '0';

    -- CPU Instantiation
    U_Datapath: Datapath port map(
        clk => cpu_clk_gated,
        rst => CPU_rst,
        BootAddr => BootAddr,
        DebugReg => debug_reg,
        PCWrite => PCWrite,
        PCWriteCond => PCWriteCond,
        IorD => IorD,
        IRWrite => IRWrite,
        MemtoReg => MemtoReg,
        RegDst => RegDst,
        RegWrite => RegWrite,
        ALUSrcA => ALUSrcA,
        ALUSrcB => ALUSrcB,
        ALUOp => ALUOp,
        PCSource => PCSource,
        MemDataIn => MemDataIn,
        MemAddrOut => MemAddrOut,
        MemDataOut => MemDataOut,
        Opcode => Opcode,
        Funct => Funct,
        Debug_R1 => Debug_R1,
        Debug_PC => Debug_PC
    );

    U_Controller: Controller port map(
        clk => cpu_clk_gated,
        rst => CPU_rst,
        Opcode => Opcode,
        Funct => Funct,
        Zero => '0', -- BNEZ condition handled inside Datapath (A != 0)
        PCWrite => PCWrite,
        PCWriteCond => PCWriteCond,
        IorD => IorD,
        MemRead => MemRead,
        MemWrite => MemWrite,
        IRWrite => IRWrite,
        MemtoReg => MemtoReg,
        RegDst => RegDst,
        RegWrite => RegWrite,
        ALUSrcA => ALUSrcA,
        ALUSrcB => ALUSrcB,
        ALUOp => ALUOp,
        PCSource => PCSource,
        StateOut => StateOut
    );

    -- LED: SRAM data in MEM_VIEW, else selected register
    light <= MemDataIn when boot_state = MEM_VIEW else Debug_R1;
    
    -- SW address (active-low: ON=0, invert for actual address)
    sw_addr <= not SW;
    
    -- Left 7-segment: prog_num in SELECT, SW addr high in MEM_VIEW, else FSM state
    stateCnt <= not hex2seg(prog_num) when boot_state = SELECT_PROG else
                not hex2seg(sw_addr(7 downto 4)) when boot_state = MEM_VIEW else
                not hex2seg(StateOut);
    
    -- Right 7-segment: sel in SELECT, SW addr low in MEM_VIEW, else PC
    showCnt  <= not hex2seg("00" & sel) when boot_state = SELECT_PROG else
                not hex2seg(sw_addr(3 downto 0)) when boot_state = MEM_VIEW else
                not hex2seg(Debug_PC(3 downto 0));

end Behavioral;
