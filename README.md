# Thiết kế và đóng gói IP `hamming_ip` (Hamming(7,4) — AXI4-Lite) trên Arty A7-35T

Đồ án học phần **Thiết kế hệ thống nhúng** — Học viện Kỹ thuật Mật mã (KMA).  
Thiết kế lõi IP phần cứng `hamming_ip` thực hiện mã hóa, giải mã và tự động sửa 1 bit lỗi theo mã Hamming(7,4), đóng gói theo chuẩn giao tiếp **AXI4-Lite Slave**, tích hợp vào hệ thống nhúng **MicroBlaze** trên bo mạch **Digilent Arty A7-35T** (`xc7a35ticsg324-1L`) và kiểm chứng bằng phần mềm C trên **Vitis 2024.1** qua UART.

- **Sinh viên thực hiện:** Phạm Ngọc Thiện – DT070245
- **Giảng viên hướng dẫn:** ThS. Nguyễn Thanh Ngọc
- **Công cụ & Phần cứng:** Vivado 2024.1, Vitis Unified IDE 2024.1, Digilent Arty A7-35T

---

## 1. Cấu trúc thư mục

| Thư mục / Tệp | Chức năng |
|---|---|
| `ip_repo/hamming_ip_1_0/` | Lõi IP `hamming_ip` đóng gói chuẩn IP-XACT (`component.xml`), gồm nhân tổ hợp `hdl/hamming_core.vhd`, lớp vỏ `hdl/hamming_ip.vhd`, khối giao tiếp thanh ghi `hdl/hamming_ip_slave_lite_v1_0_S00_AXI.vhd`, `xgui/`, `bd/` và `drivers/`. |
| `hamming_soc/` | Dự án Vivado 2024.1 tích hợp MicroBlaze (64 KB BRAM nội), Clocking Wizard (100 MHz), AXI UART Lite (115200 baud) và `hamming_ip_0`, gồm `hamming_soc.xpr`, `hamming_soc.srcs/` (`design_1.bd`), `design_1_wrapper.vhd` và tệp phần cứng đã đóng gói kèm bitstream `design_1_wrapper.xsa`. |
| `vitis_app/` | Mã nguồn ứng dụng C trên Vitis (`src/helloworld.c`, `lscript.ld`, `platform.c/h`, tệp cấu hình CMake) thực hiện kiểm tra tự động vét cạn 144 trường hợp và chế độ nhập tay mã nhị phân qua UART. |
| `sim/tb_hamming_ip.vhd` | Testbench VHDL tự kiểm vét cạn toàn bộ không gian 128 từ mã (912 phép kiểm tra trên XSim) dành cho nhân lõi `hamming_core.vhd`. |

---

## 2. Quy ước đánh số bit Hamming(7,4)

- **Dữ liệu 4 bit (`data_in`, `data_out`):** thứ tự từ bit cao đến bit thấp (`[3:0]`) là `d4 d3 d2 d1`.
- **Từ mã 7 bit (`code_out`, `code_in`):** thứ tự từ vị trí 7 đến vị trí 1 (`[6:0]`) là `d4 d3 d2 p3 d1 p2 p1`, trong đó:
  - `p1 = d1 ⊕ d2 ⊕ d4` (vị trí 1, bit 0)
  - `p2 = d1 ⊕ d3 ⊕ d4` (vị trí 2, bit 1)
  - `p3 = d2 ⊕ d3 ⊕ d4` (vị trí 4, bit 3)
- **Hội chứng giải mã (`err_pos[2:0]` = `s3 s2 s1`):** trả về đúng số thứ tự vị trí bit lỗi từ `1` đến `7` (`0` khi không lỗi); cờ `err_flag = 1` khi phát hiện lỗi.

---

## 3. Bản đồ địa chỉ hệ thống (Address Map)

| Khối phần cứng | Giao diện | Địa chỉ cơ sở (Base Address) | Dải địa chỉ | Ghi chú |
|---|---|---|---|---|
| `microblaze_0_local_memory` | DLMB / ILMB | `0x0000_0000` | `64 KB` | Bộ nhớ BRAM nội lưu mã lệnh và dữ liệu MicroBlaze |
| `axi_uartlite_0` | `S_AXI` | `0x4060_0000` | `64 KB` | Giao tiếp USB-UART tốc độ `115200` baud, `8N1` |
| `hamming_ip_0` | `S00_AXI` | `0x44A0_0000` | `64 KB` | Lõi IP mã hóa/giải mã Hamming(7,4) chuẩn AXI4-Lite |

---

## 4. Bản đồ thanh ghi AXI4-Lite của `hamming_ip`

Lõi `hamming_ip` sử dụng 4 thanh ghi ánh xạ bộ nhớ độ rộng 32-bit (địa chỉ cơ sở `BASE = 0x44A0_0000`), ghép nối trực tiếp với nhân tổ hợp `hamming_core`:

| Offset | Tên thanh ghi | Thanh ghi nội bộ | Quyền truy cập | Bố trí bit | Chức năng |
|---|---|---|---|---|---|
| `0x00` | `REG_DATA_IN` | `slv_reg0` | R/W | `[3:0]` = `data_in`<br>`[31:4]` = Dự phòng (`0`) | CPU ghi 4 bit dữ liệu đầu vào (`d4 d3 d2 d1`) đưa vào nhánh mã hóa (Encoder). |
| `0x04` | `REG_CODE_IN` | `slv_reg1` | R/W | `[6:0]` = `code_in`<br>`[31:7]` = Dự phòng (`0`) | CPU ghi từ mã 7 bit (`d4 d3 d2 p3 d1 p2 p1`, có thể đã chèn lỗi bằng phép XOR mặt nạ) đưa vào nhánh giải mã (Decoder). |
| `0x08` | `REG_CODE_OUT` | `reg_code_out` | R (Chỉ đọc) | `[6:0]` = `code_out`<br>`[31:7]` = `0` | Đọc từ mã 7 bit đầu ra từ nhánh mã hóa tương ứng với `REG_DATA_IN`. |
| `0x0C` | `REG_DEC_OUT` | `reg_dec_out` | R (Chỉ đọc) | `[3:0]` = `data_out`<br>`[4]` = `err_flag`<br>`[7:5]` = `err_pos[2:0]`<br>`[31:8]` = `0` | Đọc kết quả giải mã: 4 bit dữ liệu đã khôi phục (`data_out`), cờ phát hiện lỗi (`err_flag`), và vector syndrome chỉ vị trí bit lỗi `0..7` (`err_pos`). |

> Ghi chú: Trong thiết kế phần cứng, `slv_reg0` và `slv_reg1` là thanh ghi ghi/đọc từ phía MicroBlaze, còn offset `0x08` và `0x0C` được nối thẳng từ ngõ ra tổ hợp của `hamming_core` lên đường đọc `S_AXI_RDATA` để CPU đọc kết quả ngay tức thì ở chu kỳ tiếp theo mà không phát sinh độ trễ bổ sung.

---

## 5. Hướng dẫn tải về và chạy thử

### Cách 1: Chạy trực tiếp trên kit Arty A7-35T bằng Vitis 2024.1 (nhanh nhất, không cần tổng hợp lại)
1. Tải toàn bộ repository về máy tính.
2. Mở **Vitis Unified IDE 2024.1** → tạo một workspace trống.
3. Tạo **Platform Component** (`standalone`, processor `microblaze_0`) và trỏ tới tệp phần cứng đã kèm sẵn bitstream:
   `hamming_soc/design_1_wrapper.xsa` → bấm **Build**.
4. Tạo **Application Component** sử dụng Platform vừa tạo, chép mã nguồn trong `vitis_app/src/helloworld.c` vào thư mục `src/` của ứng dụng → bấm **Build**.
5. Cắm bo mạch **Arty A7-35T** qua cổng USB, mở Serial Monitor / PuTTY ở cổng COM tương ứng với tốc độ **`115200` baud (8N1)**, rồi bấm **Run** trên Vitis.
6. Chương trình sẽ tự kiểm vét cạn `144/144 PASS (0 FAIL)` và chuyển sang chế độ tương tác: gõ 4 bit nhị phân `data_in` (ví dụ `1011`) rồi gõ vị trí lỗi `0..7` (`0` = không lỗi, `1..7` = lật bit 1..7) để quan sát `code_out`, `code_in`, `err_flag`, `err_pos` và `data_out`.

### Cách 2: Mở lại dự án phần cứng trên Vivado 2024.1
1. Mở tệp `hamming_soc/hamming_soc.xpr` bằng **Vivado 2024.1**.
   *(Dự án đã cấu hình sẵn đường dẫn tương đối `../ip_repo/hamming_ip_1_0` nên tự nhận diện lõi `hamming_ip` mà không cần trỏ lại IP Repository.)*
2. Mở **Open Block Design** (`design_1`) để xem sơ đồ kết nối, hoặc chạy **Generate Bitstream → Export Hardware (Include bitstream)** để xuất lại tệp `.xsa`.

### Cách 3: Chạy mô phỏng XSim cho nhân lõi `hamming_core`
1. Tạo dự án mô phỏng VHDL trong Vivado, thêm 2 tệp: `ip_repo/hamming_ip_1_0/hdl/hamming_core.vhd` (Design Source) và `sim/tb_hamming_ip.vhd` (Simulation Source).
2. Chạy **Run Behavioral Simulation**, sau đó gõ `run all` trong **Tcl Console** để xác nhận kết quả `PASS: 912 kiem tra, 0 loi`.

---

## 6. Video chạy thực tế trên kit Arty A7-35T

- **Link video demo:** [TKHTN-Phạm Ngọc Thiện - Google Drive](https://drive.google.com/drive/u/0/folders/1sxbOTDLgW-hNFDsxNY8FI6oCTEEUbih9)

**Nội dung trình bày trong video:**
- **Nạp hệ thống & kết nối UART:** Nạp tệp phần cứng kèm bitstream (`design_1_wrapper.xsa`) và chương trình C (`helloworld.c`) từ Vitis 2024.1 lên bo mạch Digilent Arty A7-35T, mở Serial Monitor ở tốc độ `115200` baud (`8N1`).
- **Tự kiểm vét cạn lúc khởi động:** MicroBlaze tự động duyệt qua toàn bộ `16` mẫu dữ liệu 4 bit (`0000`–`1111`) để đối chiếu bộ mã hóa với bảng chuẩn `GOLDEN` và kiểm tra đủ `16 × 8 = 128` trường hợp giải mã (0 lỗi và 7 vị trí lỗi đơn bit) thông qua 4 thanh ghi AXI4-Lite → hiển thị kết quả `Auto-test: 144/144 PASS (0 FAIL)`.
- **Kiểm chứng tương tác trực tiếp bằng mã nhị phân:**
  - Người dùng nhập trực tiếp chuỗi 4 bit nhị phân `data_in` (ví dụ `1011`, `1101`) và chọn vị trí lỗi từ `0` đến `7` (`0` = không lỗi; `1..7` = chèn lỗi đơn bit vào từng vị trí của từ mã 7 bit, bao gồm cả 3 bit kiểm tra `p1, p2, p3` tại vị trí `1, 2, 4` và 4 bit dữ liệu `d1, d2, d3, d4` tại vị trí `3, 5, 6, 7`).
  - Lõi `hamming_ip` mã hóa ra `code_out` (đọc tại `0x08`), phần mềm XOR mặt nạ lật đúng 1 bit tạo `code_in` gửi xuống `0x04`, sau đó đọc thanh ghi `0x0C` (`REG_DEC_OUT`) và in ra đầy đủ 5 tín hiệu nhị phân: `code_out`, `code_in`, `err_flag` (`0`/`1`), `err_pos` (`000`–`111`, chỉ đúng vị trí bit bị lỗi) và `data_out` luôn khôi phục chính xác về đúng `data_in` ban đầu (`[OK]`).
