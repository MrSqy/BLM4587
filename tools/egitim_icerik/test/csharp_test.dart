import 'dart:convert';
import 'dart:io';
import 'package:egitim_icerik/egitim_icerik.dart';
import 'package:egitim_icerik/src/artimli_aktarim.dart';
import 'package:egitim_icerik/src/yukleme_komutu.dart';
import 'package:egitim_icerik/src/yukleme_plani.dart';
import 'package:test/test.dart';

void main() {
  late Directory tmp;
  late String kok;
  File yaz(String ad, String metin) {
    final f = File('$kok/dersler/$ad');
    f.parent.createSync(recursive: true);
    return f..writeAsStringSync(metin);
  }

  const metin = '''# Alıştırmalar
## Görev 1 — Selam
**Dosya:** `gorevler/selam.cs`

**Beklenen çıktı:**

```text
Çay
```
## Görev 2 — Neden?
**Kabul ölçütü:** Açıkla.
''';
  const secim = {'CS-02', 'CS-10'};
  Map<String, dynamic> oku() => egitimleriAktar(kok, dersKodlari: secim);
  YuklemePlani plan() => yuklemePlani(oku(), secim);
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('cs-');
    kok = '${tmp.path}/kaynak';
    for (final kod in secim) {
      yaz('$kod/README.md', '# $kod — Konu\n\nAnlatım');
      yaz('$kod/ALISTIRMALAR.md', metin);
      yaz('$kod/gorevler/selam.cs', '// Başla\n');
      yaz('$kod/cozumler/selam.cs', 'GİZLİ');
      yaz('$kod/obj/derleme.cs', 'GİZLİ');
    }
    yaz('CS-08/README.md', 'seçilmeyen eksik ders');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('CS keşfi, sayısal seçim, çözüm dışlama ve v2 Markdown', () {
    expect(dersKlasorleriniBul(kok), hasLength(3));
    final veri = oku();
    expect(jsonEncode(veri), isNot(contains('GİZLİ')));
    final p = plan();
    expect(p.dersler.map((d) => d['kod']), ['CS-02', 'CS-10']);
    expect(p.paket['kategoriler'][0]['kisaltma'], 'CS');
    final d = p.dersler.first;
    expect(d['icerikMarkdown'], contains('Anlatım'));
    final g = d['gorevler'][0];
    expect(g['aciklama'], contains('```csharp\n// Başla\n```'));
    expect(g['aciklama'], contains('Çay'));
    expect(g['tur'], 'aciklama');
    expect(g['kontrol'], isNull);
    expect(g['baslangicDosyasi'], isNull);
    expect(g['baslangicKodu'], '');
    expect(d['gorevler'][1]['aciklama'], isNot(contains('csharp')));
    expect(
      () => yuklemePlani(veri, secim, surum: 1),
      throwsA(isA<YuklemeHatasi>()),
    );
  });
  test('Özel test, proje, eksik dosya ve çıktı reddedilir', () {
    for (final bozuk in [
      metin.replaceFirst('**Dosya:', '**Sınanan:'),
      metin.replaceFirst('**Dosya:', '**Proje:'),
      metin.replaceFirst('selam.cs', 'yok.cs'),
      metin.replaceFirst('Beklenen çıktı', 'Sonuç'),
    ]) {
      yaz('CS-02/ALISTIRMALAR.md', bozuk);
      expect(oku, throwsFormatException);
    }
  });
  test('Markdown eklenince DTO sınırı aşılırsa kesilmez', () {
    yaz('CS-02/gorevler/selam.cs', 'x' * 50000);
    expect(plan, throwsA(isA<YuklemeHatasi>()));
  });
  test('Yerel SHA-256 başlangıç ve çıktı değişikliğini ayrı algılar', () {
    final hedef = Uri.parse('http://localhost:5080/');
    final durum = ArtimliDurum('${tmp.path}/test.json', kaynak: kok);
    List<ArtimliDers> ayir() => durum.ayir(plan(), hedef);
    for (final d in ayir()) {
      expect(d.durum, 'yeni');
      durum.dogrulandi(hedef, d.plan);
    }
    expect(ayir().map((d) => d.durum), everyElement('degismemis'));
    yaz('CS-02/gorevler/selam.cs', '// değişti');
    expect(ayir().map((d) => d.durum), ['degismis', 'degismemis']);
    yaz('CS-10/ALISTIRMALAR.md', metin.replaceFirst('Çay', 'Su'));
    expect(ayir().map((d) => d.durum), everyElement('degismis'));
  });
  test('CS dry-run onaysız engelli, onaylı ağsız ve kayıtsız', () async {
    final dosya = '${tmp.path}/dry.json';
    for (final onay in [false, true]) {
      final log = <String>[];
      final sonuc = await yuklemeKomutu(
        [
          '--kaynak',
          kok,
          '--api',
          'http://localhost:5080',
          '--ders',
          'CS-02',
          '--dry-run',
          '--artimli',
          '--durum-dosyasi',
          dosya,
          if (onay) '--kismi-aktarimi-onayla',
        ],
        yaz: log.add,
        gonder: (_, _, _, _) async => fail('HTTP'),
      );
      expect(sonuc, onay ? 0 : 2);
      expect(log.join('\n'), contains('çalıştırılabilir C#'));
      expect(File(dosya).existsSync(), isFalse);
    }
  });
}
