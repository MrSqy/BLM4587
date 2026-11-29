import 'dart:convert';

import 'package:egitim_platformu/ekranlar/yonetim_ekrani.dart';
import 'package:egitim_platformu/servisler/oturum_servisi.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'destek/oturum_destegi.dart';

void main() {
  testWidgets('görev düzenlenip pasifleştirildiğinde liste yenilenir', (
    tester,
  ) async {
    final onceki = oturumServisi;
    final gorev = <String, dynamic>{
      'id': 11,
      'no': 1,
      'baslik': 'İlk başlık',
      'aciklama': '',
      'tur': 'aciklama',
      'aktif': true,
    };
    final oturum = oturumYaniti();
    oturum['kullanici'] = <String, dynamic>{
      ...(oturum['kullanici'] as Map<String, String>),
      'yonetici': true,
    };
    oturumServisi = denemeOturumu(
      yanit: (istek) async {
        if (istek.url.path.endsWith('/hesap/giris')) return jsonYanit(oturum);
        expect(istek.headers['authorization'], 'Bearer test-token');
        switch (istek.method) {
          case 'GET':
            expect(istek.url.path, endsWith('/egitimler/42/gorevler'));
            return jsonYanit([gorev]);
          case 'PUT':
            expect(istek.url.path, endsWith('/egitimler/42/gorevler/11'));
            gorev['baslik'] = (jsonDecode(istek.body) as Map)['baslik'];
          case 'DELETE':
            expect(istek.url.path, endsWith('/egitimler/42/gorevler/11'));
            gorev['aktif'] = false;
        }
        return http.Response('', 204);
      },
    );
    try {
      await oturumServisi.giris('yonetici@ornek.com', 'Test123!');
      await tester.pumpWidget(
        const MaterialApp(home: YonetimEkrani(egitimId: 42)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('İlk başlık'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Yeni başlık');
      final kaydet = find.widgetWithText(FilledButton, 'Kaydet');
      await tester.ensureVisible(kaydet);
      await tester.tap(kaydet);
      await tester.pumpAndSettle();
      expect(find.text('Yeni başlık'), findsOneWidget);
      expect(find.text('İlk başlık'), findsNothing);

      await tester.tap(find.byTooltip('İşlemler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pasifleştir'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Pasifleştir'));
      await tester.pumpAndSettle();
      expect(find.text('1 · aciklama · Pasif'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      oturumServisi.dispose();
      oturumServisi = onceki;
    }
  });
}
