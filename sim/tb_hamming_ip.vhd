----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/12/2026 11:39:47 AM
-- Design Name: 
-- Module Name: tb_hamming_ip - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description: 
-- 
-- Dependencies: 
-- 
-- Revision:
-- Revision 0.01 - File Created
-- Additional Comments:
-- 
----------------------------------------------------------------------------------


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use ieee.numeric_std.all;
-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity tb_hamming_ip is
end entity tb_hamming_ip;

architecture sim of tb_hamming_ip is

    signal data_in  : std_logic_vector(3 downto 0) := (others => '0');
    signal code_out : std_logic_vector(6 downto 0);
    signal code_in  : std_logic_vector(6 downto 0) := (others => '0');
    signal data_out : std_logic_vector(3 downto 0);
    signal err_flag : std_logic;
    signal err_pos  : std_logic_vector(2 downto 0);

    type code_array is array (0 to 15) of std_logic_vector(6 downto 0);

    -- Bang codeword chuan: chi so = gia tri d4 d3 d2 d1, noi dung = vi tri 7..1
    constant GOLDEN : code_array := (
         0 => "0000000",
         1 => "0000111",
         2 => "0011001",
         3 => "0011110",
         4 => "0101010",
         5 => "0101101",
         6 => "0110011",
         7 => "0110100",
         8 => "1001011",
         9 => "1001100",
        10 => "1010010",
        11 => "1010101",
        12 => "1100001",
        13 => "1100110",
        14 => "1111000",
        15 => "1111111"
    );

    function count_ones(v : std_logic_vector) return integer is
        variable n : integer := 0;
    begin
        for i in v'range loop
            if v(i) = '1' then
                n := n + 1;
            end if;
        end loop;
        return n;
    end function;

begin

    dut : entity work.hamming_core
        port map (
            data_in  => data_in,
            code_out => code_out,
            code_in  => code_in,
            data_out => data_out,
            err_flag => err_flag,
            err_pos  => err_pos
        );

    stim : process
        variable n_err : integer := 0;
        variable n_chk : integer := 0;
        variable cw    : std_logic_vector(6 downto 0);
        variable mask  : std_logic_vector(6 downto 0);
        variable w_vec : std_logic_vector(6 downto 0);
        variable diff  : std_logic_vector(6 downto 0);
        variable found : integer;
        variable dist  : integer;
        variable pos   : integer;

        procedure check(cond : boolean; msg : string) is
        begin
            n_chk := n_chk + 1;
            if not cond then
                n_err := n_err + 1;
                report msg severity error;
            end if;
        end procedure;
    begin
        ------------------------------------------------------------------
        -- Test 1: bo ma hoa so voi bang codeword chuan
        ------------------------------------------------------------------
        for d in 0 to 15 loop
            data_in <= std_logic_vector(to_unsigned(d, 4));
            wait for 10 ns;
            check(code_out = GOLDEN(d), "T1 ENC sai: d=" & integer'image(d));
        end loop;

        ------------------------------------------------------------------
        -- Test 2: ma hoa -> chen 0/1 loi -> giai ma (16 x 8 = 128 ca)
        ------------------------------------------------------------------
        for d in 0 to 15 loop
            data_in <= std_logic_vector(to_unsigned(d, 4));
            wait for 10 ns;
            cw := code_out;

            for e in 0 to 7 loop                 -- e = 0: khong loi, e = 1..7: lat bit vi tri e
                mask := (others => '0');
                if e /= 0 then
                    mask(e - 1) := '1';
                end if;
                code_in <= cw xor mask;
                wait for 10 ns;

                check(data_out = data_in,
                      "T2 DATA sai: d=" & integer'image(d) & " e=" & integer'image(e));
                check(to_integer(unsigned(err_pos)) = e,
                      "T2 ERR_POS sai: d=" & integer'image(d) & " e=" & integer'image(e));
                check((err_flag = '1') = (e /= 0),
                      "T2 ERR_FLAG sai: d=" & integer'image(d) & " e=" & integer'image(e));
            end loop;
        end loop;

        ------------------------------------------------------------------
        -- Test 3: giai ma vet can du 128 tu 7 bit
        -- (ma hoan hao: moi tu cach dung 1 codeword khong qua 1 bit)
        ------------------------------------------------------------------
        for w in 0 to 127 loop
            w_vec := std_logic_vector(to_unsigned(w, 7));
            code_in <= w_vec;
            wait for 10 ns;

            found := -1;
            dist  := 0;
            pos   := 0;
            for k in 0 to 15 loop
                diff := w_vec xor GOLDEN(k);
                if count_ones(diff) <= 1 then
                    found := k;
                    dist  := count_ones(diff);
                    if dist = 1 then
                        for i in 0 to 6 loop
                            if diff(i) = '1' then
                                pos := i + 1;
                            end if;
                        end loop;
                    end if;
                end if;
            end loop;

            check(found /= -1, "T3 khong tim thay codeword gan: w=" & integer'image(w));
            check(to_integer(unsigned(data_out)) = found,
                  "T3 DATA sai: w=" & integer'image(w));
            check((err_flag = '1') = (dist = 1),
                  "T3 ERR_FLAG sai: w=" & integer'image(w));
            check(to_integer(unsigned(err_pos)) = pos,
                  "T3 ERR_POS sai: w=" & integer'image(w));
        end loop;

        ------------------------------------------------------------------
        -- Minh hoa: loi 2 bit (khong tinh vao ket qua PASS/FAIL)
        ------------------------------------------------------------------
        data_in <= std_logic_vector(to_unsigned(11, 4));
        wait for 10 ns;
        code_in <= code_out xor "0000101";       -- lat 2 bit: vi tri 1 va 3
        wait for 10 ns;
        report "DEMO loi 2 bit: data_in=11, data_out="
               & integer'image(to_integer(unsigned(data_out)))
               & " (Hamming(7,4) khong sua duoc loi 2 bit)" severity note;
        wait for 10 ns;

        ------------------------------------------------------------------
        if n_err = 0 then
            report "PASS: " & integer'image(n_chk) & " kiem tra, 0 loi" severity note;
        else
            report "FAIL: " & integer'image(n_err) & "/" & integer'image(n_chk)
                   & " kiem tra sai" severity failure;
        end if;
        wait;
    end process stim;

end architecture sim;
