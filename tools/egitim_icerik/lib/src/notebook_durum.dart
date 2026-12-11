import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'artimli_aktarim.dart';
import 'yukleme_plani.dart';

/// Ders kayıtlarından ayrı şema. Bekleyen yazma niyeti başarı kaydı değildir.
class NotebookDurum {
  final ArtimliDurum _dosyaKorumasi;
  Map<String, dynamic> _kayitlar = {};
  NotebookDurum(String yol, {required String kaynak})
    : _dosyaKorumasi = ArtimliDurum(yol, kaynak: kaynak);
  File get dosya => _dosyaKorumasi.dosya;
  Future<T> kilitli<T>(Future<T> Function() islem) =>
      _dosyaKorumasi.kilitli(islem);

  String anahtar(Uri hedef, String kaynak, String goreliYol) {
    var kok = p.normalize(Directory(kaynak).resolveSymbolicLinksSync());
    if (Platform.isWindows) kok = kok.toLowerCase();
    return paketOzeti({
      'hedef': apiAdresi(hedef.toString()).normalizePath().toString(),
      'kaynak': kok,
      'yol': goreliYol,
    }, dersSiralamasi: false);
  }

  void oku() {
    _kayitlar = {};
    if (FileSystemEntity.typeSync(dosya.path, followLinks: false) ==
        FileSystemEntityType.link) {
      throw YuklemeHatasi('Notebook durum dosyası sembolik bağlantı olamaz.');
    }
    if (!dosya.existsSync()) return;
    try {
      if (dosya.lengthSync() > 8 * 1024 * 1024) throw const FormatException();
      final veri = jsonDecode(dosya.readAsStringSync(encoding: utf8));
      if (veri is! Map ||
          veri['notebookDurumSurumu'] != 1 ||
          veri['kayitlar'] is! Map) {
        throw const FormatException();
      }
      for (final e in (veri['kayitlar'] as Map).entries) {
        final v = e.value;
        if (e.key is! String ||
            !RegExp(r'^[a-f0-9]{64}$').hasMatch(e.key as String) ||
            v is! Map ||
            !{
              'dogrulandi',
              'olusturma-belirsiz',
              'yazma-bekliyor',
            }.contains(v['durum']) ||
            v['dersKodu'] is! String ||
            v['egitimId'] is! int ||
            v['egitimId'] < 1 ||
            v['hedefOzeti'] is! String ||
            !RegExp(r'^[a-f0-9]{64}$').hasMatch(v['hedefOzeti'] as String)) {
          throw const FormatException();
        }
        if (v['durum'] != 'olusturma-belirsiz' &&
            (v['id'] is! int ||
                v['id'] < 1 ||
                v['surum'] is! int ||
                v['surum'] < 1 ||
                v['ozet'] is! String ||
                !RegExp(r'^[a-f0-9]{64}$').hasMatch(v['ozet'] as String))) {
          throw const FormatException();
        }
      }
      _kayitlar = Map<String, dynamic>.from(veri['kayitlar'] as Map);
    } on FormatException {
      throw YuklemeHatasi(
        '${dosya.path}: geçersiz/başka türde notebook durum kaydı; üzerine yazılmadı.',
      );
    } on TypeError {
      throw YuklemeHatasi('${dosya.path}: geçersiz notebook durum yapısı.');
    }
  }

  Map<String, dynamic>? kayit(String key) => _kayitlar[key] == null
      ? null
      : Map<String, dynamic>.from(_kayitlar[key] as Map);

  void yaz(String key, Map<String, dynamic>? veri) {
    final yeni = {..._kayitlar};
    if (veri == null) {
      yeni.remove(key);
    } else {
      yeni[key] = veri;
    }
    final gecici = File(
      '${dosya.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      gecici.writeAsStringSync(
        '${jsonEncode({'notebookDurumSurumu': 1, 'kayitlar': yeni})}\n',
        encoding: utf8,
        flush: true,
      );
      gecici.renameSync(dosya.path);
      _kayitlar = yeni;
    } finally {
      if (gecici.existsSync()) gecici.deleteSync();
    }
  }
}
