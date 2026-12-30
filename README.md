# sliceMap

Ok kenarda gezer, dokununca içeri dönüp alanı keser. Topa değmeden tarlanın çoğunu kapat. Godot 4.8 ile yazıldı; web, Android ve iOS aynı projeden çıkar.

## Dosyalar

| Yer | İş |
| --- | --- |
| `core/field.gd` | Kesme fiziği ve çarpışma |
| `core/game_state.gd` | Süre, kombo, devam hakkı, kayıt |
| `core/level_config.gd`, `data/levels.json` | Haritalar: şekil, hedef, süre, hız, yıldız eşikleri, kilit |
| `core/economy.gd`, `data/shop.json` | Jeton, mağaza, günlük ödül, görevler |
| `core/progress.gd` | Rekorlar ve yıldızlar |
| `services/ad_manager.gd` | Reklam kuralları (sıklık, ödül türleri) |
| `services/iap.gd` | Satın alma arayüzü |
| `services/platform.gd`, `web/platform.js` | Tarayıcı köprüsü: hesap, bulut kaydı, reklam ağı |
| `services/audio_controller.gd` | Ses |
| `ui/` | Çizim, ekranlar, parçacık havuzu |

## Derleme ve test

```
godot --headless --path . -s tests/rules.gd
godot --headless --path . -s tests/run.gd
./build.sh        # build/public içine çıkarır
firebase emulators:start --project demo-slicemap   # http://127.0.0.1:5000
```

Adresin sonuna `?deneme` eklersen sahte reklamlar ve ücretsiz deneme satın alması açılır.

## Firebase'de yayınlama

1. [Firebase konsolunda](https://console.firebase.google.com) proje aç, Project settings altında bir **web uygulaması** ekle.
2. **Authentication** > Sign-in method: **Google** ve **Email/Password** seçeneklerini aç.
3. **Firestore Database** oluştur.
4. Derlenmiş paketi (`slicemap-web.zip`, Releases sayfasında) aç ve klasöründe çalıştır:

```
npm install -g firebase-tools
firebase login
firebase deploy --only hosting,firestore:rules --project PROJE_KIMLIGIN
```

Firebase ayarını kopyalaman gerekmez; oyun onu Hosting'den kendisi alır. Özel alan adı kullanırsan Authentication > Settings > Authorized domains listesine ekle.

**Her değişiklikte kendiliğinden yayınlansın istersen:** `firebase init hosting:github` komutunun oluşturduğu gizli anahtarı depoda `FIREBASE_SERVICE_ACCOUNT` adıyla, proje kimliğini de `FIREBASE_PROJECT_ID` değişkeni olarak ekle. Bu yol yalnız oyunu yayınlar; `firestore.rules` için yukarıdaki komutu bir kez çalıştır.

## Reklam

`web/config.js` içindeki `reklam.yayinci` alanına AdSense yayıncı kimliğini yaz. Oyun içi tam ekran reklamlar için AdSense'te ayrıca [H5 Games Ads başvurusu](https://developers.google.com/ad-placement/docs/signup) gerekir. Yayına çıkarken `test: false` yap. Avrupa'daki oyuncular için AdSense > Privacy & messaging bölümünde rıza mesajını aç.

## Android ve iOS

Henüz bağlanmadı. AdMob ve UMP rızası `services/platform.gd`, Google Play Billing ve StoreKit `services/iap.gd` içine gelir; reklam ve ekonomi kuralları değişmez.
