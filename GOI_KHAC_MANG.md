# Gọi video qua Wi-Fi và 4G/5G

## Gọi nhóm 3–4 người với bản 1.1.0

1. Mỗi người dùng điện thoại Android ARM64 cài [VideoCall-1.1.0-Nhom-arm64.apk](VideoCall-1.1.0-Nhom-arm64.apk). Có thể cài đè bản trước cùng chữ ký. Bản cũ vẫn gọi 1–1 nhưng không tham gia nhóm được.
2. Dùng chung địa chỉ HTTPS và mã trong `.run\KetNoi.txt` ở màn hình đăng nhập ứng dụng. Mỗi người đặt tên khác nhau. Chia sẻ riêng với người được mời. Khi chỉ thử chung Wi-Fi, nhập IP LAN của laptop kèm `:8080`, để trống mã. Máy ảo Android trên laptop dùng `10.0.2.2:8080` cho LAN.
3. Mọi người giữ ứng dụng mở. Một người bấm **Gọi nhóm**, chọn 2 hoặc 3 người rồi bấm **Gọi nhóm 3 người** hoặc **Gọi nhóm 4 người**. Người nhận bấm **Tham gia** và cấp quyền camera, micro trong vòng 60 giây. Nếu có người bận, chọn lại khi họ rảnh.
4. Mỗi cặp thử kết nối trực tiếp trước. Nếu sau khoảng 12 giây vẫn chưa kết nối và có TURN, ứng dụng thử lại với TURN miễn phí. Khi một ô báo lỗi, các cặp khác vẫn có thể nói chuyện. Nếu nhiều cặp đều cần TURN, hạn mức miễn phí có thể không đủ. Không có chuyển đổi sang dịch vụ có phí.
5. Kiểm tra trên từng máy. Nhóm 3 cần hiện 2/2 kết nối, nhóm 4 cần 3/3. Mỗi người lần lượt nói một số và giơ tay để mọi người còn lại xác nhận cả tiếng và hình chuyển động. Chỉ số kết nối riêng lẻ chưa chứng minh hình và tiếng hoạt động.
6. Bấm nút đỏ để rời nhóm. Khi người mời rời đi, các lời mời chưa trả lời bị hủy. Nếu còn ít nhất hai người đã tham gia thì họ vẫn gọi tiếp. Khi cần mời lại, kết thúc và tạo nhóm mới.

Các lệnh thử bằng tín hiệu tổng hợp trên laptop, không dùng webcam hay micro thật

```powershell
uv run --offline tools/verify_group.py --lan --size 3
uv run --offline tools/verify_group.py --lan --size 4
uv run --offline tools/verify_group.py --size 4 --relay
```

Lệnh cuối thử WSS và buộc một đầu của một cặp dùng TURN. Năm cặp khác dùng kết nối trực tiếp. Kết quả này không đại diện cho bốn máy ở bốn mạng khác nhau.

## Gọi từ máy ảo đến điện thoại của bạn ở xa

1. Giữ laptop kết nối Internet, không cho máy ngủ. Nếu máy ảo đã ở màn hình **Thiết bị đang trực tuyến**, giữ nguyên phiên đang chạy. Không mở lại `StartInternet.bat` và không dùng IP LAN cho cuộc gọi này.
2. Trên máy ảo, mở **… → Microphone → Enable Host Microphone Access** khi sẵn sàng nói. Nếu Windows hỏi quyền, cho phép Android Emulator dùng micro. [Hướng dẫn của Android](https://developer.android.com/studio/run/emulator-extended-controls). Máy ảo hiện dùng webcam laptop làm camera sau duy nhất. Đóng ứng dụng khác đang giữ webcam và mở nắp che nếu có.
3. Gửi riêng [APK ARM64](video_call_flutter/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk) cho người bạn dùng Android ARM64 từ Android 7.0. Gửi riêng địa chỉ HTTPS và mã của phiên hiện tại từ `.run\KetNoi.txt`. Không gửi thư mục dự án, nhật ký hay khóa TURN. Người nhận cài APK, nhập một tên khác, nhập đúng địa chỉ và mã, rồi bấm **Kết nối máy chủ**. Hai máy cần ở hai mạng khác nhau và cùng mở ứng dụng.
4. Khi thấy tên nhau, bên máy ảo nhấn **Gọi Video**. Bên điện thoại chọn **Trả lời**. Cấp quyền camera và micro trên cả hai khi được hỏi. Nếu vừa hiện yêu cầu cấp quyền mà cuộc gọi hết thời gian, thử gọi lại.
5. Xác nhận từng chiều trong khoảng 30 giây. Bạn giơ số ngón tay bất kỳ và đọc một số khác. Nhờ người kia nhắc lại cả hai rồi đổi vai. Chỉ tính đạt khi cả hai nhìn rõ chuyển động của đối phương và nghe đúng tiếng. Hình của mình ở góc màn hình, chuông gọi hoặc đồng hồ chạy chưa chứng minh được điều này.

Nếu một bên không nghe tiếng, kiểm tra quyền, nút tắt micro, loa và quyền micro máy chủ của máy ảo. Nếu thiếu hình, kiểm tra quyền camera và webcam. Nếu cả hai đã vào được danh sách nhưng cuộc gọi liên tục không kết nối, có thể đường truyền trực tiếp bị chặn. Khi chưa có TURN miễn phí phù hợp, dừng tại đây. Không đăng ký dịch vụ và không nhập thông tin thanh toán.

### Kiểm tra riêng trên laptop

Chạy `uv run --offline tools/verify_call.py` từ thư mục dự án để thử WSS và âm thanh, hình ảnh giả lập theo cả hai chiều. Thêm `--lan` để thử máy chủ nội bộ. Hai phiên thử tự ngắt sau khi hoàn tất. Kết quả chỉ áp dụng cho laptop, không xác nhận kết nối thực từ máy ảo đến điện thoại ở xa.

Để kiểm tra rstream, chạy `uv run --offline tools/verify_call.py --mode single` khi hai máy không gọi. Một đầu bắt buộc dùng TURN, đầu kia dùng STUN. Bài thử kiểm tra cả cặp ICE đã chọn và nội dung hình, tiếng ở mỗi chiều. Sau khi thử, chờ phiên kiểm tra ngắt trước khi gọi. `SKIP` nghĩa là chưa thử được. Các chế độ `relay` và `tls` yêu cầu hai lượt cấp phát đồng thời, có thể vượt hạn mức thử miễn phí. APK hiện tại tự chọn đường kết nối.

## Dùng bản đã biên dịch

1. Trên laptop, nếu đã có tệp `.run\KetNoi.txt` và phiên đang chạy, mở tệp để lấy địa chỉ và mã. Nếu chưa có phiên, nháy đúp **StartInternet.bat**, chờ tệp xuất hiện và giữ cửa sổ mở. Máy tính phải có Internet và không được chuyển sang chế độ ngủ.
2. Cài APK mới trên cả hai thiết bị. Các bản APK nằm ở `video_call_flutter\build\app\outputs\flutter-apk\`. Dùng bản ARM64 trên điện thoại ARM64. Dùng `app-debug.apk` trên máy ảo x86_64 hoặc khi cần bản đa kiến trúc. Đây là các bản thử nghiệm ký bằng khóa debug.
3. Cho một điện thoại dùng Wi-Fi và tắt Wi-Fi trên điện thoại còn lại để dùng 4G/5G. Cả hai nhập **cùng địa chỉ HTTPS** và **cùng mã truy cập** trong tệp, đặt hai tên khác nhau rồi bấm **Kết nối máy chủ**. Chỉ sao chép phần sau nhãn, không thêm cổng 8080. Máy ảo cũng dùng địa chỉ HTTPS này khi thử với điện thoại.
4. Chọn người còn lại, nhấn **Gọi Video**, cho phép camera và micro, rồi chọn **Trả lời** trên máy nhận. Giữ ứng dụng mở trên cả hai máy.
5. Nháy đúp **StopInternet.bat** khi xong. Chờ vài giây để tệp thông tin phiên biến mất. Mỗi lần khởi động lại, gửi địa chỉ và mã mới cho người bạn muốn gọi.

Mã là mật khẩu chung của phiên. Bất kỳ ai có địa chỉ và mã đều có thể tham gia, xem tên trực tuyến và gọi. Chỉ chia sẻ riêng với người cần gọi. Không chia sẻ cả thư mục `.run`. Ứng dụng chỉ lưu lại tên và địa chỉ. Mã phải nhập lại khi đăng nhập.

## Nếu kết nối gặp vấn đề

| Dấu hiệu | Cách xử lý |
| --- | --- |
| Không thấy tệp thông tin phiên | Kiểm tra `.run\internet.log` và `.run\tunnel.log`. Cần Java 21 trở lên, cổng 18080 còn trống và mạng cho phép cloudflared kết nối. |
| Đăng nhập thất bại | Dùng đúng địa chỉ và mã của phiên hiện tại. Mở địa chỉ trong trình duyệt sẽ nhận HTTP 401 vì trình duyệt không gửi mã. |
| Hai máy không thấy nhau | Kiểm tra cả hai dùng cùng đường hầm. Máy chủ LAN cổng 8080 và máy chủ Internet cổng 18080 có danh sách người dùng riêng. |
| Thấy nhau, đổ chuông nhưng không có hình hoặc âm thanh | Kiểm tra quyền camera và micro, thử đổi mạng. Khi NAT hoặc tường lửa chặn WebRTC trực tiếp, cần TURN để chuyển tiếp. |

Đường hầm [Cloudflare Quick Tunnel](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/) chỉ phục vụ thử nghiệm. Nó chuyển tiếp HTTPS và WebSocket để hai máy tìm nhau và trao đổi thông tin kết nối. Mặc định WebRTC dùng STUN và truyền âm thanh, hình ảnh trực tiếp khi đường mạng cho phép. Máy chủ LAN vẫn hoạt động độc lập qua **StartJavaServer.bat**, dùng IP nội bộ và để trống mã.

## Cập nhật TURN miễn phí cho buổi thử

1. Mở [Free STUN/TURN Server của rstream](https://rstream.io/tools/turn-server). Bấm **Generate** rồi **Download**. Tệp có hiệu lực một giờ kể từ khi tạo. Không cần đăng ký tài khoản hay nhập thẻ.
2. Nháy đúp [UpdateFreeTurn.bat](UpdateFreeTurn.bat) và chọn tệp `turn-credentials.json` vừa tải. Cũng có thể kéo tệp JSON thả lên tệp BAT. Cửa sổ sẽ báo giờ hết hạn theo giờ trên laptop. Chỉ giữ tệp JSON trên laptop, không gửi cho bạn mình.
3. Kết thúc cuộc gọi cũ nếu đang thử rồi gọi lại. Không cần khởi động lại máy chủ, đổi mã hay cài lại APK khi chỉ cập nhật TURN. Hai thiết bị dùng phiên Internet có mã để nhận cấu hình mới. Máy chủ LAN vẫn dùng đường trực tiếp.

Máy chủ đọc `.run\rstream-turn.json` ở đầu mỗi cuộc gọi. Khi thiếu tệp, tệp không hợp lệ hoặc chỉ còn dưới 30 giây, máy chủ chỉ cấp STUN. Tệp mới không thay đổi cuộc gọi đang diễn ra. Gói miễn phí chỉ dùng đánh giá ngắn, có giới hạn băng thông và số lượt cấp phát. Không dùng cho vận hành thường xuyên. Khi hết hạn mức, dừng thử. Không có cơ chế chuyển sang gói trả phí.

## Biên dịch lại khi sửa mã nguồn

Dừng phiên Internet trước khi đóng gói lại tệp JAR. Trên máy hiện tại, chạy ở thư mục gốc bằng PowerShell.

```powershell
.\.run\apache-maven-3.9.11\bin\mvn.cmd -f VideoCallServer\pom.xml package
Set-Location video_call_flutter
flutter pub get
flutter test
flutter build apk --debug
flutter build apk --release --split-per-abi --target-platform android-arm64
```

Trên máy mới có thể thay đường dẫn Maven bằng `mvn` nếu đã cài Maven. Tệp khởi chạy sẽ tải cloudflared cho Windows x64 và kiểm tra SHA-256 khi chưa có công cụ trong `.run`.
