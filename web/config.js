// Oyunun yayın ayarları. Buraya gizli anahtar yazma: bu dosyayı herkes görebilir.
window.OYUN_AYAR = {
  // Firebase Hosting'de boş bırak: ayarları Hosting kendisi verir (/__/firebase/init.json).
  // Başka yerde yayınlarsan Firebase konsolundaki web uygulaması ayarını buraya yapıştır.
  firebase: null,

  reklam: {
    // AdSense yayıncı kimliğin, örnek "ca-pub-1234567890123456". Boşken reklam yoktur.
    yayinci: "",
    // Menü altındaki banner için AdSense reklam birimi numarası. Boşken banner yoktur.
    banner: "",
    // true iken Google deneme reklamı gösterir. Yayına çıkarken false yap.
    test: true,
    // true iken Google'a bağlanmadan sahte reklam gösterir. Adrese ?deneme eklemek de aynısını yapar.
    deneme: false
  },

  // Gizlilik sayfasında görünecek iletişim e-postası.
  iletisim: ""
};
