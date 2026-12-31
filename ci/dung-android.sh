#!/usr/bin/env bash
# Dựng thư mục android/ từ mẫu Flutter rồi chép phần riêng của MyMy đè lên.
set -e
flutter create --no-pub --platforms android --org vn.mymy --project-name mymy "$RUNNER_TEMP/mymy"
cp -r "$RUNNER_TEMP/mymy/android" android
cp -r android_them/app/. android/app/
cat android_them/them.gradle.kts >> android/app/build.gradle.kts
