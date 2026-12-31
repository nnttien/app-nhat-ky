#!/usr/bin/env bash
# Chạy app trên máy ảo, rồi soi file video app đã lưu vào thư viện.
set -e
flutter test integration_test/may_that_test.dart -d emulator-5554
adb pull /sdcard/Movies/MyMy video-thu
f=$(ls video-thu/*.mp4 | head -1)
info=$(ffprobe -v error -count_frames -select_streams v -show_entries stream=codec_name,width,height,nb_read_frames,duration -of csv=p=0 "$f")
echo "video: $info"
# 2 giây mở đầu + 2 ảnh x 2 giây, 24 hình mỗi giây = 144 hình.
echo "$info" | grep -q '^h264,720,1280,.*144' || { echo "Error: video sai: $info"; exit 1; }
