#include "xparameters.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xuartlite_l.h"

#ifdef XPAR_HAMMING_IP_0_BASEADDR
    #define HAMMING_BASEADDR  XPAR_HAMMING_IP_0_BASEADDR
#elif defined(XPAR_HAMMING_IP_0_S00_AXI_BASEADDR)
    #define HAMMING_BASEADDR  XPAR_HAMMING_IP_0_S00_AXI_BASEADDR
#else
    #define HAMMING_BASEADDR  0x44A00000U
#endif

#ifdef XPAR_AXI_UARTLITE_0_BASEADDR
    #define UART_BASEADDR     XPAR_AXI_UARTLITE_0_BASEADDR
#elif defined(XPAR_XUARTLITE_0_BASEADDR)
    #define UART_BASEADDR     XPAR_XUARTLITE_0_BASEADDR
#else
    #define UART_BASEADDR     0x40600000U
#endif

#define REG_DATA_IN   0x00U
#define REG_CODE_IN   0x04U
#define REG_CODE_OUT  0x08U
#define REG_DEC_OUT   0x0CU

static const u8 GOLDEN[16] = {
    0x00, 0x07, 0x19, 0x1E,
    0x2A, 0x2D, 0x33, 0x34,
    0x4B, 0x4C, 0x52, 0x55,
    0x61, 0x66, 0x78, 0x7F
};

static void print_bin(u32 val, int bits)
{
    for (int i = bits - 1; i >= 0; i--) {
        xil_printf("%d", (int)((val >> i) & 1U));
    }
}

static u8 hamming_encode_hw(u8 data_in)
{
    Xil_Out32(HAMMING_BASEADDR + REG_DATA_IN, (u32)(data_in & 0x0FU));
    return (u8)(Xil_In32(HAMMING_BASEADDR + REG_CODE_OUT) & 0x7FU);
}

static void hamming_decode_hw(u8 code_in, u8 *data_out, u8 *err_flag, u8 *err_pos)
{
    Xil_Out32(HAMMING_BASEADDR + REG_CODE_IN, (u32)(code_in & 0x7FU));
    u32 raw = Xil_In32(HAMMING_BASEADDR + REG_DEC_OUT);
    *data_out = (u8)(raw & 0x0FU);
    *err_flag = (u8)((raw >> 4) & 0x01U);
    *err_pos  = (u8)((raw >> 5) & 0x07U);
}

static u8 read_4bit_bin(void)
{
    u8 val = 0;
    int cnt = 0;
    while (cnt < 4) {
        char c = (char)XUartLite_RecvByte(UART_BASEADDR);
        if (c == '0' || c == '1') {
            val = (u8)((val << 1) | (u8)(c - '0'));
            cnt++;
            xil_printf("%c", c);
        } else if ((c == '\b' || c == 0x7F) && cnt > 0) {
            val >>= 1;
            cnt--;
            xil_printf("\b \b");
        }
    }
    xil_printf("\r\n");
    return val;
}

static u8 read_err_pos(void)
{
    while (1) {
        char c = (char)XUartLite_RecvByte(UART_BASEADDR);
        if (c >= '0' && c <= '7') {
            xil_printf("%c\r\n", c);
            return (u8)(c - '0');
        }
    }
}

static void run_quick_selftest(void)
{
    int pass = 0, fail = 0;
    for (u8 d = 0; d < 16; d++) {
        u8 cw = hamming_encode_hw(d);
        if (cw == GOLDEN[d]) pass++; else fail++;
        for (u8 pos = 0; pos <= 7; pos++) {
            u8 mask = (pos == 0) ? 0x00U : (u8)(1U << (pos - 1));
            u8 d_out, e_flag, e_pos;
            hamming_decode_hw((u8)(cw ^ mask), &d_out, &e_flag, &e_pos);
            if ((d_out == d) && (e_flag == (pos != 0)) && (e_pos == pos)) pass++;
            else fail++;
        }
    }
    xil_printf("Auto-test: %d/144 PASS (%d FAIL)\r\n", pass, fail);
}

int main(void)
{
    xil_printf("\r\n=== HAMMING(7,4) IP TEST (AXI4-Lite) ===\r\n");
    run_quick_selftest();

    while (1) {
        xil_printf("\r\nNhap data_in (4 bit): ");
        u8 d_in = read_4bit_bin();

        xil_printf("Chon vi tri loi (0=khong loi, 1..7): ");
        u8 pos = read_err_pos();

        u8 cw   = hamming_encode_hw(d_in);
        u8 mask = (pos == 0) ? 0x00U : (u8)(1U << (pos - 1));
        u8 rx   = (u8)(cw ^ mask);
        u8 d_out, e_flag, e_pos;
        hamming_decode_hw(rx, &d_out, &e_flag, &e_pos);

        xil_printf("  code_out : "); print_bin(cw, 7);    xil_printf("\r\n");
        xil_printf("  code_in  : "); print_bin(rx, 7);    xil_printf("\r\n");
        xil_printf("  err_flag : %d\r\n", e_flag);
        xil_printf("  err_pos  : "); print_bin(e_pos, 3); xil_printf(" (vi tri %d)\r\n", e_pos);
        xil_printf("  data_out : "); print_bin(d_out, 4);
        xil_printf(" [%s]\r\n", (d_out == d_in) ? "OK" : "FAIL");
    }

    return 0;
}