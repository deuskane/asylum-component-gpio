-------------------------------------------------------------------------------
-- Title      : tb_GPIO_irq_ack_collision_pkg
-- Project    : Asylum
-------------------------------------------------------------------------------
-- File       : tb_GPIO_irq_ack_collision_pkg.vhd
-- Author     : Mathieu Rosiere
-- Company    :
-- Created    : 2026-12-04
-- Platform   :
-- Standard   : VHDL'08
-------------------------------------------------------------------------------
-- Description:
--  Scenario ack_collision of tb_GPIO_irq, from reset : the rising edge of
--  the lowest IRQ_POSEDGE line, swept from 0 to C_DELAY_MAX cycles after the
--  request, and the write of 1 to its isr bit C_WRITE_DELAY cycles after it.
--  The edge reaches isr C_SYNC_CYCLES edges after the pin (synchronizer). An
--  edge before the write is cleared by it ; an edge in the cycle of the
--  write, or after it, stays in isr (rw1c with priority "hw", GPIO-B3/R9).
--  Each of the three orders is reached at least once.
-------------------------------------------------------------------------------
-- Copyright (c) 2026
-------------------------------------------------------------------------------
-- Revisions  :
-- Date        Version  Author   Description
-- 2026-12-04  1.0      mrosiere Created
-------------------------------------------------------------------------------

library ieee;
use     ieee.std_logic_1164.all;

library uvvm_util;
context uvvm_util.uvvm_util_context;

library bitvis_vip_sbi;
use     bitvis_vip_sbi.sbi_bfm_pkg.all;

library asylum;
use     asylum.GPIO_irq_csr_pkg.all;

library work;
use     work.tb_GPIO_bfm_pkg.all;

package tb_GPIO_irq_ack_collision_pkg is

  -- Rising edge of a pin swept around the write of 1 to its isr bit
  procedure run
    (constant nb_io    : in    natural          -- NB_IO
    ;constant posedge  : in    byte_t           -- IRQ_POSEDGE
    ;signal   clk      : in    std_logic
    ;signal   sbi_if   : inout t_sbi_if
    ;signal   pins     : out   std_logic_vector -- data_i
    ;signal   mon      : in    t_tb_mon
    );

end package tb_GPIO_irq_ack_collision_pkg;

package body tb_GPIO_irq_ack_collision_pkg is

  -- Pin edge from 0 to C_DELAY_MAX cycles after the request, write of isr
  -- C_WRITE_DELAY cycles after it : edges before, in the cycle of and after
  -- the write
  constant C_DELAY_MAX   : natural := 10;
  constant C_WRITE_DELAY : natural := 3;

  procedure run
    (constant nb_io    : in    natural
    ;constant posedge  : in    byte_t
    ;signal   clk      : in    std_logic
    ;signal   sbi_if   : inout t_sbi_if
    ;signal   pins     : out   std_logic_vector
    ;signal   mon      : in    t_tb_mon
    ) is
    constant C_LINE    : byte_t := lowest(posedge and lines(nb_io));
    variable v_order   : integer;                         -- Event edge - write edge
    variable v_before  : natural := 0;
    variable v_same    : natural := 0;
    variable v_after   : natural := 0;
  begin
    log(ID_SEQUENCER, "ack_collision : rising edge of line " & to_string(C_LINE, BIN, AS_IS) & " around the write of 1 to its isr bit", C_TB_SCOPE);
    wr(GPIO_IRQ_DATA_OE, x"00", "Every line input", clk, sbi_if);
    set_pins(x"00", clk, pins);
    settle(clk);
    wr(GPIO_IRQ_ISR, x"FF", "Clear isr", clk, sbi_if);

    for delay in 0 to C_DELAY_MAX loop
      -- Rising edge of the pin delay cycles after this falling edge, write of
      -- isr C_WRITE_DELAY cycles after it
      wait until falling_edge(clk);
      pins <= C_LINE(pins'length-1 downto 0) after delay*C_CLK_PERIOD;
      cycles(C_WRITE_DELAY, clk);
      wr(GPIO_IRQ_ISR, C_LINE, "Write 1 to the isr bit, edge " & to_string(delay) & " cycles after the request", clk, sbi_if);
      cycles(C_DELAY_MAX + C_SYNC_CYCLES + 4, clk);       -- The edge reached isr

      v_order := mon.pin_cyc + C_SYNC_CYCLES - mon.write_cyc;
      if    v_order < 0
      then
        v_before := v_before + 1;
        chk(GPIO_IRQ_ISR, x"00"  , "Edge before the write of 1 : cleared"      , clk, sbi_if);
      elsif v_order = 0
      then
        v_same   := v_same   + 1;
        chk(GPIO_IRQ_ISR, C_LINE , "Edge in the cycle of the write of 1 : kept", clk, sbi_if);
      else
        v_after  := v_after  + 1;
        chk(GPIO_IRQ_ISR, C_LINE , "Edge after the write of 1 : latched"       , clk, sbi_if);
      end if;

      -- Pin back to 0 (a falling edge interrupt of the line, if any, is
      -- cleared too)
      set_pins(x"00", clk, pins);
      settle(clk);
      wr(GPIO_IRQ_ISR, x"FF", "Clear isr", clk, sbi_if);
    end loop;

    check_value(v_before > 0, TB_ERROR, "An edge before the write of 1"         , C_TB_SCOPE);
    check_value(v_same   > 0, TB_ERROR, "An edge in the cycle of the write of 1", C_TB_SCOPE);
    check_value(v_after  > 0, TB_ERROR, "An edge after the write of 1"          , C_TB_SCOPE);
  end procedure;

end package body tb_GPIO_irq_ack_collision_pkg;
