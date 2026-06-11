library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity Controller is
    Port ( 
           clk         : in  STD_LOGIC;
           rst         : in  STD_LOGIC;
           Opcode      : in  STD_LOGIC_VECTOR (4 downto 0);
           Funct       : in  STD_LOGIC_VECTOR (7 downto 0);
           Zero        : in  STD_LOGIC;
           PCWrite     : out STD_LOGIC;
           PCWriteCond : out STD_LOGIC;
           IorD        : out STD_LOGIC;
           MemRead     : out STD_LOGIC;
           MemWrite    : out STD_LOGIC;
           IRWrite     : out STD_LOGIC;
           MemtoReg    : out STD_LOGIC_VECTOR (1 downto 0);
           RegDst      : out STD_LOGIC_VECTOR (1 downto 0);
           RegWrite    : out STD_LOGIC;
           ALUSrcA     : out STD_LOGIC;
           ALUSrcB     : out STD_LOGIC_VECTOR (1 downto 0);
           ALUOp       : out STD_LOGIC_VECTOR (1 downto 0);
           PCSource    : out STD_LOGIC_VECTOR (1 downto 0);
           StateOut    : out STD_LOGIC_VECTOR (3 downto 0)
         );
end Controller;

architecture Behavioral of Controller is
    -- FSM: 12 states for multi-cycle execution
    type state_type is (
        S_IF, S_ID,
        S_EX_R, S_EX_ADDIU, S_EX_MEM, S_EX_BNEZ, S_EX_JR,
        S_MEM_RD, S_MEM_WR,
        S_WB_R, S_WB_ADDIU, S_WB_MEM
    );
    signal state, next_state : state_type;

    -- Instruction decode flags
    signal is_ADDU, is_SUBU, is_XOR : boolean;
    signal is_ADDIU, is_LW, is_SW, is_BNEZ, is_JR : boolean;
begin

    -- Opcode & Funct decoding
    is_ADDU  <= (Opcode = "11100" and Funct(1 downto 0) = "01");
    is_SUBU  <= (Opcode = "11100" and Funct(1 downto 0) = "11");
    is_XOR   <= (Opcode = "11101" and Funct(4 downto 0) = "01110");
    is_ADDIU <= (Opcode = "01001");
    is_LW    <= (Opcode = "10011");
    is_SW    <= (Opcode = "11011");
    is_BNEZ  <= (Opcode = "00101");
    is_JR    <= (Opcode = "11101" and Funct = "00000000");

    process(clk, rst)
    begin
        if rst = '1' then
            state <= S_IF;
        elsif rising_edge(clk) then
            state <= next_state;
        end if;
    end process;

    process(state, is_ADDU, is_SUBU, is_XOR, is_ADDIU, is_LW, is_SW, is_BNEZ, is_JR)
    begin
        next_state <= state;
        case state is
            when S_IF =>
                next_state <= S_ID;
            when S_ID =>
                if is_ADDU or is_SUBU or is_XOR then
                    next_state <= S_EX_R;
                elsif is_ADDIU then
                    next_state <= S_EX_ADDIU;
                elsif is_LW or is_SW then
                    next_state <= S_EX_MEM;
                elsif is_BNEZ then
                    next_state <= S_EX_BNEZ;
                elsif is_JR then
                    next_state <= S_EX_JR;
                else
                    next_state <= S_IF;
                end if;
            when S_EX_R =>
                next_state <= S_WB_R;
            when S_EX_ADDIU =>
                next_state <= S_WB_ADDIU;
            when S_EX_MEM =>
                if is_LW then
                    next_state <= S_MEM_RD;
                else
                    next_state <= S_MEM_WR;
                end if;
            when S_EX_BNEZ =>
                next_state <= S_IF;
            when S_EX_JR =>
                next_state <= S_IF;
            when S_MEM_RD =>
                next_state <= S_WB_MEM;
            when S_MEM_WR =>
                next_state <= S_IF;
            when S_WB_R =>
                next_state <= S_IF;
            when S_WB_ADDIU =>
                next_state <= S_IF;
            when S_WB_MEM =>
                next_state <= S_IF;
            when others =>
                next_state <= S_IF;
        end case;
    end process;

    process(state, is_ADDU, is_SUBU, is_XOR)
    begin
        PCWrite     <= '0';
        PCWriteCond <= '0';
        IorD        <= '0';
        MemRead     <= '0';
        MemWrite    <= '0';
        IRWrite     <= '0';
        MemtoReg    <= "00";
        RegDst      <= "00";
        RegWrite    <= '0';
        ALUSrcA     <= '0';
        ALUSrcB     <= "00";
        ALUOp       <= "00";
        PCSource    <= "00";
        StateOut    <= "0000";

        case state is
            when S_IF =>
                StateOut <= "0001";
                MemRead  <= '1';
                IRWrite  <= '1';
                ALUSrcA  <= '0';
                ALUSrcB  <= "01";
                ALUOp    <= "00";
                PCWrite  <= '1';
                PCSource <= "00";

            when S_ID =>
                StateOut <= "0010";
                ALUSrcA  <= '0';
                ALUSrcB  <= "10";
                ALUOp    <= "00";

            when S_EX_R =>
                StateOut <= "0011";
                ALUSrcA  <= '1';
                ALUSrcB  <= "00";
                if is_ADDU then ALUOp <= "00";
                elsif is_SUBU then ALUOp <= "01";
                elsif is_XOR then ALUOp <= "10";
                end if;

            when S_EX_ADDIU =>
                StateOut <= "0100";
                ALUSrcA  <= '1';
                ALUSrcB  <= "10";
                ALUOp    <= "00";

            when S_EX_MEM =>
                StateOut <= "0101";
                ALUSrcA  <= '1';
                ALUSrcB  <= "11";
                ALUOp    <= "00";

            when S_EX_BNEZ =>
                StateOut   <= "0110";
                PCWriteCond <= '1';
                PCSource    <= "01";

            when S_EX_JR =>
                StateOut <= "0111";
                PCWrite  <= '1';
                PCSource <= "10";

            when S_MEM_RD =>
                StateOut <= "1000";
                MemRead  <= '1';
                IorD     <= '1';

            when S_MEM_WR =>
                StateOut <= "1001";
                MemWrite <= '1';
                IorD     <= '1';

            when S_WB_R =>
                StateOut <= "1010";
                RegWrite <= '1';
                if is_XOR then
                    RegDst <= "01";  -- rx (XOR writes back to rx, not rz)
                else
                    RegDst <= "00";  -- rz (ADDU/SUBU)
                end if;
                MemtoReg <= "00";

            when S_WB_ADDIU =>
                StateOut <= "1011";
                RegWrite <= '1';
                RegDst   <= "01";
                MemtoReg <= "00";

            when S_WB_MEM =>
                StateOut <= "1100";
                RegWrite <= '1';
                RegDst   <= "10";
                MemtoReg <= "01";

            when others =>
                StateOut <= "0000";
        end case;
    end process;
end Behavioral;