library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity game_edit is
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           gest_edit : in STD_LOGIC;
           b_up : in STD_LOGIC;
           b_down : in STD_LOGIC;
           b_left : in STD_LOGIC;
           b_right : in STD_LOGIC;
           b_center : in STD_LOGIC;
           color_out : out STD_LOGIC;
           x : out STD_LOGIC_VECTOR (8 downto 0);
           y : out STD_LOGIC_VECTOR (7 downto 0);
           gest_RW_RAM : out STD_LOGIC;
           color_in : in STD_LOGIC);
end game_edit;

architecture Behavioral of game_edit is

    type state is (INIT, DEPLACEMENT, WAIT_STATE, EDIT_CELL);

    signal etat_prst, etat_futur : state;
    signal s_x : unsigned(8 downto 0);
    signal s_y : unsigned(7 downto 0);
    signal mem_x : unsigned(8 downto 0) := (others => '0');
    signal mem_y : unsigned(7 downto 0) := (others => '0');

    constant GRID_WIDTH  : natural := 320;
    constant GRID_HEIGHT : natural := 240;
    constant LAST_X : unsigned(8 downto 0) := to_unsigned(GRID_WIDTH - 1, 9);
    constant LAST_Y : unsigned(7 downto 0) := to_unsigned(GRID_HEIGHT - 1, 8);

begin

    x <= std_logic_vector(s_x);
    y <= std_logic_vector(s_y);

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                etat_prst <= INIT;
            else
                etat_prst <= etat_futur;
            end if;
        end if;
    end process;

    gestion_etat : process(etat_prst, b_right, b_left, b_up, b_down, b_center,
                           gest_edit, color_in, mem_x, mem_y, s_x, s_y)
    begin
        -- Retain the current cursor position unless a movement is requested.
        etat_futur <= etat_prst;
        color_out <= color_in;
        gest_RW_RAM <= '0';
        s_x <= mem_x;
        s_y <= mem_y;

        case etat_prst is
            when INIT =>
                if gest_edit = '1' then
                    etat_futur <= DEPLACEMENT;
                end if;

            when DEPLACEMENT =>
                s_x <= s_x;
                s_y <= s_y;

                if b_center = '1' then
                    etat_futur <= WAIT_STATE;
                elsif gest_edit = '0' then
                    etat_futur <= INIT;
                    mem_x <= s_x;
                    mem_y <= s_y;
                end if;

                if b_right = '1' then
                    if s_x < LAST_X then
                        s_x <= s_x + 1;
                    else
                        s_x <= (others => '0');
                    end if;
                elsif b_left = '1' then
                    if s_x > 0 then
                        s_x <= s_x - 1;
                    else
                        s_x <= LAST_X;
                    end if;
                end if;

                if b_up = '1' then
                    if s_y > 0 then
                        s_y <= s_y - 1;
                    else
                        s_y <= LAST_Y;
                    end if;
                elsif b_down = '1' then
                    if s_y < LAST_Y then
                        s_y <= s_y + 1;
                    else
                        s_y <= (others => '0');
                    end if;
                end if;

            when WAIT_STATE =>
                gest_RW_RAM <= '1';
                etat_futur <= EDIT_CELL;

            when EDIT_CELL =>
                color_out <= not color_in;
                if gest_edit = '0' then
                    etat_futur <= INIT;
                    mem_x <= s_x;
                    mem_y <= s_y;
                else
                    etat_futur <= DEPLACEMENT;
                end if;
        end case;
    end process;

end Behavioral;
