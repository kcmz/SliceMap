#!/usr/bin/env bash
# sliceMap'i Firebase'de yayınlar. Firebase konsolundaki Cloud Shell'de çalışmak üzere yazıldı.
# Kullanım: bash yayinla.sh [proje-kimliği]
# Kısa adres: ADRES=slicemap ile https://slicemap.web.app açılır (ad boşsa). Sonraki çalıştırmalar bunu hatırlar.
# Tekrar çalıştırmak güvenlidir: var olanı yeniden oluşturmaz, yalnız oyunu günceller.
set -euo pipefail

# Bütünü okunmadan çalışmasın diye işlev içinde (curl | bash).
ana() {
PROJE="${1:-${DEVSHELL_PROJECT_ID:-${GOOGLE_CLOUD_PROJECT:-}}}"
PAKET="${PAKET:-https://codeload.github.com/kcmz/SliceMap/tar.gz/refs/heads/paket}"
BOLGE="${BOLGE:-eur3}" # Firestore'un yeri (Avrupa). Sonradan değiştirilemez.

if [ -z "$PROJE" ]; then
  echo "Proje bulunamadı. Şöyle çalıştır: bash yayinla.sh PROJE_KIMLIGIN" >&2
  exit 1
fi
fb() { npx -y firebase-tools@15 "$@" --project "$PROJE" --non-interactive < /dev/null; }
# --json hatayı da çıktının içine yazar; başarısızsa göster ve bir kez daha dene (yalnız okuma komutları için).
fbj() {
  local cikti deneme
  for deneme in 1 2; do
    if cikti="$(fb "$@" --json)"; then printf '%s\n' "$cikti"; return 0; fi
    [ "$deneme" = 2 ] || sleep "${BEKLE:-5}"
  done
  echo "Firebase şu hatayı verdi:" >&2
  printf '%s\n' "$cikti" | node -e 'const s=require("fs").readFileSync(0,"utf8");let m=s;try{m=JSON.parse(s).error||s}catch(e){}console.error("  "+(typeof m==="string"?m:JSON.stringify(m)))'
  case "$cikti" in *uthenticat*|*redential*|*401*) izin_anlat;; esac
  return 1
}
izin_anlat() {
  echo >&2
  echo "Google hesabın bu oturumda izin vermemiş. Yayınlama komutunu yeniden çalıştır, pencere açılınca Yetkilendir (Authorize) de." >&2
  echo "Pencere hiç açılmıyorsa önce şunu çalıştır, verdiği bağlantıda hesabını seç, çıkan kodu buraya yapıştır:" >&2
  echo "  gcloud auth login --update-adc" >&2
}

echo "Proje: $PROJE"
klasor="$(mktemp -d)"
trap 'kod=$?; rm -rf "${klasor:-}"; [ "$kod" = 0 ] || echo "Güncelleme tamamlanmadı. Yukarıdaki satırları olduğu gibi gönder." >&2' EXIT
cd "$klasor"

# Cloud Shell her yeni oturumda izin ister. Pencere firebase komutunda değil burada açılsın.
echo "Google izni denetleniyor. Pencere açılırsa Yetkilendir (Authorize) düğmesine bas."
if ! gcloud auth print-access-token > /dev/null; then izin_anlat; exit 1; fi

echo "1/5 Oyun indiriliyor"
curl -fsSL -o paket.tar.gz "$PAKET"
tar -xzf paket.tar.gz --strip-components=1

echo "2/5 Web uygulaması hazırlanıyor"
uygulama() { fbj apps:list WEB | node -e 'const r=JSON.parse(require("fs").readFileSync(0,"utf8")||"{}").result||[];console.log(r[0]?r[0].appId:"")'; }
kimlik="$(uygulama)"
if [ -z "$kimlik" ]; then
  fb apps:create WEB sliceMap
  kimlik="$(uygulama)"
fi
fbj apps:sdkconfig WEB "$kimlik" > ayar.json
node -e '
const fs = require("fs");
const cfg = JSON.parse(fs.readFileSync("ayar.json", "utf8")).result.sdkConfig;
if (!cfg || !cfg.apiKey) throw new Error("Firebase ayarı okunamadı");
const yol = "build/public/config.js", eski = fs.readFileSync(yol, "utf8");
const yeni = eski.replace("firebase: null", () => "firebase: " + JSON.stringify(cfg));
if (yeni === eski) throw new Error("config.js beklenen biçimde değil");
fs.writeFileSync(yol, yeni);'

# Projedeki ikinci Hosting sitesi varsa oyun orada durur, ilk adres oraya yönlendirir.
siteler="$(fbj hosting:sites:list | node -e 'const r=JSON.parse(require("fs").readFileSync(0,"utf8")||"{}").result||{};console.log((r.sites||[]).map(s=>s.name.split("/").pop()).join("\n"))')"
site="${ADRES:-$(grep -vx "$PROJE" <<< "$siteler" | head -n 1 || true)}"
site="${site:-$PROJE}"
if [ "$site" != "$PROJE" ] && ! grep -qx "$site" <<< "$siteler"; then
  if ! fb hosting:sites:create "$site"; then
    echo
    echo "$site.web.app alınamadı. Yukarıdaki satır nedenini söyler, çoğunlukla ad başkasındadır."
    echo "Hiçbir şey değişmedi. Komutu başka bir adla yeniden çalıştır, örnek: ADRES=slicemap-oyun"
    exit 1
  fi
fi
SITE="$site" PROJE="$PROJE" node -e '
const fs = require("fs"), { SITE, PROJE } = process.env;
if (SITE !== PROJE) {
  const f = JSON.parse(fs.readFileSync("firebase.json", "utf8")), hedef = `https://${SITE}.web.app/`;
  fs.mkdirSync("build/eski", { recursive: true });
  fs.writeFileSync("build/eski/404.html", `<!doctype html><meta charset="utf-8"><title>sliceMap</title><a href="${hedef}">sliceMap</a>`);
  const yon = kaynak => ({ source: kaynak, destination: hedef, type: 302 });
  f.hosting = [{ ...f.hosting, site: SITE }, { site: PROJE, public: "build/eski", redirects: [yon("/"), yon("/index.html")] }];
  fs.writeFileSync("firebase.json", JSON.stringify(f));
}'

echo "3/5 Veritabanı hazırlanıyor"
gcloud services enable firestore.googleapis.com --project "$PROJE" --quiet
if ! fb firestore:databases:get "(default)" > /dev/null 2>&1; then
  fb firestore:databases:create "(default)" --location "$BOLGE"
fi

echo "4/5 Oyun yayınlanıyor"
fb deploy --only hosting,firestore:rules

echo "5/5 Google ve e-posta girişi açılıyor"
EPOSTA="${EPOSTA:-$(gcloud config get-value account 2>/dev/null)}" node -e '
const fs = require("fs"), f = JSON.parse(fs.readFileSync("firebase.json", "utf8"));
f.auth = { providers: { emailPassword: true, googleSignIn: { oAuthBrandDisplayName: "sliceMap", supportEmail: process.env.EPOSTA } } };
fs.writeFileSync("firebase.json", JSON.stringify(f));'
if ! fb deploy --only auth; then
  echo
  echo "Giriş yöntemleri kendiliğinden açılamadı. Şu sayfada Google ve Email/Password seçeneklerini aç:"
  echo "https://console.firebase.google.com/project/$PROJE/authentication/providers"
fi

if [ "$site" != "$PROJE" ]; then
  # Google girişi yalnız izinli adreslerde açılır.
  api="https://identitytoolkit.googleapis.com/admin/v2/projects/$PROJE/config"
  baslik=(-H "Authorization: Bearer $(gcloud auth print-access-token)" -H "x-goog-user-project: $PROJE" -H "Content-Type: application/json")
  if ! { curl -fsS "${baslik[@]}" "$api" | ALAN="$site.web.app" node -e '
const d = JSON.parse(require("fs").readFileSync(0, "utf8")).authorizedDomains || [];
if (!d.length) throw new Error("Alan listesi boş geldi");
console.log(JSON.stringify({ authorizedDomains: [...new Set([...d, process.env.ALAN])] }));' > alanlar.json &&
    curl -fsS -X PATCH "${baslik[@]}" -d @alanlar.json "$api?updateMask=authorizedDomains" > /dev/null; }; then
    echo
    echo "Giriş için $site.web.app adresini şu sayfada Authorized domains listesine ekle:"
    echo "https://console.firebase.google.com/project/$PROJE/authentication/settings"
  fi
fi

echo
echo "Oyunun adresi: https://$site.web.app"
}
ana "$@"
