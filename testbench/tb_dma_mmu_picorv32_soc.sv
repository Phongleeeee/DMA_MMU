`timescale 1ns / 1ps

module tb_dma_mmu_picorv32_soc #(
    parameter bit AUTO_FINISH = 1'b1,
    parameter LOG_PATH = "C:/rtl/rtl/Project_Vivado/reports/picorv32_soc_test.log"
) (
    output logic test_done_o,
    output logic test_pass_o
);
    logic clk = 1'b0;
    logic rst_n = 1'b0;
    logic uart_rx = 1'b1;
    wire uart_tx;
    wire cpu_trap;
    wire dma_irq;
    wire uart_irq;
    wire [7:0] tx_byte;
    wire tx_byte_valid;
    integer log_fd;
    localparam real SIM_CLOCK_PERIOD_NS = 6.667;

    always #(SIM_CLOCK_PERIOD_NS/2.0) clk = ~clk;

    dma_mmu_picorv32_soc #(
        .UART_DEFAULT_DIV(4),
        // Use a string literal instead of a command-line macro. XSim and
        // ModelSim escape quoted macro values differently on Windows.
        .MEM_INIT_FILE("C:/rtl/rtl/Project_Vivado/firmware/build/soc_demo.hex")
    ) dut (
        .clk_i(clk), .rst_ni(rst_n),
        .uart_rx_i(uart_rx), .uart_tx_o(uart_tx),
        .cpu_trap_o(cpu_trap), .dma_irq_o(dma_irq),
        .uart_irq_o(uart_irq),
        .uart_tx_byte_o(tx_byte),
        .uart_tx_byte_valid_o(tx_byte_valid)
    );

    initial begin
        test_done_o = 1'b0;
        test_pass_o = 1'b0;
        log_fd = $fopen(LOG_PATH, "w");
        if (log_fd == 0) begin
            $display("Cannot open PicoRV32 SoC test log");
            test_done_o = 1'b1;
            if (AUTO_FINISH)
                $finish;
        end
    end

    task automatic soc_log(input string msg);
        begin
            $display("[%0t] %s", $time, msg);
            if (log_fd != 0)
                $fdisplay(log_fd, "[%0t] %s", $time, msg);
        end
    endtask

    task automatic complete_soc_test(input bit passed, input string msg);
        begin
            if (!test_done_o) begin
                soc_log(msg);
                test_pass_o = passed;
                test_done_o = 1'b1;
                if (log_fd != 0) begin
                    $fclose(log_fd);
                    log_fd = 0;
                end
                if (AUTO_FINISH)
                    $finish;
            end
        end
    endtask

    initial begin
        repeat (12) @(posedge clk);
        rst_n <= 1'b1;
    end

    always @(posedge clk) begin
        if (!test_done_o && rst_n && cpu_trap) begin
            $error("PicoRV32 entered trap state");
            complete_soc_test(1'b0, "SOC TEST FAILED: PicoRV32 entered trap state");
        end

        if (!test_done_o && tx_byte_valid) begin
            soc_log($sformatf("UART TX byte: 0x%02x (%c)", tx_byte, tx_byte));
            if (tx_byte == 8'h46) begin
                $error("CPU firmware reported DMA/IOMMU failure");
                complete_soc_test(1'b0,
                    "SOC TEST FAILED: CPU firmware reported DMA/IOMMU failure");
            end
            if (tx_byte == 8'h50) begin
                if (dut.system_ram_inst.mem[16'h5000 >> 2] !== 32'h1111_1111
                    || dut.system_ram_inst.mem[16'h5004 >> 2] !== 32'h2222_2222
                    || dut.system_ram_inst.mem[16'h5008 >> 2] !== 32'h3333_3333
                    || dut.system_ram_inst.mem[16'h500c >> 2] !== 32'h4444_4444) begin
                    $error("Destination memory does not match DMA source");
                    complete_soc_test(1'b0,
                        "SOC TEST FAILED: destination memory does not match DMA source");
                end else begin
                    soc_log("SOC M2M DATA: CPU-programmed memory input -> DMA memory output");
                    for (int n = 0; n < 4; n++) begin
                        soc_log($sformatf(
                            "  WORD[%0d] IN  PA=0x%04x DATA=0x%08x | OUT PA=0x%04x DATA=0x%08x | MATCH",
                            n, 16'h4000+n*4,
                            dut.system_ram_inst.mem[(16'h4000 >> 2)+n],
                            16'h5000+n*4,
                            dut.system_ram_inst.mem[(16'h5000 >> 2)+n]));
                    end
                    soc_log("PASS: PicoRV32 configured IOMMU and DMA; M2M copy verified");
                    complete_soc_test(1'b1, "SOC TEST PASSED");
                end
            end
        end
    end

    initial begin
        #500000;
        if (!test_done_o) begin
            $error("Timeout waiting for PicoRV32 firmware completion");
            complete_soc_test(1'b0,
                "SOC TEST FAILED: timeout waiting for PicoRV32 firmware completion");
        end
    end

endmodule
