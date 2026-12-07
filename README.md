# 🕳️ Kara Delik

*[English below: Black Hole](#english)*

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


---

<a id="english"></a>

# 🕳️ Black Hole (English)

**A macOS app that swallows the screenshots landing on your desktop and gathers similar ones into folders with matching names.**

A small black hole sits on your desktop. When you take a new screenshot, it pulls the image in along a spiral orbit, analyzes it with Apple Vision and drops it into a folder with similar images. Each folder is named after the words those images share. Your desktop stays clean, and your screenshots end up in topic‑by‑topic stacks.

```
Desktop/
└── Kara Delik/
    ├── Continuous Random Variables/   (9)
    ├── Youtube Varyans Grafik/        (6)
    ├── Safari – Exercises Probability/(4)
    └── Tekiller/                      (singles with no match yet)
```

## Features

- **Auto‑swallow:** watches the desktop and grabs each new screenshot the moment it appears.
- **Smart grouping:** compares two images in two ways:
  - visual similarity (`VNGenerateImageFeaturePrintRequest`),
  - overlap of the text inside them (OCR, `VNRecognizeTextRequest`, Turkish + English).
- **Automatic folder names:** builds a name from the group's shared words. Capitalized words unique to that group are preferred, and the name of the frontmost app is added too.
- **Singles:** an image with no match waits in the `Tekiller` ("singles") folder. When a second similar one arrives, the two start a new stack together.
- **Learns from you:** the folders themselves are the source of truth. If you move an image to another folder in Finder or rename a folder, the black hole uses that for future images.
- **Stacks panel:** click the black hole to see your groups as thumbnail decks.
- **Drag and drop:** drop any image onto the black hole to feed it.
- **Undo:** "Son Yutulanı Geri Çıkar" (bring back the last one) returns the latest image to the desktop.
- **Light on CPU:** animation stops completely when idle (0% CPU). It wakes up when you hover over it or while it swallows something.

## Requirements

- macOS 14 Sonoma or later
- Apple Silicon (arm64)
- Xcode Command Line Tools (`xcode-select --install`)

## Install

```bash
git clone https://github.com/applejackdotcom/KaraDelik.git
cd KaraDelik
./build.sh
open "build/Kara Delik.app"
```

On first launch macOS asks for access to your Desktop folder. If there are already screenshots on the desktop, the app asks whether to swallow them all now.

For everyday use, move `build/Kara Delik.app` to `/Applications` and turn on **Girişte Başlat** (launch at login) from the menu.

## Usage

| Action | Result |
|---|---|
| Click | Opens the stacks panel |
| Drag | Moves the black hole around the desktop |
| Drop an image on it | Swallows the image |
| Right‑click / menu bar icon | Settings and commands |

The interface is in Turkish. Menu items: swallow everything on the desktop now · open the Kara Delik folder · bring back the last one · auto‑swallow · always on top · show the black hole · launch at login.

## Developer tools

The binary can also be run from the command line without touching any files:

```bash
# Show how screenshots in a folder would be grouped (moves nothing)
"build/Kara Delik.app/Contents/MacOS/KaraDelik" --dry-run ~/Desktop

# Print each image's nearest neighbors and distances (for tuning thresholds)
"build/Kara Delik.app/Contents/MacOS/KaraDelik" --matrix ~/Desktop

# Render the README image
"build/Kara Delik.app/Contents/MacOS/KaraDelik" --snapshot docs/karadelik.png

# Watch a test folder instead of the real desktop
KARADELIK_DESKTOP=/tmp/test "build/Kara Delik.app/Contents/MacOS/KaraDelik"
```

Similarity thresholds live in the `Config` section of `Sources/Core.swift`.

## Privacy

All analysis happens on your Mac with Apple Vision. No image or text is ever sent to the internet. Image signatures (visual fingerprint and recognized text) are stored only in `Kara Delik/.karadelik-index.json`.

## License

[MIT](LICENSE)
