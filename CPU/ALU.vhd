library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_ARITH.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;

entity ALU is
    Port ( 
           A       : in  STD_LOGIC_VECTOR (15 downto 0);
           B       : in  STD_LOGIC_VECTOR (15 downto 0);
           ALUOp   : in  STD_LOGIC_VECTOR (1 downto 0);
           ShiftAmount : in STD_LOGIC_VECTOR (2 downto 0);
           Result  : out STD_LOGIC_VECTOR (15 downto 0);
           Zero    : out STD_LOGIC
         );
end ALU;

architecture Behavioral of ALU is
    signal temp_result : STD_LOGIC_VECTOR (15 downto 0);
begin
    process(A, B, ALUOp, ShiftAmount)
    begin
        case ALUOp is
            when "00" => -- ADD
                temp_result <= A + B;
            when "01" => -- SUB
                temp_result <= A - B;
            when "10" => -- XOR
                temp_result <= A xor B;
            when "11" => -- SLL (±£¡ÙºÊ»›)
                if ShiftAmount = "000" then
                    temp_result <= B(7 downto 0) & x"00";
                else
                    case ShiftAmount is
                        when "001" => temp_result <= B(14 downto 0) & "0";
                        when "010" => temp_result <= B(13 downto 0) & "00";
                        when "011" => temp_result <= B(12 downto 0) & "000";
                        when "100" => temp_result <= B(11 downto 0) & "0000";
                        when "101" => temp_result <= B(10 downto 0) & "00000";
                        when "110" => temp_result <= B(9 downto 0)  & "000000";
                        when "111" => temp_result <= B(8 downto 0)  & "0000000";
                        when others => temp_result <= B;
                    end case;
                end if;
            when others => 
                temp_result <= (others => '0');
        end case;
    end process;
    
    Result <= temp_result;
    
    -- Zero flag for BEQZ
    Zero <= '1' when (temp_result = x"0000") else '0';

end Behavioral;
