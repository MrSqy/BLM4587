# Eğitim içerik aracı — kullanım kılavuzu

Bağımsız Dart CLI; eğitim kaynaklarını güvenli biçimde tarar, UTF-8 JSON üretir
ve açıkça seçilen ders/notebookları yerel API'ye aktarır. Kaynakları değiştirmez;
Python, C# veya notebook hücrelerini çalıştırmaz. Flutter uygulamasını derlemez.

## 1. Desteklenen kaynaklar ve sınırlar

| Kaynak | Keşif / JSON | API aktarımı |
|---|---|---|
| Python | `dersler/PY-<sayı>`; sayısal sıra | Ders/görev metinleri, desteklenen başlangıç ve kontroller |
| Teknik Mülakat demo | `teknik-mulakat-v2.json` + TM-DEMO klasörleri | Yalnız v2; manifest sırası, 4 derslik doğrulanmış demo |
| `.ipynb` | Güvenli ağaç taraması, nbformat 4 doğrulaması | Ayrı notebook API'si; tam JSON belgesi ve ders ilişkisi |
| C# dili | `dersler/CS-<sayı>` sıralanır. CS-01–CS-03 doğrulandı | Yalnız v2 açıklama görevleri. Kod ve beklenen çıktı Markdown içinde |

Notebook belgesinin yüklenmesi, seçtiği çekirdeğin veya kodun çalışabildiği
anlamına gelmez. Gerçek notebook API entegrasyonu henüz doğrulanmadı. Kaynak
notebooklar sağlandığında yapılacak; mock test veya dry-run gerçek aktarım değildir.
Geçmiş Python/TM-DEMO gerçek denemeleri `raporlar/nisa/hafta-03.md` ve
`hafta-04.md` içindedir; yeni bir ortamın hazır olduğunu kanıtlamaz.

## 2. Kurulum ve gereksinimler

- Dart SDK **^3.12.2** (`pubspec.yaml`). Kurulu Flutter'ın Dart SDK'sı da kullanılabilir;
  bu araç için Android SDK, emülatör veya Flutter güncellemesi gerekmez.
- Bağımlılıklar: `path`, `crypto`. Geliştirmede `test`, `lints`.
- Kaynak klasörüne okuma; kaynak dışında JSON/durum dosyalarına yazma izni.
- Gerçek yükleme için güncel API/DB, yönetici hesabı ve uygun JWT yapılandırması.
  Araç API/Docker başlatmaz veya migration uygulamaz.

Bütün örnekler paket klasöründen çalıştırılır:

```powershell
cd C:\dev\BLM4587\tools\egitim_icerik
dart pub get
```

`dart` PATH'te değilse bu makinedeki karşılığı:

```powershell
& C:\dev\flutter\bin\cache\dart-sdk\bin\dart.exe --version
```

## 3. Klasör ve veri yapısı

```text
tools/egitim_icerik/
  bin/egitim_icerik.dart       CLI girişi
  lib/src/kaynak_duzeni.dart   Python / TM-DEMO / C# keşfi ve manifest kontrolü
  lib/src/aktarim.dart         Ders ayrıştırma ve dışa aktarım JSON'u
  lib/src/markdown.dart        Markdown / Obsidian dönüşümleri
  lib/src/icerik_birlestir.dart README + alıştırma birleşimi
  lib/src/python.dart         Python test tanımı taraması (çalıştırmaz)
  lib/src/yukleme_*.dart       Ders planı, CLI, hata ve veri kaybı kontrolleri
  lib/src/api_yukleyici.dart   HTTP, oturum, geri okuma, sunucu fark desteği
  lib/src/artimli_aktarim.dart Yerel ders SHA-256 kaydı ve dosya kilidi
  lib/src/notebook_*.dart      Notebook keşfi, CLI, ayrı kayıt ve API
  test/                       Geçici kaynaklar, fixture ve sahte HTTP testleri
  build/                      Git dışında; üretilen JSON / yerel aktarım kayıtları
```

Python dersinde `README.md` ve `ALISTIRMALAR.md` zorunludur. Başlık README H1'den,
kimlik/sıra klasörden; görevler kod blokları dışındaki `## Görev N — Başlık` veya
`### Görev N — Başlık` bölümlerinden alınır. `**Dosya:**` görevin `gorevler/`
başlangıcını eşler. Varsa beklenen çıktı, stdin, çıkış kodu ve yasaklar korunur.
`test_gorev_N` tanımları bulunan kaynaklarda dosya/satır/fonksiyon ilişkisi ve
import/yardımcı kaynakları saklanır; testler çalıştırılmaz veya uydurulmaz.

TM-DEMO manifesti kategori/sıra/kod/görev kontrolünü belirler. Markdown, başlangıç
kodu ve manifest uyuşmazlığı hatadır; Python düzeni varsayılmaz.

Dışa aktarım JSON'u `semaSurumu: 1` içerir: kategoriler, dersler, görevler,
`markdownDosyalari`, `kaynakDosyalari`, test tanımları, ortak dosyalar, ek belgeler
ve uyarılar. Markdown dışı dosyalar UTF-8, binary dosyalar base64 arşivlenebilir.
Geçici `id/kategoriId/egitimId` değerleri DB kimliği değildir ve API'ye gönderilmez.
API adaptörü bundan ayrı `surum: 1` veya `surum: 2` paketi üretir.

README + ALISTIRMALAR; tek ders başlığı, **Konu anlatımı** ve **Alıştırmalar**
bölümleriyle birleşir. Callout/wiki bağlantıları desteklenen biçimde dönüştürülür;
kod blokları korunur. Desteklenmeyen gömme/biçimler sessizce silinmez, uyarılır.
Birleşen iki belge arasındaki başlık bağlantıları uyarlanır; diğer göreli dosya
bağlantıları korunur/uyarılır, sunucuda dosya URL'si uydurulmaz.

Çözüm klasörleri (`cozumler`, `çözümler`, `solutions`), CEVAPLAR.md, referans.py ve
geliştirme klasörleri kaynak arşivinden dışlanır. Kaynak arşivinde sembolik bağlar
izlenmez; TM-DEMO doğrulamasında reddedilir. Kaynağın içine JSON/durum yazılması,
sembolik bağlantıyla yönlendirilse de reddedilir.

## 4. CLI komutları ve parametreleri

```powershell
dart run bin/egitim_icerik.dart --help
dart run bin/egitim_icerik.dart yukle --help
dart run bin/egitim_icerik.dart notebook-yukle --help
```

`-h` de yardım açar. Seçenekler ayrı argümanlardır (`--api ADRES`); `--api=ADRES`
biçimi desteklenmez. Parola/token komut satırına verilmez.

| Komut | Davranış |
|---|---|
| `<kaynak>` | Desteklenen ders klasörlerini ve sayısını listeler |
| `<kaynak> <cikti.json> [--ders <kodlar>]` | Seçilen dersleri, seçim yoksa tümünü ayrıştırır. JSON kaynağın dışında olmalı. |
| `yukle ...` | Açıkça seçilmiş dersler için plan/dry-run/aktarım |
| `notebook-yukle ...` | Keşfedilen notebooklar için plan/dry-run/aktarım |

### Ders `yukle` seçenekleri

| Seçenek | Anlamı |
|---|---|
| `--kaynak <klasör>` | Zorunlu eğitim kaynağı |
| `--api <temel-adres>` | Zorunlu backend kökü; ör. `http://localhost:5080` |
| `--ders <kodlar>` | Zorunlu, virgülle ayrılmış PY/TM-DEMO/CS seçimi |
| `--surum 1 veya 2` | Varsayılan 2; 1 eski pytest sözleşmesi, TM-DEMO ve CS için kullanılamaz |
| `--dry-run` | HTTP/oturum/kayıt yazımı olmadan yerel plan |
| `--artimli` | Yerel SHA-256 kaydına göre yeni/değişmiş dersler |
| `--durum-dosyasi <dosya>` | Yalnız artımlı kipte; varsayılan `build/aktarim-durumu.json` |
| `--kismi-aktarimi-onayla` | Raporlanan arşiv/alan eksiklerini kabul eder; çalışma bağımlılığı engelini aşmaz |
| `--v2-gecisini-onayla` | Yedek ve etki onayı sonrası mevcut dersin boş üst kod/test alanlarıyla v2 geçişi; v1'de yasak |
| `--zaman-asimi <saniye>` | İstek başına 1–120; varsayılan 20 |

### Notebook `notebook-yukle` seçenekleri

| Seçenek | Anlamı |
|---|---|
| `--kaynak <klasör>`, `--api <adres>` | Zorunlu |
| `--esleme <json>` | Kaynak köküne göre açık dosya → ders/başlık/notebookId eşlemesi |
| `--ders <kodlar>` | İsteğe bağlı daraltma; yoksa keşfedilen bütün notebooklar |
| `--dry-run` | HTTP/oturum/kayıt veya kilit yazımı yok |
| `--artimli` | Aynı içeriği GET ile doğrulayıp notebook POST/PUT göndermeden atlar |
| `--durum-dosyasi <dosya>` | Varsayılan `build/notebook-aktarim-durumu.json`; artımlı olmayan kipte de ID/sürüm takibi için kullanılır |
| `--zaman-asimi <saniye>` | 1–120; varsayılan 20 |

## 5. Kullanım örnekleri ve dry-run

Kaynak yollarını kendi ortamına uyarlayın. Aşağıdaki yükleme örneklerinin tamamı
**dry-run**; API'ye yazmaz ve ders/notebook kodu çalıştırmaz.

```powershell
# Ders keşfi ve yerel JSON üretimi
dart run bin/egitim_icerik.dart C:\dev\python-egitim
dart run bin/egitim_icerik.dart C:\dev\python-egitim build/egitimler.json
dart run bin/egitim_icerik.dart C:\dev\teknik-mulakat-demo
dart run bin/egitim_icerik.dart C:\dev\teknik-mulakat-demo build/teknik-mulakat.json

# Varsayılan kayıp koruması; gerçek kaynakta arşiv eksikleri nedeniyle çıkış 2 beklenir
dart run bin/egitim_icerik.dart yukle --kaynak C:\dev\python-egitim --api http://localhost:5080 --ders PY-01 --dry-run

# Raporlanan kısmi kapsamı kabul eden yerel planlar
dart run bin/egitim_icerik.dart yukle --kaynak C:\dev\python-egitim --api http://localhost:5080 --ders PY-01 --dry-run --kismi-aktarimi-onayla
dart run bin/egitim_icerik.dart yukle --kaynak C:\dev\python-egitim --api http://localhost:5080 --ders PY-01 --artimli --dry-run --kismi-aktarimi-onayla
dart run bin/egitim_icerik.dart yukle --kaynak C:\dev\teknik-mulakat-demo --api http://localhost:5080 --ders TM-DEMO-00,TM-DEMO-01,TM-DEMO-14,TM-DEMO-27 --dry-run --kismi-aktarimi-onayla
dart run bin/egitim_icerik.dart yukle --kaynak C:\dev\teknik-mulakat-demo --api http://localhost:5080 --ders TM-DEMO-00,TM-DEMO-01,TM-DEMO-14,TM-DEMO-27 --artimli --dry-run --kismi-aktarimi-onayla

# Küçük notebook fixture'ı; ML eğitimi değildir
dart run bin/egitim_icerik.dart notebook-yukle --kaynak test/fixtures/notebooklar --esleme test/fixtures/notebooklar/esleme.json --api http://localhost:5080 --ders PY-01 --artimli --dry-run
```

Dry-run kaynak/DTO doğrulaması yapar; API'nin açık olduğunu, migration'ın
uygulandığını, dersin DB'de bulunduğunu, yönetici yetkisini veya mevcut veriye
etkiyi doğrulamaz. Ders durumunda YENİ, bu API hedefinde doğrulanmış **yerel kayıt
yok** demektir; sunucuda ders yok demek değildir.

### C# dili • ilk üç ders

8.2 için plandaki `dotnet-junior-backend` yerine ekipçe sağlanan **C# dili**
kaynağının ilk üç dersi seçildi. Kök olarak `dersler` dizininin üstünü verin.
Kodlar sabitlenmez. Listeleme 20 klasörü gösterir. Tümünü ayrıştırmaya
çalışmak CS-08 özel testlerine geldiğinde durur.

```powershell
$cs = 'C:\dev\Csharp\programlama-dilleri\csharp'
$dersler = 'CS-01,CS-02,CS-03'
dart run bin/egitim_icerik.dart $cs
dart run bin/egitim_icerik.dart $cs build/cs-8-2.json --ders $dersler
dart run bin/egitim_icerik.dart yukle --kaynak $cs --api http://localhost:5080 --ders $dersler --dry-run --kismi-aktarimi-onayla
dart run bin/egitim_icerik.dart yukle --kaynak $cs --api http://localhost:5080 --ders $dersler --artimli --dry-run --kismi-aktarimi-onayla
```

- Yerel JSON'da 21 görev, 15 UTF-8 `gorevler/*.cs` başlangıcı ve 15 çıktı
  kontrolü beklenir. Çözüm dosyaları ve bin/obj/.vs dizinleri alınmaz.
- V2 paketinde 21 görev de `aciklama` türündedir. Beklenen çıktı metinde,
  başlangıç kodu `csharp` bloğundadır. API çalıştırılabilir C# görevlerini
  desteklemez. Görevde `kontrol` ve `baslangicDosyasi` null, `baslangicKodu` boştur.
- LAB, TROUBLESHOOTING, ornek.cs ve ortak kontrol programı API'ye gitmez.
  Kısmi onay olmadan plan engellenir. SHA-256 gönderilecek metni ve gömülü
  kodu kapsar. Yalnız yerel arşiv değişirse yeniden yükleme planlanmaz.
- CS-04 ve sonrası doğrulanmış kapsamın dışındadır. CS-08 özel testleri ve
  CS-14 projeleri reddedilir. Eksik başlangıç veya çıktı için ALISTIRMALAR.md
  ve dosya yolunu kontrol edin. Kısmi onay ayrıştırma hatalarını atlamaz.
- Bu örnekler HTTP göndermez. Gerçek yükleme öncesinde mevcut CS kayıtlarını
  ve v2 geçiş etkilerini ayrıca inceleyin. C# notebook çalıştırma kapsam dışıdır.

## 6. Kimlik doğrulama ve gerçek aktarım

Gerçek yazma yalnız `localhost`, `127.0.0.1`, `::1` hedeflerinde desteklenir.
API adresi http/https olmalı; kullanıcı bilgisi, sorgu veya fragment içeremez.
TLS kontrolü kapatılmaz; yönlendirmeler ve yazma istekleri otomatik tekrarlanmaz.

İki komut da `EGITIM_EPOSTA` ve `EGITIM_SIFRE` süreç ortamını kullanır. PowerShell'de
parolayı geçmişe/komut argümanına yazmadan tanımlama:

```powershell
$env:EGITIM_EPOSTA = Read-Host 'Yönetici e-posta'
$guvenliSifre = Read-Host 'Yönetici parolası' -AsSecureString
$ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($guvenliSifre)
try { $env:EGITIM_SIFRE = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
    $guvenliSifre.Dispose()
    Remove-Variable ptr, guvenliSifre
}
# İş bittikten sonra:
# Remove-Item Env:EGITIM_EPOSTA, Env:EGITIM_SIFRE
```

Ortam değerlerini, cookie veya JWT'yi ekrana/dosyaya dökmeyin. Mevcut yönetici
hesabı gerekir; normal kayıt hesabı otomatik yönetici yapılmaz.

| Yol | Yetkilendirme / doğrulama |
|---|---|
| Ders | `/Hesap/Giris` cookie + `/api/icerik/antiforgery` CSRF; `/api/icerik/aktar` POST. Korunan geri okuma gerektiğinde JWT girişini kullanır. V2 için önce Swagger sözleşmesi denetlenir. |
| Notebook | `/api/hesap/giris` Bearer JWT; derse bağlı yazımı sunucu yönetici rolüyle sınırlar. Ders kodu API'de tek gerçek egitimId'ye çözülür. |

**Çoklu ders aktarımında oturum**
`yukle --artimli` aynı komut boyunca yönetici oturumunu bellekte tutar.
Her yeni veya değişmiş ders için yöneticiye özel uçtan taze CSRF değeri alır.
Önceki oturum bu kontrolde 401 döndürürse bir kez yeniden giriş yapar.
Tekrarlanan 401, yetki eksikliği (403), beklenmeyen yönlendirme veya geçersiz
CSRF değeri aktarımı durdurur. Giriş POST'unun 302/303 yanıtı tek başına
yetki kanıtı sayılmaz. Geri okumada 401 alınırsa JWT alınıp yalnız ilgili
GET bir kez tekrarlanır. Aktarım POST'u otomatik tekrarlanmaz. Sonuç
belirsizse yeniden çalıştırmadan önce sunucu kaydını kontrol edin.

Gerçek aktarım için ilgili dry-run komutundan `--dry-run` kaldırılır. Bunu yalnız
kapsam, mevcut kayıt etkisi, yedek ve yönetici erişimi kontrol edildikten sonra yapın.
`--v2-gecisini-onayla` yedek almaz. V2 seçili dersin **tam görev listesini** yeniler;
eksik eski görevler pasifleşir, silinmez. Eski ders kod/test alanlarına paketteki
boş değerlerin yazılması varsayılan olarak engellenir; kısmi kapsam onayı bunu açmaz.

## 7. Artımlı aktarım: üç farklı davranış

### Ders CLI'si: yerel SHA-256

`yukle --artimli`, `ArtimliYukleyici` yolunu kullanır. Hash, gerçekten gönderilen
sürüm/kategori/ders/görev/kod/kontrol alanlarını kapsar. Nesne anahtarları, görev
numarası sırası ve yasak listesi sırası normalize edilir; Markdown/kod/stdout
boşlukları ve satır sonları değiştirilmez. Kaynağın mtime değeri kullanılmaz.

İlk kayıtsız çalışmada seçili dersler yeni sayılır. Değişenler ayrı ders paketleriyle
gönderilir; değişmeyenler için **hiç HTTP isteği gönderilmez**. Başarılı POST ve
mevcut geri okuma doğrulamasından sonra yerel kayıt atomik güncellenir. Hata olursa
durur; başarısız ve sonraki dersler yeniden denenebilir. GET'in döndürmediği ders
`testKodu` bağımsız doğrulanamaz; mevcut sunucunun işlem onayı esas alınır.

Kayıt API adresinin şema/host/port/temel yoluna göre ayrılır; sır/kaynak kod içermez.
Mevcut Python veya CS kategorisinin sunucuda korunan metadatası karşılaştırmada korunur;
TM-DEMO kategori uyuşmazlığı engellenir. Aynı kayıt dosyası kilitlenir; `.kilit`
dosyası kalabilir. Dry-run kaydı/klasörü/kilidi değiştirmez.

**Sınır:** Sunucuda başka araçla yapılan değişiklik veya DB geri yüklemesi yerel
hash kaydından anlaşılmaz. Böyle durumlarda açık tam aktarım veya yeni durum
kaydıyla yeniden inceleme gerekir; veri korumaları devam eder. Tam aktarım bu
kaydı güncellemez. Kaynakta eksilen dersler otomatik silinmez.

### Kütüphane düzeyi: sunucuda fark karşılaştırması

`IcerikYukleyici.yukle(..., artimli: true)`, cookie/CSRF ile `/api/icerik/fark`
POST'undan değişen dersleri alabilen ayrı mevcut kütüphane yoludur. CLI'deki
`--artimli` buna yönlenmez; `ArtimliYukleyici` iç çağrısı bu parametreyi kullanmaz.
Yeni CLI modu/bayrağı yoktur. Tam CLI aktarımı da bu karşılaştırmayı çağırmaz.
Bu yolun sahte HTTP testleri, gerçek sunucu entegrasyonu kanıtı değildir.

### Notebook: ayrı kayıt ve sunucudan GET

Notebook kaydı hedef + kaynak kökü + göreli yol ile ayrılır; API ID/sürüm, hash ve
işlem durumunu tutar. Ders durum dosyasıyla aynı değildir. Hash başlık, egitimId ve
tüm notebook JSON'unu kapsar; yalnız nesne anahtarları normalize edilir,
**hücreler dahil hiçbir dizi yeniden sıralanmaz**.

`--artimli` gerçek işlemde sunucudaki notebooku GET ile okur. Aynı belgeyi yazmadan
atlar; değişmiş kaydı aynı ID üzerinden son sürümle PUT eder. Dış içerik/sürüm
çakışması engellenir; 409 force veya otomatik tekrar ile aşılmaz. Bayrak olmadan
bilinen notebook aynı ID'de güncellenir; her seferinde yeni POST oluşturulmaz.

## 8. Notebook eşlemesi ve belirsiz işlem kurtarma

Kaynak ağacında tek ders kodlu ata klasörü varsa otomatik eşlenir. Belirsiz veya
klasör dışındaki notebook için `--esleme` gerekir; dosya adından ders tahmin edilmez.
Başlık varsayılan olarak uzantısız dosya adı; `baslik` ile açıkça verilebilir.

```json
{
  "notlar/giris.ipynb": {
    "dersKodu": "PY-01",
    "baslik": "Notebook ile giriş"
  }
}
```

Yollar kaynak köküne göre `/` ayraçlıdır. Güvensiz/kayıp/dışlanan yol, bilinmeyen
eşleme alanı, aynı derste yinelenen başlık veya iki dosyada aynı notebookId hatadır.
Notebook taraması `.ipynb_checkpoints`, `cevaplar.ipynb`, `referans.ipynb` ve çözüm/
geliştirme klasörlerini dışlar; sembolik dosya/dizin bağlarını izlemez.

UTF-8/JSON, nbformat 4, temel hücre/çıktı yapıları, metadata, execution_count ve
4.5+ hücre ID'leri kontrol edilir. Yinelenen JSON anahtarları ve hücre kimlikleri reddedilir.
Bilinmeyen alanlar, source metin/liste biçimi, metadata, attachments ve kayıtlı
çıktılar korunur; JSON girintisi bayt bayt korunmaz. Bu tam Jupyter JSON Schema
veya Python sözdizimi doğrulayıcısı değildir.

| İşlem | API sözleşmesi |
|---|---|
| Oluşturma | `POST /api/notebooklar`: baslik, icerik, egitimId → 201 |
| Güncelleme | `PUT /api/notebooklar/{id}`: baslik, icerik, surum → 204 |
| Geri okuma | `GET /api/notebooklar/{id}`: ID, ders, başlık, belge ve sürüm karşılaştırılır |

POST'tan **önce** `olusturma-belirsiz` niyeti diske yazılır. Yanıt kaybı, süreç
kapanması veya 5xx sonrası tekrar POST engellenir; API'de idempotency varmış gibi
davranılmaz. Bilinen 400/401/403/404/409/413/422/429 reddetmeleri yeniden denenebilir.
ID alındıktan veya PUT denendikten sonra `yazma-bekliyor` tutulur; GET doğrulanmadan
güncel sayılmaz. Sonraki komut önce aynı ID'yi okur; hedef zaten kaydolmuşsa tekrar
yazmaz. Kısmi hatada önceki doğrulananlar kalır, sonraki işlemler durur.

Belirsiz POST veya mevcut aynı başlıklı kayıtta önce API listesini/ayrıntısını
salt okunur inceleyin. Gerçek ID'yi eşlemeye `"notebookId": 80` gibi ekleyin
(80 yalnız örnektir). Araç yalnız aynı dersteki başlık/belgesi tamamen eşit kaydı
benimser; farklı içeriği ezmez. Kayıt yokluğu kesinleşmeden durum dosyasını silip
yeniden POST denemeyin. Kaynak kökü/yolu değişirse yeni yerel kimlik oluşur.
Notebook başka derse taşınmaz; kaynakta eksilen veya sunucudan silinen kayıtlar
otomatik oluşturulmaz/silinmez. Aynı kaynak için tek kalıcı durum kaydı kullanın;
farklı kayıt dosyaları/bilgisayarlar arasında idempotency garantisi yoktur.

## 9. Hatalar, limitler ve veri kaybı koruması

| Durum | Ne yapılmalı? |
|---|---|
| Dersler/README/ALISTIRMALAR yok veya görev biçimi bozuk | Kaynak yolunu ve gerçek düzenini düzeltin; araç içerik uydurmaz |
| TM-DEMO manifesti/başlangıç/kontrol uyuşmazlığı | Manifest ve kaynak dosyalarını karşılaştırın; tam koleksiyon varsaymayın |
| Dışarıda kalacak alanlar / çıkış 2 | Dry-run raporunu okuyun; yalnız kabul edilen kapsam için kısmi onay kullanın |
| V2 ek modül/veri veya pytest engeli | Tek bağımsız program sözleşmesine uygun değil; kısmi onayla aşılamaz |
| Mevcut dersin boş kod/test alanları | Yedek ve etki kararı olmadan v2 geçiş onayı vermeyin |
| API bağlantı/timeout/TLS hatası | API adresi/çalışma ortamını kontrol edin; kaynak ayrıştırma hatası değildir |
| 401 / 403 / 503 giriş | Kimlik bilgisi, yönetici yetkisi veya API JWT yapılandırmasını kontrol edin |
| 409 / 413 / 429 | Sürüm/veri çakışmasını inceleyin; boyutu azaltın veya hız sınırını bekleyin; otomatik yazma tekrarı yok |
| Bozuk veya başka türe ait durum kaydı | Üzerine yazılmaz; doğru kayıt/şemayı seçin, belirsiz işlemi atlamayın |
| Notebook ders eşlemesi belirsiz | Açık eşleme ve API'de tek gerçek ders kodu sağlayın |

Ders paketi en fazla 5 MiB; kategori 50, kategori başına ders 500, ders başına görev 100.
Ders başlığı 150, Markdown 200000, üst kod/test 100000 karakter. V2 görev kodu
100000, beklenen çıktı 64000, stdin 32000 karakter; çıkış kodu 0–255, en fazla
30 yasak (her biri 1–100 karakter). Notebook dosyası ve API zarfı 2 MiB, başlığı
1–150 karakter. Limitler aşılırsa bilgi kesilerek sessizce aktarılmaz.

V2 çalıştırılabilir görevler için yalnız `gorevler/*.py` tek bağımsız başlangıç ve stdout kontrolünü destekler.
README/ALISTIRMALAR ana metne gider; LAB/TROUBLESHOOTING, ornek.py, ortak kontrol
programı ve ek belgeler için API arşiv alanı yoktur, kayıp raporunda belirtilir.
Dışa aktarım JSON'u daha geniş kaynak arşividir; API'ye tamamının gittiği varsayılmaz.
Harici notebook veri dosyaları/modülleri yüklenmez veya kurulmaz; bağlantıları JSON'da
kalır. Kayıtlı çıktıları/gizli değerleri paylaşım öncesi inceleyin; araç notebooku
loglamaz veya otomatik sansürleyip içeriğini değiştirmez.

Çıkış kodları: **0** başarılı listeleme/JSON, kabul edilen dry-run veya doğrulanmış
aktarım; **1** hata/doğrulanamayan işlem; **2** ders aktarımında kapsam onayı gerekli.
HTTP hata gövdeleri hassas bilgi içerebileceği için aktarım loguna yazılmaz.

## 10. Testler ve manuel doğrulama

Paket klasöründe:

```powershell
dart format --output=none --set-exit-if-changed bin lib test
dart analyze
dart test
```

Testler geçici kaynak ve sahte HTTP kullanır; kişisel `C:\dev` yollarına bağımlı
değildir. Keşif/Markdown/görev, kaynak koruma, DTO limitleri, tam ve artımlı ders
aktarımı, sunucu fark kütüphane yolu, notebook eşleme/CRUD/409/belirsiz yazma ve
dry-run denetlenir. Windows'ta bağlantı oluşturma izni yoksa ilgili sembolik bağ
testi atlanabilir; bu başarı sayılmaz. Güncel sonuçlar `raporlar/nisa/hafta-09.md`
içindedir. C# odaklı testler için `dart test test/csharp_test.dart` çalıştırın.

Gerçek notebook doğrulaması kaynaklar ve API hazır olduğunda ayrıca yapılmalı:
benzersiz başlıklı test kopyasıyla oluştur → doğru ders/GET içeriği → artımlı
atlama → kaynak kopyasında küçük değişiklik → aynı ID ile PUT/sürüm artışı.
Mevcut ders/görev ve eski notebookların değişmediği ayrıca kontrol edilmeli.
Sırları ekran kaydına/dosyaya yazmayın. Gerçek aktarım, mobil görüntüleme veya
kod çalıştırma doğrulamalarını birbirinin yerine raporlamayın.
