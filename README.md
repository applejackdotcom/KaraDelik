# 🕳️ Kara Delik

**Masaüstüne düşen ekran görüntülerini yutan ve benzerlerini aynı isimli klasörlerde toplayan bir macOS uygulaması.**

<p align="center">
  <img src="docs/karadelik.png" width="360" alt="Kara Delik">
</p>

Masaüstünde küçük bir kara delik durur. Yeni bir ekran görüntüsü aldığında onu sarmal bir yörüngeyle içine çeker, Apple Vision ile analiz eder ve benzer görüntülerle aynı klasöre koyar. Klasöre, görüntülerde ortak geçen kelimelerden bir ad verir. Böylece masaüstün dağılmaz, ekran görüntülerin de konu konu ayrılmış yığınlarda durur.

```
Masaüstü/
└── Kara Delik/
    ├── Continuous Random Variables/   (9)
    ├── Youtube Varyans Grafik/        (6)
    ├── Safari – Exercises Probability/(4)
    └── Tekiller/                      (henüz benzeri olmayanlar)
```

## Özellikler

- **Otomatik yutma:** Masaüstünü izler; yeni bir ekran görüntüsü düşer düşmez yakalar.
- **Akıllı gruplama:** İki görüntüyü iki açıdan karşılaştırır:
  - görsel benzerlik (`VNGenerateImageFeaturePrintRequest`),
  - içindeki yazıların örtüşmesi (OCR, `VNRecognizeTextRequest`, Türkçe + İngilizce).
- **Otomatik klasör adı:** Grubun ortak kelimelerinden ad üretir. Büyük yazılmış ve o gruba özgü kelimeler öne çıkar; o an öndeki uygulamanın adı da eklenir.
- **Tekiller:** Benzeri olmayan görüntü `Tekiller` klasöründe bekler. İkinci benzeri gelince ikisi birlikte yeni bir yığın kurar.
- **Seni öğrenir:** Klasörlerin kendisi esas alınır. Bir görüntüyü Finder'da başka klasöre taşırsan ya da bir klasörün adını değiştirirsen, kara delik sonraki görüntülerde buna göre karar verir.
- **Yığınlar paneli:** Kara deliğe tıklayınca gruplar küçük resimli desteler halinde açılır.
- **Sürükle-bırak:** Herhangi bir resmi kara deliğin üstüne bırakarak yutturabilirsin.
- **Geri alma:** "Son Yutulanı Geri Çıkar" ile son görüntü masaüstüne geri döner.
- **İşlemci dostu:** Boştayken animasyon tamamen durur (%0 CPU). Fareyle üzerine gelince ya da bir şey yutarken canlanır.

## Gereksinimler

- macOS 14 Sonoma veya daha yeni
- Apple Silicon (arm64)
- Xcode Command Line Tools (`xcode-select --install`)

## Kurulum

```bash
git clone https://github.com/applejackdotcom/KaraDelik.git
cd KaraDelik
./build.sh
open "build/Kara Delik.app"
```

İlk açılışta macOS masaüstü klasörüne erişim izni ister. Masaüstünde zaten ekran görüntüsü varsa, hepsini şimdi yutmak isteyip istemediğini sorar.

Kalıcı kullanım için `build/Kara Delik.app`'i `/Applications` klasörüne taşıyabilir ve menüden **Girişte Başlat**'ı açabilirsin.

## Kullanım

| Hareket | Ne yapar |
|---|---|
| Tıkla | Yığınlar panelini açar |
| Sürükle | Kara deliği masaüstünde taşır |
| Üstüne resim bırak | Resmi yutar |
| Sağ tık / menü çubuğu simgesi | Ayarlar ve komutlar |

Menüde şunlar var: Masaüstündekileri Şimdi Yut · Kara Delik Klasörünü Aç · Son Yutulanı Geri Çıkar · Otomatik Yut · Her Zaman Üstte · Kara Deliği Göster · Girişte Başlat.

## Geliştirici araçları

Uygulama komut satırından dosyalara dokunmadan da çalıştırılabilir:

```bash
# Bir klasördeki ekran görüntülerinin nasıl gruplanacağını gösterir (hiçbir şey taşımaz)
"build/Kara Delik.app/Contents/MacOS/KaraDelik" --dry-run ~/Desktop

# Her görüntünün en yakın komşularını ve mesafeleri yazdırır (eşik ayarı için)
"build/Kara Delik.app/Contents/MacOS/KaraDelik" --matrix ~/Desktop

# README görselini üretir
"build/Kara Delik.app/Contents/MacOS/KaraDelik" --snapshot docs/karadelik.png

# Gerçek masaüstü yerine bir deneme klasörünü izler
KARADELIK_DESKTOP=/tmp/deneme "build/Kara Delik.app/Contents/MacOS/KaraDelik"
```

Benzerlik eşikleri `Sources/Core.swift` içindeki `Config` bölümündedir.

## Proje yapısı

```
Sources/
├── Core.swift   # Vision analizi, kümeleme, klasör adlandırma, dosya işlemleri
├── UI.swift     # Kara delik animasyonu (SwiftUI Canvas) ve yığınlar paneli
├── App.swift    # Pencere, masaüstü izleme, menüler, sürükle-bırak
├── CLI.swift    # --dry-run / --matrix
└── main.swift   # Giriş noktası
build.sh         # swiftc ile .app paketi derler (Xcode projesi gerekmez)
Info.plist
```

## Gizlilik

Tüm analiz cihazında, Apple Vision ile yapılır. Hiçbir görüntü veya metin internete gönderilmez. Görüntülerin imzaları (görsel parmak izi ve okunan metin) yalnızca `Kara Delik/.karadelik-index.json` dosyasında saklanır.

## Lisans

[MIT](LICENSE)
