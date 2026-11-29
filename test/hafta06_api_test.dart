import 'dart:convert';
import 'dart:io';

import 'package:egitim_platformu/servisler/api_istemcisi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('yönetimde PUT ve gövdesiz DELETE Bearer ile gönderilir', () async {
    final istekler = <http.Request>[];
    final api = ApiIstemcisi(
      adres: 'http://127.0.0.1:5080/api/mobil/',
      istemci: MockClient((istek) async {
        istekler.add(istek);
        return http.Response('', 204);
      }),
    )..tokenOku = () => 'yonetici-token';
    const yol = 'yonetim/egitimler/1/gorevler/7';
    expect(
      await api.iste(yol, metot: 'PUT', veri: {'baslik': 'Görev'}),
      isNull,
    );
    expect(await api.iste(yol, metot: 'DELETE'), isNull);
    expect(istekler.map((i) => i.method), ['PUT', 'DELETE']);
    expect(istekler.map((i) => i.headers['authorization']), [
      'Bearer yonetici-token',
      'Bearer yonetici-token',
    ]);
    expect(jsonDecode(istekler.first.body), {'baslik': 'Görev'});
    expect(istekler.last.body, '');
  });

  test(
    'WebSocket gerçek HTTP yükseltmesi ve Bearer ile ping pong yapar',
    () async {
      final sunucu = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => sunucu.close(force: true));
      final api = ApiIstemcisi(
        adres: 'http://127.0.0.1:${sunucu.port}/api/mobil/',
      )..tokenOku = () => 'notebook-token';
      late Uri adres;
      late String? kimlik;
      sunucu.listen((istek) async {
        adres = istek.uri;
        kimlik = istek.headers.value(HttpHeaders.authorizationHeader);
        final soket = await WebSocketTransformer.upgrade(istek);
        soket.add('{"tur":"baglandi","oturumId":"deneme","notebookId":4}');
        await for (final mesaj in soket) {
          if (mesaj == '{"tur":"ping"}') {
            soket.add('{"tur":"pong","oturumId":"deneme"}');
          }
        }
      });

      final soket = await api.notebookBaglan(notebookId: 4);
      addTearDown(soket.close);
      final mesajlar = <String>[];
      await for (final mesaj in soket.timeout(const Duration(seconds: 5))) {
        final veri = jsonDecode(mesaj as String) as Map;
        mesajlar.add(veri['tur'] as String);
        if (mesajlar.length == 1) {
          soket.add('{"tur":"ping"}');
        } else {
          break;
        }
      }
      expect(mesajlar, ['baglandi', 'pong']);
      expect(adres.path, '/api/mobil/notebook-oturumu');
      expect(adres.queryParameters, {'notebookId': '4'});
      expect(kimlik, 'Bearer notebook-token');
    },
  );

  test('WebSocket yönlendirmesinde adrese ikinci istek gönderilmez', () async {
    final sunucu = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => sunucu.close(force: true));
    final api = ApiIstemcisi(
      adres: 'http://127.0.0.1:${sunucu.port}/api/mobil/',
    )..tokenOku = () => 'notebook-token';
    var istekSayisi = 0;
    sunucu.listen((istek) async {
      istekSayisi++;
      if (istek.uri.path == '/api/mobil/notebook-oturumu') {
        await istek.response.redirect(Uri.parse('/baska-yol'));
      } else {
        await istek.response.close();
      }
    });
    await expectLater(api.notebookBaglan(), throwsA(isA<ApiHatasi>()));
    expect(istekSayisi, 1);
  });
}
