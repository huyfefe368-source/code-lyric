# Code Lyrics

App tạo video lyrics kiểu code-typing (giống video mẫu): ném file nhạc vào,
app nhận diện lyrics ngay trên máy, biến thành pseudocode, gõ từng ký tự theo
nhịp hát trên nền đen, rồi export MP4 dọc.

Chạy local 100% trên máy, không cần server. Một codebase Flutter cho
iOS (bản chính), Android và Windows. Build bằng GitHub Actions.

## Cách dùng

1. Mở app, bấm **Chọn file nhạc** (mp3/wav/m4a...).
2. Bấm **Nhận diện lyrics** để Whisper nghe và lấy timing từng từ.
   Lần đầu cần mạng để tải model, các lần sau chạy offline.
   Nếu nghe sai, sửa trực tiếp trong ô lyrics.
   Hoặc dán lyrics tay (mỗi dòng một câu) rồi bấm **Tạo code**.
3. Chọn **Mẫu video lyric** và độ phân giải (720x1280 nhanh hơn, 1080x1920 nét hơn).
   Có sẵn 11 mẫu thuộc 8 kiểu: code gốc/neon, karaoke vàng/hồng, chữ to
   giữa màn hình (thường + gradient), phụ đề cổ điển, neon phát sáng,
   máy đánh chữ, xếp dòng mờ dần, nhịp đập theo từ.
4. Bấm phát để xem trước, sửa từng dòng code nếu muốn.
5. Bấm **Export video**, xong thì bấm **Chia sẻ video** để lưu/gửi.

## Build bằng GitHub Actions

1. Tạo repo GitHub mới, push toàn bộ thư mục project này lên nhánh
   `main` hoặc `master` — Actions tự build ngay khi push.
2. Muốn build lại thủ công: vào tab **Actions** → **Build Code Lyrics** →
   **Run workflow** (hoặc push tag dạng `v1.0.0`).
3. Tải artifact:
   - `code-lyrics-ios-unsigned-ipa` — file IPA cho iPhone.
   - `code-lyrics-android-apk` — file APK cho Android.
   - `code-lyrics-windows` — file zip cho Windows (giải nén, chạy `code_lyrics.exe`;
     cần cài ffmpeg và thêm vào PATH để export).

## Cài trên iPhone (TrollStore Lite, iOS 18.6.2 jailbreak Dopamine RootHide)

1. Tải file `code-lyrics-unsigned.ipa` từ artifact về iPhone.
2. Mở file bằng **TrollStore Lite** (Share → TrollStore Lite) và xác nhận cài.
3. App chạy khi jailbreak đang active. Reboot mà chưa jailbreak lại thì
   app chưa mở được, jailbreak lại là dùng tiếp.

Không cần Apple Developer account, không bị hết hạn 7 ngày như sideload thường.

## Cấu trúc chính

- `lib/main.dart` — giao diện: chọn nhạc, nhận diện, xem trước, export.
- `lib/lyrics_to_code.dart` — biến lyrics thành code + tô màu syntax.
- `lib/templates.dart` — 11 mẫu lyric (8 kiểu hiển thị) và hàm tính từ đang hát.
- `lib/lyric_painter.dart` — vẽ frame cho mọi mẫu, cache layout chữ để
  xem trước và export nhanh; dùng chung cho cả hai để hình khớp nhau.
- `lib/code_painter.dart` — vẽ riêng kiểu code-typing (typing, cursor đỏ,
  camera, glow) được `lyric_painter` gọi lại cho mẫu code.
- `lib/whisper_service.dart` — whisper.cpp on-device qua `whisper_ggml`,
  lấy timing từng từ; kèm căn lyrics tay khi cần.
- `lib/export_service.dart` — render frame và ghép nhạc.
  iOS dùng AVAssetWriter, Android dùng MediaCodec (đều encode phần cứng,
  bitrate 6 Mbps cho 720p và 12 Mbps cho 1080p), Windows dùng ffmpeg.
  Frame gửi dạng raw RGBA thay vì PNG để bỏ chi phí nén từng frame;
  xem trước giới hạn ~30fps và cache layout chữ để mượt và đỡ nóng máy.
- `ios/Runner/VideoExporter.swift`, `android/.../VideoExporter.kt` —
  encoder native phía sau MethodChannel `com.vortex.code_lyrics/export`.

## Giới hạn đã biết của MVP

- Whisper nghe nhạc hát sai nhiều hơn thoại: luôn kiểm tra và sửa lyrics
  trước khi export. Đoạn nhạc dài nên cắt điệp khúc trước khi đưa vào.
- Export trên điện thoại tốn thời gian và nóng máy: ưu tiên 720x1280,
  để màn hình sáng trong lúc export.
- Dòng cũ mờ dần bằng độ trong suốt, chưa blur thật như video mẫu.
- Font đang dùng monospace hệ thống. Muốn giống mẫu hơn, thả file
  JetBrains Mono TTF vào `assets/fonts/` và khai báo trong `pubspec.yaml`.
- Lần build CI đầu tiên có thể cần sửa lỗi native (Swift/Kotlin) nếu
  template Flutter thay đổi: xem log Actions và sửa theo lỗi cụ thể.
