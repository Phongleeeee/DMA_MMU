`timescale 1ns / 1ps

module tb_dma_mmu_axi_top #(
    parameter bit AUTO_FINISH = 1'b1,
    parameter LOG_PATH = "C:/rtl/rtl/Project_Vivado/reports/dma_mmu_axi_test.log",
    parameter PERF_LOG_PATH = "C:/rtl/rtl/Project_Vivado/reports/dma_throughput.log"
) (
    output logic test_done_o,
    output logic test_pass_o
);

    localparam int AXI_ADDR_WIDTH = 16;
    localparam int AXI_DATA_WIDTH = 32;
    localparam int AXI_ID_WIDTH = 4;
    localparam int M_AXI_ID_WIDTH = AXI_ID_WIDTH+1;
    localparam int WORDS = 8;
    localparam int BUS_BYTES = AXI_DATA_WIDTH/8;
    // Match the behavioral benchmark to the post-route verified SoC target.
    localparam real SIM_CLOCK_PERIOD_NS = 6.667;
    localparam real SIM_CLOCK_MHZ = 1000.0/SIM_CLOCK_PERIOD_NS;

    logic clk = 1'b0;
    logic rst_n = 1'b0;
    always #(SIM_CLOCK_PERIOD_NS/2.0) clk = ~clk;

    logic cpu_bus_idle;
    wire irq;

    logic [7:0] axil_awaddr;
    logic [2:0] axil_awprot;
    logic axil_awvalid;
    wire axil_awready;
    logic [31:0] axil_wdata;
    logic [3:0] axil_wstrb;
    logic axil_wvalid;
    wire axil_wready;
    wire [1:0] axil_bresp;
    wire axil_bvalid;
    logic axil_bready;
    logic [7:0] axil_araddr;
    logic [2:0] axil_arprot;
    logic axil_arvalid;
    wire axil_arready;
    wire [31:0] axil_rdata;
    wire [1:0] axil_rresp;
    wire axil_rvalid;
    logic axil_rready;

    wire [M_AXI_ID_WIDTH-1:0] m_axi_awid;
    wire [AXI_ADDR_WIDTH-1:0] m_axi_awaddr;
    wire [7:0] m_axi_awlen;
    wire [2:0] m_axi_awsize;
    wire [1:0] m_axi_awburst;
    wire m_axi_awlock;
    wire [3:0] m_axi_awcache;
    wire [2:0] m_axi_awprot;
    wire [3:0] m_axi_awqos;
    wire [3:0] m_axi_awregion;
    wire m_axi_awvalid;
    wire m_axi_awready;
    wire [AXI_DATA_WIDTH-1:0] m_axi_wdata;
    wire [AXI_DATA_WIDTH/8-1:0] m_axi_wstrb;
    wire m_axi_wlast;
    wire m_axi_wvalid;
    wire m_axi_wready;
    wire [M_AXI_ID_WIDTH-1:0] m_axi_bid;
    wire [1:0] m_axi_bresp;
    wire m_axi_bvalid;
    wire m_axi_bready;
    wire [M_AXI_ID_WIDTH-1:0] m_axi_arid;
    wire [AXI_ADDR_WIDTH-1:0] m_axi_araddr;
    wire [7:0] m_axi_arlen;
    wire [2:0] m_axi_arsize;
    wire [1:0] m_axi_arburst;
    wire m_axi_arlock;
    wire [3:0] m_axi_arcache;
    wire [2:0] m_axi_arprot;
    wire [3:0] m_axi_arqos;
    wire [3:0] m_axi_arregion;
    wire m_axi_arvalid;
    wire m_axi_arready;
    wire [M_AXI_ID_WIDTH-1:0] m_axi_rid;
    wire [AXI_DATA_WIDTH-1:0] m_axi_rdata;
    wire [1:0] m_axi_rresp;
    wire m_axi_rlast;
    wire m_axi_rvalid;
    wire m_axi_rready;

    logic [31:0] s_axis_tdata;
    logic [3:0] s_axis_tkeep;
    logic s_axis_tvalid;
    wire s_axis_tready;
    logic s_axis_tlast;
    wire [31:0] m_axis_tdata;
    wire [3:0] m_axis_tkeep;
    wire m_axis_tvalid;
    logic m_axis_tready;
    wire m_axis_tlast;

    dma_mmu_axi_top #(
        .AXI_ADDR_WIDTH(AXI_ADDR_WIDTH),
        .AXI_DATA_WIDTH(AXI_DATA_WIDTH),
        .AXI_ID_WIDTH(AXI_ID_WIDTH),
        .AXIL_ADDR_WIDTH(8),
        .LEN_WIDTH(16),
        .PAGE_SHIFT(12),
        .PT_ENTRIES(16),
        .TLB_ENTRIES(4),
        .AXI_MAX_BURST_LEN(16)
    ) dut (
        .aclk(clk), .aresetn(rst_n), .cpu_bus_idle_i(cpu_bus_idle),
        .irq_o(irq),
        .s_axil_awaddr(axil_awaddr), .s_axil_awprot(axil_awprot),
        .s_axil_awvalid(axil_awvalid), .s_axil_awready(axil_awready),
        .s_axil_wdata(axil_wdata), .s_axil_wstrb(axil_wstrb),
        .s_axil_wvalid(axil_wvalid), .s_axil_wready(axil_wready),
        .s_axil_bresp(axil_bresp), .s_axil_bvalid(axil_bvalid),
        .s_axil_bready(axil_bready), .s_axil_araddr(axil_araddr),
        .s_axil_arprot(axil_arprot), .s_axil_arvalid(axil_arvalid),
        .s_axil_arready(axil_arready), .s_axil_rdata(axil_rdata),
        .s_axil_rresp(axil_rresp), .s_axil_rvalid(axil_rvalid),
        .s_axil_rready(axil_rready),
        .m_axi_awid, .m_axi_awaddr, .m_axi_awlen, .m_axi_awsize,
        .m_axi_awburst, .m_axi_awlock, .m_axi_awcache, .m_axi_awprot,
        .m_axi_awqos, .m_axi_awregion, .m_axi_awvalid, .m_axi_awready,
        .m_axi_wdata, .m_axi_wstrb, .m_axi_wlast, .m_axi_wvalid,
        .m_axi_wready, .m_axi_bid, .m_axi_bresp, .m_axi_bvalid,
        .m_axi_bready, .m_axi_arid, .m_axi_araddr, .m_axi_arlen,
        .m_axi_arsize, .m_axi_arburst, .m_axi_arlock, .m_axi_arcache,
        .m_axi_arprot, .m_axi_arqos, .m_axi_arregion, .m_axi_arvalid,
        .m_axi_arready, .m_axi_rid, .m_axi_rdata, .m_axi_rresp,
        .m_axi_rlast, .m_axi_rvalid, .m_axi_rready,
        .s_axis_periph_tdata(s_axis_tdata),
        .s_axis_periph_tkeep(s_axis_tkeep),
        .s_axis_periph_tvalid(s_axis_tvalid),
        .s_axis_periph_tready(s_axis_tready),
        .s_axis_periph_tlast(s_axis_tlast),
        .m_axis_periph_tdata(m_axis_tdata),
        .m_axis_periph_tkeep(m_axis_tkeep),
        .m_axis_periph_tvalid(m_axis_tvalid),
        .m_axis_periph_tready(m_axis_tready),
        .m_axis_periph_tlast(m_axis_tlast)
    );

    axi_ram #(
        .DATA_WIDTH(AXI_DATA_WIDTH),
        .ADDR_WIDTH(AXI_ADDR_WIDTH),
        .STRB_WIDTH(AXI_DATA_WIDTH/8),
        .ID_WIDTH(M_AXI_ID_WIDTH),
        .PIPELINE_OUTPUT(0)
    ) mem_inst (
        .clk(clk), .rst(!rst_n),
        .s_axi_awid(m_axi_awid), .s_axi_awaddr(m_axi_awaddr),
        .s_axi_awlen(m_axi_awlen), .s_axi_awsize(m_axi_awsize),
        .s_axi_awburst(m_axi_awburst), .s_axi_awlock(m_axi_awlock),
        .s_axi_awcache(m_axi_awcache), .s_axi_awprot(m_axi_awprot),
        .s_axi_awvalid(m_axi_awvalid), .s_axi_awready(m_axi_awready),
        .s_axi_wdata(m_axi_wdata), .s_axi_wstrb(m_axi_wstrb),
        .s_axi_wlast(m_axi_wlast), .s_axi_wvalid(m_axi_wvalid),
        .s_axi_wready(m_axi_wready), .s_axi_bid(m_axi_bid),
        .s_axi_bresp(m_axi_bresp), .s_axi_bvalid(m_axi_bvalid),
        .s_axi_bready(m_axi_bready), .s_axi_arid(m_axi_arid),
        .s_axi_araddr(m_axi_araddr), .s_axi_arlen(m_axi_arlen),
        .s_axi_arsize(m_axi_arsize), .s_axi_arburst(m_axi_arburst),
        .s_axi_arlock(m_axi_arlock), .s_axi_arcache(m_axi_arcache),
        .s_axi_arprot(m_axi_arprot), .s_axi_arvalid(m_axi_arvalid),
        .s_axi_arready(m_axi_arready), .s_axi_rid(m_axi_rid),
        .s_axi_rdata(m_axi_rdata), .s_axi_rresp(m_axi_rresp),
        .s_axi_rlast(m_axi_rlast), .s_axi_rvalid(m_axi_rvalid),
        .s_axi_rready(m_axi_rready)
    );

    integer errors = 0;
    integer log_fd;
    integer perf_log_fd;
    integer aw_count;
    integer ar_count;
    integer max_awlen;
    integer max_arlen;
    integer transparent_blocked_cycles;
    logic transparent_pattern_enable;
    logic [31:0] stream_out [0:31];
    integer stream_out_count;
    integer stream_out_last_count;

    // Performance monitor.  It observes only existing valid/ready handshakes;
    // therefore it does not change the RTL or the measured implementation.
    longint unsigned perf_cycle_count;
    logic perf_window;
    logic perf_seen_start;
    logic perf_seen_done;
    longint unsigned perf_dma_start_cycle;
    longint unsigned perf_dma_done_cycle;
    integer perf_bus_r_bytes;
    integer perf_bus_w_bytes;
    integer perf_axis_in_bytes;
    integer perf_axis_out_bytes;
    integer perf_bus_ar_transactions;
    integer perf_bus_aw_transactions;
    longint unsigned perf_bus_r_first_cycle;
    longint unsigned perf_bus_r_last_cycle;
    longint unsigned perf_bus_w_first_cycle;
    longint unsigned perf_bus_w_last_cycle;
    // Full AXI transaction windows include address/control and response
    // overhead.  These are intentionally separate from the active data-beat
    // windows above, which only describe instantaneous bus bandwidth.
    longint unsigned perf_bus_r_txn_first_cycle;
    longint unsigned perf_bus_r_txn_last_cycle;
    longint unsigned perf_bus_w_txn_first_cycle;
    longint unsigned perf_bus_w_txn_last_cycle;
    longint unsigned perf_axis_in_first_cycle;
    longint unsigned perf_axis_in_last_cycle;
    longint unsigned perf_axis_out_first_cycle;
    longint unsigned perf_axis_out_last_cycle;

    function automatic integer keep_bytes(input logic [3:0] keep);
        begin
            keep_bytes = keep[0] + keep[1] + keep[2] + keep[3];
        end
    endfunction

    always @(posedge clk) begin
        if (!rst_n) begin
            perf_cycle_count <= 0;
            perf_seen_start <= 1'b0;
            perf_seen_done <= 1'b0;
            perf_dma_start_cycle <= 0;
            perf_dma_done_cycle <= 0;
        end else begin
            perf_cycle_count <= perf_cycle_count + 1;
            if (perf_window) begin
                if (dut.cfg_start) begin
                    perf_seen_start <= 1'b1;
                    perf_seen_done <= 1'b0;
                    perf_dma_start_cycle <= perf_cycle_count;
                end
                if ((dut.dma_done || dut.dma_fault) && perf_seen_start) begin
                    perf_seen_done <= 1'b1;
                    perf_dma_done_cycle <= perf_cycle_count;
                end

                if (m_axi_arvalid && m_axi_arready) begin
                    if (perf_bus_ar_transactions == 0)
                        perf_bus_r_txn_first_cycle <= perf_cycle_count;
                    perf_bus_ar_transactions <= perf_bus_ar_transactions + 1;
                end
                if (m_axi_awvalid && m_axi_awready) begin
                    if (perf_bus_aw_transactions == 0)
                        perf_bus_w_txn_first_cycle <= perf_cycle_count;
                    perf_bus_aw_transactions <= perf_bus_aw_transactions + 1;
                end

                if (m_axi_rvalid && m_axi_rready) begin
                    if (perf_bus_r_bytes == 0)
                        perf_bus_r_first_cycle <= perf_cycle_count;
                    perf_bus_r_last_cycle <= perf_cycle_count;
                    perf_bus_r_bytes <= perf_bus_r_bytes + BUS_BYTES;
                    if (m_axi_rlast)
                        perf_bus_r_txn_last_cycle <= perf_cycle_count;
                end
                if (m_axi_wvalid && m_axi_wready) begin
                    if (perf_bus_w_bytes == 0)
                        perf_bus_w_first_cycle <= perf_cycle_count;
                    perf_bus_w_last_cycle <= perf_cycle_count;
                    perf_bus_w_bytes <= perf_bus_w_bytes
                                      + keep_bytes(m_axi_wstrb);
                end
                if (m_axi_bvalid && m_axi_bready)
                    perf_bus_w_txn_last_cycle <= perf_cycle_count;
                if (s_axis_tvalid && s_axis_tready) begin
                    if (perf_axis_in_bytes == 0)
                        perf_axis_in_first_cycle <= perf_cycle_count;
                    perf_axis_in_last_cycle <= perf_cycle_count;
                    perf_axis_in_bytes <= perf_axis_in_bytes
                                        + keep_bytes(s_axis_tkeep);
                end
                if (m_axis_tvalid && m_axis_tready) begin
                    if (perf_axis_out_bytes == 0)
                        perf_axis_out_first_cycle <= perf_cycle_count;
                    perf_axis_out_last_cycle <= perf_cycle_count;
                    perf_axis_out_bytes <= perf_axis_out_bytes
                                         + keep_bytes(m_axis_tkeep);
                end
            end
        end
    end

    task automatic perf_begin;
        begin
            // Change the measurement window away from a sampling edge.
            @(negedge clk);
            perf_window = 1'b1;
            perf_seen_start = 1'b0;
            perf_seen_done = 1'b0;
            perf_dma_start_cycle = 0;
            perf_dma_done_cycle = 0;
            perf_bus_r_bytes = 0;
            perf_bus_w_bytes = 0;
            perf_axis_in_bytes = 0;
            perf_axis_out_bytes = 0;
            perf_bus_ar_transactions = 0;
            perf_bus_aw_transactions = 0;
            perf_bus_r_first_cycle = 0;
            perf_bus_r_last_cycle = 0;
            perf_bus_w_first_cycle = 0;
            perf_bus_w_last_cycle = 0;
            perf_bus_r_txn_first_cycle = 0;
            perf_bus_r_txn_last_cycle = 0;
            perf_bus_w_txn_first_cycle = 0;
            perf_bus_w_txn_last_cycle = 0;
            perf_axis_in_first_cycle = 0;
            perf_axis_in_last_cycle = 0;
            perf_axis_out_first_cycle = 0;
            perf_axis_out_last_cycle = 0;
        end
    endtask

    task automatic perf_end_and_log(
        input string test_name,
        input [1:0] transfer_type,
        input integer payload_bytes
    );
        longint unsigned command_cycles;
        longint unsigned source_first;
        longint unsigned source_last;
        longint unsigned source_span;
        longint unsigned destination_first;
        longint unsigned destination_last;
        longint unsigned destination_span;
        longint unsigned data_first;
        longint unsigned data_last;
        longint unsigned data_span;
        longint unsigned bus_r_span;
        longint unsigned bus_w_span;
        longint unsigned bus_r_full_span;
        longint unsigned bus_w_full_span;
        integer source_bytes;
        integer destination_bytes;
        real command_mbps;
        real source_mbps;
        real destination_mbps;
        real end_to_end_mbps;
        real bus_r_mbps;
        real bus_w_mbps;
        real bus_r_effective_mbps;
        real bus_w_effective_mbps;
        real bus_r_efficiency;
        real bus_w_efficiency;
        real dma_standalone_mbps;
        real system_loss_percent;
        begin
            @(negedge clk);
            perf_window = 1'b0;

            command_cycles = perf_seen_start && perf_seen_done
                           ? perf_dma_done_cycle-perf_dma_start_cycle+1 : 0;
            bus_r_span = perf_bus_r_bytes != 0
                       ? perf_bus_r_last_cycle-perf_bus_r_first_cycle+1 : 0;
            bus_w_span = perf_bus_w_bytes != 0
                       ? perf_bus_w_last_cycle-perf_bus_w_first_cycle+1 : 0;
            bus_r_full_span = perf_bus_ar_transactions != 0
                           && perf_bus_r_bytes != 0
                           ? perf_bus_r_txn_last_cycle
                             -perf_bus_r_txn_first_cycle+1 : 0;
            bus_w_full_span = perf_bus_aw_transactions != 0
                           && perf_bus_w_bytes != 0
                           ? perf_bus_w_txn_last_cycle
                             -perf_bus_w_txn_first_cycle+1 : 0;

            case (transfer_type)
                2'd0: begin // memory -> memory
                    source_bytes = perf_bus_r_bytes;
                    source_first = perf_bus_r_first_cycle;
                    source_last = perf_bus_r_last_cycle;
                    destination_bytes = perf_bus_w_bytes;
                    destination_first = perf_bus_w_first_cycle;
                    destination_last = perf_bus_w_last_cycle;
                end
                2'd1: begin // peripheral -> memory
                    source_bytes = perf_axis_in_bytes;
                    source_first = perf_axis_in_first_cycle;
                    source_last = perf_axis_in_last_cycle;
                    destination_bytes = perf_bus_w_bytes;
                    destination_first = perf_bus_w_first_cycle;
                    destination_last = perf_bus_w_last_cycle;
                end
                default: begin // memory -> peripheral
                    source_bytes = perf_bus_r_bytes;
                    source_first = perf_bus_r_first_cycle;
                    source_last = perf_bus_r_last_cycle;
                    destination_bytes = perf_axis_out_bytes;
                    destination_first = perf_axis_out_first_cycle;
                    destination_last = perf_axis_out_last_cycle;
                end
            endcase

            source_span = source_bytes != 0
                        ? source_last-source_first+1 : 0;
            destination_span = destination_bytes != 0
                             ? destination_last-destination_first+1 : 0;
            if (source_bytes != 0 && destination_bytes != 0) begin
                data_first = source_first < destination_first
                           ? source_first : destination_first;
                data_last = source_last > destination_last
                          ? source_last : destination_last;
                data_span = data_last-data_first+1;
            end else begin
                data_span = 0;
            end

            command_mbps = command_cycles != 0
                         ? payload_bytes*SIM_CLOCK_MHZ/command_cycles : 0.0;
            source_mbps = source_span != 0
                        ? source_bytes*SIM_CLOCK_MHZ/source_span : 0.0;
            destination_mbps = destination_span != 0
                             ? destination_bytes*SIM_CLOCK_MHZ
                               /destination_span : 0.0;
            end_to_end_mbps = data_span != 0
                            ? payload_bytes*SIM_CLOCK_MHZ/data_span : 0.0;
            bus_r_mbps = bus_r_span != 0
                       ? perf_bus_r_bytes*SIM_CLOCK_MHZ/bus_r_span : 0.0;
            bus_w_mbps = bus_w_span != 0
                       ? perf_bus_w_bytes*SIM_CLOCK_MHZ/bus_w_span : 0.0;
            bus_r_effective_mbps = bus_r_full_span != 0
                                 ? perf_bus_r_bytes*SIM_CLOCK_MHZ
                                   /bus_r_full_span : 0.0;
            bus_w_effective_mbps = bus_w_full_span != 0
                                 ? perf_bus_w_bytes*SIM_CLOCK_MHZ
                                   /bus_w_full_span : 0.0;
            bus_r_efficiency = bus_r_span != 0
                             ? 100.0*perf_bus_r_bytes
                               /(bus_r_span*BUS_BYTES) : 0.0;
            bus_w_efficiency = bus_w_span != 0
                             ? 100.0*perf_bus_w_bytes
                               /(bus_w_span*BUS_BYTES) : 0.0;
            // Standalone reference assumes an ideal source and destination:
            // one DATA_WIDTH beat is accepted every clock, with no AXI
            // address/response, IOMMU, arbitration, or software overhead.
            dma_standalone_mbps = BUS_BYTES*SIM_CLOCK_MHZ;
            system_loss_percent = dma_standalone_mbps != 0.0
                                ? 100.0*(dma_standalone_mbps-command_mbps)
                                  /dma_standalone_mbps : 0.0;

            if (perf_log_fd != 0) begin
                $fdisplay(perf_log_fd,
                    "------------------------------------------------------------");
                $fdisplay(perf_log_fd, "TEST: %s", test_name);
                $fdisplay(perf_log_fd,
                    "Payload=%0d bytes | clock=%.3f MHz", payload_bytes,
                    SIM_CLOCK_MHZ);
                $fdisplay(perf_log_fd, "[A] DMA STANDALONE REFERENCE (ideal interfaces, no AXI/IOMMU wait)");
                case (transfer_type)
                    2'd0: $fdisplay(perf_log_fd,
                        "    DMA-only datapath: READ=%.3f MB/s, WRITE=%.3f MB/s (theoretical 1 word/clock)",
                        dma_standalone_mbps, dma_standalone_mbps);
                    2'd1: $fdisplay(perf_log_fd,
                        "    DMA-only datapath: STREAM-IN=%.3f MB/s, MEMORY-WRITE=%.3f MB/s (theoretical 1 word/clock)",
                        dma_standalone_mbps, dma_standalone_mbps);
                    default: $fdisplay(perf_log_fd,
                        "    DMA-only datapath: MEMORY-READ=%.3f MB/s, STREAM-OUT=%.3f MB/s (theoretical 1 word/clock)",
                        dma_standalone_mbps, dma_standalone_mbps);
                endcase
                $fdisplay(perf_log_fd, "[B] DMA + IOMMU + AXI MEASURED (fair start-to-done result)");
                $fdisplay(perf_log_fd,
                    "    Complete command: %0d cycles, effective=%.3f MB/s, reduction_vs_DMA_only=%.2f%%",
                    command_cycles, command_mbps, system_loss_percent);
                $fdisplay(perf_log_fd,
                    "    Source endpoint active span: bytes=%0d cycles=%0d, instantaneous=%.3f MB/s",
                    source_bytes, source_span, source_mbps);
                $fdisplay(perf_log_fd,
                    "    Destination endpoint active span: bytes=%0d cycles=%0d, instantaneous=%.3f MB/s",
                    destination_bytes, destination_span, destination_mbps);
                $fdisplay(perf_log_fd,
                    "    Data-window only: %0d cycles, effective=%.3f MB/s",
                    data_span, end_to_end_mbps);
                $fdisplay(perf_log_fd, "[C] AXI BUS DETAILS");
                $fdisplay(perf_log_fd,
                    "    AXI READ full transaction (AR -> last R): bytes=%0d AR=%0d cycles=%0d, effective=%.3f MB/s",
                    perf_bus_r_bytes, perf_bus_ar_transactions,
                    bus_r_full_span, bus_r_effective_mbps);
                $fdisplay(perf_log_fd,
                    "    AXI READ active data beats only: cycles=%0d, instantaneous=%.3f MB/s, utilization=%.2f%%",
                    bus_r_span, bus_r_mbps, bus_r_efficiency);
                $fdisplay(perf_log_fd,
                    "    AXI WRITE full transaction (AW -> B): bytes=%0d AW=%0d cycles=%0d, effective=%.3f MB/s",
                    perf_bus_w_bytes, perf_bus_aw_transactions,
                    bus_w_full_span, bus_w_effective_mbps);
                $fdisplay(perf_log_fd,
                    "    AXI WRITE active data beats only: cycles=%0d, instantaneous=%.3f MB/s, utilization=%.2f%%",
                    bus_w_span, bus_w_mbps, bus_w_efficiency);
                $fdisplay(perf_log_fd,
                    "    AXI-Stream IN=%0d bytes | AXI-Stream OUT=%0d bytes",
                    perf_axis_in_bytes, perf_axis_out_bytes);
            end
        end
    endtask

    always @(posedge clk) begin
        if (!rst_n) begin
            aw_count <= 0;
            ar_count <= 0;
            max_awlen <= 0;
            max_arlen <= 0;
        end else begin
            if (m_axi_awvalid && m_axi_awready) begin
                aw_count <= aw_count + 1;
                if (m_axi_awlen > max_awlen)
                    max_awlen <= m_axi_awlen;
            end
            if (m_axi_arvalid && m_axi_arready) begin
                ar_count <= ar_count + 1;
                if (m_axi_arlen > max_arlen)
                    max_arlen <= m_axi_arlen;
            end
        end
    end

    integer transparent_divider;
    always @(posedge clk) begin
        if (!rst_n) begin
            cpu_bus_idle <= 1'b1;
            transparent_divider <= 0;
            transparent_blocked_cycles <= 0;
        end else if (!transparent_pattern_enable) begin
            cpu_bus_idle <= 1'b1;
            transparent_divider <= 0;
        end else begin
            transparent_divider <= transparent_divider + 1;
            cpu_bus_idle <= (transparent_divider[1:0] != 2'b00);
            if (!cpu_bus_idle && dut.dma_busy)
                transparent_blocked_cycles <= transparent_blocked_cycles + 1;
        end
    end

    always @(posedge clk) begin
        if (!rst_n) begin
            stream_out_count <= 0;
            stream_out_last_count <= 0;
        end else if (m_axis_tvalid && m_axis_tready) begin
            stream_out[stream_out_count] <= m_axis_tdata;
            stream_out_count <= stream_out_count + 1;
            if (m_axis_tlast)
                stream_out_last_count <= stream_out_last_count + 1;
        end
    end

    task automatic log_message(input string msg);
        begin
            $display("%s", msg);
            if (log_fd != 0)
                $fdisplay(log_fd, "[%0t] %s", $time, msg);
        end
    endtask

    task automatic fail(input string msg);
        begin
            errors = errors + 1;
            $display("ERROR: %s", msg);
            if (log_fd != 0)
                $fdisplay(log_fd, "[%0t] ERROR: %s", $time, msg);
        end
    endtask

    task automatic axil_write(input [7:0] addr, input [31:0] data);
        bit aw_done;
        bit w_done;
        begin
            aw_done = 0;
            w_done = 0;
            @(posedge clk);
            axil_awaddr <= addr;
            axil_awvalid <= 1'b1;
            axil_wdata <= data;
            axil_wstrb <= 4'hf;
            axil_wvalid <= 1'b1;
            axil_bready <= 1'b1;
            while (!(aw_done && w_done)) begin
                @(posedge clk);
                if (!aw_done && axil_awvalid && axil_awready) begin
                    aw_done = 1;
                    axil_awvalid <= 1'b0;
                end
                if (!w_done && axil_wvalid && axil_wready) begin
                    w_done = 1;
                    axil_wvalid <= 1'b0;
                end
            end
            while (!axil_bvalid)
                @(posedge clk);
            if (axil_bresp != 2'b00)
                fail($sformatf("AXI-Lite write response %0d", axil_bresp));
            @(posedge clk);
            axil_bready <= 1'b0;
        end
    endtask

    task automatic axil_read(input [7:0] addr, output [31:0] data);
        begin
            @(posedge clk);
            axil_araddr <= addr;
            axil_arvalid <= 1'b1;
            axil_rready <= 1'b1;
            while (!(axil_arvalid && axil_arready))
                @(posedge clk);
            @(posedge clk);
            axil_arvalid <= 1'b0;
            while (!axil_rvalid)
                @(posedge clk);
            data = axil_rdata;
            if (axil_rresp != 2'b00)
                fail($sformatf("AXI-Lite read response %0d", axil_rresp));
            @(posedge clk);
            axil_rready <= 1'b0;
        end
    endtask

    task automatic program_page(
        input [3:0] index,
        input [3:0] vpn,
        input [3:0] ppn,
        input bit read_perm,
        input bit write_perm
    );
        begin
            axil_write(8'h20, index);
            axil_write(8'h24, vpn);
            axil_write(8'h28, ppn);
            axil_write(8'h2c, {29'd0, write_perm, read_perm, 1'b1});
        end
    endtask

    task automatic run_dma(
        input [15:0] src,
        input [15:0] dst,
        input [19:0] length,
        input [1:0] transfer_type,
        input [1:0] dma_mode,
        input [7:0] burst_words,
        output [31:0] final_status
    );
        integer timeout;
        reg [31:0] status;
        begin
            axil_write(8'h00, 32'h0000_0002);
            axil_write(8'h08, src);
            axil_write(8'h0c, dst);
            axil_write(8'h10, length);
            axil_write(8'h14, {16'd0, burst_words, 4'd0,
                               dma_mode, transfer_type});
            axil_write(8'h00, 32'h0000_0001);
            status = 0;
            timeout = 0;
            while (!status[1] && !status[2] && timeout < 5000) begin
                axil_read(8'h04, status);
                timeout = timeout + 1;
            end
            if (timeout >= 5000)
                fail("DMA timeout");
            final_status = status;
        end
    endtask

    task automatic send_peripheral_frame(input integer count);
        begin
            for (int n = 0; n < count; n++) begin
                @(posedge clk);
                s_axis_tdata <= 32'hd100_0000 + n;
                s_axis_tkeep <= 4'hf;
                s_axis_tlast <= (n == count-1);
                s_axis_tvalid <= 1'b1;
                while (!(s_axis_tvalid && s_axis_tready))
                    @(posedge clk);
                s_axis_tvalid <= 1'b0;
            end
            @(posedge clk);
            s_axis_tlast <= 1'b0;
        end
    endtask

    reg [31:0] status;
    reg [31:0] hit_count;
    reg [31:0] miss_count;
    integer aw_before;
    integer ar_before;

    initial begin : axi_test_sequence
        test_done_o = 1'b0;
        test_pass_o = 1'b0;
        log_fd = $fopen(LOG_PATH, "w");
        if (log_fd == 0) begin
            $display("Cannot open AXI test log");
            test_done_o = 1'b1;
            if (AUTO_FINISH)
                $finish;
            disable axi_test_sequence;
        end
        perf_log_fd = $fopen(PERF_LOG_PATH, "w");
        if (perf_log_fd == 0) begin
            $display("Cannot open DMA throughput log");
            $fclose(log_fd);
            log_fd = 0;
            test_done_o = 1'b1;
            if (AUTO_FINISH)
                $finish;
            disable axi_test_sequence;
        end
        $fdisplay(perf_log_fd, "DMA STANDALONE VS DMA+IOMMU+AXI THROUGHPUT REPORT");
        $fdisplay(perf_log_fd,
            "Clock used by this behavioral benchmark: %.3f MHz",
            SIM_CLOCK_MHZ);
        $fdisplay(perf_log_fd,
            "[A] DMA standalone is the ideal raw datapath reference: one 32-bit word/clock, no AXI/IOMMU wait.");
        $fdisplay(perf_log_fd,
            "[B] DMA+IOMMU+AXI is measured from cfg_start to done and includes all protocol/control latency.");
        $fdisplay(perf_log_fd,
            "[C] AXI full-transaction speed includes AR-to-last-R or AW-to-B; active-beat speed is diagnostic only.");
        $fdisplay(perf_log_fd,
            "MB/s uses decimal MB. Maximum of a 32-bit bus at %.3f MHz is %.3f MB/s per direction.",
            SIM_CLOCK_MHZ, BUS_BYTES*SIM_CLOCK_MHZ);

        axil_awaddr = 0;
        axil_awprot = 0;
        axil_awvalid = 0;
        axil_wdata = 0;
        axil_wstrb = 0;
        axil_wvalid = 0;
        axil_bready = 0;
        axil_araddr = 0;
        axil_arprot = 0;
        axil_arvalid = 0;
        axil_rready = 0;
        s_axis_tdata = 0;
        s_axis_tkeep = 0;
        s_axis_tvalid = 0;
        s_axis_tlast = 0;
        m_axis_tready = 1;
        cpu_bus_idle = 1;
        transparent_pattern_enable = 0;
        perf_window = 1'b0;

        repeat (8) @(posedge clk);
        rst_n = 1;
        repeat (8) @(posedge clk);

        log_message("DMA/MMU AXI SELF-CHECKING TEST START");
        log_message("Programming 4 KiB software page table");
        program_page(0, 4'h1, 4'h0, 1, 1); // VA 1000 -> PA 0000
        program_page(1, 4'h2, 4'h1, 1, 1); // VA 2000 -> PA 1000
        program_page(2, 4'h3, 4'h2, 1, 1); // VA 3000 -> PA 2000
        program_page(3, 4'h4, 4'h3, 1, 0); // read-only page

        for (int n = 0; n < WORDS; n++) begin
            mem_inst.mem[n] = 32'ha500_0000 + n;
            mem_inst.mem['h400+n] = 0;
            mem_inst.mem['h800+n] = 0;
        end

        // -------------------------------------------------------------
        log_message("TEST 1: memory -> memory, BURST mode");
        aw_before = aw_count;
        ar_before = ar_count;
        perf_begin();
        run_dma(16'h1000, 16'h2000, WORDS*4, 2'd0, 2'd0, 8'd8,
                status);
        perf_end_and_log("M2M / BURST", 2'd0, WORDS*4);
        if (status[2])
            fail($sformatf("M2M fault code=%02x", status[15:8]));
        for (int n = 0; n < WORDS; n++)
            if (mem_inst.mem['h400+n] !== 32'ha500_0000+n)
                fail($sformatf("M2M word %0d expected=%08x got=%08x",
                               n, 32'ha500_0000+n,
                               mem_inst.mem['h400+n]));
        log_message("M2M DATA: memory input -> memory output");
        for (int n = 0; n < WORDS; n++) begin
            if (mem_inst.mem[n] === mem_inst.mem['h400+n])
                log_message($sformatf(
                    "  WORD[%0d] IN  VA=0x%04x DATA=0x%08x | OUT VA=0x%04x DATA=0x%08x | MATCH",
                    n, 16'h1000+n*4, mem_inst.mem[n],
                    16'h2000+n*4, mem_inst.mem['h400+n]));
            else
                log_message($sformatf(
                    "  WORD[%0d] IN  VA=0x%04x DATA=0x%08x | OUT VA=0x%04x DATA=0x%08x | MISMATCH",
                    n, 16'h1000+n*4, mem_inst.mem[n],
                    16'h2000+n*4, mem_inst.mem['h400+n]));
        end
        log_message($sformatf("PASS M2M: AR transactions=%0d AW transactions=%0d max ARLEN=%0d max AWLEN=%0d",
                    ar_count-ar_before, aw_count-aw_before,
                    max_arlen, max_awlen));

        // -------------------------------------------------------------
        log_message("TEST 2: peripheral -> memory, CYCLE-STEALING mode");
        aw_before = aw_count;
        perf_begin();
        fork
            begin
                run_dma(16'h0000, 16'h3000, WORDS*4,
                        2'd1, 2'd1, 8'd1, status);
            end
            begin
                send_peripheral_frame(WORDS);
            end
        join
        perf_end_and_log("S2M / CYCLE-STEALING", 2'd1, WORDS*4);
        if (status[2])
            fail($sformatf("S2M fault code=%02x", status[15:8]));
        for (int n = 0; n < WORDS; n++)
            if (mem_inst.mem['h800+n] !== 32'hd100_0000+n)
                fail($sformatf("S2M word %0d expected=%08x got=%08x",
                               n, 32'hd100_0000+n,
                               mem_inst.mem['h800+n]));
        if (aw_count-aw_before != WORDS)
            fail($sformatf("Cycle stealing expected %0d one-beat writes, got %0d",
                           WORDS, aw_count-aw_before));
        log_message("S2M DATA: AXI-Stream peripheral input -> memory output");
        for (int n = 0; n < WORDS; n++) begin
            if (mem_inst.mem['h800+n] === 32'hd100_0000+n)
                log_message($sformatf(
                    "  WORD[%0d] IN  S_AXIS DATA=0x%08x | OUT VA=0x%04x DATA=0x%08x | MATCH",
                    n, 32'hd100_0000+n, 16'h3000+n*4,
                    mem_inst.mem['h800+n]));
            else
                log_message($sformatf(
                    "  WORD[%0d] IN  S_AXIS DATA=0x%08x | OUT VA=0x%04x DATA=0x%08x | MISMATCH",
                    n, 32'hd100_0000+n, 16'h3000+n*4,
                    mem_inst.mem['h800+n]));
        end
        log_message($sformatf("PASS S2M: %0d independent one-beat writes with release gaps",
                              aw_count-aw_before));

        // -------------------------------------------------------------
        log_message("TEST 3: memory -> peripheral, TRANSPARENT mode");
        stream_out_count = 0;
        stream_out_last_count = 0;
        transparent_blocked_cycles = 0;
        ar_before = ar_count;
        transparent_pattern_enable = 1;
        perf_begin();
        run_dma(16'h1000, 16'h0000, WORDS*4,
                2'd2, 2'd2, 8'd1, status);
        transparent_pattern_enable = 0;
        repeat (5) @(posedge clk);
        perf_end_and_log("M2S / TRANSPARENT", 2'd2, WORDS*4);
        if (status[2])
            fail($sformatf("M2S fault code=%02x", status[15:8]));
        if (stream_out_count != WORDS)
            fail($sformatf("M2S expected %0d stream beats, got %0d",
                           WORDS, stream_out_count));
        for (int n = 0; n < WORDS; n++)
            if (stream_out[n] !== 32'ha500_0000+n)
                fail($sformatf("M2S beat %0d expected=%08x got=%08x",
                               n, 32'ha500_0000+n, stream_out[n]));
        if (stream_out_last_count != 1)
            fail($sformatf("M2S expected one TLAST, got %0d",
                           stream_out_last_count));
        if (transparent_blocked_cycles == 0)
            fail("Transparent test did not create CPU-busy cycles");
        log_message("M2S DATA: memory input -> AXI-Stream peripheral output");
        for (int n = 0; n < WORDS; n++) begin
            if (mem_inst.mem[n] === stream_out[n])
                log_message($sformatf(
                    "  WORD[%0d] IN  VA=0x%04x DATA=0x%08x | OUT M_AXIS DATA=0x%08x TLAST=%0d | MATCH",
                    n, 16'h1000+n*4, mem_inst.mem[n], stream_out[n],
                    (n == WORDS-1)));
            else
                log_message($sformatf(
                    "  WORD[%0d] IN  VA=0x%04x DATA=0x%08x | OUT M_AXIS DATA=0x%08x TLAST=%0d | MISMATCH",
                    n, 16'h1000+n*4, mem_inst.mem[n], stream_out[n],
                    (n == WORDS-1)));
        end
        log_message($sformatf("PASS M2S: beats=%0d TLAST=%0d CPU-busy wait cycles=%0d AR transactions=%0d",
                              stream_out_count, stream_out_last_count,
                              transparent_blocked_cycles,
                              ar_count-ar_before));

        // -------------------------------------------------------------
        log_message("TEST 4: IOMMU denies write to read-only page");
        run_dma(16'h0000, 16'h4000, 4,
                2'd1, 2'd0, 8'd1, status);
        if (!status[2])
            fail("IOMMU permission test did not fault");
        if (status[15:8] != 8'h32)
            fail($sformatf("Expected destination permission fault 0x32, got %02x",
                           status[15:8]));
        else begin
            log_message($sformatf(
                "IOMMU I/O: IN request=S2M WRITE dst_VA=0x4000 length=4 | OUT allow=0 fault=0x%02x",
                status[15:8]));
            log_message("PASS IOMMU: write permission fault code 0x32");
        end

        axil_read(8'h34, hit_count);
        axil_read(8'h38, miss_count);
        log_message($sformatf("TLB statistics: hits=%0d misses=%0d replacement=pseudo-LRU",
                              hit_count, miss_count));
        if (hit_count == 0 || miss_count == 0)
            fail("TLB test expected both hits and misses");

        if (errors == 0)
            log_message("ALL DMA/MMU AXI TESTS PASSED");
        else
            log_message($sformatf("DMA/MMU AXI TESTS FAILED: %0d errors", errors));

        test_pass_o = (errors == 0);
        test_done_o = 1'b1;
        if (perf_log_fd != 0) begin
            $fdisplay(perf_log_fd,
                "------------------------------------------------------------");
            $fdisplay(perf_log_fd, "END OF THROUGHPUT REPORT");
            $fclose(perf_log_fd);
            perf_log_fd = 0;
        end
        $fclose(log_fd);
        log_fd = 0;
        if (AUTO_FINISH) begin
            repeat (10) @(posedge clk);
            $finish;
        end
    end

    initial begin
        #2ms;
        if (!test_done_o) begin
            $display("GLOBAL TIMEOUT: DMA/IOMMU AXI test");
            if (log_fd != 0) begin
                $fdisplay(log_fd, "[%0t] GLOBAL TIMEOUT", $time);
                $fclose(log_fd);
                log_fd = 0;
            end
            if (perf_log_fd != 0) begin
                $fdisplay(perf_log_fd, "GLOBAL TIMEOUT");
                $fclose(perf_log_fd);
                perf_log_fd = 0;
            end
            test_pass_o = 1'b0;
            test_done_o = 1'b1;
            if (AUTO_FINISH)
                $finish;
        end
    end

    wire _unused = &{1'b0, irq, m_axi_awqos, m_axi_awregion,
                     m_axi_arqos, m_axi_arregion};

endmodule
