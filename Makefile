IVERILOG ?= iverilog
VVP ?= vvp
.PHONY: test clean
test:
	mkdir -p build
	$(IVERILOG) -g2012 -Wall -s apb_gpio_tb_v2 -o build/apb_gpio.vvp rtl/apb_gpio_v2.sv verification/apb_gpio_tb_v2.sv
	$(VVP) build/apb_gpio.vvp
clean:
	rm -f build/apb_gpio.vvp build/apb_gpio.vcd
