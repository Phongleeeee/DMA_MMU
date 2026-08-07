/* Multi-image UART <-> DMA/IOMMU <-> BRAM <-> systolic pipeline.
 *
 * The host uploads up to four grayscale frames without rebuilding the FPGA.
 * Images retain their original size up to 128x128.  The host pads each edge
 * to a multiple of four and converts raster pixels to signed, centered 4x4
 * tiles.  Each real frame exercises all three DMA directions in Burst mode:
 *
 *   UART RX -> S2M -> input slot
 *   input slot -> M2M -> shared work buffer
 *   work buffer -> M2S -> systolic -> S2M -> scratch/output slot
 *   output slot -> M2S -> UART TX
 *
 * Packet protocol (all integers little-endian):
 *   host:   "UPL1", id:u32, orig_w:u16, orig_h:u16,
 *                    pad_w:u16, pad_h:u16, len:u32, crc32:u32
 *   device: "RDY1", id:u32
 *   host:   len bytes of tiled/centered GRAY8 payload
 *   device: "ACK1", id:u32, status:u32
 *   host:   "RUN1", count:u32
 *   device: "OUT1", same geometry, len:u32, crc32:u32,
 *                    len bytes of padded raster GRAY8, "PASS"
 *   device: "DONE", count:u32
 */

#include "soc_map.h"

using u8  = unsigned char;
using s8  = signed char;
using u16 = unsigned short;
using u32 = unsigned int;
using s32 = signed int;

#ifndef SOC_UART_DIVIDER
#define SOC_UART_DIVIDER 4u
#endif

namespace {

constexpr u32 MAX_FRAMES       = 4u;
constexpr u32 MAX_SIDE         = 128u;
constexpr u32 SLOT_BYTES       = MAX_SIDE * MAX_SIDE; // 16 KiB
constexpr u32 INPUT_BASE       = 0x00010000u;
constexpr u32 OUTPUT_BASE      = 0x00020000u;
constexpr u32 WORK_ADDR        = 0x00030000u;
constexpr u32 SCRATCH_ADDR     = 0x00034000u;
constexpr u32 IDENTITY_ADDR    = 0x00035000u;

constexpr u32 DMA_TYPE_M2M = 0u;
constexpr u32 DMA_TYPE_S2M = 1u;
constexpr u32 DMA_TYPE_M2S = 2u;
constexpr u32 DMA_MODE_BURST = 0u;
constexpr u32 DMA_STATUS_DONE  = 1u << 1;
constexpr u32 DMA_STATUS_FAULT = 1u << 2;

struct FrameInfo {
    u32 id;
    u16 orig_w;
    u16 orig_h;
    u16 pad_w;
    u16 pad_h;
    u32 length;
    u32 input_crc;
    // Keep the structure at 32 bytes so frame-slot indexing is a shift on
    // baseline RV32I and never pulls in a software multiply helper.
    u32 reserved[3];
};

FrameInfo frames[MAX_FRAMES];
u32 last_dma_status;

inline volatile u8* bytes_at(u32 address)
{
    return reinterpret_cast<volatile u8*>(address);
}

inline volatile s32* words_at(u32 address)
{
    return reinterpret_cast<volatile s32*>(address);
}

inline u32 input_addr(u32 slot)  { return INPUT_BASE + slot * SLOT_BYTES; }
inline u32 output_addr(u32 slot) { return OUTPUT_BASE + slot * SLOT_BYTES; }

u32 multiply_u32(u32 a, u32 b)
{
    u32 result = 0u;
    while (b != 0u) {
        if (b & 1u)
            result += a;
        a <<= 1;
        b >>= 1;
    }
    return result;
}

inline void uart_putc(u8 value) { UART_DATA = static_cast<u32>(value); }

void uart_write(const char* text, u32 count)
{
    for (u32 i = 0; i < count; ++i)
        uart_putc(static_cast<u8>(text[i]));
}

void uart_u16(u16 value)
{
    uart_putc(static_cast<u8>(value));
    uart_putc(static_cast<u8>(value >> 8));
}

void uart_u32(u32 value)
{
    uart_putc(static_cast<u8>(value));
    uart_putc(static_cast<u8>(value >> 8));
    uart_putc(static_cast<u8>(value >> 16));
    uart_putc(static_cast<u8>(value >> 24));
}

void wait_uart_drain()
{
    while ((UART_STATUS & 0x9u) != 0x1u) {
    }
}

u8 uart_getc()
{
    while ((UART_STATUS & 0x2u) == 0u) {
    }
    return static_cast<u8>(UART_DATA);
}

u16 uart_get_u16()
{
    u16 value = uart_getc();
    value |= static_cast<u16>(uart_getc()) << 8;
    return value;
}

u32 uart_get_u32()
{
    u32 value = uart_getc();
    value |= static_cast<u32>(uart_getc()) << 8;
    value |= static_cast<u32>(uart_getc()) << 16;
    value |= static_cast<u32>(uart_getc()) << 24;
    return value;
}

constexpr u32 tag4(char a, char b, char c, char d)
{
    return static_cast<u32>(static_cast<u8>(a)) |
           (static_cast<u32>(static_cast<u8>(b)) << 8) |
           (static_cast<u32>(static_cast<u8>(c)) << 16) |
           (static_cast<u32>(static_cast<u8>(d)) << 24);
}

// Recover command framing after reset, USB-UART reconnects, or an isolated
// byte injected between batches.  Reading fixed four-byte words permanently
// loses alignment after one stray byte; a sliding window finds the next real
// protocol marker without changing the packet format.
u32 uart_get_command()
{
    const u32 upload = tag4('U', 'P', 'L', '1');
    const u32 run    = tag4('R', 'U', 'N', '1');
    u32 window = 0u;
    for (;;) {
        window = (window >> 8) | (static_cast<u32>(uart_getc()) << 24);
        if (window == upload || window == run)
            return window;
    }
}

u32 crc32(const volatile u8* data, u32 length)
{
    u32 crc = 0xffffFFFFu;
    for (u32 i = 0; i < length; ++i) {
        crc ^= data[i];
        for (u32 bit = 0; bit < 8u; ++bit)
            crc = (crc >> 1) ^ (0xedb88320u & (0u - (crc & 1u)));
    }
    return ~crc;
}

void program_cpu_page(u32 index, u32 vpn, u32 flags)
{
    CPU_MMU_PT_INDEX = index;
    CPU_MMU_PT_VPN   = vpn;
    CPU_MMU_PT_PPN   = vpn;
    CPU_MMU_PT_FLAGS = flags;
}

void configure_cpu_base()
{
    const u32 rx = CPU_MMU_PTE_VALID | CPU_MMU_PTE_READ |
                   CPU_MMU_PTE_EXEC;
    const u32 rw = CPU_MMU_PTE_VALID | CPU_MMU_PTE_READ |
                   CPU_MMU_PTE_WRITE;
    program_cpu_page(0u, 0x00u, rx);
    program_cpu_page(1u, 0x01u, rw); // .data/.bss from linker_uart_batch.ld
    program_cpu_page(2u, 0x0fu, rw); // stack
}

void configure_cpu_window(u32 base, u32 pages, bool include_scratch)
{
    const u32 rw = CPU_MMU_PTE_VALID | CPU_MMU_PTE_READ |
                   CPU_MMU_PTE_WRITE;
    configure_cpu_base();
    u32 index = 3u;
    for (u32 page = 0; page < pages; ++page)
        program_cpu_page(index++, (base >> 12) + page, rw);
    if (include_scratch)
        program_cpu_page(index++, SCRATCH_ADDR >> 12, rw);
    for (; index < 16u; ++index)
        program_cpu_page(index, 0u, 0u);
    CPU_MMU_TLB_CTRL = CPU_MMU_TLB_INVALIDATE | CPU_MMU_CLEAR_FAULT;
    CPU_MMU_CONTROL = CPU_MMU_ENABLE;
}

void program_iommu_page(u32 index, u32 vpn, bool read, bool write)
{
    u32 flags = 1u | (read ? 2u : 0u) | (write ? 4u : 0u);
    IOMMU_PT_INDEX = index;
    IOMMU_PT_VPN   = vpn;
    IOMMU_PT_PPN   = vpn;
    IOMMU_PT_FLAGS = flags;
}

void clear_iommu()
{
    for (u32 i = 0; i < 16u; ++i) {
        IOMMU_PT_INDEX = i;
        IOMMU_PT_VPN = 0u;
        IOMMU_PT_PPN = 0u;
        IOMMU_PT_FLAGS = 0u;
    }
}

u32 map_iommu_range(u32 index, u32 address, u32 length,
                    bool read, bool write)
{
    const u32 first = address >> 12;
    const u32 last = (address + length - 1u) >> 12;
    for (u32 vpn = first; vpn <= last; ++vpn)
        program_iommu_page(index++, vpn, read, write);
    return index;
}

void finish_iommu_map(u32 next)
{
    for (u32 i = next; i < 16u; ++i) {
        IOMMU_PT_INDEX = i;
        IOMMU_PT_VPN = 0u;
        IOMMU_PT_PPN = 0u;
        IOMMU_PT_FLAGS = 0u;
    }
    IOMMU_TLB_CTRL = 1u;
}

u32 dma_config(u32 type)
{
    return (16u << 8) | (DMA_MODE_BURST << 2) | type;
}

bool run_dma(u32 type, u32 source, u32 destination, u32 bytes)
{
    last_dma_status = 0u;
    DMA_CONTROL      = 2u;
    DMA_SRC_VADDR    = source;
    DMA_DST_VADDR    = destination;
    DMA_LENGTH_BYTES = bytes;
    DMA_CONFIG       = dma_config(type);
    DMA_CONTROL      = 1u;
    for (;;) {
        const u32 status = DMA_STATUS;
        if (status & DMA_STATUS_FAULT) {
            last_dma_status = status;
            return false;
        }
        if (status & DMA_STATUS_DONE) {
            last_dma_status = status;
            return true;
        }
    }
}

void send_status(const char* tag, u32 id, u32 status)
{
    wait_uart_drain();
    uart_write(tag, 4u);
    uart_u32(id);
    uart_u32(status);
    wait_uart_drain();
}

bool receive_frame(u32 slot)
{
    FrameInfo& frame = frames[slot];
    frame.id        = uart_get_u32();
    frame.orig_w    = uart_get_u16();
    frame.orig_h    = uart_get_u16();
    frame.pad_w     = uart_get_u16();
    frame.pad_h     = uart_get_u16();
    frame.length    = uart_get_u32();
    frame.input_crc = uart_get_u32();

    const bool geometry_ok = frame.orig_w != 0u && frame.orig_h != 0u &&
        frame.orig_w <= frame.pad_w && frame.orig_h <= frame.pad_h &&
        frame.pad_w <= MAX_SIDE && frame.pad_h <= MAX_SIDE &&
        (frame.pad_w & 3u) == 0u && (frame.pad_h & 3u) == 0u &&
        frame.length == multiply_u32(frame.pad_w, frame.pad_h) &&
        (frame.length & 3u) == 0u;
    if (!geometry_ok) {
        send_status("NAK1", frame.id, 1u);
        return false;
    }

    // Permit only the selected input slot as an IOMMU write destination.
    clear_iommu();
    const u32 next = map_iommu_range(0u, input_addr(slot), frame.length,
                                     false, true);
    finish_iommu_map(next);

    // CPU consumes headers; payload ownership now moves to UART AXI-Stream.
    uart_write("RDY1", 4u);
    uart_u32(frame.id);
    wait_uart_drain();
    UART_CONTROL = 3u;
    const bool dma_ok = run_dma(DMA_TYPE_S2M, 0u, input_addr(slot),
                                frame.length);
    UART_CONTROL = 1u;
    if (!dma_ok) {
        // Return the complete sticky DMA status so simulation and the host
        // can distinguish an IOMMU denial (0x2x/0x3x) from an AXI engine
        // response error (0x4x..0x6x).  Bit 2 remains the fault indication.
        send_status("NAK1", frame.id, last_dma_status);
        return false;
    }

    const u32 pages = (frame.length + 4095u) >> 12;
    configure_cpu_window(input_addr(slot), pages, false);
    if (crc32(bytes_at(input_addr(slot)), frame.length) != frame.input_crc) {
        send_status("NAK1", frame.id, 3u);
        return false;
    }
    send_status("ACK1", frame.id, 0u);
    return true;
}

bool process_tile(u32 source, u32 output, u32 tile_index,
                  u32 tile_row, u32 tile_col, u32 padded_width)
{
    SYSTOLIC_STREAM_CTRL = SYSTOLIC_STREAM_SELECT |
                           SYSTOLIC_STREAM_RESET_INPUT |
                           SYSTOLIC_STREAM_CLEAR_ERROR;
    if (!run_dma(DMA_TYPE_M2S, source + tile_index * 16u, 0u, 16u))
        return false;
    if (!run_dma(DMA_TYPE_M2S, IDENTITY_ADDR, 0u, 16u))
        return false;
    if (!run_dma(DMA_TYPE_S2M, 0u, SCRATCH_ADDR, 64u))
        return false;
    if (SYSTOLIC_STREAM_STATUS & SYSTOLIC_STREAM_ERROR)
        return false;

    volatile s32* scratch = words_at(SCRATCH_ADDR);
    volatile u8* out = bytes_at(output);
    for (u32 element = 0; element < 16u; ++element) {
        s32 pixel = scratch[element] + 128;
        if (pixel < 0) pixel = 0;
        if (pixel > 255) pixel = 255;
        const u32 row = tile_row * 4u + element / 4u;
        const u32 col = tile_col * 4u + element % 4u;
        out[multiply_u32(row, padded_width) + col] = static_cast<u8>(pixel);
    }
    return true;
}

bool process_and_send(u32 slot)
{
    const FrameInfo& frame = frames[slot];
    const u32 pages = (frame.length + 4095u) >> 12;

    // Actual M2M transfer: preserve uploaded slot and copy to shared work RAM.
    clear_iommu();
    u32 next = map_iommu_range(0u, input_addr(slot), frame.length, true, false);
    next = map_iommu_range(next, WORK_ADDR, frame.length, false, true);
    finish_iommu_map(next);
    SYSTOLIC_STREAM_CTRL = 0u;
    if (!run_dma(DMA_TYPE_M2M, input_addr(slot), WORK_ADDR, frame.length))
        return false;

    // Processing uses M2S for A/B and S2M for every INT32 result tile.
    clear_iommu();
    next = map_iommu_range(0u, WORK_ADDR, frame.length, true, false);
    next = map_iommu_range(next, IDENTITY_ADDR, 16u, true, false);
    next = map_iommu_range(next, SCRATCH_ADDR, 64u, false, true);
    finish_iommu_map(next);
    configure_cpu_window(output_addr(slot), pages, true);
    const u32 tile_rows = frame.pad_h >> 2;
    const u32 tile_cols = frame.pad_w >> 2;
    u32 tile = 0u;
    for (u32 tile_row = 0; tile_row < tile_rows; ++tile_row) {
        for (u32 tile_col = 0; tile_col < tile_cols; ++tile_col) {
            if (!process_tile(WORK_ADDR, output_addr(slot), tile,
                              tile_row, tile_col, frame.pad_w))
                return false;
            ++tile;
        }
    }

    const u32 output_crc = crc32(bytes_at(output_addr(slot)), frame.length);
    SYSTOLIC_STREAM_CTRL = 0u;
    UART_CONTROL = 1u;
    wait_uart_drain();
    uart_write("OUT1", 4u);
    uart_u32(frame.id);
    uart_u16(frame.orig_w);
    uart_u16(frame.orig_h);
    uart_u16(frame.pad_w);
    uart_u16(frame.pad_h);
    uart_u32(frame.length);
    uart_u32(output_crc);
    wait_uart_drain();

    clear_iommu();
    next = map_iommu_range(0u, output_addr(slot), frame.length, true, false);
    finish_iommu_map(next);
    if (!run_dma(DMA_TYPE_M2S, output_addr(slot), 0u, frame.length))
        return false;
    wait_uart_drain();
    uart_write("PASS", 4u);
    wait_uart_drain();
    return true;
}

[[noreturn]] void batch_main()
{
    UART_DIVIDER = SOC_UART_DIVIDER;
    UART_CONTROL = 1u; // CPU reads headers; DMA RX is enabled only for payload.
    DMA_ACCESS_CTRL = 0u;

    // Initialize identity B before enabling CPU-side MMU translation.
    volatile u8* identity = bytes_at(IDENTITY_ADDR);
    for (u32 i = 0; i < 16u; ++i)
        identity[i] = 0u;
    identity[0] = 1u;
    identity[5] = 1u;
    identity[10] = 1u;
    identity[15] = 1u;
    configure_cpu_base();
    CPU_MMU_TLB_CTRL = CPU_MMU_TLB_INVALIDATE | CPU_MMU_CLEAR_STATS;
    CPU_MMU_CONTROL = CPU_MMU_ENABLE;

    for (;;) {
        uart_write("BCH1", 4u);
        uart_u32(MAX_FRAMES);
        wait_uart_drain();

        u32 loaded = 0u;
        while (loaded < MAX_FRAMES) {
            const u32 command = uart_get_command();
            if (command == tag4('U', 'P', 'L', '1')) {
                if (receive_frame(loaded))
                    ++loaded;
            } else if (command == tag4('R', 'U', 'N', '1')) {
                const u32 requested = uart_get_u32();
                if (loaded != 0u && requested == loaded)
                    break;
                send_status("NAK1", 0u, 4u);
            }
        }

        for (u32 slot = 0; slot < loaded; ++slot) {
            if (!process_and_send(slot)) {
                send_status("FAIL", frames[slot].id, 5u);
                break;
            }
        }
        uart_write("DONE", 4u);
        uart_u32(loaded);
        wait_uart_drain();
    }
}

} // namespace

extern "C" [[noreturn, gnu::naked, gnu::section(".text.start")]] void _start()
{
    __asm__ volatile (
        "li sp, 0x10000\n"
        "j uart_image_batch_entry\n"
    );
}

extern "C" [[noreturn]] void uart_image_batch_entry()
{
    batch_main();
}
