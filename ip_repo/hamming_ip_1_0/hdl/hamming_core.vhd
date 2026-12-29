library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity hamming_core is
    port (
        -- Encoder
        data_in  : in  std_logic_vector(3 downto 0);   -- d4 d3 d2 d1
        code_out : out std_logic_vector(6 downto 0);   -- vi tri 7..1 = d4 d3 d2 p3 d1 p2 p1
        -- Decoder
        code_in  : in  std_logic_vector(6 downto 0);   -- codeword nhan duoc (co the loi)
        data_out : out std_logic_vector(3 downto 0);   -- d4 d3 d2 d1 sau khi sua
        err_flag : out std_logic;                      -- 1 = co loi 1 bit
        err_pos  : out std_logic_vector(2 downto 0)    -- syndrome = vi tri bit loi (0 = khong loi)
    );
end entity hamming_core;

architecture rtl of hamming_core is
    signal syn       : std_logic_vector(2 downto 0);
    signal err_mask  : std_logic_vector(6 downto 0);
    signal corrected : std_logic_vector(6 downto 0);
begin

    ------------------------------------------------------------------
    -- ENCODER: p1 p2 d1 p3 d2 d3 d4 (vi tri 1..7)
    ------------------------------------------------------------------
    code_out(0) <= data_in(0) xor data_in(1) xor data_in(3);   -- p1 = d1^d2^d4
    code_out(1) <= data_in(0) xor data_in(2) xor data_in(3);   -- p2 = d1^d3^d4
    code_out(2) <= data_in(0);                                 -- d1
    code_out(3) <= data_in(1) xor data_in(2) xor data_in(3);   -- p3 = d2^d3^d4
    code_out(4) <= data_in(1);                                 -- d2
    code_out(5) <= data_in(2);                                 -- d3
    code_out(6) <= data_in(3);                                 -- d4

    ------------------------------------------------------------------
    -- DECODER
    ------------------------------------------------------------------
    syn(0) <= code_in(0) xor code_in(2) xor code_in(4) xor code_in(6);  -- vi tri 1,3,5,7
    syn(1) <= code_in(1) xor code_in(2) xor code_in(5) xor code_in(6);  -- vi tri 2,3,6,7
    syn(2) <= code_in(3) xor code_in(4) xor code_in(5) xor code_in(6);  -- vi tri 4,5,6,7

    with syn select
        err_mask <= "0000001" when "001",
                    "0000010" when "010",
                    "0000100" when "011",
                    "0001000" when "100",
                    "0010000" when "101",
                    "0100000" when "110",
                    "1000000" when "111",
                    "0000000" when others;

    corrected <= code_in xor err_mask;

    data_out <= corrected(6) & corrected(5) & corrected(4) & corrected(2);
    err_flag <= syn(2) or syn(1) or syn(0);
    err_pos  <= syn;

end architecture rtl;