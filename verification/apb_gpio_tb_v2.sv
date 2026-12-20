`timescale 1ns/1ps
module apb_gpio_case #(
    parameter integer W = 8,
    parameter bit MASKED = 1
)(output reg finished = 0);
    reg PCLK=0;
    always #5 PCLK=~PCLK;
    reg PRESETn=1, PSEL=0, PENABLE=0, PWRITE=0;
    reg [31:0] PADDR=0, PWDATA=0;
    wire [31:0] PRDATA;
    wire PREADY, PSLVERR;
    reg [W-1:0] gpio_in=0;
    wire [W-1:0] gpio_out, gpio_dir;
    apb_gpio_v2 #(.GPIO_WIDTH(W), .OUT_MASKED(MASKED)) dut (.*);

    localparam [31:0] OUT=32'h0, DIR=32'h4, IN=32'h8;
    localparam [31:0] WMASK=32'hffffffff >> (32-W);
    reg [W-1:0] m_out, m_dir, m_s1, m_in;
    reg [W-1:0] old_dir=0, old_out=0, old_in=0, old_pin=0;
    reg [W-1:0] dir_rise=0, dir_fall=0, out_rise=0, out_fall=0;
    reg [W-1:0] in_rise=0, in_fall=0, pin_rise=0, pin_fall=0;
    integer checks=0, scenarios=0, transfers=0;

    task automatic require(input bit ok, input string what);
        begin
            if (!ok) $fatal(1,"W=%0d MASKED=%0d %s @%0t",W,MASKED,what,$time);
            checks=checks+1;
        end
    endtask

    // Independent shadow registers plus a separate two-edge pin reference.
    // Compare after nonblocking assignments have settled.
    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            m_dir=0; m_out=0; m_s1=0; m_in=0;
        end else begin
            m_in=m_s1;
            m_s1=gpio_in;
            if (PSEL && PENABLE && PWRITE) begin
                case (PADDR[11:0])
                    12'h000: m_out=PWDATA[W-1:0];
                    12'h004: m_dir=PWDATA[W-1:0];
                    default: ;
                endcase
            end
        end
        #1;
        require(dut.reg_out === m_out, "OUT shadow mismatch");
        require(dut.reg_dir === m_dir, "DIR shadow mismatch");
        require(dut.reg_in === m_in, "CDC shadow mismatch");
        require(gpio_dir === m_dir, "direction pin mismatch");
        require(gpio_out === (MASKED ? (m_out&m_dir) : m_out), "data pin mismatch");
        require(PREADY === 1'b1, "PREADY must be high");
        if (PRESETn) begin
            dir_rise=dir_rise | (~old_dir & gpio_dir);
            dir_fall=dir_fall | (old_dir & ~gpio_dir);
            out_rise=out_rise | (~old_out & dut.reg_out);
            out_fall=out_fall | (old_out & ~dut.reg_out);
            in_rise=in_rise | (~old_in & dut.reg_in);
            in_fall=in_fall | (old_in & ~dut.reg_in);
            pin_rise=pin_rise | (~old_pin & gpio_out);
            pin_fall=pin_fall | (old_pin & ~gpio_out);
        end
        old_dir=gpio_dir; old_out=dut.reg_out; old_in=dut.reg_in; old_pin=gpio_out;
    end

    task automatic transfer(input bit wr, input [31:0] a,
                            input [31:0] d, input bit leave_selected);
        reg err;
        reg [31:0] expected;
        begin
            // Setup interval, then ACCESS; one clock edge completes each.
            @(negedge PCLK); #1;
            PSEL=1; PENABLE=0; PWRITE=wr; PADDR=a; PWDATA=d;
            #1;
            require(PRDATA === 32'h0, "PRDATA must be zero in setup");
            require(PSLVERR === 1'b0, "PSLVERR asserted in setup");
            @(negedge PCLK); #1;
            PENABLE=1;
            #1;
            expected=0;
            err=0;
            case(a[11:0])
                12'h000: if (!wr) expected=m_out;
                12'h004: if (!wr) expected=m_dir;
                12'h008: if (wr) err=1; else expected=m_in;
                default: err=1;
            endcase
            require(PSLVERR === err,"wrong slave error");
            require(PRDATA === expected,"wrong read/idle data");
            require(PREADY === 1'b1,"unexpected wait");
            @(posedge PCLK); #2;
            transfers=transfers+1;
            if (!leave_selected) begin PSEL=0; PENABLE=0; PWRITE=0; end
        end
    endtask

    task automatic wr(input [31:0] a,input [31:0] d);
        transfer(1,a,d,0);
    endtask
    task automatic rd(input [31:0] a);
        transfer(0,a,0,0);
    endtask
    task automatic sync_check(input [W-1:0] val);
        reg [W-1:0] previous;
        begin
            @(negedge PCLK); #1;
            previous=dut.reg_in; gpio_in=val;
            @(posedge PCLK); #2;
            require(dut.reg_in === previous,"input must remain old after first sampling edge");
            @(posedge PCLK); #2;
            require(dut.reg_in === val,"input must update after second sampling edge");
            rd(IN);
        end
    endtask
    task automatic passed(input string what);
        begin scenarios=scenarios+1; $display("PASS W=%0d MASKED=%0d scenario %0d %s",W,MASKED,scenarios,what); end
    endtask

    integer i,j,k;
    initial begin
        #1 PRESETn=0;
        repeat(3) @(negedge PCLK);
        #1 PRESETn=1;
        rd(OUT); rd(DIR); rd(IN); passed("reset and readback");
        wr(DIR,WMASK); wr(OUT,32'hA5A5A5A5); rd(OUT); rd(DIR);
        require(gpio_out === (32'hA5A5A5A5 & WMASK),"full output"); passed("all outputs");
        wr(OUT,WMASK); wr(DIR,0);
        require(gpio_out === (MASKED ? '0 : {W{1'b1}}),"mask behavior");
        require(dut.reg_out === {W{1'b1}},"mask must preserve OUT");
        wr(DIR,WMASK); require(gpio_out === {W{1'b1}},"stored output must reappear");
        passed("mask and retained state");
        sync_check({W{1'b1}}); sync_check('0); passed("two-edge synchronization");
        wr(IN,32'hdeadbeef); rd(IN); rd(DIR); rd(OUT); passed("read-only write rejected");
        rd(32'h00c); wr(32'h040,WMASK); rd(32'h100); wr(32'h001,WMASK);
        rd(32'h002); rd(32'hfff); rd(DIR); rd(OUT); passed("unmapped and misaligned");
        wr(DIR,32'h55555555); wr(DIR,32'haaaaaaaa); wr(DIR,0); wr(DIR,WMASK);
        passed("direction patterns");
        for (i=0;i<W;i=i+1) begin wr(OUT,(32'h1<<i)); wr(OUT,~(32'h1<<i)); end
        wr(OUT,WMASK); wr(OUT,0); rd(OUT); passed("walking output bits");
        transfer(1,OUT,32'hf0f0f0f0,1); transfer(1,DIR,WMASK,1);
        transfer(0,OUT,0,1); transfer(1,OUT,WMASK,1);
        transfer(0,DIR,0,1); transfer(0,OUT,0,0); passed("back-to-back transfer pairs");

        @(negedge PCLK); #1; PSEL=1; PENABLE=0; PWRITE=1; PADDR=OUT; PWDATA=WMASK;
        @(negedge PCLK); #1; PENABLE=1;
        #1 PRESETn=0; #2;
        require(gpio_out === '0 && gpio_dir === '0,"async reset during ACCESS");
        require(PSLVERR === 0 && PRDATA === 0,"reset response");
        PSEL=0; PENABLE=0; PWRITE=0; gpio_in=0;
        repeat(2) @(negedge PCLK); #1 PRESETn=1;
        rd(OUT); rd(DIR); rd(IN); passed("reset during active transfer");
        for (j=0;j<W;j=j+1) begin sync_check(32'h1<<j); sync_check(~(32'h1<<j)); end
        sync_check({W{1'b1}}); sync_check('0); passed("walking input bits");

        fork
            begin
                for (integer n=0;n<20;n=n+1) begin
                    wr(DIR,WMASK); wr(OUT,32'h9e3779b9*n); rd(IN);
                end
            end
            begin
                for (integer n=0;n<50;n=n+1) begin
                    @(negedge PCLK); #3; gpio_in=32'h41c64e6d*(n+7);
                end
            end
        join
        passed("asynchronous patterns during bus traffic");
        wr(32'h12345004,WMASK); wr(32'h12345000,32'h98765432);
        rd(32'h12345000); rd(32'h12345004); passed("read after write and selected aperture");
        require(dir_rise === {W{1'b1}} && dir_fall === {W{1'b1}},"DIR toggle coverage");
        require(out_rise === {W{1'b1}} && out_fall === {W{1'b1}},"OUT toggle coverage");
        require(in_rise === {W{1'b1}} && in_fall === {W{1'b1}},"IN toggle coverage");
        require(pin_rise === {W{1'b1}} && pin_fall === {W{1'b1}},"GPIO_OUT toggle coverage");
        passed("bit-level toggle closure");
        $display("RESULT W=%0d MASKED=%0d: PASS %0d scenarios, %0d transfers, %0d checks",W,MASKED,scenarios,transfers,checks);
        finished=1;
    end
endmodule

module apb_gpio_tb_v2;
    wire [3:0] finished;
    apb_gpio_case #(.W(8), .MASKED(1)) canonical(finished[0]);
    apb_gpio_case #(.W(8), .MASKED(0)) unmasked(finished[1]);
    apb_gpio_case #(.W(1), .MASKED(1)) min_width(finished[2]);
    apb_gpio_case #(.W(32),.MASKED(1)) max_width(finished[3]);
    initial begin
        $dumpfile("build/apb_gpio.vcd"); $dumpvars(0,apb_gpio_tb_v2);
        wait (&finished);
        $display("RESULT: PASS (14 scenarios x 4 configurations)");
        $finish;
    end
    initial begin
        #1000000;
        $fatal(1,"watchdog: regression did not finish");
    end
endmodule
