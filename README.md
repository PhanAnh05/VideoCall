# VideoCall cho Android

**Đồ án Lập trình ứng dụng di động · Phiên bản 1.1.0**

VideoCall cho phép người dùng Android gọi video **1–1** hoặc tạo **nhóm 3–4 người** qua mạng nội bộ (Wi-Fi LAN) hoặc qua Internet (máy chủ Java Spring Boot triển khai trên Render.com). Người dùng chỉ cần nhập tên hiển thị, kết nối cùng một máy chủ và gọi cho bạn bè đang trực tuyến.

[Triển khai online (Render.com)](#triển-khai-máy-chủ-online-miễn-phí-rendercom) · [Chạy cục bộ (LAN)](#chạy-cục-bộ-lan--build-apk-android) · [Kiểm thử](#kiểm-thử) · [Tải slide thuyết trình](ThuyetTrinh/VideoCall-Android.pptx)

## Giao diện và tính năng

| Kết nối máy chủ | Bạn bè trực tuyến | Chọn thành viên | Nhận lời mời |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/login.png" width="210" alt="Màn hình nhập tên và địa chỉ máy chủ"> | <img src="docs/images/online.png" width="210" alt="Danh sách bạn bè và nút Gọi Video"> | <img src="docs/images/group.png" width="210" alt="Chọn ba người để tạo cuộc gọi bốn thành viên"> | <img src="docs/images/invite.png" width="210" alt="Hộp thoại từ chối hoặc tham gia nhóm"> |

- **Gọi 1–1.** Nhấn **Gọi Video** cạnh tên một người. Người nhận có thể trả lời hoặc từ chối; máy chủ báo nếu người nhận đang bận.
- **Gọi nhóm 3–4 người.** Nhấn **Gọi nhóm**, chọn 2 hoặc 3 người rồi gửi lời mời. Người nhận có 60 giây để tham gia. Mỗi thành viên có ô video và trạng thái kết nối riêng (mô hình WebRTC mesh, tối đa 6 kết nối cho nhóm 4 người).
- **Điều khiển cuộc gọi.** Bật/tắt micro, camera, loa ngoài, đổi camera trước/sau và kết thúc cuộc gọi.
- **Quản lý phòng nhóm.** Khi người tạo nhóm rời đi, máy chủ hủy các lời mời đang chờ; những người đã tham gia vẫn tiếp tục trò chuyện nếu còn ít nhất hai người.

## Cấu trúc thư mục

```text
VideoCall/
├── VideoCallServer/          # Backend Signaling Server (Java 21 + Spring Boot + WebSocket)
├── video_call_flutter/       # Ứng dụng Android (Flutter / Dart + WebRTC)
├── docs/images/              # Ảnh minh họa giao diện
├── ThuyetTrinh/              # Slide thuyết trình đồ án
├── Dockerfile                # Đóng gói container chạy VideoCallServer
├── render.yaml               # Cấu hình Render Blueprint (Free tier)
├── StartJavaServer.bat       # Chạy nhanh server trên Windows khi thử mạng LAN
└── README.md
```

## Triển khai máy chủ online miễn phí (Render.com)

Kho mã nguồn đã cấu hình sẵn [Dockerfile](Dockerfile) và [render.yaml](render.yaml) để chạy máy chủ từ xa khi thuyết trình mà không cần bật server trên laptop:

1. Đăng nhập [Render Dashboard](https://dashboard.render.com/), chọn **New +** → **Web Service**.
2. Chọn repo `PhanAnh05/VideoCall` (hoặc dán `https://github.com/PhanAnh05/VideoCall` vào mục **Public Git Repository**).
3. Cấu hình:
   - **Region:** `Singapore (Southeast Asia)`
   - **Runtime:** `Docker`
   - **Instance Type:** `Free`
   - **Health Check Path:** `/healthz`
4. Sau khi deploy xong, Render cấp một URL HTTPS cố định (hiện đang chạy tại `https://videocall-jid4.onrender.com` và đã đặt sẵn làm địa chỉ mặc định trong app). Mặc định `VIDEO_CALL_CODE` để trống (mở công khai), nên các thành viên chỉ cần mở app, đặt tên hiển thị và **để trống ô Mã truy cập** để gọi 1–1 hoặc gọi nhóm ngay.
5. **Mẹo trước giờ thuyết trình:** Gói miễn phí của Render tự ngủ sau 15 phút không có truy cập; hãy mở `https://videocall-jid4.onrender.com/healthz` trước khoảng 1 phút cho đến khi hiện `{"status":"UP"}` để đánh thức server.
6. **Cấu hình TURN tùy chọn (nếu Wi-Fi trường hoặc 4G chặn WebRTC P2P trực tiếp):** Trong mục **Environment** của service trên Render, thêm `TURN_URLS`, `TURN_USERNAME`, `TURN_CREDENTIAL`. Ứng dụng sẽ tự động lấy cấu hình ICE từ `/api/ice`.

## Chạy cục bộ (LAN) & Build APK Android

### 1. Chạy máy chủ LAN (Windows)
Yêu cầu JDK 21 trở lên và Maven 3.9.x:

```powershell
.\StartJavaServer.bat
```

- Máy ảo Android trên cùng máy dùng địa chỉ `10.0.2.2:8080`.
- Điện thoại thật cùng Wi-Fi nhập IP LAN của máy tính kèm `:8080` (ví dụ `192.168.1.10:8080`) và để trống mã truy cập.

### 2. Chạy ứng dụng hoặc build APK (Flutter)

```powershell
Set-Location video_call_flutter
flutter pub get
flutter run
```

Build APK phát hành cho điện thoại Android **ARM64**:

```powershell
flutter build apk --release --split-per-abi --target-platform android-arm64
```

Tệp APK được tạo tại `video_call_flutter/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.

## Kiểm thử

```powershell
# Kiểm thử Backend Java
mvn -f VideoCallServer/pom.xml test

# Kiểm thử ứng dụng Flutter
Set-Location video_call_flutter
flutter pub get
flutter analyze
flutter test
```
