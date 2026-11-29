import 'dart:io';

import 'package:egitim_platformu/ekranlar/ders_ekrani.dart';
import 'package:egitim_platformu/ekranlar/indirilen_dersler_ekrani.dart';
import 'package:egitim_platformu/modeller/egitim.dart';
import 'package:egitim_platformu/modeller/gorev.dart';
import 'package:egitim_platformu/servisler/api_istemcisi.dart';
import 'package:egitim_platformu/servisler/egitim_servisi.dart';
import 'package:egitim_platformu/servisler/indirilen_ders_deposu.dart';
import 'package:egitim_platformu/servisler/oturum_servisi.dart';
import 'package:egitim_platformu/servisler/yerel_dosya_deposu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

const _sunucu = 'http://localhost:5080/api/mobil/';
const _ders = Egitim(
  id: 1,
  kategoriId: 1,
  kod: 'PY-01',
  baslik: 'İlk ders',
  icerikMarkdown:
      'Yerel ders içeriği\n\n![Örnek görsel](https://example.test/resim.png)',
  baslangicKodu: '# Başlangıç',
  testKodu: 'Öğrenciye sunulmayan test',
  misafireAcik: true,
  erisilebilir: true,
  gorevler: [
    Gorev(
      id: 10,
      egitimId: 1,
      no: 1,
      baslik: 'Satırları say',
      aciklama: 'Boş olmayan satırları say.',
      baslangicKodu: 'print(0)',
      kontrol: GorevKontrolu(beklenenCikti: '2'),
    ),
  ],
);
const _korumali = Egitim(
  id: 2,
  kategoriId: 1,
  kod: 'PY-02',
  baslik: 'Korumalı ders',
  erisilebilir: true,
);

class _TekDersServisi extends SahteEgitimServisi {
  @override
  Future<Egitim?> egitimGetir(int id) async => _ders;
}

class _BellekteDersler extends IndirilenDersDeposu {
  Egitim? _kayit;

  @override
  Future<void> indir(String sunucu, String? hesap, Egitim ders) async {
    _kayit = ders;
  }

  @override
  Future<({List<Egitim> dersler, int okunamayan})> liste(
    String sunucu,
    String? hesap,
  ) async => (dersler: [?_kayit], okunamayan: 0);
}

class _OturumDeposu implements OturumDeposu {
  @override
  Future<String?> oku() async => null;
  @override
  Future<void> yaz(String? veri) async {}
}

void main() {
  test(
    'ders içeriği çevrimdışı saklanır; sunucu, hesap ve misafir ayrılır',
    () async {
      final dizin = await Directory.systemTemp.createTemp('blm-cevrimdisi-');
      addTearDown(() => dizin.delete(recursive: true));
      final dosyalar = YerelDosyaDeposu(dizin: () async => dizin);
      final depo = IndirilenDersDeposu(dosyalar: dosyalar);

      await depo.indir(_sunucu, 'ogrenci', _korumali);
      await depo.indir(_sunucu, null, _ders);
      await expectLater(
        Future.sync(() => depo.indir(_sunucu, null, _korumali)),
        throwsStateError,
      );

      final yeniden = IndirilenDersDeposu(dosyalar: dosyalar);
      final misafir = (await yeniden.liste(_sunucu, null)).dersler.single;
      expect(misafir.icerikMarkdown, _ders.icerikMarkdown);
      expect(misafir.baslangicKodu, _ders.baslangicKodu);
      expect(misafir.gorevler.single.baslangicKodu, 'print(0)');
      expect(misafir.testKodu, isEmpty);
      expect(misafir.gorevler.single.kontrol, isNull);
      expect((await yeniden.liste(_sunucu, 'ogrenci')).dersler.single.id, 2);
      expect((await yeniden.liste(_sunucu, 'diger')).dersler, isEmpty);
      expect(
        (await yeniden.liste('https://diger.invalid/', 'ogrenci')).dersler,
        isEmpty,
      );

      await dosyalar.yaz('indirilen-dersler', _sunucu, null, '9.json', '{');
      final kismi = await yeniden.liste(_sunucu, null);
      expect(kismi.dersler.single.id, 1);
      expect(kismi.okunamayan, 1);
    },
  );

  testWidgets('normal ders ekranından indirilir ve ağ kullanmadan açılır', (
    tester,
  ) async {
    final depo = _BellekteDersler();
    final istemci = MockClient(
      (_) async => throw StateError('Ağ kullanılmamalı.'),
    );
    final oturum = OturumServisi(
      ApiIstemcisi(istemci: istemci),
      _OturumDeposu(),
    );
    addTearDown(istemci.close);
    addTearDown(oturum.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: DersEkrani(
          ozet: _ders,
          servis: _TekDersServisi(),
          indirilenler: depo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Çevrimdışı indir'));
    await tester.pumpAndSettle();
    expect(find.text('Ders çevrimdışı okumaya hazır.'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('indirilenler'),
        home: IndirilenDerslerEkrani(oturum: oturum, depo: depo),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('İlk ders'));
    await tester.pumpAndSettle();
    expect(find.text('Yerel ders içeriği'), findsOneWidget);
    expect(find.text('Örnek görsel (çevrimdışı)'), findsOneWidget);
    expect(find.text('Test Et'), findsNothing);
    await tester.tap(find.text('1. Satırları say'));
    await tester.pumpAndSettle();
    expect(find.text('Boş olmayan satırları say.'), findsOneWidget);
  });
}
