# Hướng Dẫn Thuyết Trình: Hệ Thống Video Call Cơ Bản (Flutter Dart + Java BE)

Tài liệu này dùng để trình bày trước lớp môn Lập trình ứng dụng di động về các **package / module** và chức năng cốt lõi của phần mềm gọi Video 1-1 ở mức cơ bản (không E2EE, không Database, không Kotlin):
- **Mobile App (mở bằng Android Studio):** `video_call_flutter/` — **Flutter (ngôn ngữ Dart) + Android Host Java thuần (`MainActivity.java` + Groovy `.gradle`, 0 Kotlin)**.
- **Backend (`VideoCallServer/`):** **Java + Spring Boot + WebSocket (Maven, 0 Kotlin)**.

---

## 1. Kiến trúc tổng quan

| Thành phần | Công nghệ | Vai trò |
| :--- | :--- | :--- |
| **Backend (`VideoCallServer/`)** | **Java + Spring Boot + WebSocket** | Làm **Signaling Server** (máy chủ điều phối): quản lý danh sách thiết bị đang trực tuyến và chuyển tiếp tín hiệu gọi/ngắt máy/SDP/ICE giữa 2 điện thoại. |
| **Mobile Client (`video_call_flutter/`)** | **Flutter (Dart) + Java Android Host + WebRTC** | Ứng dụng di động mở bằng **Android Studio**: hiển thị giao diện, kết nối WebSocket với Backend Java, mở Camera/Micro và truyền hình ảnh/âm thanh trực tiếp ngang hàng (**P2P**) qua `flutter_webrtc`. |

> **Điểm nhấn khi thuyết trình:** Video Call không truyền hình ảnh đi vòng qua server Web mà chia làm 2 kênh:
> 1. **Kênh Signaling (WebSocket qua Java Backend):** Tìm người dùng online, gửi lời mời gọi, trao đổi thông số mạng (SDP & ICE Candidate).
> 2. **Kênh Media (WebRTC P2P):** Truyền luồng Video và Audio trực tiếp giữa 2 điện thoại theo thời gian thực.

---

## 2. Các Package & Class — Backend Java (`VideoCallServer/`)

Thư mục mã nguồn: `VideoCallServer/src/main/java/com/videocall/server/`

| Package | Class | Chức năng chính |
| :--- | :--- | :--- |
| `com.videocall.server` | `VideoCallServerApplication` | Khởi chạy Spring Boot Server (`main`), tự động quét và in địa chỉ **IP LAN** của laptop để nhập vào app. |
| `com.videocall.server.config` | `WebSocketConfig` | Mở endpoint `/ws/signaling`, cho phép mọi nguồn kết nối và nâng bộ đệm text lên `64KB` để truyền vừa gói SDP WebRTC. |
| `com.videocall.server.model` | `SignalType`, `SignalMessage`, `UserSession` | Mô hình hóa 11 loại bản tin JSON (`JOIN`, `JOIN_OK`, `ONLINE_USERS`, `CALL_REQUEST`, `CALL_ACCEPT`, `CALL_REJECT`, `OFFER`, `ANSWER`, `ICE_CANDIDATE`, `END_CALL`, `ERROR`) và thông tin phiên thiết bị. |
| `com.videocall.server.service` | `UserSessionService`, `CallSignalingService` | Lưu danh sách user online bằng `ConcurrentHashMap`, kiểm tra trùng tên, định tuyến lời mời gọi, báo bận, chuyển tiếp SDP/ICE và báo `END_CALL` nếu 1 bên mất mạng. |
| `com.videocall.server.websocket` | `SignalingWebSocketHandler` | Kế thừa `TextWebSocketHandler`, nhận JSON từ Flutter và chuyển sang `CallSignalingService` xử lý. |
| `com.videocall.server.controller` | `ServerStatusController` | REST API (`GET /api/status`, `GET /api/users`) phục vụ trang web theo dõi thiết bị online tại `http://localhost:8080`. |

---

## 3. Các Package & Thành phần — Mobile App (`video_call_flutter/`)

Thư mục mã nguồn Dart: `video_call_flutter/lib/` và phần Android Host Java: `video_call_flutter/android/`

| Thư mục / Package | File / Class | Chức năng chính |
| :--- | :--- | :--- |
| `lib/models/` | `signal_message.dart` (`SignalType`, `SignalMessage`) | Chuyển đổi qua lại giữa đối tượng Dart và JSON khớp 1-1 với Backend Java. |
| `lib/services/` | `signaling_service.dart` (`SignalingService`) | Kết nối `WebSocket` (`dart:io`) tới Java Server, đăng nhập `JOIN`, phát các stream sự kiện (`onlineUsersStream`, `incomingCallStream`, `offerStream`, `answerStream`, `iceCandidateStream`, `callEndedStream`). |
| `lib/services/` | `webrtc_service.dart` (`WebRtcService`) | Khởi tạo `RTCVideoRenderer` (local/remote), mở Camera/Micro (`getUserMedia`), tạo `RTCPeerConnection` với STUN server, tạo `Offer`/`Answer`, xử lý `RTCIceCandidate`, bật/tắt Mic, Camera, Đổi camera, Loa ngoài. |
| `lib/widgets/` | `call_control_bar.dart` (`CallControlBar`) | Thanh 5 nút điều khiển cuộc gọi (Mic, Camera, Đổi camera, Loa ngoài, Kết thúc). |
| `lib/screens/` | `login_screen.dart` (`LoginScreen`) | Màn hình 1: Nhập tên hiển thị và IP:Cổng của Backend Java (`10.0.2.2:8080` hoặc IP LAN). |
| `lib/screens/` | `user_list_screen.dart` (`UserListScreen`) | Màn hình 2: Hiển thị danh sách thiết bị khác đang online, xin quyền Camera/Micro (`permission_handler`), bấm **Gọi Video** hoặc hộp thoại **Trả lời / Từ chối**. |
| `lib/screens/` | `video_call_screen.dart` (`VideoCallScreen`) | Màn hình 3: Hiển thị video đối phương toàn màn hình, video bản thân thu nhỏ góc trên, bộ đếm thời gian và thanh điều khiển. |
| `lib/` | `main.dart` (`VideoCallFlutterApp`) | Khởi tạo ứng dụng Material 3 và tiêm `SignalingService`. |
| `android/.../MainActivity.java` | `MainActivity` (Java thuần) | Điểm khởi chạy phía Android bằng Java thuần (`FlutterActivity`), dùng Groovy Gradle (`build.gradle`, `settings.gradle`) — không chứa file Kotlin nào. |

---

## 4. Luồng hoạt động của một cuộc gọi Video Call

```text
Thiết bị A (Flutter)           Java Backend (WebSocket)           Thiết bị B (Flutter)
       |                                  |                                 |
       |--- JOIN ("SinhVien1") ---------->|                                 |
       |<-- JOIN_OK + ONLINE_USERS -------|<-- JOIN ("SinhVien2") ----------|
       |                                  |--- ONLINE_USERS --------------->|
       |                                  |                                 |
       |--- CALL_REQUEST (to: SV2) ------>|--- CALL_REQUEST (from: SV1) --->|
       |                                  |     [Hiện hộp thoại Trả lời]    |
       |<-- CALL_ACCEPT (from: SV2) ------|<-- CALL_ACCEPT (to: SV1) -------|
       |                                  |                                 |
       |=== Tạo WebRTC Offer (SDP) ======>|=== Chuyển tiếp OFFER ==========>|
       |<== Chuyển tiếp ANSWER ===========|<== Tạo WebRTC Answer (SDP) =====|
       |<== Trao đổi ICE_CANDIDATE ======>|<== Trao đổi ICE_CANDIDATE =====>|
       |                                  |                                 |
       |<============== TRUYỀN VIDEO / AUDIO TRỰC TIẾP (WebRTC P2P) =======>|
       |                                  |                                 |
       |--- END_CALL -------------------->|--- END_CALL ------------------->|
```

---

## 5. Hướng dẫn mở bằng Android Studio & Demo 2 thiết bị

**Gọi giữa Wi-Fi và 4G/5G** — Xem [hướng dẫn gọi khác mạng](GOI_KHAC_MANG.md). Chế độ này dùng `StartInternet.bat`, địa chỉ HTTPS và mã riêng. Các bước dùng IP nội bộ bên dưới vẫn áp dụng khi cả hai máy cùng mạng.

### Bước 1: Chạy Backend Java (`VideoCallServer`)
- Nháy đúp **`StartJavaServer.bat`** ở thư mục gốc `c:\Learn\VIDEOCALL\`.
- Quan sát log để lấy **IP LAN** của laptop (ví dụ `192.168.2.5:8080`), đồng thời có thể mở trình duyệt vào `http://localhost:8080` để chiếu bảng thiết bị online khi thuyết trình.

### Bước 2: Mở & chạy App Flutter trong Android Studio
1. Mở **Android Studio** → **Open** → chọn thư mục `c:\Learn\VIDEOCALL\video_call_flutter`.
2. Chọn máy ảo (**Android Emulator**) hoặc điện thoại thật đã bật USB Debugging → nhấn **Run (Shift + F10)**.
3. Hoặc build file cài đặt APK trực tiếp:
   ```powershell
   cd c:\Learn\VIDEOCALL\video_call_flutter
   flutter build apk --debug
   ```
   File APK nằm tại `video_call_flutter\build\app\outputs\flutter-apk\app-debug.apk`.

### Bước 3: Thử gọi Video giữa 2 thiết bị
- **2 điện thoại thật cùng Wi-Fi với Laptop:** Nhập tên khác nhau (vd `May1`, `May2`), ô Server nhập `<IP-LAN-Laptop>:8080`.
- **Android Emulator trên Laptop:** Giữ mặc định `10.0.2.2:8080`. Nếu dùng 1 máy ảo + 1 điện thoại thật cùng Wi-Fi, máy ảo nhập `10.0.2.2:8080` còn điện thoại thật nhập `<IP-LAN-Laptop>:8080`.


---

## 6. Gợi ý dàn ý chia Slide PowerPoint (10 Slide)

Bạn có thể copy trực tiếp bố cục và gạch đầu dòng dưới đây vào từng slide:

### Slide 1: Trang bìa
- **Tiêu đề:** Xây Dựng Ứng Dụng Gọi Video 1-1 Cơ Bản (Flutter & Java Backend)
- **Môn học:** Lập trình ứng dụng di động
- **Công nghệ chính:** Flutter (Dart) + Android Java Host (`MainActivity.java`) + Java Spring Boot WebSocket + WebRTC
- *Ghi chú nói:* Giới thiệu ngắn gọn mục tiêu bài thuyết trình là trình bày kiến trúc các package và luồng hoạt động cơ bản của một cuộc gọi video giữa 2 thiết bị qua mạng.

### Slide 2: Mục tiêu & Phạm vi phiên bản cơ bản
- **Mục tiêu:**
  - Hiểu cách chia trách nhiệm giữa **Signaling Server (Java)** và **Media P2P (WebRTC)**.
  - Xây dựng ứng dụng Android bằng **Flutter (Dart + Java Host, không dùng Kotlin)** có thể đăng nhập tên, xem danh sách trực tuyến và gọi video 1-1.
- **Phạm vi:** Tập trung vào luồng gọi video cốt lõi (chưa tích hợp Database, đăng ký OTP hay mã hóa đầu cuối nâng cao).
- *Ghi chú nói:* Nhấn mạnh nhóm chọn giữ hệ thống gọn nhẹ để làm rõ phần kiến trúc mạng, WebSocket và WebRTC trước lớp.

### Slide 3: Kiến trúc tổng quan (Mô hình 2 kênh)
- **Kênh 1 — Signaling (WebSocket qua `VideoCallServer`):**
  - Thiết bị đăng ký tên (`JOIN`), nhận danh sách online (`ONLINE_USERS`), gửi/nhận lời mời gọi và trao đổi thông số kết nối (`OFFER`, `ANSWER`, `ICE_CANDIDATE`).
- **Kênh 2 — Media Streaming (WebRTC P2P):**
  - Hai điện thoại truyền trực tiếp Camera và Micro với nhau, không đi qua server Java để giảm độ trễ.
- *(Chèn sơ đồ ở Mục 4 vào slide này)*

### Slide 4: Cấu trúc Package — Backend Java (`VideoCallServer`)
- `com.videocall.server` (`VideoCallServerApplication`): Khởi động Spring Boot và in IP LAN ra màn hình.
- `com.videocall.server.config` (`WebSocketConfig`): Cấu hình endpoint `/ws/signaling` và buffer `64KB`.
- `com.videocall.server.model` (`SignalType`, `SignalMessage`, `UserSession`): Định nghĩa bản tin JSON và phiên thiết bị.
- `com.videocall.server.service` (`UserSessionService`, `CallSignalingService`): Quản lý danh sách online (`ConcurrentHashMap`) và định tuyến tín hiệu cuộc gọi.
- `com.videocall.server.websocket` (`SignalingWebSocketHandler`): Nhận/trả JSON trên kết nối WebSocket.
- `com.videocall.server.controller` (`ServerStatusController`): Cung cấp API `/api/status`, `/api/users` cho dashboard web.

### Slide 5: Cấu trúc Package — Mobile App (`video_call_flutter`)
- `lib/models/` (`signal_message.dart`): Ánh xạ JSON ↔ Object Dart (`SignalType`, `SignalMessage`).
- `lib/services/` (`signaling_service.dart`, `webrtc_service.dart`): Tách riêng lớp giao tiếp WebSocket và lớp xử lý Camera/Micro/WebRTC.
- `lib/screens/` (`login_screen.dart`, `user_list_screen.dart`, `video_call_screen.dart`): 3 màn hình chính của ứng dụng.
- `lib/widgets/` (`call_control_bar.dart`): Tái sử dụng thanh 5 nút điều khiển cuộc gọi.
- `android/` (`MainActivity.java`, `build.gradle`, `settings.gradle`): Phần Android Host viết bằng Java thuần và Groovy Gradle, **không có file Kotlin nào trong mã nguồn dự án**.

### Slide 6: Giao thức bản tin & Luồng bắt tay WebRTC
- **Nhóm bản tin phòng & danh sách:** `JOIN`, `JOIN_OK`, `ONLINE_USERS`, `ERROR`.
- **Nhóm bản tin cuộc gọi:** `CALL_REQUEST`, `CALL_ACCEPT`, `CALL_REJECT`, `END_CALL`.
- **Nhóm bản tin bắt tay WebRTC:** `OFFER` (SDP người gọi), `ANSWER` (SDP người nghe), `ICE_CANDIDATE` (địa chỉ mạng IP/Port tìm được qua STUN).
- *Ghi chú nói:* Giải thích ngắn gọn: 2 máy phải trao đổi SDP (khả năng giải mã video/audio) và ICE Candidate (đường đi mạng) qua Backend Java trước khi thấy hình của nhau.

### Slide 7: Các chức năng chính trên 3 màn hình
- **Màn hình 1 (`LoginScreen`):** Nhập tên hiển thị + IP:Cổng máy chủ (`10.0.2.2:8080` hoặc IP LAN), tự lưu bằng `SharedPreferences`.
- **Màn hình 2 (`UserListScreen`):** Cập nhật danh sách thiết bị đang online theo thời gian thực, kiểm tra quyền Camera/Micro (`permission_handler`), bấm **Gọi Video** hoặc nhận hộp thoại **Trả lời / Từ chối**.
- **Màn hình 3 (`VideoCallScreen` + `CallControlBar`):** Video đối phương toàn màn hình, video bản thân PiP góc trên, đồng hồ đếm thời gian gọi, và 5 nút: Tắt/bật Mic, Tắt/bật Camera, Đổi camera trước/sau, Loa ngoài, Kết thúc.

### Slide 8: Demo thực tế trước lớp
- **Bước 1:** Chạy `StartJavaServer.bat` → chiếu Dashboard `http://localhost:8080` lên màn hình để thấy danh sách thiết bị online nhảy realtime.
- **Bước 2:** Mở app trên 2 máy (2 điện thoại cùng Wi-Fi hoặc Emulator + điện thoại) → đăng nhập 2 tên khác nhau.
- **Bước 3:** Thực hiện gọi video, test tắt Mic / đổi Camera / Loa ngoài / Kết thúc cuộc gọi.

### Slide 9: Hạn chế bản cơ bản & Hướng phát triển
- **Hạn chế hiện tại:**
  - Chỉ dùng STUN (`stun.l.google.com:19302`), nên hoạt động tốt nhất trên cùng Wi-Fi/LAN hoặc mạng dễ xuyên NAT; nếu 2 máy chạy 4G/5G có firewall chặt có thể cần thêm **TURN Server**.
  - Danh sách người dùng lưu trên RAM (`ConcurrentHashMap`), chưa lưu lịch sử cuộc gọi vào Database.
- **Hướng phát triển:** Bổ sung TURN server (`coturn`), lưu tài khoản & lịch sử vào SQL, gọi nhóm nhiều người (SFU) và mã hóa tin nhắn.

### Slide 10: Tổng kết & Hỏi đáp (Q&A)
- Tóm tắt lại mô hình **Flutter (Dart + Android Java) + Backend Java (Spring Boot WebSocket) + WebRTC P2P**.
- Cảm ơn thầy/cô và các bạn đã lắng nghe — Mời đặt câu hỏi.

---

## 7. Bộ câu hỏi vấn đáp thường gặp (Q&A) & Gợi ý trả lời

### Câu 1: Tại sao phải dùng cả Backend Java (WebSocket) lẫn WebRTC? Sao không gửi video thẳng qua Spring Boot?
- **Trả lời:** Vì Spring Boot WebSocket chỉ phù hợp truyền dữ liệu văn bản nhẹ (JSON điều khiển). Nếu gửi luồng video/âm thanh độ phân giải cao đi vòng qua server trung tâm sẽ gây trễ (lag) và quá tải băng thông. Do đó Backend Java chỉ làm **Signaling Server** để hai máy kết nối với nhau, sau đó **WebRTC** sẽ truyền hình ảnh/âm thanh **trực tiếp P2P** giữa 2 điện thoại.

### Câu 2: `OFFER`, `ANSWER` (SDP) và `ICE_CANDIDATE` trong code dùng để làm gì?
- **Trả lời:**
  - **SDP (`OFFER` / `ANSWER`):** Là bản mô tả thông số đa phương tiện (codec video/audio hỗ trợ, độ phân giải, thông tin phiên) mà hai máy thỏa thuận với nhau trước khi truyền media.
  - **`ICE_CANDIDATE`:** Là các cặp địa chỉ IP và cổng mạng tiềm năng (LAN hoặc IP public từ STUN) giúp WebRTC tìm ra đường truyền tốt nhất nối 2 thiết bị lại với nhau.

### Câu 3: STUN Server (`stun.l.google.com:19302`) có vai trò gì? Nếu 2 máy khác mạng hoàn toàn (4G/5G) thì sao?
- **Trả lời:** Điện thoại thường nằm sau bộ định tuyến (NAT) nên chỉ biết IP nội bộ (như `192.168.x.x`). **STUN server** giúp điện thoại hỏi xem "IP public và port bên ngoài của mình là gì" để gửi cho đối phương qua `ICE_CANDIDATE`. Trong trường hợp 2 mạng 4G/5G có NAT đối xứng (Symmetric NAT) chặn kết nối trực tiếp, hệ thống thực tế sẽ cần triển khai thêm **TURN server** để chuyển tiếp gói tin media.

### Câu 4: Tại sao trong `WebSocketConfig` ở Backend Java lại phải cấu hình `setMaxTextMessageBufferSize(65536)`?
- **Trả lời:** Vì kích thước bộ đệm WebSocket mặc định của Tomcat là `8KB`, trong khi một gói **SDP (`OFFER` / `ANSWER`)** của WebRTC chứa nhiều thông tin codec nên thường dài hơn `8KB`. Nếu không nâng lên `64KB` (`65536` bytes), kết nối WebSocket sẽ bị ngắt với mã lỗi `1009 (Message Too Big)` ngay khi gọi.

### Câu 5: Tại sao `UserSessionService` dùng `ConcurrentHashMap` thay vì `HashMap` thông thường?
- **Trả lời:** Vì nhiều thiết bị kết nối WebSocket đồng thời trên các luồng (thread) khác nhau của server. Nếu dùng `HashMap` thường sẽ dễ xảy ra lỗi xung đột dữ liệu hoặc `ConcurrentModificationException` khi vừa thêm/xóa user vừa duyệt danh sách phát `ONLINE_USERS`. `ConcurrentHashMap` đảm bảo an toàn đa luồng (`thread-safe`) và cho phép `putIfAbsent` để chặn trùng tên người dùng chính xác.

### Câu 6: Tại sao trên Flutter chỉ gửi `CALL_ACCEPT` sau khi `VideoCallScreen` khởi tạo xong `WebRtcService`?
- **Trả lời:** Vì ngay khi bên gọi nhận được `CALL_ACCEPT`, bên gọi sẽ tạo và gửi gói `OFFER` qua WebSocket. Nếu bên nhận bấm "Trả lời" ở `UserListScreen` mà gửi `CALL_ACCEPT` ngay lập tức trước khi mở `VideoCallScreen` và khởi tạo `RTCPeerConnection`, gói `OFFER` có thể đến sớm và bị rơi mất. Việc đợi `init()` xong mới gửi `CALL_ACCEPT` giúp tránh hoàn toàn lỗi race condition này.

### Câu 7: Nếu một bên đang gọi mà bất ngờ tắt app hoặc rớt mạng thì bên còn lại xử lý thế nào?
- **Trả lời:** Trên Backend Java, khi socket đóng đột ngột, `SignalingWebSocketHandler.afterConnectionClosed` sẽ gọi `CallSignalingService.handleDisconnect`. Nhờ trường `activePeer` lưu trong `UserSession`, server biết user đó đang gọi với ai, tự động xóa `activePeer` và gửi bản tin `END_CALL` (kèm thông báo `"Đối phương đã ngắt kết nối."`) cho máy còn lại để thoát màn hình cuộc gọi, đồng thời cập nhật lại `ONLINE_USERS`.

### Câu 8: Tại sao máy ảo Android nhập địa chỉ `10.0.2.2:8080`, còn điện thoại thật lại nhập IP LAN của laptop?
- **Trả lời:** Trên Android Emulator, `localhost` (`127.0.0.1`) trỏ vào chính máy ảo đó, còn `10.0.2.2` là địa chỉ alias đặc biệt của Android Emulator dùng để trỏ ra `localhost` của máy tính đang chạy server. Với điện thoại thật cùng Wi-Fi, điện thoại phải kết nối qua IP mạng LAN nội bộ của laptop (ví dụ `192.168.x.x:8080`).

### Câu 9: Project này có dùng Kotlin ở đâu không?
- **Trả lời:** Toàn bộ mã nguồn do nhóm viết đều **không dùng Kotlin**: Backend viết 100% bằng **Java (Spring Boot + Maven)**, phần giao diện và logic di động viết bằng **Dart (Flutter)**, phần Android Host dùng **`MainActivity.java`** và cấu hình Gradle viết bằng **Groovy (`.gradle`)** — kiểm tra toàn bộ dự án `VideoCallServer/` và `video_call_flutter/` có **0 file `.kt` và 0 file `.kts`**. *(Lưu ý thêm: ở lớp thư viện bên thứ ba tải từ pub.dev, plugin `flutter_webrtc` có chứa cấu hình Kotlin nội bộ của thư viện đó khi Gradle đóng gói).*
