# LeoBuddy Flutter 客户端

LeoBuddy 的 Web、Android 与 iOS 共用客户端。本阶段仅包含全局 Material 3 Token、Riverpod 导航状态与宽窄屏壳层。

## 运行

需要 Flutter 3.24+ / Dart 3.5+。

```sh
flutter pub get
flutter run -d chrome
```

Android 与 iOS 可分别通过已连接设备运行；iOS 构建需要 macOS 和 Xcode。

## 验证

```sh
flutter analyze
flutter test
```

Inter 字体位于 `assets/fonts/`，其 SIL Open Font License 一并保留。
