// Ilovani ishga tushiradi: yuklanish ekrani, Firebase kutubxonalari,
// so'ng Flutter.
//
// Alohida faylda turishining sababi - xavfsizlik siyosati
// (Content-Security-Policy, qarang: render.yaml) sahifa ichiga yozilgan
// skriptlarni taqiqlaydi. Shu sababdan Firebase ham shu yerda yuklanadi:
// FlutterFire uni o'zi yuklasa, sahifaga inline skript qo'shadi va
// brauzer uni to'sib qo'yadi. `window.firebase_core` tayyor tursa,
// FlutterFire hech narsa qo'shmaydi.

// MUHIM: bu versiya `firebase_core_web` paketidagi
// `supportedFirebaseJsSdkVersion` bilan bir xil bo'lishi shart. Firebase
// paketlari yangilanganda shu qator ham yangilanadi - mos kelmasa
// `flutter test` (test/web_config_test.dart) xato beradi.
const FIREBASE_JS_VERSION = '11.9.1';
const FIREBASE_BASE = `https://www.gstatic.com/firebasejs/${FIREBASE_JS_VERSION}`;

const splash = document.getElementById('splash');
const note = document.getElementById('splash-note');

function showNote(text) {
  if (!note) return;
  if (text) note.textContent = text;
  note.hidden = false;
}

// Flutter birinchi kadrni chizganda yuklanish ekrani silliq yo'qoladi.
window.addEventListener('flutter-first-frame', () => {
  if (!splash) return;
  splash.classList.add('hide');
  setTimeout(() => splash.remove(), 350);
}, { once: true });

// Internet sekin bo'lsa foydalanuvchi sababsiz kutib qolmasin.
const slowTimer = setTimeout(() => showNote(), 15000);

async function loadFirebase() {
  // Avval asosiy modul, keyin qolganlari: bir vaqtda yuklansa Safari'da
  // modul hali tayyor bo'lmasdan o'qilib, xato berishi mumkin.
  window.firebase_core = await import(`${FIREBASE_BASE}/firebase-app.js`);
  const [auth, database] = await Promise.all([
    import(`${FIREBASE_BASE}/firebase-auth.js`),
    import(`${FIREBASE_BASE}/firebase-database.js`),
  ]);
  window.firebase_auth = auth;
  window.firebase_database = database;
}

function loadFlutter() {
  const script = document.createElement('script');
  script.src = 'flutter_bootstrap.js';
  script.async = true;
  script.onerror = () => fail();
  document.body.appendChild(script);
}

function fail() {
  clearTimeout(slowTimer);
  const spinner = splash && splash.querySelector('.spinner');
  if (spinner) spinner.remove();
  showNote('Ilovani yuklab bo\'lmadi. Internet aloqasini tekshirib, ' +
      'sahifani yangilang.');
}

try {
  await loadFirebase();
  loadFlutter();
} catch (error) {
  console.error('Firebase kutubxonalarini yuklab bo\'lmadi:', error);
  fail();
}
