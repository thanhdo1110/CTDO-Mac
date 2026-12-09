<div align="center">

<img src="Resources/ctdo_logo.png" width="96" height="96" alt="Logo CTDO" />

# CTDO

**Một ứng dụng thanh menu thuần Swift/AppKit thay thế 6 phần mềm chạy nền trên macOS.**  
Phát triển bởi **CTDOTEAM** · Dev by **[dothanh1110](https://github.com/thanhdo1110)**

<p>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-0f172a?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Apple_Silicon-Native_arm64-0d9488?style=flat-square" alt="Apple Silicon" />
  <img src="https://img.shields.io/badge/CPU_khi_nghỉ-0.0%25-059669?style=flat-square" alt="Idle CPU 0.0%" />
  <img src="https://img.shields.io/badge/RAM-~17_MB-0284c7?style=flat-square" alt="RAM ~17 MB" />
  <img src="https://img.shields.io/badge/Ngôn_ngữ-EN_%7C_VI_%7C_中文-1e293b?style=flat-square" alt="EN VI ZH" />
</p>

<p>
  <a href="README.md">English</a> &nbsp;·&nbsp;
  <strong>Tiếng Việt</strong> &nbsp;·&nbsp;
  <a href="README.zh.md">简体中文</a>
</p>

<br />

<img src="Resources/cover.jpg" width="100%" alt="Ảnh bìa CTDO" />

</div>

---

Cài rời từng app cho chỉnh độ sáng màn ngoài, khóa sạc pin, chuyển cửa sổ Alt+Tab, lịch sử Clipboard, chia cửa sổ và dọn rác thường ngốn 600 MB–1.2 GB RAM và đánh thức CPU liên tục.

**CTDO** gom toàn bộ vào một tiến trình menu-bar thuần Swift & AppKit. Khi đóng bảng điều khiển và các cửa sổ HUD, toàn bộ cây SwiftUI và bộ đệm ảnh được giải phóng ngay — giữ mức tiêu thụ thực tế chỉ **~17 MB `phys_footprint`** và **0.0% CPU khi nghỉ**.

<p align="center">
  <img src="docs/screenshots/hero-overview.png" width="100%" alt="Giao diện chính CTDO: Màn hình, Pin & Phần cứng SMC, Phím tắt" />
</p>

---

## Tính năng chính

### Quản lý Clipboard + Quick Look gốc của macOS
Ưu tiên tốc độ thao tác thực tế. Nội dung vừa sao chép được đồng bộ ngay lập tức (bắt sự kiện `⌘C`/`⌘X` + kiểm tra `changeCount`) và luôn đẩy lên vị trí `#1` (các mục đã ghim nằm riêng trên thanh ghim 1-click phía trên, không bao giờ che mất nội dung vừa copy).

- **Hiện ngay tại con trỏ chuột**: mặc định bật popup sát ngay vị trí con trỏ chuột (tự kẹp an toàn trên mọi góc và đa màn hình), hoặc chuyển sang **Giữa màn hình** / **Nhớ vị trí kéo**.
- **Bảng cài đặt riêng trong HUD (`⌘,` hoặc `⚙️`)**: chuyển nhanh **2 cột có Xem trước** (`680×470`) ↔ **1 cột nhỏ gọn** (`410×470`), bấm 1 lần dán trực tiếp hoặc chỉ sao chép, đẩy mục vừa dán lên `#1` (MRU), mặc định dán chữ thuần, âm thanh phản hồi, tự xóa lịch sử cũ và tự bỏ qua mật khẩu (`Concealed` / `Transient` từ 1Password, Bitwarden, Keychain).
- **Quick Look gốc macOS (`Space` hoặc `⌘Y`)**: hiển thị ảnh thu nhỏ ở danh sách trái và xem trước trực tiếp bên phải cho **mọi định dạng macOS hỗ trợ** — JPEG, PNG, HEIC, WEBP, GIF, SVG, RAW, PSD, PDF (kèm số trang), video MP4/MOV, âm thanh MP3/M4A, tài liệu Office/iWork, mã nguồn (đọc & bôi đen trực tiếp), mô hình 3D USDZ, file ZIP và thư mục. Nhấn `Space` hoặc `⌘Y` để mở cửa sổ `QLPreviewView` phóng to, cuộn trang/phát video và nhấn `↑`/`↓` duyệt từng mục giống hệt Finder.

<p align="center">
  <img src="docs/screenshots/clipboard-quicklook.png" width="100%" alt="Clipboard HUD với Quick Look gốc macOS và Cài đặt riêng" />
</p>

---

### Chuyển cửa sổ AltTab dạng lưới
Thay thế trình chuyển app mặc định bằng danh sách từng cửa sổ độc lập theo đúng thứ tự Z-order MRU của WindowServer.

- **Lưới tự co giãn, không mất hàng trên**: 1–5 cửa sổ nằm gọn trên 1 hàng ngang; tối đa 24 cửa sổ hiển thị cùng lúc dạng 6×4 không cần cuộn. Khi vượt 24 cửa sổ, cuộn khóa theo từng hàng để hàng trên không bao giờ bị đẩy khuất sớm.
- **Mở nhanh tức thì**: quét cửa sổ các ứng dụng song song (`DispatchQueue.concurrentPerform`) kết hợp gom thuộc tính `AXUIElementCopyMultipleAttributeValues`, nhanh hơn ~6 lần so với quét tuần tự.
- **Điều khiển bàn phím đầy đủ**: `⌘Tab` / `⌥Tab` chuyển tiếp, `↑↓←→` duyệt lưới, `1–9` chọn tức thì, `W` đóng cửa sổ, `M` thu nhỏ, `H` ẩn app, `Q` thoát app, `Esc` hoặc bấm ra ngoài để hủy. Thao tác bấm-thả nhanh chuyển ngay không chớp HUD.

<p align="center">
  <img src="docs/screenshots/alttab-switcher.png" width="100%" alt="AltTab chuyển cửa sổ dạng lưới của CTDO" />
</p>

---

### Màn hình, Pin SMC & Phần cứng
- **Màn hình**: chỉnh độ sáng màn tích hợp và màn ngoài DDC/CI (`F1`/`F2` theo màn hình có con trỏ chuột), đổi độ phân giải / HiDPI / tần số quét (`60 Hz`, `120 Hz` ProMotion, `144 Hz`) cho từng màn, tạo **Màn hình ảo (Virtual Display)** gồm cả tỉ lệ siêu rộng `21:9`. Phím khẩn cấp `⌃⌥⌘1` bật lại màn hình chính khi lỡ tắt toàn bộ màn thật.
- **Pin & Nguồn SMC**: khóa sạc phần cứng **70% / 80% / 90%** (chạy điện AC trực tiếp chống chai pin), sạc đầy 100% tạm thời, hiệu chuẩn pin 3 bước, **Sleep Guard** (ngắt Bluetooth khi ngủ & báo cáo tụt pin khi mở máy) và cảnh báo pin nóng.
- **Nhiệt độ, Quạt & Hệ thống**: đọc cảm biến CPU/GPU/NAND trên Apple Silicon, điều chỉnh quạt thủ công, đóng băng ứng dụng ăn CPU (`SIGSTOP`, tự rã đông khi thoát), đo tốc độ chép file thực tế, cắt & di chuyển tệp Finder (`⌘X` → `⌘V`), chụp ảnh màn hình kèm vẽ/chữ Tiếng Việt/che mờ pixel, ngăn kéo Menu Bar và dọn dẹp hệ thống.

---

### Hỗ trợ 3 ngôn ngữ gốc — EN · VI · 简体中文
Chuyển đổi tức thì giữa **Tiếng Việt**, **English** và **简体中文** ngay trên nút góc trên mà không cần khởi động lại ứng dụng.

<p align="center">
  <img src="docs/screenshots/trilingual-showcase.png" width="100%" alt="Giao diện 3 ngôn ngữ: English, Tiếng Việt, 简体中文" />
</p>

---

## Bảng phím tắt mặc định

Mọi phím tắt toàn cục đều có thể đổi, tắt hoặc khôi phục mặc định trong **Phím tắt → Tùy chỉnh...**.

| Chức năng | Phím tắt mặc định |
| :--- | :--- |
| Chuyển cửa sổ (AltTab) | `⌘Tab` / `⌥Tab` (`⇧` đi ngược) |
| Thao tác trong AltTab | `↑↓←→` · `1–9` · `W` đóng · `M` thu nhỏ · `H` ẩn · `Q` thoát |
| Mở Clipboard HUD | `⌘⇧V` |
| Quick Look / Cài đặt Clipboard | `Space` / `⌘Y` (Quick Look) · `⌘,` (Cài đặt) · `1–9` (Dán nhanh) |
| Dán chữ thuần / Ghim / Xóa | `⇧↵` · `⌥P` · `⌥⌫` · `Tab` (đổi bộ lọc) |
| Chia cửa sổ & Phóng to | `⌃⌥←` `⌃⌥→` `⌃⌥↑` `⌃⌥↓` · `⌃⌥↵` · `⌃⌥⌫` (khôi phục) |
| Đưa cửa sổ sang màn khác | `⌥⌘←` / `⌥⌘→` |
| Chụp màn hình & Chú thích | `⌘⇧1` / `F4` |
| Ngăn kéo Menu Bar | `⌥⌘B` |
| Cắt & Dán tệp trong Finder | `⌘X` → `⌘V` |
| Cứu hộ bật lại màn hình chính | `⌃⌥⌘1` |

---

## Tài nguyên đo thực tế

Đo trực tiếp trên Apple Silicon (bản Release `/Applications/CTDO.app`):

| Thông số | Kết quả đo thực tế |
| :--- | :--- |
| CPU ở trạng thái nghỉ (`top -l 5 -s 1`) | **`0.0%`** (`0` idle wakeups) |
| RAM (`footprint` / Activity Monitor) | **`17 MB`** `phys_footprint` |
| Kiểm thử tự động (`swift test`) | **57/57 tests pass** (6 suites), 0 cảnh báo biên dịch |
| Thư viện ngoài | 0 dependency — thuần Swift, AppKit, SwiftUI, IOKit, CoreGraphics, Quartz, QuickLookThumbnailing |

---

## Build & Cài đặt từ mã nguồn

**Yêu cầu:** macOS 14.0+ và Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/thanhdo1110/CTDO-Mac.git
cd CTDO-Mac

# Khuyên chạy 1 lần: tạo chứng chỉ tự ký cục bộ để macOS giữ nguyên quyền
# Trợ năng & Ghi màn hình sau mỗi lần build lại
./scripts/setup-signing-identity.sh

# Build Release, ký app, tạo gói .zip/.dmg, cài vào /Applications/CTDO.app và mở ngay
./build.sh
```

Chạy bộ test:

```bash
swift test
```

> **Quyền hệ thống:** Cấp quyền **Trợ năng (Accessibility)** (cho phím tắt, AltTab, chia cửa sổ, Finder `⌘X→⌘V`) và **Ghi màn hình (Screen Recording)** (cho ảnh xem trước AltTab & chụp màn hình) tại **Cài đặt hệ thống → Quyền riêng tư & Bảo mật**.

---

<p align="center">
  <img src="docs/screenshots/about-ctdo.png" width="88%" alt="Nhận diện CTDO ở Dark & Light Mode" />
</p>

## Tác giả & Giấy phép

Phát triển bởi **CTDOTEAM** — **[dothanh1110](https://github.com/thanhdo1110)**.  
Phát hành theo giấy phép [GNU General Public License v3.0](LICENSE).
