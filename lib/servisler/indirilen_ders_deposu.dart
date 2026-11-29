import 'dart:convert';
import 'dart:io';

import '../modeller/egitim.dart';
import 'yerel_dosya_deposu.dart';

class IndirilenDersDeposu {
  final YerelDosyaDeposu dosyalar;
  const IndirilenDersDeposu({this.dosyalar = yerelDosyaDeposu});

  static const _klasor = 'indirilen-dersler';

  Future<void> indir(String sunucu, String? hesap, Egitim ders) {
    if (!ders.erisilebilir || (hesap == null && !ders.misafireAcik)) {
      throw StateError('Bu ders indirilemiyor.');
    }
    final veri = ders.toJson()
      ..remove('testKodu')
      ..['gorevler'] = [
        for (final gorev in ders.gorevler) gorev.toJson()..remove('kontrol'),
      ];
    return dosyalar.yaz(
      _klasor,
      sunucu,
      hesap,
      '${ders.id}.json',
      jsonEncode(veri),
    );
  }

  Future<({List<Egitim> dersler, int okunamayan})> liste(
    String sunucu,
    String? hesap,
  ) async {
    final dersler = <Egitim>[];
    var okunamayan = 0;
    final dosyaAdi = RegExp(r'^(\d+)\.json$');
    for (final dosya in await dosyalar.dosyalariListele(
      _klasor,
      sunucu,
      hesap,
    )) {
      final kimlik = dosyaAdi.firstMatch(dosya.uri.pathSegments.last)?.group(1);
      final id = kimlik == null ? null : int.tryParse(kimlik);
      if (id == null) continue;
      try {
        final json = jsonDecode(await dosya.readAsString());
        if (json is! Map<String, dynamic>) {
          throw const FormatException('Geçersiz ders kaydı.');
        }
        final ders = Egitim.fromJson(json);
        if (ders.id != id ||
            !ders.erisilebilir ||
            (hesap == null && !ders.misafireAcik)) {
          throw const FormatException('Ders ve kayıt kapsamı eşleşmiyor.');
        }
        dersler.add(ders);
      } on FormatException {
        okunamayan++;
      } on FileSystemException {
        okunamayan++;
      } on TypeError {
        okunamayan++;
      }
    }
    dersler.sort((a, b) {
      final kodSirasi = a.kod.compareTo(b.kod);
      return kodSirasi == 0 ? a.id.compareTo(b.id) : kodSirasi;
    });
    return (dersler: dersler, okunamayan: okunamayan);
  }
}
