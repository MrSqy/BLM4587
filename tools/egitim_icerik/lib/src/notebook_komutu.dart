import 'dart:io';
import 'api_yukleyici.dart';
import 'notebook_durum.dart';
import 'notebook_kaynak.dart';
import 'notebook_yukleyici.dart';
import 'yukleme_plani.dart';

const notebookYardimi = '''Notebook yükleme:
  dart run bin/egitim_icerik.dart notebook-yukle --kaynak <klasor> --api <temel-adres> [--ders PY-01] [--esleme esleme.json] [--artimli] [--dry-run]
  --durum-dosyasi <dosya>  Ayrı notebook kaydı; build/notebook-aktarim-durumu.json.
  --zaman-asimi <saniye>   1–120; varsayılan 20.
Eşleme: {"ornek.ipynb":{"dersKodu":"PY-01","baslik":"Örnek","notebookId":42}}
notebookId isteğe bağlıdır; yalnız aynı sunucu içeriğine güvenli bağlama yapar.
Dry-run sıfır HTTP/kayıt yazımı. Gerçek yükleme yalnız loopback, JWT yönetici oturumu.
Sırlar süreçte EGITIM_EPOSTA/EGITIM_SIFRE ile verilir; argümana yazılmaz.''';

Future<int> notebookKomutu(
  List<String> args, {
  Map<String, String>? ortam,
  HttpGonder? gonder,
  void Function(String)? yaz,
}) async {
  final void Function(String) cikti = yaz ?? (s) => stdout.writeln(s);
  ApiBaglantisi? baglanti;
  try {
    if (args.length == 1 && {'--help', '-h'}.contains(args.single)) {
      cikti(notebookYardimi);
      return 0;
    }
    final degerler = <String, String>{};
    final bayraklar = <String>{};
    for (var i = 0; i < args.length; i++) {
      final a = args[i];
      if ({'--dry-run', '--artimli'}.contains(a)) {
        if (!bayraklar.add(a)) {
          throw YuklemeHatasi('Yinelenen notebook seçeneği.');
        }
      } else if ({
        '--kaynak',
        '--api',
        '--ders',
        '--esleme',
        '--durum-dosyasi',
        '--zaman-asimi',
      }.contains(a)) {
        if (degerler.containsKey(a) ||
            i + 1 >= args.length ||
            args[i + 1].startsWith('--')) {
          throw YuklemeHatasi('Notebook seçenek değeri eksik/yinelenmiş.');
        }
        degerler[a] = args[++i];
      } else {
        throw YuklemeHatasi(
          'Bilinmeyen notebook seçeneği; --help kullanın. Sırlar komut satırına verilmez.',
        );
      }
    }
    if (!degerler.containsKey('--kaynak') || !degerler.containsKey('--api')) {
      throw YuklemeHatasi('--kaynak ve --api zorunlu.');
    }
    final sure = int.tryParse(degerler['--zaman-asimi'] ?? '20');
    if (sure == null || sure < 1 || sure > 120) {
      throw YuklemeHatasi('Zaman aşımı 1–120 saniye olmalı.');
    }
    final temel = apiAdresi(degerler['--api']!);
    final kaynak = degerler['--kaynak']!;
    final dersler = degerler['--ders']?.split(',').map((s) => s.trim()).toSet();
    final notebooklar = notebooklariBul(
      kaynak,
      eslemeYolu: degerler['--esleme'],
      dersler: dersler,
    );
    final durum = NotebookDurum(
      degerler['--durum-dosyasi'] ?? 'build/notebook-aktarim-durumu.json',
      kaynak: kaynak,
    );
    durum.oku();
    cikti(
      'Notebook planı: ${notebooklar.length} dosya, ${notebooklar.map((n) => n.dersKodu).toSet().length} ders. Hedef: $temel',
    );
    for (final n in notebooklar) {
      final eski = durum.kayit(durum.anahtar(temel, kaynak, n.goreliYol));
      final etiket = eski == null
          ? (n.notebookId == null ? 'YENİ' : 'BAĞLANACAK')
          : eski['durum'] != 'dogrulandi'
          ? 'BEKLEYEN/BELİRSİZ — önce geri okuma veya açık bağlama gerekli'
          : eski['dersKodu'] != n.dersKodu
          ? 'ENGELLİ — ders ilişkisi değişmiş'
          : eski['ozet'] == notebookOzeti(n.paket(eski['egitimId'] as int)) &&
                bayraklar.contains('--artimli')
          ? 'ATLANACAK (yerel kayıt; sunucu gerçek işlemde okunacak)'
          : 'GÜNCELLENECEK';
      cikti(
        '$etiket ${n.goreliYol} → ${n.dersKodu} / ${n.baslik}; ${(n.icerik['cells'] as List).length} hücre.',
      );
    }
    if (bayraklar.contains('--dry-run')) {
      cikti(
        'DRY-RUN: HTTP isteği ve kayıt yazımı yok. API ders kimliği, oturum ve sunucu sürümü kontrol edilmedi. Kod çalıştırılmadı.',
      );
      return 0;
    }
    if (!yerelAdres(temel)) {
      throw YuklemeHatasi(
        'Notebook yazımı yalnız loopback hedefte desteklenir.',
      );
    }
    final env = ortam ?? Platform.environment;
    baglanti = gonder == null
        ? ApiBaglantisi(zamanAsimi: Duration(seconds: sure))
        : null;
    await NotebookYukleyici(
      temel,
      gonder ?? baglanti!.gonder,
      durum,
      kaynak,
      cikti,
    ).yukle(
      notebooklar,
      eposta: env['EGITIM_EPOSTA'] ?? '',
      sifre: env['EGITIM_SIFRE'] ?? '',
      artimli: bayraklar.contains('--artimli'),
    );
    cikti('Notebook aktarımı geri okumayla doğrulandı; kod çalıştırılmadı.');
    return 0;
  } on YuklemeHatasi catch (e) {
    cikti('Hata: ${e.mesaj}');
    return 1;
  } on FormatException catch (e) {
    cikti('Notebook hatası: ${e.message}');
    return 1;
  } on FileSystemException catch (e) {
    cikti('Notebook/durum dosyası okunamadı veya yazılamadı: ${e.path}');
    return 1;
  } finally {
    baglanti?.kapat();
  }
}
