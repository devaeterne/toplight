# Toplight

[English](README.md)

MacBook çentiğini küçük bir kontrol paneline çevirir. Fareyi çentiğe götür, panel açılsın.

- **Müzik:** Spotify ve Apple Music
- **Tepsi:** dosya bekletme ve AirDrop
- **Claude Code:** açık oturumlar ve o an ne yaptıkları
- **Kontroller:** ses, parlaklık, Wi-Fi ve pil
- **Brain özeti:** yalnız DaSoftBrain Control Center kurulu Mac'lerde; diğerlerinde kapalı gelir

Arayüz Türkçe ve İngilizcedir, sistem dilini izler. Modüller, sıra, boyut, renk ve girişte başlatma sağ üstteki dişliden ayarlanır.

## Gereksinimler

- macOS 15 veya üstü
- Swift 6 içeren Xcode ya da Command Line Tools (`xcode-select --install`)

Çentiği olmayan Mac'lerde panel ekranın üst ortasındaki küçük bir şeritten açılır.

## Kurulum

```bash
git clone https://github.com/devaeterne/toplight.git
cd toplight
./install.sh
```

Uygulama `~/Applications` içine kurulur ve açılır. Kendi Mac'inde derlendiği için notarization gerekmez. Son sürüme güncellemek için:

```bash
./install.sh --update
```

Kaldırmak için:

```bash
./install.sh --uninstall
```

Girişte başlatmayı açtıysan kaldırmadan önce ayarlardan kapat.

## İzinler ve gizlilik

- Uygulama kendisi ağ isteği yapmaz ve veri göndermez.
- **Otomasyon:** Müzik düğmelerine ilk basışta istenir. Güncellemeden sonra yeniden sorulabilir. Bunu önlemek için kendi imza kimliğinle kur: `SIGN_ID="Apple Development: …" ./install.sh`
- **Claude Code:** `~/.claude/sessions/*.json` ve oturum kayıtlarının sonu yalnız okunur. Hook veya ayar değişikliği yapılmaz. Biçim belgelenmemiş; bir Claude Code güncellemesi bozabilir.
- **Tepsi:** Dosyaların yalnız yolu tutulur; kopyalanmaz, silinmez.
- **Parlaklık:** Açık API olmadığı için özel DisplayServices kullanılır; bulunamazsa çubuk gizlenir.
- **Wi-Fi:** Ağ adı Konum izni istediği için gösterilmez.
- **Brain özeti:** Control Center'ın yerel dosyasını, Codex ve dispatcher'ın yerel kota kayıtlarını okur. Yeni ölçüm yapmaz.

## Geliştirme

    swift test
    ./build.sh        # dist/Toplight.app

`--pinned` paneli açık tutar, `--settings` ayarları açık başlatır, `--snapshot dosya.png` panelin görüntüsünü yazıp çıkar.

## Lisans

[MIT](LICENSE)
