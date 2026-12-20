`timescale 1ns/1ps
// Reference reconstruction from Mini_Project_Report_v3_Final_updated.docx.
// Full-word, zero-wait APB-style GPIO slave. PSEL is decoded by the interconnect.
// No byte strobes or protection attributes in the original report interface.
module apb_gpio_v2 #(
    parameter integer GPIO_WIDTH = 8,
    parameter bit OUT_MASKED = 1'b1
)(
    input wire PCLK,
    input wire PRESETn,
    input wire PSEL,
    input wire PENABLE,
    input wire PWRITE,
    input wire [31:0] PADDR,
    input wire [31:0] PWDATA,
    output reg [31:0] PRDATA,
    output wire PREADY,
    output wire PSLVERR,
    input wire [GPIO_WIDTH-1:0] gpio_in,
    output wire [GPIO_WIDTH-1:0] gpio_out,
    output wire [GPIO_WIDTH-1:0] gpio_dir
);
    localparam [11:0] ADDR_OUT = 12'h000;
    localparam [11:0] ADDR_DIR = 12'h004;
    localparam [11:0] ADDR_IN  = 12'h008;

    reg [GPIO_WIDTH-1:0] reg_out, reg_dir;
    (* ASYNC_REG = "TRUE" *) reg [GPIO_WIDTH-1:0] sync_1, reg_in;
    wire access = PRESETn && PSEL && PENABLE;
    wire is_out = PADDR[11:0] == ADDR_OUT;
    wire is_dir = PADDR[11:0] == ADDR_DIR;
    wire is_in  = PADDR[11:0] == ADDR_IN;
    // Exact offset decoding also rejects every misaligned access.
    assign PSLVERR = access && !(is_out || is_dir || (is_in && !PWRITE));
    assign PREADY = 1'b1;
    assign gpio_dir = reg_dir;
    assign gpio_out = OUT_MASKED ? (reg_out & reg_dir) : reg_out;

    // Only successful ACCESS writes have side effects.
    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            reg_out <= '0;
            reg_dir <= '0;
        end else if (access && PWRITE && !PSLVERR) begin
            if (is_out) reg_out <= PWDATA[GPIO_WIDTH-1:0];
            if (is_dir) reg_dir <= PWDATA[GPIO_WIDTH-1:0];
        end
    end

    // Synchronize each asynchronous GPIO bit independently.
    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            sync_1 <= '0;
            reg_in <= '0;
        end else begin
            sync_1 <= gpio_in;
            reg_in <= sync_1;
        end
    end

    always @* begin
        PRDATA = 32'h0;
        if (access && !PWRITE && !PSLVERR) begin
            case (PADDR[11:0])
                ADDR_OUT: PRDATA[GPIO_WIDTH-1:0] = reg_out;
                ADDR_DIR: PRDATA[GPIO_WIDTH-1:0] = reg_dir;
                ADDR_IN:  PRDATA[GPIO_WIDTH-1:0] = reg_in;
                default: PRDATA = 32'h0;
            endcase
        end
    end
endmodule
