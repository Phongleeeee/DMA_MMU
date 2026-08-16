`timescale 1ns / 1ps

// VC707 board wrapper.
//
// The MIG owns the board's 200 MHz differential clock and the 1-GiB DDR3
// device.  Its UI clock feeds an MMCM that generates the verified 150 MHz SoC
// clock.  Firmware remains in the small on-chip AXI BRAM; full-resolution
// image buffers are addressed through DDR3 at 0x8000_0000.
module dma_mmu_picorv32_vc707_top #(
    parameter MEM_INIT_FILE = "",
    parameter integer SOC_AXI_ADDR_WIDTH = 32,
    parameter integer SOC_BRAM_ADDR_WIDTH = 18,
    // Two routing bits are added by the internal and system crossbars.  Three
    // DMA ID bits therefore produce the five-bit ID accepted by VC707 MIG.
    parameter integer SOC_DMA_AXI_ID_WIDTH = 3
) (
    input  wire        sys_clk_p,
    input  wire        sys_clk_n,
    input  wire        cpu_reset,
    input  wire        uart_rx_i,
    output wire        uart_tx_o,
    output wire [3:0]  led_o,

    inout  wire [63:0] ddr3_dq,
    inout  wire [7:0]  ddr3_dqs_n,
    inout  wire [7:0]  ddr3_dqs_p,
    output wire [13:0] ddr3_addr,
    output wire [2:0]  ddr3_ba,
    output wire        ddr3_ras_n,
    output wire        ddr3_cas_n,
    output wire        ddr3_we_n,
    output wire        ddr3_reset_n,
    output wire [0:0]  ddr3_ck_p,
    output wire [0:0]  ddr3_ck_n,
    output wire [0:0]  ddr3_cke,
    output wire [0:0]  ddr3_cs_n,
    output wire [7:0]  ddr3_dm,
    output wire [0:0]  ddr3_odt
);

    localparam integer DDR_AXI_ID_WIDTH = SOC_DMA_AXI_ID_WIDTH + 2;

    wire ddr_ui_clk;
    wire ddr_ui_reset;
    wire ddr_init_calib_complete;
    wire mmcm_clkfb_unbuf;
    wire mmcm_clkfb;
    wire mmcm_clk150_unbuf;
    wire clk_150mhz;
    wire mmcm_locked;

    // MIG UI clock is 200 MHz for the selected VC707 DDR3 configuration.
    // 200 MHz * 3 / 1 / 4 = 150 MHz; MMCM VCO = 600 MHz.
    MMCME2_BASE #(
        .BANDWIDTH("OPTIMIZED"),
        .CLKIN1_PERIOD(5.000),
        .DIVCLK_DIVIDE(1),
        .CLKFBOUT_MULT_F(3.000),
        .CLKOUT0_DIVIDE_F(4.000),
        .STARTUP_WAIT("FALSE")
    ) soc_mmcm_inst (
        .CLKIN1(ddr_ui_clk), .CLKFBIN(mmcm_clkfb),
        .RST(ddr_ui_reset), .PWRDWN(1'b0),
        .CLKFBOUT(mmcm_clkfb_unbuf),
        .CLKOUT0(mmcm_clk150_unbuf), .LOCKED(mmcm_locked),
        .CLKOUT0B(), .CLKOUT1(), .CLKOUT1B(), .CLKOUT2(),
        .CLKOUT2B(), .CLKOUT3(), .CLKOUT3B(), .CLKOUT4(),
        .CLKOUT5(), .CLKOUT6(), .CLKFBOUTB()
    );

    BUFG soc_mmcm_feedback_bufg_inst (
        .I(mmcm_clkfb_unbuf), .O(mmcm_clkfb)
    );
    BUFG soc_clock_bufg_inst (
        .I(mmcm_clk150_unbuf), .O(clk_150mhz)
    );

    // Assert immediately on board reset, DDR calibration loss, or MMCM loss;
    // release synchronously only after the complete memory path is ready.
    wire reset_async = cpu_reset | ~ddr_init_calib_complete | ~mmcm_locked;
    reg [2:0] reset_pipe = 3'b111;
    always @(posedge clk_150mhz or posedge reset_async) begin
        if (reset_async)
            reset_pipe <= 3'b111;
        else
            reset_pipe <= {reset_pipe[1:0], 1'b0};
    end
    wire soc_rst_ni = ~reset_pipe[2];

    wire [DDR_AXI_ID_WIDTH-1:0] ddr_awid;
    wire [31:0] ddr_awaddr;
    wire [7:0] ddr_awlen;
    wire [2:0] ddr_awsize;
    wire [1:0] ddr_awburst;
    wire ddr_awlock;
    wire [3:0] ddr_awcache;
    wire [2:0] ddr_awprot;
    wire [3:0] ddr_awqos;
    wire ddr_awvalid, ddr_awready;
    wire [31:0] ddr_wdata;
    wire [3:0] ddr_wstrb;
    wire ddr_wlast, ddr_wvalid, ddr_wready;
    wire [DDR_AXI_ID_WIDTH-1:0] ddr_bid;
    wire [1:0] ddr_bresp;
    wire ddr_bvalid, ddr_bready;
    wire [DDR_AXI_ID_WIDTH-1:0] ddr_arid;
    wire [31:0] ddr_araddr;
    wire [7:0] ddr_arlen;
    wire [2:0] ddr_arsize;
    wire [1:0] ddr_arburst;
    wire ddr_arlock;
    wire [3:0] ddr_arcache;
    wire [2:0] ddr_arprot;
    wire [3:0] ddr_arqos;
    wire ddr_arvalid, ddr_arready;
    wire [DDR_AXI_ID_WIDTH-1:0] ddr_rid;
    wire [31:0] ddr_rdata;
    wire [1:0] ddr_rresp;
    wire ddr_rlast, ddr_rvalid, ddr_rready;

    wire cpu_trap;
    wire dma_irq;
    wire uart_irq;
    wire [7:0] uart_tx_byte_unused;
    wire uart_tx_byte_valid_unused;

    dma_mmu_picorv32_soc #(
        .AXI_ADDR_WIDTH(SOC_AXI_ADDR_WIDTH),
        .BRAM_ADDR_WIDTH(SOC_BRAM_ADDR_WIDTH),
        .DMA_AXI_ID_WIDTH(SOC_DMA_AXI_ID_WIDTH),
        .UART_DEFAULT_DIV(1300),
        .MEM_INIT_FILE(MEM_INIT_FILE)
    ) soc_inst (
        .clk_i(clk_150mhz), .rst_ni(soc_rst_ni),
        .uart_rx_i(uart_rx_i), .uart_tx_o(uart_tx_o),
        .cpu_trap_o(cpu_trap), .dma_irq_o(dma_irq),
        .uart_irq_o(uart_irq),
        .uart_tx_byte_o(uart_tx_byte_unused),
        .uart_tx_byte_valid_o(uart_tx_byte_valid_unused),
        .ddr_m_axi_awid_o(ddr_awid), .ddr_m_axi_awaddr_o(ddr_awaddr),
        .ddr_m_axi_awlen_o(ddr_awlen), .ddr_m_axi_awsize_o(ddr_awsize),
        .ddr_m_axi_awburst_o(ddr_awburst), .ddr_m_axi_awlock_o(ddr_awlock),
        .ddr_m_axi_awcache_o(ddr_awcache), .ddr_m_axi_awprot_o(ddr_awprot),
        .ddr_m_axi_awqos_o(ddr_awqos), .ddr_m_axi_awvalid_o(ddr_awvalid),
        .ddr_m_axi_awready_i(ddr_awready), .ddr_m_axi_wdata_o(ddr_wdata),
        .ddr_m_axi_wstrb_o(ddr_wstrb), .ddr_m_axi_wlast_o(ddr_wlast),
        .ddr_m_axi_wvalid_o(ddr_wvalid), .ddr_m_axi_wready_i(ddr_wready),
        .ddr_m_axi_bid_i(ddr_bid), .ddr_m_axi_bresp_i(ddr_bresp),
        .ddr_m_axi_bvalid_i(ddr_bvalid), .ddr_m_axi_bready_o(ddr_bready),
        .ddr_m_axi_arid_o(ddr_arid), .ddr_m_axi_araddr_o(ddr_araddr),
        .ddr_m_axi_arlen_o(ddr_arlen), .ddr_m_axi_arsize_o(ddr_arsize),
        .ddr_m_axi_arburst_o(ddr_arburst), .ddr_m_axi_arlock_o(ddr_arlock),
        .ddr_m_axi_arcache_o(ddr_arcache), .ddr_m_axi_arprot_o(ddr_arprot),
        .ddr_m_axi_arqos_o(ddr_arqos), .ddr_m_axi_arvalid_o(ddr_arvalid),
        .ddr_m_axi_arready_i(ddr_arready), .ddr_m_axi_rid_i(ddr_rid),
        .ddr_m_axi_rdata_i(ddr_rdata), .ddr_m_axi_rresp_i(ddr_rresp),
        .ddr_m_axi_rlast_i(ddr_rlast), .ddr_m_axi_rvalid_i(ddr_rvalid),
        .ddr_m_axi_rready_o(ddr_rready)
    );

    vc707_axi_ddr3_bridge ddr3_bridge_inst (
        .sys_clk_p(sys_clk_p), .sys_clk_n(sys_clk_n),
        .sys_rst_i(cpu_reset), .soc_clk_i(clk_150mhz),
        .soc_aresetn_i(soc_rst_ni),
        .s_axi_awid(ddr_awid), .s_axi_awaddr(ddr_awaddr),
        .s_axi_awlen(ddr_awlen), .s_axi_awsize(ddr_awsize),
        .s_axi_awburst(ddr_awburst), .s_axi_awlock(ddr_awlock),
        .s_axi_awcache(ddr_awcache), .s_axi_awprot(ddr_awprot),
        .s_axi_awqos(ddr_awqos), .s_axi_awvalid(ddr_awvalid),
        .s_axi_awready(ddr_awready), .s_axi_wdata(ddr_wdata),
        .s_axi_wstrb(ddr_wstrb), .s_axi_wlast(ddr_wlast),
        .s_axi_wvalid(ddr_wvalid), .s_axi_wready(ddr_wready),
        .s_axi_bid(ddr_bid), .s_axi_bresp(ddr_bresp),
        .s_axi_bvalid(ddr_bvalid), .s_axi_bready(ddr_bready),
        .s_axi_arid(ddr_arid), .s_axi_araddr(ddr_araddr),
        .s_axi_arlen(ddr_arlen), .s_axi_arsize(ddr_arsize),
        .s_axi_arburst(ddr_arburst), .s_axi_arlock(ddr_arlock),
        .s_axi_arcache(ddr_arcache), .s_axi_arprot(ddr_arprot),
        .s_axi_arqos(ddr_arqos), .s_axi_arvalid(ddr_arvalid),
        .s_axi_arready(ddr_arready), .s_axi_rid(ddr_rid),
        .s_axi_rdata(ddr_rdata), .s_axi_rresp(ddr_rresp),
        .s_axi_rlast(ddr_rlast), .s_axi_rvalid(ddr_rvalid),
        .s_axi_rready(ddr_rready), .ui_clk_o(ddr_ui_clk),
        .ui_reset_o(ddr_ui_reset),
        .init_calib_complete_o(ddr_init_calib_complete),
        .ddr3_dq(ddr3_dq), .ddr3_dqs_n(ddr3_dqs_n),
        .ddr3_dqs_p(ddr3_dqs_p), .ddr3_addr(ddr3_addr),
        .ddr3_ba(ddr3_ba), .ddr3_ras_n(ddr3_ras_n),
        .ddr3_cas_n(ddr3_cas_n), .ddr3_we_n(ddr3_we_n),
        .ddr3_reset_n(ddr3_reset_n), .ddr3_ck_p(ddr3_ck_p),
        .ddr3_ck_n(ddr3_ck_n), .ddr3_cke(ddr3_cke),
        .ddr3_cs_n(ddr3_cs_n), .ddr3_dm(ddr3_dm),
        .ddr3_odt(ddr3_odt)
    );

    assign led_o[0] = ddr_init_calib_complete;
    assign led_o[1] = cpu_trap;
    assign led_o[2] = dma_irq;
    assign led_o[3] = uart_irq;

endmodule
