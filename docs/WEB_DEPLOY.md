# Abror | Mobile — web versiyani Render'ga o'rnatish

Web versiya telefondagi ilovaning aynan o'zi (bitta Flutter kodi), brauzer
uchun yig'ilgan. Server kodi yo'q: brauzer Firebase bilan to'g'ridan-to'g'ri
ishlaydi, ma'lumotni esa `database.rules.json` qoidalari himoya qiladi.
Shuning uchun sayt Render'da **statik sayt** sifatida turadi: bepul, uxlab
qolmaydi va CDN orqali tez ochiladi.

Manzil: **https://abror.uzafo.uz**

---

## 1. Kodni GitHub'ga joylash

Render saytni Git repozitoriydan yig'adi.

1. GitHub'da **yopiq (private)** repozitoriy oching, masalan `abror-mobile`.
2. Loyiha papkasida:

   ```bash
   git init
   git add .
   git commit -m "Abror | Mobile"
   git branch -M main
   git remote add origin https://github.com/<akkaunt>/abror-mobile.git
   git push -u origin main
   ```

`build/`, `.dart_tool/` kabi papkalar `.gitignore` orqali yuklanmaydi —
Render ularni o'zi yig'adi.

## 2. Render'da Blueprint

1. Render Dashboard → **New** → **Blueprint**.
2. GitHub repozitoriyni tanlang. Render `render.yaml` ni o'qib, `abror-mobile`
   nomli statik saytni ko'rsatadi → **Apply**.
3. Birinchi yig'ish ~8–12 daqiqa davom etadi (Flutter yuklab olinadi).
   Keyingilari tezroq.

`render.yaml` da hammasi tayyor: yig'ish buyrug'i, xavfsizlik sarlavhalari,
keshlash va domen.

## 3. Domenni ulash (abror.uzafo.uz)

1. Render'da saytning **Settings → Custom Domains** bo'limida
   `abror.uzafo.uz` turgan bo'ladi (Blueprint qo'shadi). Yonida Render
   ko'rsatadigan manzilni ko'chirib oling (odatda
   `abror-mobile.onrender.com`).
2. `uzafo.uz` domeni boshqariladigan joyda (DNS paneli) yozuv qo'shing:

   | Turi  | Nomi    | Qiymati                       |
   |-------|---------|-------------------------------|
   | CNAME | `abror` | `abror-mobile.onrender.com`   |

3. Render'da **Verify** ni bosing. HTTPS sertifikati avtomatik beriladi
   (bir necha daqiqadan bir soatgacha).

## 4. Firebase sozlamalari

1. **Authentication → Settings → Authorized domains** → **Add domain** →
   `abror.uzafo.uz`.
2. Agar Google Cloud Console'da web API kalitiga cheklov qo'yilgan bo'lsa
   (*APIs & Services → Credentials → Browser key*), **Website restrictions**
   ro'yxatiga `https://abror.uzafo.uz/*` ni qo'shing. Cheklov bo'lmasa —
   hech narsa qilish shart emas.
3. `database.rules.json` allaqachon e'lon qilingan bo'lishi kerak (telefon
   ilovasi bilan bir xil qoidalar).

## 5. Yangilash

`main` tarmog'iga `git push` qilinishi bilan Render saytni o'zi qayta
yig'adi. Foydalanuvchilar yangi versiyani sahifani keyingi ochishda oladi:
asosiy fayllar keshlanmaydi (`Cache-Control: no-cache`), shu sabab eski
versiya "qotib" qolmaydi.

## 6. iPhone va kompyuterda ishlatish

- **iPhone (Safari):** saytni oching → *Ulashish* → **Bosh ekranga
  qo'shish**. Ilova ikonka bilan, manzil satrisiz ochiladi.
- **Kompyuter (Chrome/Edge):** manzil satridagi *O'rnatish* belgisi orqali
  alohida oyna sifatida o'rnatish mumkin.
- **Boshqaruvchi** keng ekranda (1024 px dan) kompyuter ko'rinishida
  ishlaydi: chapda doimiy yon panel, bosh sahifa ikki ustunda, ro'yxatlar
  2–3 ustunda. Xodimlar ko'rinishi telefondagi kabi (o'rtada ustun).
- **Chek:** web versiyada chek brauzerning chop etish oynasi orqali
  chiqadi (Bluetooth'ga brauzer ulana olmaydi). Termoprinter kompyuterga
  o'rnatilgan bo'lsa, chop etish oynasida uni tanlang, qog'oz o'lchamini
  58 mm yoki 80 mm qilib, hoshiyalarni o'chiring.

## 7. Kompyuterda sinab ko'rish

```bash
flutter build web --release --no-web-resources-cdn
node tool/serve_web.mjs
```

So'ng brauzerda http://localhost:5599 — Render'dagi bilan **bir xil
xavfsizlik sarlavhalari** ostida ochiladi (`render.yaml` dan o'qiladi).

## Xavfsizlik

- **Content-Security-Policy:** sahifa faqat o'z fayllarini va Firebase /
  Google manzillarini ishlata oladi. Sahifa ichiga yozilgan skriptlar
  taqiqlangan, shu sabab Firebase `web/boot.js` orqali yuklanadi.
- **X-Frame-Options / frame-ancestors:** sayt boshqa sayt ichiga joylanmaydi.
- **HSTS:** faqat HTTPS.
- **noindex:** sayt qidiruv tizimlarida chiqmaydi (`robots.txt` ham).
- Firebase kalitlari sir emas (ular har qanday Firebase web ilovasida ochiq
  turadi). Ma'lumotni himoya qiluvchi narsa — baza qoidalari.

## Firebase paketlari yangilanganda

`web/boot.js` dagi `FIREBASE_JS_VERSION` `firebase_core_web` paketi kutgan
versiya bilan bir xil bo'lishi shart. Mos kelmasa:

- `flutter test` (`test/web_config_test.dart`) xato beradi;
- Render'dagi yig'ish `tool/check_web_config.dart` da to'xtaydi — buzuq
  sayt chiqib ketmaydi.

Xato matnida qaysi versiyani yozish kerakligi aytiladi.
