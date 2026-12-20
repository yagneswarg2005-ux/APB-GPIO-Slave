`timescale 1ns/1ps
// Optional checker for a simulator with concurrent SVA and bind support.
// Not included in the portable Icarus regression.
module apb_gpio_sva #(
    parameter integer W=8,
    parameter bit MASKED=1
)(
    input logic PCLK, PRESETn, PSEL, PENABLE, PWRITE, PREADY, PSLVERR,
    input logic [31:0] PADDR, PWDATA, PRDATA,
    input logic [W-1:0] gpio_dir, gpio_out, reg_dir, reg_out, reg_in, gpio_in
);
    wire acc=PSEL && PENABLE;
    wire wr_acc=acc && PWRITE &&
        ((PADDR[11:0]==12'h000)||(PADDR[11:0]==12'h004));
    wire valid=(PADDR[11:0]==12'h000)||(PADDR[11:0]==12'h004)||
        ((PADDR[11:0]==12'h008)&&!PWRITE);
    default clocking cb @(posedge PCLK); endclocking
    default disable iff (!PRESETn);
    a_setup_access: assert property ((PSEL && !PENABLE) |=> (PSEL && PENABLE));
    a_ctrl_stable: assert property ((PSEL && !PENABLE) |=>
        ($stable(PADDR) && $stable(PWRITE) && (!PWRITE || $stable(PWDATA))));
    a_pready: assert property (PREADY);
    a_pin_dir: assert property (gpio_dir==reg_dir);
    a_pin_data: assert property (gpio_out==(MASKED ? (reg_out & reg_dir) : reg_out));
    a_access_error: assert property (acc |-> (PSLVERR==!valid));
    a_inactive_error: assert property (!acc |-> !PSLVERR);
    a_inactive_read: assert property ((!acc || PWRITE || PSLVERR) |-> (PRDATA==0));
    a_no_write: assert property (!wr_acc |=> ($stable(reg_dir) && $stable(reg_out)));
    a_cdc: assert property ((PRESETn ##1 PRESETn ##1 PRESETn) |-> (reg_in==$past(gpio_in,2)));
endmodule

bind apb_gpio_v2 apb_gpio_sva #(.W(GPIO_WIDTH), .MASKED(OUT_MASKED)) u_apb_gpio_sva (
    .PCLK(PCLK), .PRESETn(PRESETn), .PSEL(PSEL), .PENABLE(PENABLE),
    .PWRITE(PWRITE), .PREADY(PREADY), .PSLVERR(PSLVERR),
    .PADDR(PADDR), .PWDATA(PWDATA), .PRDATA(PRDATA), .gpio_dir(gpio_dir),
    .gpio_out(gpio_out), .reg_dir(reg_dir), .reg_out(reg_out),
    .reg_in(reg_in), .gpio_in(gpio_in)
);
