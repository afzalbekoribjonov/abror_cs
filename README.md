# Abror | Mobile

Abror gilam yuvish korxonasi uchun buyurtmalarni boshqarish ilovasi
(Flutter + Firebase Realtime Database).

Bitta kod — ikki platforma:

- **Android ilova** — APK, Telegram orqali tarqatiladi:
  `flutter build apk --release --target-platform android-arm,android-arm64,android-x64`
- **Web versiya** (iPhone va kompyuter uchun) — https://abror.uzafo.uz,
  Render'da statik sayt. O'rnatish: [docs/WEB_DEPLOY.md](docs/WEB_DEPLOY.md)

Boshqaruvchi kompyuterda (1024 px dan keng ekran) desktop ko'rinishida
ishlaydi: doimiy yon panel, ko'p ustunli bosh sahifa va ro'yxatlar.

## Tekshiruv

```bash
flutter analyze
flutter test
flutter test tool/      # ekranlarning namuna rasmlari: build/preview/
```
