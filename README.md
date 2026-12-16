# VideoCall cho Android

**Đồ án Lập trình ứng dụng di động · Phiên bản 1.1.0**

VideoCall cho phép người dùng Android gọi video **1–1** hoặc tạo **nhóm 3–4 người**. Người dùng chọn tên hiển thị, kết nối với cùng một máy chủ và gọi cho bạn bè đang trực tuyến. Ứng dụng hỗ trợ cả mạng Wi-Fi nội bộ và kết nối qua Internet, chẳng hạn khi một người dùng Wi-Fi và người kia dùng 4G/5G.

[Chạy thử](#chạy-thử-trên-windows) · [Kiến trúc](#kiến-trúc-hệ-thống) · [Kiểm thử](#kiểm-thử) · [Tải slide thuyết trình](ThuyetTrinh/VideoCall-Android.pptx)

## Giao diện và tính năng

| Kết nối máy chủ | Bạn bè trực tuyến | Chọn thành viên | Nhận lời mời |
| :---: | :---: | :---: | :---: |
| <img src="docs/images/login.png" width="210" alt="Màn hình nhập tên và địa chỉ máy chủ LAN"> | <img src="docs/images/online.png" width="210" alt="Danh sách bạn bè và nút Gọi Video"> | <img src="docs/images/group.png" width="210" alt="Chọn ba người để tạo cuộc gọi bốn thành viên"> | <img src="docs/images/invite.png" width="210" alt="Hộp thoại từ chối hoặc tham gia nhóm"> |

*Ảnh dựng từ giao diện Flutter của dự án với dữ liệu mẫu.*

- **Gọi 1–1.** Nhấn **Gọi Video** cạnh tên một người. Người nhận có thể trả lời hoặc từ chối. Máy chủ báo nếu người nhận đang bận.
- **Gọi nhóm.** Nhấn **Gọi nhóm**, chọn 2 hoặc 3 người rồi gửi lời mời. Người nhận có 60 giây để tham gia. Mỗi thành viên có một ô video và trạng thái kết nối riêng.
- **Điều khiển cuộc gọi.** Bật hoặc tắt micro, camera và loa ngoài, chuyển giữa camera trước và sau, hoặc nhấn nút đỏ để rời cuộc gọi.
- **Quản lý thành viên.** Khi người tạo nhóm rời đi, máy chủ hủy các lời mời đang chờ. Những người đã tham gia vẫn có thể trò chuyện nếu còn ít nhất hai người.

## Chạy thử trên Windows

### 1. Chuẩn bị môi trường

| Thành phần | Yêu cầu |
| --- | --- |
| Máy chủ | JDK 21 trở lên và Maven 3.9.x. Đặt `JAVA_HOME` và thêm `mvn` vào `PATH`. |
| Ứng dụng | Flutter kèm Dart `^3.14.0`, Android SDK Platform 37. Dự án đã chạy với Flutter 3.50.1. |
| Thiết bị | Android 7.0 trở lên (API 24). Cần 2 thiết bị để thử gọi 1–1, có thể dùng máy ảo Android làm một đầu cuộc gọi. |
| Chế độ Internet | Windows x64, PowerShell và kết nối Internet. Script tự tải và kiểm tra `cloudflared` nếu máy chưa có. |

Mở PowerShell, tải mã nguồn và kiểm tra các công cụ.

```powershell
git clone https://github.com/PhanAnh05/VideoCall.git
Set-Location VideoCall
java -version
mvn -version
flutter doctor
```

### 2. Chọn một chế độ máy chủ

Chạy lệnh tương ứng **từ thư mục gốc của kho**. Giữ máy chủ hoạt động trong suốt buổi thử.

| Chế độ | Lệnh khởi động | Địa chỉ nhập trong ứng dụng | Mã truy cập |
| --- | --- | --- | --- |
| Cùng Wi-Fi | `.\StartJavaServer.bat` | IP nội bộ của máy chủ kèm cổng `8080`, ví dụ `192.168.1.10:8080` | Để trống |
| Khác mạng | `.\StartInternet.bat` | Địa chỉ HTTPS trong `.run\KetNoi.txt` | Nhập mã của cùng phiên |

- **Máy ảo Android** trên máy chạy server dùng `10.0.2.2:8080` ở chế độ LAN. Ở chế độ Internet, máy ảo và điện thoại đều dùng địa chỉ HTTPS.
- **Hai chế độ có danh sách người dùng riêng.** Nếu một máy vào LAN và máy kia vào Internet, hai bên sẽ không thấy nhau.
- **Phiên Internet** chạy máy chủ tại `127.0.0.1:18080` và mở đường hầm Cloudflare tạm thời. Dùng `.\StopInternet.bat` để dừng. Mỗi phiên mới có địa chỉ và mã mới. Nếu đã sửa backend, dừng phiên và chạy `mvn -f VideoCallServer/pom.xml package` để cập nhật tệp JAR trước khi khởi động lại.

> **Giữ kín thông tin phiên.** Chỉ gửi địa chỉ và mã cho người được mời. Không đưa thư mục `.run/`, tệp cấu hình TURN hay nhật ký phiên lên GitHub. Chỉ dùng chế độ LAN không có mã trên mạng tin cậy.

### Triển khai máy chủ online miễn phí (Render.com) cho buổi thuyết trình

Kho mã nguồn đã kèm sẵn [Dockerfile](Dockerfile) và [render.yaml](render.yaml) để đưa máy chủ Java Spring Boot lên Render (gói Free, không cần thẻ) và gọi video từ xa mà không phải bật máy chủ trên laptop:

1. Đăng nhập [Render](https://dashboard.render.com/), chọn **New +** → **Blueprint**, chọn repository `PhanAnh05/VideoCall` và nhấn **Apply**.
2. Sau khi deploy xong, Render cấp một địa chỉ HTTPS cố định (ví dụ `https://videocall-server.onrender.com`). Cấu hình mặc định mở công khai (`VIDEO_CALL_CODE=""`), nên mọi người chỉ cần nhập địa chỉ HTTPS đó, đặt tên hiển thị và **để trống ô Mã truy cập** để gọi 1–1 hoặc gọi nhóm ngay.
3. **Mẹo trước giờ thuyết trình:** Gói miễn phí của Render sẽ ngủ sau 15 phút không có truy cập; hãy mở `https://<ten-dich-vu>.onrender.com/healthz` trên trình duyệt khoảng 1 phút trước khi trình bày để đánh thức máy chủ (hoặc chờ 30–50 giây ở lần kết nối đầu tiên trong app).
4. **Cấu hình TURN tùy chọn (nếu Wi-Fi trường hoặc 4G chặn kết nối P2P trực tiếp):** Trong mục **Environment** của service trên Render, điền thêm `TURN_URLS` (các URL `turn:`/`turns:` cách nhau bởi dấu phẩy), `TURN_USERNAME` và `TURN_CREDENTIAL` (ví dụ từ dịch vụ TURN miễn phí như Metered Open Relay). App sẽ tự động lấy cấu hình ICE từ `/api/ice`.

### 3. Chạy ứng dụng Android

Mở cửa sổ PowerShell thứ hai tại thư mục gốc. Khởi động máy ảo hoặc kết nối điện thoại đã bật gỡ lỗi USB.

```powershell
Set-Location video_call_flutter
flutter pub get
flutter devices
flutter run
```

Để tạo APK thử nghiệm cho điện thoại **ARM64**, chạy lệnh sau trong `video_call_flutter`.

```powershell
flutter build apk --release --split-per-abi --target-platform android-arm64
```

Flutter tạo tệp `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`. Bản dựng hiện dùng khóa ký debug để phục vụ đồ án. Kho mã nguồn không kèm APK.

### 4. Thực hiện cuộc gọi

1. Mở ứng dụng trên các máy, đặt tên khác nhau và nhấn **Kết nối máy chủ**.
2. Chọn **Gọi Video** hoặc **Gọi nhóm**. Với nhóm, tất cả thành viên cần dùng bản hỗ trợ gọi nhóm từ 1.1.0.
3. Cấp quyền camera và micro khi ứng dụng yêu cầu. Người nhận nhấn **Trả lời** hoặc **Tham gia**.
4. Lần lượt giơ tay và đọc một số để những người còn lại xác nhận cả chuyển động và âm thanh. Kiểm tra từng chiều, kể cả khi màn hình đã báo kết nối.

## Kiến trúc hệ thống

Ứng dụng tách việc **điều phối cuộc gọi** khỏi việc **truyền hình và tiếng**. Vì vậy, hai máy có thể thấy nhau trực tuyến và đổ chuông ngay cả khi WebRTC chưa tìm được đường truyền.

| Thành phần | Vai trò |
| --- | --- |
| [Ứng dụng Flutter và Dart](video_call_flutter/lib/) | Hiển thị giao diện, xin quyền, quản lý camera, micro và các kết nối WebRTC. |
| [Java Spring Boot và WebSocket](VideoCallServer/src/main/java/com/videocall/server/service/) | Quản lý phiên trực tuyến, kiểm tra trạng thái bận, điều phối phòng và chuyển tiếp thông tin thiết lập kết nối SDP/ICE. |
| [Cloudflare Quick Tunnel](StartInternet.ps1) | Cho phép thiết bị ngoài mạng LAN truy cập máy chủ trên laptop qua HTTPS và WebSocket bảo mật (WSS). |
| [WebRTC, STUN và TURN](video_call_flutter/lib/services/group_link.dart) | WebRTC tìm đường kết nối giữa các thiết bị với sự hỗ trợ của STUN. TURN chuyển tiếp dữ liệu khi cần và khi còn hạn mức. |

### Vì sao giới hạn nhóm ở 4 người?

Ứng dụng dùng mô hình **mesh**. Mỗi cặp người tham gia có một kết nối WebRTC hai chiều. Nhóm `n` người cần `n × (n − 1) / 2` kết nối. Nhóm 3 người cần 3 kết nối, còn nhóm 4 người cần 6 kết nối. Mỗi thiết bị trong nhóm 4 người phải gửi và nhận dữ liệu với 3 thiết bị khác.

[Máy chủ giới hạn phòng ở 4 thành viên](VideoCallServer/src/main/java/com/videocall/server/service/GroupRooms.java) để hạn chế tải trên thiết bị và đường truyền. Mỗi cặp thử kết nối trực tiếp trước. Nếu sau khoảng 12 giây vẫn chưa kết nối và có cấu hình TURN hợp lệ, ứng dụng thử lại với TURN cho cặp đó.

### TURN miễn phí cho buổi thử

Phiên Internet có thể dùng thông tin TURN tạm thời của rstream. Chạy `.\UpdateFreeTurn.bat` trên máy chủ và chọn tệp JSON vừa tải theo [hướng dẫn cập nhật TURN](GOI_KHAC_MANG.md#cập-nhật-turn-miễn-phí-cho-buổi-thử). Kết thúc cuộc gọi cũ và gọi lại để nhận cấu hình mới. Không cần cài lại APK.

Nếu tệp thiếu, không hợp lệ hoặc chỉ còn tối đa 30 giây hiệu lực, máy chủ chỉ cấp STUN. Hạn mức TURN miễn phí có thể không đủ khi nhiều cặp cần chuyển tiếp cùng lúc.

## Kiểm thử

### Kết quả đã ghi nhận

| Tình huống | Môi trường | Kết quả |
| --- | --- | --- |
| 1–1 khác mạng | Máy ảo Android và điện thoại Android ở xa | Hai bên xác nhận có hình và tiếng. |
| Nhóm 3 người | 3 máy khách mô phỏng trên cùng laptop, qua LAN | Cả 3 cặp đều nhận đúng âm thanh và hình ảnh chuyển động ở cả hai chiều. |
| Nhóm 4 người | 4 máy khách mô phỏng trên cùng laptop, thử qua LAN và WSS | Cả 6 cặp đều có hình và tiếng hai chiều. Trong lần thử WSS, 1 cặp dùng TURN và 5 cặp kết nối trực tiếp. |

**Phần cần kiểm chứng tiếp** là cuộc gọi nhóm giữa 3–4 thiết bị trên các mạng thực tế khác nhau. Các bài mô phỏng trên laptop chưa xác nhận trường hợp này.

### Chạy lại các bài kiểm tra

Từ thư mục gốc, chạy kiểm thử backend và Flutter.

```powershell
mvn -f VideoCallServer/pom.xml test
Push-Location video_call_flutter
flutter pub get
flutter analyze
flutter test
Pop-Location
```

Các bài thử WebRTC trong [tools/](tools/) cần `uv` và Python 3.11 trở lên. Chúng tạo âm thanh và hình ảnh tổng hợp, không cần dùng camera hay micro thật. Lần chạy đầu có thể cần tải thư viện.

```powershell
# Khi máy chủ LAN đang chạy
uv run tools/verify_call.py --lan
uv run tools/verify_group.py --lan --size 3
uv run tools/verify_group.py --lan --size 4

# Khi phiên Internet đang chạy và có TURN hợp lệ
uv run tools/verify_group.py --size 4 --relay
```

## Xử lý sự cố

| Hiện tượng | Cách kiểm tra |
| --- | --- |
| Trình duyệt báo HTTP 401 | Máy chủ Internet yêu cầu mã. Nhập địa chỉ HTTPS và mã vào hai ô tương ứng trong ứng dụng. |
| Hai máy không thấy nhau | Kiểm tra tên hiển thị, chế độ máy chủ và địa chỉ của phiên hiện tại. |
| Có chuông nhưng thiếu hình hoặc tiếng | Kiểm tra quyền camera và micro, nút tắt tiếng và cấu hình TURN. Với máy ảo, kiểm tra thêm quyền dùng micro của máy tính. |
| Một người không thể tham gia nhóm | Kiểm tra phiên bản ứng dụng, trạng thái bận và thời hạn 60 giây của lời mời. |

Xem thêm [hướng dẫn thử giữa Wi-Fi và 4G/5G](GOI_KHAC_MANG.md) và [slide báo cáo đồ án](ThuyetTrinh/VideoCall-Android.pptx).
