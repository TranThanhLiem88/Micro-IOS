# MicroCAD Free cho iOS (Không cần đăng nhập / Không cần kích hoạt)

Gói dự án này bao gồm **cả 2 phiên bản** đầy đủ tính năng (Vẽ CAD 2D, Cắt Trim, Nối Extend, Bắt điểm OSNAP, Đo khoảng cách/diện tích, Chuyển đổi tọa độ VN-2000 ↔ WGS-84, Quản lý Layer & Dự án, Xuất DXF và Xuất ảnh PNG):

1. **`PWA_WebApp_iPhone/`** — Dùng ngay trên iPhone qua Safari (*Thêm vào màn hình chính*), chạy ngoại tuyến, không cần máy Mac hay gia hạn chứng chỉ 7 ngày.
2. **`iOS_Native_Project/`** — Ứng dụng gốc SwiftUI cho iOS 17+ kèm quy trình GitHub Actions tự động đóng gói tệp `.ipa`.

---

## Cách 1: Cài nhanh bản Web App (PWA) ra màn hình chính iPhone (Khuyên dùng)

1. Tạo một kho lưu trữ (Repository) mới trên GitHub và tải toàn bộ các tệp sau khi giải nén vào đó.
2. Vào **Settings → Pages → Source: GitHub Actions**.
3. Sau khoảng 30 giây, GitHub sẽ cấp đường dẫn dạng `https://<tên-tài-khoản>.github.io/<tên-repo>/`.
4. Mở đường dẫn bằng **Safari trên iPhone**, nhấn nút **Chia sẻ (Share)** → **Thêm vào MH chính (Add to Home Screen)**.
5. Biểu tượng **MicroCAD** sẽ xuất hiện như ứng dụng iOS bình thường và hoạt động ngoại tuyến hoàn toàn.

---

## Cách 2: Đóng gói thành tệp `.ipa` gốc cho iOS bằng GitHub Actions (Không cần máy Mac)

1. Đẩy toàn bộ thư mục sau khi giải nén lên GitHub (thư mục `.github/workflows/` đã được đặt sẵn ở gốc).
2. Vào tab **Actions** trên GitHub → chọn workflow **Build iOS IPA (MicroCAD Free)** → nhấn **Run workflow**.
3. Sau khoảng 2–3 phút, tải tệp **`MicroCADFree-iOS-IPA`** (chứa `MicroCADFree-iOS.ipa`) ở mục **Artifacts**.
4. Cài `.ipa` lên iPhone bằng **Sideloadly**, **AltStore**, hoặc **TrollStore**.

> Nếu bạn có máy Mac cài Xcode 15+: mở Terminal trong thư mục `iOS_Native_Project`, chạy `brew install xcodegen && xcodegen generate`, sau đó mở `MicroCADFree.xcodeproj` bằng Xcode và nhấn Run lên iPhone.
