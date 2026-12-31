// Oyunun tarayıcı tarafı: hesap, bulut kaydı ve reklam. Godot tarafı: platform.gd
{
const ayar = window.OYUN_AYAR || {}, reklam = ayar.reklam || {};
const $ = id => document.getElementById(id);
let bildir = () => {};
const yolla = (tur, veri = '') => bildir(tur, String(veri));

// ---------- hesap ----------
let auth = null, db = null, A = null, F = null, uid = null, sonKayit = '';

const HATA = {
  'auth/invalid-email': 'E-posta adresi geçerli değil.',
  'auth/missing-password': 'Parolanı yaz.',
  'auth/weak-password': 'Parola en az 6 karakter olmalı.',
  'auth/email-already-in-use': 'Bu e-postayla bir hesap var. Giriş yapmayı dene.',
  'auth/invalid-credential': 'E-posta veya parola yanlış.',
  'auth/wrong-password': 'E-posta veya parola yanlış.',
  'auth/user-not-found': 'E-posta veya parola yanlış.',
  'auth/too-many-requests': 'Çok fazla deneme oldu. Biraz sonra tekrar dene.',
  'auth/network-request-failed': 'İnternet bağlantısı kurulamadı.',
  'auth/popup-blocked': 'Tarayıcı giriş penceresini engelledi. Açılır pencereye izin ver.',
  'auth/operation-not-allowed': 'Bu giriş yöntemi Firebase konsolunda açılmamış.',
  'auth/unauthorized-domain': 'Bu adres Firebase konsolunda yetkili alan adlarına eklenmemiş.',
};
const SESSIZ = ['auth/popup-closed-by-user', 'auth/cancelled-popup-request'];

async function hesapBaslat() {
  let cfg = ayar.firebase;
  if (!cfg) {
    try {
      const r = await fetch('/__/firebase/init.json');
      if (r.ok && (r.headers.get('content-type') || '').includes('json')) cfg = await r.json();
    } catch (e) { /* Firebase Hosting dışında bu adres yoktur */ }
  }
  if (!cfg || !cfg.apiKey) return yolla('account', 'off');
  try {
    const App = await import('./vendor/firebase-app.js');
    [A, F] = await Promise.all([import('./vendor/firebase-auth.js'), import('./vendor/firebase-firestore-lite.js')]);
    const app = App.initializeApp(cfg);
    auth = A.getAuth(app);
    auth.languageCode = 'tr';
    db = F.getFirestore(app);
    if (ayar.emulator) { // yalnız geliştirme: firebase emulators:start
      A.connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
      F.connectFirestoreEmulator(db, '127.0.0.1', 8080);
    }
    A.onAuthStateChanged(auth, oturumDegisti);
  } catch (e) {
    console.error('Hesap açılamadı', e);
    yolla('account', 'off');
  }
}

async function oturumDegisti(u) {
  uid = u ? u.uid : null;
  sonKayit = '';
  goster(u);
  yolla('account', u ? (u.displayName || u.email || 'Oyuncu') : '');
  if (!u) return;
  try {
    const d = await F.getDoc(kayitYeri());
    if (uid === u.uid) yolla('cloud', d.exists() ? d.data().progress : '{}');
  } catch (e) {
    console.error('Kayıt okunamadı', e);
    mesaj('Giriş yapıldı ama kayıtların alınamadı. İlerlemen bu cihazda duruyor.');
  }
}

const kayitYeri = () => F.doc(db, 'users', uid);

async function kaydet(json) {
  if (!uid || json === sonKayit) return;
  sonKayit = json;
  try {
    await F.setDoc(kayitYeri(), { progress: json, updated: F.serverTimestamp() });
  } catch (e) {
    sonKayit = '';
    console.error('Kayıt gönderilemedi', e);
  }
}

function goster(u) {
  $('h-giris').hidden = !!u;
  $('h-hesap').hidden = !u;
  $('h-baslik').textContent = u ? 'Hesabım' : 'Giriş yap';
  $('h-kim').textContent = u ? (u.email || u.displayName || '') : '';
  $('h-parola').value = $('h-onay').value = '';
  $('h-sil-kutu').hidden = true;
  mesaj('');
}
const mesaj = t => { $('h-mesaj').textContent = t; };

let mesgul = false;
async function dene(is, tamam) {
  if (mesgul) return;
  mesgul = true;
  mesaj('Bir saniye');
  try {
    await is();
    mesaj(tamam || '');
  } catch (e) {
    mesaj(SESSIZ.includes(e.code) ? '' : HATA[e.code] || 'Olmadı, tekrar dene. (' + (e.code || e.message) + ')');
  } finally { mesgul = false; }
}
const parolaliMi = () => auth.currentUser.providerData.some(p => p.providerId === 'password');

function hesapDugmeleri() {
  const eposta = () => $('h-eposta').value.trim(), parola = () => $('h-parola').value;
  $('h-google').onclick = () => dene(() => A.signInWithPopup(auth, new A.GoogleAuthProvider()));
  $('h-giris').onsubmit = e => { e.preventDefault(); dene(() => A.signInWithEmailAndPassword(auth, eposta(), parola())); };
  $('h-yeni').onclick = () => dene(() => A.createUserWithEmailAndPassword(auth, eposta(), parola()));
  $('h-unuttum').onclick = () => dene(async () => {
    if (!eposta()) throw { code: 'auth/invalid-email' };
    await A.sendPasswordResetEmail(auth, eposta());
  }, 'Bu adrese ait bir hesap varsa parola yenileme bağlantısı gönderildi.');
  $('h-cikis').onclick = () => dene(() => A.signOut(auth));
  $('h-sil').onclick = () => { $('h-sil-kutu').hidden = false; $('h-onay').hidden = !parolaliMi(); mesaj(''); };
  $('h-vazgec').onclick = () => { $('h-sil-kutu').hidden = true; mesaj(''); };
  // Firebase silmeden önce yeni giriş ister. Kimlik doğrulanmadan kayıt silinmez.
  $('h-evet-sil').onclick = () => dene(async () => {
    const u = auth.currentUser;
    if (parolaliMi()) await A.reauthenticateWithCredential(u, A.EmailAuthProvider.credential(u.email, $('h-onay').value));
    else await A.reauthenticateWithPopup(u, new A.GoogleAuthProvider());
    await F.deleteDoc(kayitYeri());
    await A.deleteUser(u);
  }, 'Hesabın ve buluttaki kayıtların silindi.');
  $('h-kapat').onclick = () => $('hesap').close();
  $('hesap').onclick = e => { if (e.target === $('hesap')) $('hesap').close(); };
  $('hesap').onclose = $('bilgi').onclose = () => $('canvas').focus();
  $('b-kapat').onclick = () => $('bilgi').close();
  $('bilgi').onclick = e => { if (e.target === $('bilgi')) $('bilgi').close(); };
}

// ---------- reklam ----------
// İki sağlayıcı, aynı iki işlev: odul(hazir, izlendi, bitti) ve ara(bitti).
const sus = v => yolla('ad', v ? 1 : 0);

const denemeReklam = {
  goster(sonuc, odullu) {
    const k = $('reklam'), dugme = $('r-kapat');
    let kalan = 3;
    sus(true);
    k.hidden = false;
    $('r-metin').textContent = odullu ? 'Bitince ödülünü alacaksın.' : 'Birazdan oyuna döneceksin.';
    const yaz = () => { dugme.disabled = kalan > 0; dugme.textContent = kalan > 0 ? kalan + ' saniye' : 'Oyuna dön'; };
    yaz();
    const t = setInterval(() => { kalan--; yaz(); if (kalan <= 0) clearInterval(t); }, 1000);
    dugme.onclick = () => { k.hidden = true; sonuc(); sus(false); };
  },
  odul(hazir, izlendi, bitti) { hazir(() => this.goster(() => { izlendi(); bitti(); }, true)); },
  ara(bitti) { this.goster(bitti, false); },
};

const googleReklam = {
  hazir: false,
  baslat() {
    window.adsbygoogle = window.adsbygoogle || [];
    this.cagir = o => window.adsbygoogle.push(o);
    const s = document.createElement('script');
    s.async = true;
    s.crossOrigin = 'anonymous';
    if (reklam.test) s.dataset.adbreakTest = 'on';
    s.src = 'https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=' + encodeURIComponent(reklam.yayinci);
    document.head.append(s);
    this.cagir({ preloadAdBreaks: 'on', sound: 'on', onReady: () => { this.hazir = true; } });
    return this;
  },
  odul(hazir, izlendi, bitti) {
    if (!this.hazir) return;
    this.cagir({ type: 'reward', name: 'ek-can', beforeReward: hazir, beforeAd: () => sus(true), afterAd: () => sus(false), adDismissed() {}, adViewed: izlendi, adBreakDone: bitti });
  },
  // Reklam engelleyici varsa betik hiç yüklenmez; oyun beklemeden sürer.
  ara(bitti) {
    if (!this.hazir) return bitti();
    this.cagir({ type: 'next', name: 'harita-arasi', beforeAd: () => sus(true), afterAd: () => sus(false), adBreakDone: bitti });
  },
};

let saglayici = null, goster_ = null, sira = 0;
const deneme = reklam.deneme || new URLSearchParams(location.search).has('deneme');
if (deneme) saglayici = denemeReklam;
else if (reklam.yayinci) saglayici = googleReklam.baslat();

// Banner yalnız menüde ve ekranın altında boş yer varsa görünür; düğmelerin üstüne binmez.
let bannerDolu = false;
function bannerGoster(acik) {
  const b = $('banner');
  if (!deneme && !(reklam.yayinci && reklam.banner)) return;
  b.hidden = !acik;
  if (!acik || bannerDolu) return;
  bannerDolu = true;
  if (deneme) { b.textContent = 'Deneme banner alanı'; return; }
  const i = document.createElement('ins');
  i.className = 'adsbygoogle';
  i.style.cssText = 'display:inline-block;width:320px;height:50px';
  i.dataset.adClient = reklam.yayinci;
  i.dataset.adSlot = reklam.banner;
  if (reklam.test) i.dataset.adtest = 'on';
  b.append(i);
  window.adsbygoogle.push({});
}

// ---------- Godot'nun çağırdıkları ----------
window.Oyun = {
  start(cb) { bildir = cb; hesapDugmeleri(); hesapBaslat(); if (deneme) yolla('test'); },
  openAccount() { if (auth && !$('hesap').open) { goster(auth.currentUser); $('hesap').showModal(); } },
  openInfo() { if (!$('bilgi').open) $('bilgi').showModal(); },
  save(json) { kaydet(json); },
  askReward() {
    if (!saglayici) return;
    const n = ++sira;
    goster_ = null;
    saglayici.odul(
      f => { if (n === sira) { goster_ = f; yolla('reward_ready', 1); } },
      () => yolla('rewarded'),
      () => { if (n === sira) { goster_ = null; yolla('reward_ready', 0); } });
  },
  showReward() { const f = goster_; goster_ = null; if (f) f(); },
  mapBreak() { if (saglayici) saglayici.ara(() => yolla('break_done')); else yolla('break_done'); },
  banner(acik, bos) { bannerGoster(acik && bos * innerHeight >= 58); },
};
}
