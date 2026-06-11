library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_ARITH.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;

entity Datapath is
    Port ( 
           clk         : in  STD_LOGIC;
           rst         : in  STD_LOGIC;
           BootAddr    : in  STD_LOGIC_VECTOR (15 downto 0);
           DebugReg    : in  STD_LOGIC_VECTOR (2 downto 0);
           -- Control Signals
           PCWrite     : in  STD_LOGIC;
           PCWriteCond : in  STD_LOGIC;
           IorD        : in  STD_LOGIC;
           IRWrite     : in  STD_LOGIC;
           MemtoReg    : in  STD_LOGIC_VECTOR (1 downto 0);
           RegDst      : in  STD_LOGIC_VECTOR (1 downto 0);
           RegWrite    : in  STD_LOGIC;
           ALUSrcA     : in  STD_LOGIC;
           ALUSrcB     : in  STD_LOGIC_VECTOR (1 downto 0);
           ALUOp       : in  STD_LOGIC_VECTOR (1 downto 0);
           PCSource    : in  STD_LOGIC_VECTOR (1 downto 0);
           -- Memory Interface
           MemDataIn   : in  STD_LOGIC_VECTOR (15 downto 0);
           MemAddrOut  : out STD_LOGIC_VECTOR (15 downto 0);
           MemDataOut  : out STD_LOGIC_VECTOR (15 downto 0);
           -- Outputs to Controller
           Opcode      : out STD_LOGIC_VECTOR (4 downto 0);
           Funct       : out STD_LOGIC_VECTOR (7 downto 0);
           -- Debug port
           Debug_R1    : out STD_LOGIC_VECTOR (15 downto 0);
           Debug_PC    : out STD_LOGIC_VECTOR (15 downto 0)
         );
end Datapath;

architecture Behavioral of Datapath is

    component ALU
    Port ( A : in STD_LOGIC_VECTOR(15 downto 0);
           B : in STD_LOGIC_VECTOR(15 downto 0);
           ALUOp : in STD_LOGIC_VECTOR(1 downto 0);
           ShiftAmount : in STD_LOGIC_VECTOR(2 downto 0);
           Result : out STD_LOGIC_VECTOR(15 downto 0);
           Zero : out STD_LOGIC);
    end component;

    component RegFile
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           RegWrite : in STD_LOGIC;
           ReadAddr1 : in STD_LOGIC_VECTOR(2 downto 0);
           ReadAddr2 : in STD_LOGIC_VECTOR(2 downto 0);
           WriteAddr : in STD_LOGIC_VECTOR(2 downto 0);
           WriteData : in STD_LOGIC_VECTOR(15 downto 0);
           ReadData1 : out STD_LOGIC_VECTOR(15 downto 0);
           ReadData2 : out STD_LOGIC_VECTOR(15 downto 0);
           DebugReg  : in  STD_LOGIC_VECTOR(2 downto 0);
           Debug_R1  : out STD_LOGIC_VECTOR(15 downto 0));
    end component;

    -- Internal Registers
    signal PC      : STD_LOGIC_VECTOR(15 downto 0);
    signal IR      : STD_LOGIC_VECTOR(15 downto 0);
    signal MDR     : STD_LOGIC_VECTOR(15 downto 0);
    signal A       : STD_LOGIC_VECTOR(15 downto 0);
    signal B       : STD_LOGIC_VECTOR(15 downto 0);
    signal ALUOut  : STD_LOGIC_VECTOR(15 downto 0);

    -- Internal wires
    signal PC_En     : STD_LOGIC;
    signal A_is_Zero : STD_LOGIC;
    
    signal WriteAddr_MUX : STD_LOGIC_VECTOR(2 downto 0);
    signal WriteData_MUX : STD_LOGIC_VECTOR(15 downto 0);
    
    signal ZeroExt8  : STD_LOGIC_VECTOR(15 downto 0);
    signal SignExt8  : STD_LOGIC_VECTOR(15 downto 0);
    signal SignExt5  : STD_LOGIC_VECTOR(15 downto 0);
    
    signal ALU_A_MUX : STD_LOGIC_VECTOR(15 downto 0);
    signal ALU_B_MUX : STD_LOGIC_VECTOR(15 downto 0);
    signal ALU_Res   : STD_LOGIC_VECTOR(15 downto 0);
    signal ALU_Zero  : STD_LOGIC;
    
    signal PC_Next   : STD_LOGIC_VECTOR(15 downto 0);
    signal RegReadData1, RegReadData2 : STD_LOGIC_VECTOR(15 downto 0);

begin

    -- PC Enable Logic
    -- BNEZ: branch if A != 0
    A_is_Zero <= '1' when (A = x"0000") else '0';
    PC_En <= PCWrite or (PCWriteCond and (not A_is_Zero));

    -- Output to Controller
    Opcode <= IR(15 downto 11);
    Funct  <= IR(7 downto 0);
    Debug_PC <= PC;

    -- Sign Extension & Zero Extension
    ZeroExt8 <= x"00" & IR(7 downto 0);
    SignExt8 <= x"00" & IR(7 downto 0) when IR(7) = '0' else x"FF" & IR(7 downto 0);
    SignExt5 <= "00000000000" & IR(4 downto 0) when IR(4) = '0' else "11111111111" & IR(4 downto 0);

    -- Registers Process
    process(clk, rst, BootAddr)
    begin
        if rst = '1' then
            PC <= BootAddr;
            IR <= (others => '0');
            MDR <= (others => '0');
            A <= (others => '0');
            B <= (others => '0');
            ALUOut <= (others => '0');
        elsif rising_edge(clk) then
            -- PC: normal operation (starts from BootAddr loaded during reset)
            if PC_En = '1' then
                PC <= PC_Next;
            end if;
            -- IR
            if IRWrite = '1' then
                IR <= MemDataIn;
            end if;
            -- MDR
            MDR <= MemDataIn;
            -- ALUOut
            ALUOut <= ALU_Res;
            -- A and B
            A <= RegReadData1;
            B <= RegReadData2;
        end if;
    end process;

    -- Multiplexers
    
    -- MemAddrOut MUX (IorD)
    MemAddrOut <= PC when IorD = '0' else ALUOut;
    
    -- MemDataOut
    MemDataOut <= B;
    
    -- RegDst MUX
    process(RegDst, IR)
    begin
        if RegDst = "00" then
            WriteAddr_MUX <= IR(4 downto 2);    -- rz
        elsif RegDst = "01" then
            WriteAddr_MUX <= IR(10 downto 8);   -- rx
        elsif RegDst = "10" then
            WriteAddr_MUX <= IR(7 downto 5);    -- ry
        else
            WriteAddr_MUX <= "111";             -- R7 (for JALR)
        end if;
    end process;

    -- MemtoReg MUX
    process(MemtoReg, ALUOut, MDR, ZeroExt8, PC)
    begin
        if MemtoReg = "00" then
            WriteData_MUX <= ALUOut;
        elsif MemtoReg = "01" then
            WriteData_MUX <= MDR;
        elsif MemtoReg = "10" then
            WriteData_MUX <= ZeroExt8;
        else
            WriteData_MUX <= PC;
        end if;
    end process;

    -- ALUSrcA MUX
    ALU_A_MUX <= PC when ALUSrcA = '0' else A;
    
    -- ALUSrcB MUX
    process(ALUSrcB, B, SignExt8, SignExt5)
    begin
        if ALUSrcB = "00" then
            ALU_B_MUX <= B;
        elsif ALUSrcB = "01" then
            ALU_B_MUX <= x"0001"; -- PC+1
        elsif ALUSrcB = "10" then
            ALU_B_MUX <= SignExt8;
        else
            ALU_B_MUX <= SignExt5;
        end if;
    end process;
    
    -- PCSource MUX
    process(PCSource, ALU_Res, ALUOut, A)
    begin
        if PCSource = "00" then
            PC_Next <= ALU_Res;
        elsif PCSource = "01" then
            PC_Next <= ALUOut;
        else
            PC_Next <= A;
        end if;
    end process;

    -- Component Instantiations
    U_ALU: ALU port map(
        A => ALU_A_MUX,
        B => ALU_B_MUX,
        ALUOp => ALUOp,
        ShiftAmount => IR(4 downto 2),
        Result => ALU_Res,
        Zero => ALU_Zero
    );

    U_RegFile: RegFile port map(
        clk => clk,
        rst => rst,
        RegWrite => RegWrite,
        ReadAddr1 => IR(10 downto 8), -- rx
        ReadAddr2 => IR(7 downto 5),  -- ry
        WriteAddr => WriteAddr_MUX,
        WriteData => WriteData_MUX,
        ReadData1 => RegReadData1,
        ReadData2 => RegReadData2,
        DebugReg  => DebugReg,
        Debug_R1  => Debug_R1
    );

end Behavioral;
