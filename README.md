# sliceMap

Ok kenarda gezer, dokununca içeri dönüp alanı keser. Topa değmeden tarlanın çoğunu kapat. Godot 4.8 ile yazıldı; web, Android ve iOS aynı projeden çıkar.

## Dosyalar

| Yer | İş |
| --- | --- |
| `core/field.gd` | Kesme fiziği ve çarpışma |
| `core/game_state.gd` | Süre, x1/x2/x3 hız, kombo, devam hakkı, kayıt |
| `core/level_config.gd`, `data/levels.json` | Haritalar: şekil, hedef, süre, hız, yıldız eşikleri, kilit |
| `core/economy.gd`, `data/shop.json` | Jeton, mağaza, günlük ödül, görevler |
| `tools/haritalar.py` | Ülke, kıta (`ulkeler.py`) ve simge (`sekiller/`) şekillerinden harita üretir, zorluğu ayarlar |
| `web/lisanslar.txt` | Kullanılan açık kaynaklar ve lisansları |
| `core/word_game.gd`, `data/words.json` | Kelime oyunu: her galibiyet bir harf, beş harf 30 saniyelik bir oyun |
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

Adresin sonuna `?deneme` eklersen sahte reklamlar, ücretsiz deneme satın alması ve bütün haritalar açılır.

## Firebase'de yayınlama

Telefon tarayıcısı da yeter, bilgisayara kurulum gerekmez.

1. [Firebase konsolunda](https://console.firebase.google.com) bir proje aç.
2. Projenin içindeyken sağ üstteki menüden **Cloud Shell**'i aç ve şunu yapıştır:

```
curl -fsSL https://raw.githubusercontent.com/kcmz/SliceMap/main/yayinla.sh | bash
```

`yayinla.sh` web uygulamasını kaydeder, Firestore'u oluşturur, oyunu ve güvenlik kurallarını yayınlar, Google ve e-posta girişini açar. Google giriş penceresinde destek adresi olarak Cloud Shell'e girdiğin e-posta görünür; başka bir adres için komutun sonundaki `bash` yerine `EPOSTA=adres bash` yaz. Kısa bir adres için sondaki `bash` yerine `ADRES=slicemap bash` yaz: ad boşsa oyun `slicemap.web.app` adresine taşınır, eski adres oraya yönlendirir. Oyunu güncellemek için aynı komutu yeniden çalıştır.

Özel alan adı kullanırsan Authentication > Settings > Authorized domains listesine ekle.

**Her değişiklikte kendiliğinden yayınlansın istersen:** `firebase init hosting:github` komutunun oluşturduğu gizli anahtarı depoda `FIREBASE_SERVICE_ACCOUNT` adıyla, proje kimliğini de `FIREBASE_PROJECT_ID` değişkeni olarak ekle. Bu yol yalnız oyunu yayınlar; veritabanı, kurallar ve giriş ayarları için yukarıdaki komutu bir kez çalıştır.

## Hakkımızda ve yasal sayfalar

Metinler `web/sayfalar/` içinde, `tools/sayfalar.py` derlemede birleştirir. İletişim e-postası ve veri sorumlusunun adı `web/sayfalar/ayar.json` içine yazılır; ikisi de sitede herkese görünür. KVKK metni reklam çerezleri için ayrı rıza sorulduğunu söyler: reklamı açmadan önce bu soruyu ekle.

## Reklam

`web/config.js` içindeki `reklam.yayinci` alanına AdSense yayıncı kimliğini yaz. Oyun içi tam ekran reklamlar için AdSense'te ayrıca [H5 Games Ads başvurusu](https://developers.google.com/ad-placement/docs/signup) gerekir. Yayına çıkarken `test: false` yap. Avrupa'daki oyuncular için AdSense > Privacy & messaging bölümünde rıza mesajını aç.

## Android ve iOS

Henüz bağlanmadı. AdMob ve UMP rızası `services/platform.gd`, Google Play Billing ve StoreKit `services/iap.gd` içine gelir; reklam ve ekonomi kuralları değişmez.

## Kelime listesi

`data/words.json` içindeki geçerli kelimeler [dictionary-tr](https://www.npmjs.com/package/dictionary-tr) (MIT) sözlüğünden süzüldü. Gizli kelimeler ve ipuçları elle seçildi.
