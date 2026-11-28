import 'dart:async';

import 'package:egitim_platformu/ekranlar/notebook_goruntuleyici_ekrani.dart';
import 'package:egitim_platformu/modeller/notebook.dart';
import 'package:egitim_platformu/modeller/notebook_duzenleyici.dart';
import 'package:egitim_platformu/servisler/notebook_oturumu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ekran testleri için ağ kullanmayan çalıştırıcı.
class _SahteCalistirici extends ChangeNotifier implements NotebookCalistirici {
  final List<List<String>> istekler = [];
  int durdurmaSayisi = 0;
  Completer<NotebookCalismaSonucu>? bekleyen;
  Object? hata;
  String bitisDurumu = 'tamamlandi';
  String Function(String kod) durumu = (_) => 'ok';

  @override
  NotebookOturumDurumu get durum => NotebookOturumDurumu.hazir;

  @override
  int azamiHucre = 32;

  @override
  Future<NotebookCalismaSonucu> calistir(
    List<String> hucreler, {
    void Function(int sira, HucreSonucu sonuc)? hucreGeldi,
  }) async {
    istekler.add(hucreler);
    if (hata case final hata?) throw hata;
    if (bekleyen case final bekleyen?) return bekleyen.future;
    final sonuclar = <HucreSonucu>[];
    for (final (i, kod) in hucreler.indexed) {
      final sonuc = HucreSonucu(durumu(kod), [
        AkisCiktisi(akisAdi: 'stdout', metin: 'çıktı: $kod\n'),
      ]);
      sonuclar.add(sonuc);
      hucreGeldi?.call(i, sonuc);
    }
    return NotebookCalismaSonucu(bitisDurumu, sonuclar);
  }

  @override
  Future<void> durdur() async {
    durdurmaSayisi++;
    bekleyen?.complete(const NotebookCalismaSonucu('durduruldu', []));
  }

  @override
  Future<void> kapat() async {}
}

NotebookBelgesi _notebook() => NotebookBelgesi(
  nbformat: 4,
  nbformatMinor: 5,
  metadata: const {},
  hucreler: [
    KodHucresi(
      id: 'a',
      metadata: const {},
      kaynak: 'x = 1',
      calistirmaSayisi: null,
      ciktilar: const [],
    ),
    MarkdownHucresi(
      id: 'm',
      metadata: const {},
      kaynak: 'Açıklama',
      ekler: const {},
    ),
    KodHucresi(
      id: 'b',
      metadata: const {},
      kaynak: 'print(x)',
      calistirmaSayisi: null,
      ciktilar: [AkisCiktisi(akisAdi: 'stdout', metin: 'eski çıktı\n')],
    ),
  ],
);

Future<void> _ac(WidgetTester tester, NotebookCalistirici? calistirici) async {
  await tester.pumpWidget(
    MaterialApp(
      home: NotebookGoruntuleyiciEkrani(
        notebook: _notebook(),
        calistirici: calistirici,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('çalıştırıcı yoksa çalıştırma düğmeleri gösterilmez', (
    tester,
  ) async {
    await _ac(tester, null);
    expect(find.byKey(const ValueKey('tumunuCalistir')), findsNothing);
    expect(find.byKey(const ValueKey('calistir_0')), findsNothing);
  });

  testWidgets(
    'hücre çalıştırınca önceki kod hücreleri de gönderilir, yalnız hedef güncellenir',
    (tester) async {
      final calistirici = _SahteCalistirici();
      await _ac(tester, calistirici);

      await tester.tap(find.byKey(const ValueKey('calistir_2')));
      await tester.pumpAndSettle();

      expect(calistirici.istekler.single, ['x = 1', 'print(x)']);
      expect(find.text('çıktı: print(x)'), findsOneWidget);
      expect(find.text('eski çıktı'), findsNothing);
      expect(find.text('çıktı: x = 1'), findsNothing);
      expect(find.text('Çalıştırma [2]'), findsOneWidget);
      expect(find.text('Kaydedilmemiş değişiklikler var.'), findsOneWidget);
    },
  );

  testWidgets('tümünü çalıştır bütün kod hücrelerinin çıktısını yeniler', (
    tester,
  ) async {
    final calistirici = _SahteCalistirici();
    await _ac(tester, calistirici);

    await tester.tap(find.byKey(const ValueKey('tumunuCalistir')));
    await tester.pumpAndSettle();

    expect(calistirici.istekler.single, ['x = 1', 'print(x)']);
    expect(find.text('çıktı: x = 1'), findsOneWidget);
    expect(find.text('çıktı: print(x)'), findsOneWidget);
    expect(find.text('Çalıştırma [1]'), findsOneWidget);
  });

  testWidgets('çalışırken durdur düğmesi görünür ve çalışmayı durdurur', (
    tester,
  ) async {
    final calistirici = _SahteCalistirici()..bekleyen = Completer();
    await _ac(tester, calistirici);

    await tester.tap(find.byKey(const ValueKey('calistir_0')));
    await tester.pump();
    expect(find.text('Çalışıyor…'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.byKey(const ValueKey('tumunuCalistir')), findsNothing);
    // Çalışma sürerken başka hücre başlatılamaz.
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('calistir_2')))
          .onPressed,
      isNull,
    );

    await tester.tap(find.byKey(const ValueKey('calismayiDurdur')));
    await tester.pumpAndSettle();
    expect(calistirici.durdurmaSayisi, 1);
    expect(find.text('Çalışma durduruldu.'), findsOneWidget);
    expect(find.byKey(const ValueKey('tumunuCalistir')), findsOneWidget);
    expect(find.text('eski çıktı'), findsOneWidget);
  });

  testWidgets('oturum hatası kullanıcıya gösterilir', (tester) async {
    final calistirici = _SahteCalistirici()
      ..hata = const NotebookOturumHatasi('Sunucuya ulaşılamıyor.');
    await _ac(tester, calistirici);

    await tester.tap(find.byKey(const ValueKey('calistir_0')));
    await tester.pumpAndSettle();
    expect(find.text('Sunucuya ulaşılamıyor.'), findsOneWidget);
    expect(find.text('Çalıştırılmadı'), findsNWidgets(2));
  });

  testWidgets('önceki hücre hata verirse uyarı gösterilir', (tester) async {
    final calistirici = _SahteCalistirici()
      ..durumu = (kod) => kod == 'x = 1' ? 'error' : 'ok';
    await _ac(tester, calistirici);

    await tester.tap(find.byKey(const ValueKey('calistir_2')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1. kod hücresi) hata verdi'), findsOneWidget);
  });

  testWidgets('zaman aşımı açıklaması gösterilir', (tester) async {
    final calistirici = _SahteCalistirici()..bitisDurumu = 'zaman_asimi';
    await _ac(tester, calistirici);

    await tester.tap(find.byKey(const ValueKey('calistir_0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('süre sınırını'), findsOneWidget);
  });

  testWidgets('hücre sınırı aşılınca istek gönderilmez', (tester) async {
    final calistirici = _SahteCalistirici()..azamiHucre = 1;
    await _ac(tester, calistirici);

    await tester.tap(find.byKey(const ValueKey('tumunuCalistir')));
    await tester.pumpAndSettle();
    expect(calistirici.istekler, isEmpty);
    expect(find.textContaining('en fazla 1 kod hücresi'), findsOneWidget);
  });

  test(
    'düzenleyici kod hücresinin çıktısını günceller, markdown hücresini reddeder',
    () {
      final duzenleyici = NotebookDuzenleyici(_notebook());
      duzenleyici.ciktilariGuncelle(0, [
        AkisCiktisi(akisAdi: 'stdout', metin: '1\n'),
      ], 4);
      final hucre = duzenleyici.hucreler[0] as KodHucresi;
      expect(hucre.calistirmaSayisi, 4);
      expect(hucre.kaynak, 'x = 1');
      expect(hucre.id, 'a');
      expect(duzenleyici.degisti, isTrue);
      expect(
        () => duzenleyici.ciktilariGuncelle(1, const [], 1),
        throwsArgumentError,
      );
      expect(
        duzenleyici.belge.toJson()['cells'][0]['outputs'][0]['text'],
        '1\n',
      );
    },
  );
}
