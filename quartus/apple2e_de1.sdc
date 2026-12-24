create_clock -name CLOCK_50 -period 20.000 [get_ports {CLOCK_50}]
derive_pll_clocks
derive_clock_uncertainty
set_false_path -from [get_ports {KEY[*] SW[*] PS2_CLK PS2_DAT}]
set_false_path -to [get_ports {LEDR[*] LEDG[*] HEX0[*] HEX1[*] HEX2[*] HEX3[*]}]
set_false_path -from [get_ports {UART_RXD}]
set_false_path -to [get_ports {UART_TXD}]
# primeiro estagio do sincronizador de reset (14 MHz -> 50 MHz)
set_false_path -to [get_registers {rst50[0]}]
set_false_path -from [get_ports {SD_DAT}]
set_false_path -to [get_ports {SD_CLK SD_CMD SD_DAT3}]
# SDRAM: relogio pela saida c2 do PLL (-3 ns); conferida na placa
set_false_path -to [get_ports {DRAM_*}]
set_false_path -from [get_ports {DRAM_DQ[*]}]
# flash: 2 ciclos ou mais de folga por acesso (70 ns cada)
set_false_path -to [get_ports {FL_*}]
set_false_path -from [get_ports {FL_DQ[*]}]
