# MyMy

Nhật ký ảnh theo ngày cho Android, viết bằng Flutter. Dữ liệu chỉ nằm trên máy.

- `lib/`: mã nguồn app.
- `android_them/`: phần Android riêng của MyMy (quyền, biểu tượng, tạo video, ZIP). GitHub dựng thư mục `android/` từ mẫu Flutter rồi chép phần này đè lên.
- `.github/workflows/apk.yml`: mỗi lần đẩy code lên nhánh `main`, GitHub build và phát hành `MyMy.apk` ở mục Releases.

Cần hai secret: `MYMY_KEYSTORE_BASE64` và `MYMY_KEY_PASSWORD`. Mất khóa ký thì không cài đè bản mới được, chỉ có thể gỡ rồi cài lại (nhớ sao lưu ZIP trước).
