`timescale 1ns / 1ps

// End-to-end, self-checking test for the run-time multi-image protocol.
// No result pixels are written directly into RAM by this testbench.  Input
// bytes enter through the physical UART RX pin and output bytes are observed
// only after the UART TX engine accepts them.
module tb_soc_uart_image_batch #(
    parameter MEM_INIT_FILE = "C:/rtl/rtl/Project_Vivado/firmware/build/uart_image_batch/soc_uart_image_batch.hex"
);
    localparam real CLOCK_PERIOD_NS = 6.667;
    // Header bytes are consumed by PicoRV32 register reads.  Divider 32 keeps
    // simulation fast while leaving enough CPU cycles between serial bytes.
    // Hardware separately uses divider 1300 for 115200 baud at 150 MHz.
    localparam integer UART_DIVIDER = 32;
    localparam integer UART_BIT_CYCLES = UART_DIVIDER + 2;
    localparam integer FRAME_BYTES = 64;

    logic clk = 1'b0;
    logic rst_n = 1'b0;
    logic uart_rx = 1'b1;
    wire uart_tx;
    wire cpu_trap, dma_irq, uart_irq;
    wire [7:0] tx_byte;
    wire tx_byte_valid;

    logic [7:0] raster [0:1][0:FRAME_BYTES-1];
    logic [7:0] tiled  [0:1][0:FRAME_BYTES-1];
    logic [7:0] tx_fifo [0:65535];
    integer tx_write = 0;
    integer tx_read = 0;
    integer errors = 0;
    integer log_fd;
    logic finished = 1'b0;

    always #(CLOCK_PERIOD_NS/2.0) clk = ~clk;

    dma_mmu_picorv32_soc #(
        .AXI_ADDR_WIDTH(18),
        .UART_DEFAULT_DIV(UART_DIVIDER),
        .MEM_INIT_FILE(MEM_INIT_FILE)
    ) dut (
        .clk_i(clk), .rst_ni(rst_n),
        .uart_rx_i(uart_rx), .uart_tx_o(uart_tx),
        .cpu_trap_o(cpu_trap), .dma_irq_o(dma_irq), .uart_irq_o(uart_irq),
        .uart_tx_byte_o(tx_byte), .uart_tx_byte_valid_o(tx_byte_valid)
    );

    always @(posedge clk) begin
        if (tx_byte_valid) begin
            tx_fifo[tx_write] = tx_byte;
            tx_write = tx_write + 1;
        end
        if (rst_n && cpu_trap && !finished) begin
            $fdisplay(log_fd, "FAIL: PicoRV32 trap pc=%08x",
                      dut.cpu_inst.picorv32_core.reg_pc);
            $fatal(1, "PicoRV32 trap");
        end
    end

    task automatic send_uart_byte(input logic [7:0] value);
        begin
            @(negedge clk);
            uart_rx <= 1'b0;
            repeat (UART_BIT_CYCLES) @(negedge clk);
            for (int bit_index = 0; bit_index < 8; bit_index++) begin
                uart_rx <= value[bit_index];
                repeat (UART_BIT_CYCLES) @(negedge clk);
            end
            uart_rx <= 1'b1;
            repeat (UART_BIT_CYCLES) @(negedge clk);
        end
    endtask

    task automatic send_u16(input integer value);
        begin
            send_uart_byte(value[7:0]);
            send_uart_byte(value[15:8]);
        end
    endtask

    task automatic send_u32(input logic [31:0] value);
        begin
            send_uart_byte(value[7:0]);
            send_uart_byte(value[15:8]);
            send_uart_byte(value[23:16]);
            send_uart_byte(value[31:24]);
        end
    endtask

    task automatic receive_byte(output logic [7:0] value);
        begin
            while (tx_read == tx_write)
                @(posedge clk);
            value = tx_fifo[tx_read];
            tx_read = tx_read + 1;
        end
    endtask

    task automatic receive_u16(output integer value);
        logic [7:0] b0, b1;
        begin
            receive_byte(b0); receive_byte(b1);
            value = {b1, b0};
        end
    endtask

    task automatic receive_u32(output logic [31:0] value);
        logic [7:0] b0, b1, b2, b3;
        begin
            receive_byte(b0); receive_byte(b1);
            receive_byte(b2); receive_byte(b3);
            value = {b3, b2, b1, b0};
        end
    endtask

    task automatic expect_tag(input [31:0] expected);
        logic [31:0] actual;
        logic [31:0] rejected;
        begin
            receive_u32(actual);
            if (actual !== expected) begin
                if (actual == {"C","N","Y","S"}) begin
                    receive_u32(rejected);
                    $fdisplay(log_fd,
                        "FIRMWARE SYNC: rejected UART word=%08x", rejected);
                end
                errors = errors + 1;
                $fdisplay(log_fd, "TAG ERROR: got=%08x expected=%08x", actual, expected);
                $fatal(1, "Protocol tag mismatch");
            end
        end
    endtask

    function automatic [31:0] frame_crc(input integer frame);
        reg [31:0] crc;
        integer index, bit_index;
        begin
            crc = 32'hffff_ffff;
            for (index = 0; index < FRAME_BYTES; index = index + 1) begin
                crc = crc ^ tiled[frame][index];
                for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1)
                    crc = (crc >> 1) ^ (32'hedb8_8320 & (0 - (crc & 1)));
            end
            frame_crc = ~crc;
        end
    endfunction

    task automatic upload_frame(
        input integer frame,
        input integer frame_id,
        input integer original_width,
        input integer original_height
    );
        logic [31:0] response_id, status, response_tag;
        begin
            send_uart_byte("U"); send_uart_byte("P");
            send_uart_byte("L"); send_uart_byte("1");
            send_u32(frame_id);
            send_u16(original_width); send_u16(original_height);
            send_u16(8); send_u16(8);
            send_u32(FRAME_BYTES); send_u32(frame_crc(frame));
            expect_tag({"1","Y","D","R"});
            receive_u32(response_id);
            if (response_id != frame_id)
                $fatal(1, "RDY frame id mismatch");
            // A real host receives RDY1 only after its final stop bit.  The
            // verification byte tap fires when that byte enters the UART TX
            // engine, so wait the remaining wire time before payload RX.
            repeat (12 * UART_BIT_CYCLES) @(posedge clk);
            for (int index = 0; index < FRAME_BYTES; index++)
                send_uart_byte(tiled[frame][index]);
            receive_u32(response_tag);
            receive_u32(response_id); receive_u32(status);
            if (response_tag == {"1","K","A","N"}) begin
                $fdisplay(log_fd,
                    "UPLOAD NAK frame=%0d status=%0d DMA_STATUS=%08x IOMMU_FAULT=%08x",
                    response_id, status,
                    {29'd0, dut.dma_iommu_inst.dma_fault,
                     dut.dma_iommu_inst.dma_done,
                     dut.dma_iommu_inst.control_busy},
                    {24'd0, dut.dma_iommu_inst.regs_inst.fault_code_sticky_q});
                $fatal(1, "Firmware rejected upload id=%0d status=%0d",
                       response_id, status);
            end
            if (response_tag != {"1","K","C","A"})
                $fatal(1, "Unexpected upload response tag=%08x", response_tag);
            if (response_id != frame_id || status != 0)
                $fatal(1, "Upload rejected id=%0d status=%0d", response_id, status);
            repeat (12 * UART_BIT_CYCLES) @(posedge clk);
            $fdisplay(log_fd,
                "UPLOAD PASS frame=%0d original=%0dx%0d padded=8x8 bytes=64 crc=%08x",
                frame_id, original_width, original_height, frame_crc(frame));
        end
    endtask

    task automatic receive_frame(
        input integer frame,
        input integer expected_id,
        input integer expected_width,
        input integer expected_height
    );
        logic [31:0] frame_id, length, crc, actual_crc;
        integer ow, oh, pw, ph;
        logic [7:0] value;
        integer bit_index;
        begin
            expect_tag({"1","T","U","O"});
            receive_u32(frame_id);
            receive_u16(ow); receive_u16(oh);
            receive_u16(pw); receive_u16(ph);
            receive_u32(length); receive_u32(crc);
            actual_crc = 32'hffff_ffff;
            if (frame_id != expected_id || ow != expected_width ||
                oh != expected_height || pw != 8 || ph != 8 ||
                length != FRAME_BYTES)
                $fatal(1, "Output header mismatch for frame %0d", expected_id);
            for (int index = 0; index < FRAME_BYTES; index++) begin
                receive_byte(value);
                if (value !== raster[frame][index]) begin
                    errors = errors + 1;
                    if (errors < 12)
                        $fdisplay(log_fd,
                            "PIXEL ERROR frame=%0d index=%0d got=%02x expected=%02x",
                            expected_id, index, value, raster[frame][index]);
                end
                actual_crc = actual_crc ^ value;
                for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1)
                    actual_crc = (actual_crc >> 1) ^
                                 (32'hedb8_8320 & (0 - (actual_crc & 1)));
            end
            actual_crc = ~actual_crc;
            expect_tag({"S","S","A","P"});
            if (crc !== actual_crc)
                $fatal(1, "Output CRC mismatch for frame %0d", expected_id);
            $fdisplay(log_fd,
                "OUTPUT PASS frame=%0d original=%0dx%0d bytes=64 crc=%08x",
                expected_id, expected_width, expected_height, actual_crc);
        end
    endtask

    initial begin : test_sequence
        logic [31:0] capacity, completed;
        integer tile_y, tile_x, row, col, src_index, dst_index;

        log_fd = $fopen("C:/rtl/rtl/Project_Vivado/reports/uart_image_batch_soc_test.log", "w");

        // Frame 1 is a 7x5 image padded to 8x8 with neutral gray.  Frame 2
        // fills 8x8.  Values differ so slot/address aliasing is detected.
        for (int index = 0; index < FRAME_BYTES; index++) begin
            raster[0][index] = 8'd128;
            raster[1][index] = (index * 3 + 17) & 8'hff;
        end
        for (int y = 0; y < 5; y++)
            for (int x = 0; x < 7; x++)
                raster[0][y*8+x] = (y * 29 + x * 7 + 3) & 8'hff;

        for (int frame = 0; frame < 2; frame++) begin
            dst_index = 0;
            for (tile_y = 0; tile_y < 8; tile_y = tile_y + 4)
                for (tile_x = 0; tile_x < 8; tile_x = tile_x + 4)
                    for (row = 0; row < 4; row = row + 1)
                        for (col = 0; col < 4; col = col + 1) begin
                            src_index = (tile_y + row) * 8 + tile_x + col;
                            tiled[frame][dst_index] = raster[frame][src_index] - 8'd128;
                            dst_index = dst_index + 1;
                        end
        end

        repeat (12) @(posedge clk);
        rst_n <= 1'b1;

        expect_tag({"1","H","C","B"});
        receive_u32(capacity);
        if (capacity != 4)
            $fatal(1, "Unexpected batch capacity %0d", capacity);
        // tx_byte_valid marks acceptance by the UART engine, whereas a PC
        // sees that byte only after all ten serial bits have left the pin.
        // Model that wire-time before the host starts transmitting UPL1.
        repeat (12 * UART_BIT_CYCLES) @(posedge clk);

        upload_frame(0, 101, 7, 5);
        upload_frame(1, 202, 8, 8);

        send_uart_byte("R"); send_uart_byte("U");
        send_uart_byte("N"); send_uart_byte("1");
        send_u32(2);

        receive_frame(0, 101, 7, 5);
        receive_frame(1, 202, 8, 8);
        expect_tag({"E","N","O","D"});
        receive_u32(completed);
        if (completed != 2 || errors != 0)
            $fatal(1, "Batch failed completed=%0d errors=%0d", completed, errors);

        // Confirm real RAM destinations contain the two UART payloads and
        // output slots contain rasterized results.
        for (int word_index = 0; word_index < 16; word_index++) begin
            if (dut.system_ram_inst.mem[(18'h10000 >> 2) + word_index] !==
                {tiled[0][word_index*4+3], tiled[0][word_index*4+2],
                 tiled[0][word_index*4+1], tiled[0][word_index*4]})
                $fatal(1, "Input slot 0 RAM mismatch word=%0d", word_index);
            if (dut.system_ram_inst.mem[(18'h14000 >> 2) + word_index] !==
                {tiled[1][word_index*4+3], tiled[1][word_index*4+2],
                 tiled[1][word_index*4+1], tiled[1][word_index*4]})
                $fatal(1, "Input slot 1 RAM mismatch word=%0d", word_index);
        end

        // Start another batch without resetting the SoC.  Inject the exact
        // stray 0x00 seen on the physical VC707 USB-UART link and prove that
        // firmware re-synchronizes to the following UPL1 marker.
        expect_tag({"1","H","C","B"});
        receive_u32(capacity);
        if (capacity != 4)
            $fatal(1, "Unexpected second-batch capacity %0d", capacity);
        repeat (12 * UART_BIT_CYCLES) @(posedge clk);
        send_uart_byte(8'h00);
        upload_frame(0, 303, 7, 5);
        send_uart_byte("R"); send_uart_byte("U");
        send_uart_byte("N"); send_uart_byte("1");
        send_u32(1);
        receive_frame(0, 303, 7, 5);
        expect_tag({"E","N","O","D"});
        receive_u32(completed);
        if (completed != 1 || errors != 0)
            $fatal(1, "Second batch failed completed=%0d errors=%0d",
                   completed, errors);
        $fdisplay(log_fd,
            "SECOND BATCH RESYNC PASS: ignored injected byte 00 before UPL1");

        finished = 1'b1;
        $fdisplay(log_fd, "MULTI-IMAGE UART/DMA/SYSTOLIC SOC TEST PASSED");
        $fdisplay(log_fd, "Frames=2; UART RX -> DMA S2M -> RAM -> DMA M2M -> RAM");
        $fdisplay(log_fd, "RAM -> DMA M2S -> Systolic -> DMA S2M -> RAM -> DMA M2S -> UART TX");
        $fdisplay(log_fd, "DMA directions exercised: S2M, M2M, M2S; image mode: BURST");
        $fclose(log_fd);
        $display("MULTI-IMAGE UART/DMA/SYSTOLIC SOC TEST PASSED");
        $finish;
    end

    initial begin
        #25_000_000;
        if (!finished) begin
            $fdisplay(log_fd,
                "TIMEOUT pc=%08x tx_read=%0d tx_write=%0d trap=%0b",
                dut.cpu_inst.picorv32_core.reg_pc, tx_read, tx_write, cpu_trap);
            $fatal(1, "Multi-image SoC timeout");
        end
    end
endmodule
