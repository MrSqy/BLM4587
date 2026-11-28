import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:egitim_platformu/modeller/notebook.dart';
import 'package:egitim_platformu/servisler/notebook_oturumu.dart';
import 'package:flutter_test/flutter_test.dart';

/// API'deki /api/notebook/oturum ucunun sözleşmesine uyan yerel sahte sunucu.
class _SahteSunucu {
  final HttpServer _sunucu;
  final List<Map<String, dynamic>> alinanlar = [];
  final List<String?> yetkiler = [];
  final List<WebSocket> soketler = [];

  /// Gelen her mesaja verilecek yanıtları üretir.
  FutureOr<void> Function(WebSocket soket, Map<String, dynamic> mesaj)? yanitla;
  int durumKodu = HttpStatus.switchingProtocols;
  bool hazirGonder = true;

  _SahteSunucu._(this._sunucu) {
    _sunucu.listen((istek) async {
      yetkiler.add(istek.headers.value(HttpHeaders.authorizationHeader));
      if (durumKodu != HttpStatus.switchingProtocols) {
        istek.response.statusCode = durumKodu;
        await istek.response.close();
        return;
      }
      final soket = await WebSocketTransformer.upgrade(istek);
      soketler.add(soket);
      if (hazirGonder) {
        soket.add(
          jsonEncode({'tur': 'hazir', 'cekirdek': 'python3', 'azamiHucre': 3}),
        );
      }
      soket.listen((ham) async {
        final mesaj = jsonDecode(ham as String) as Map<String, dynamic>;
        alinanlar.add(mesaj);
        await yanitla?.call(soket, mesaj);
      });
    });
  }

  static Future<_SahteSunucu> baslat() async =>
      _SahteSunucu._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  Uri get adres =>
      Uri.parse('ws://127.0.0.1:${_sunucu.port}/api/notebook/oturum');

  Future<void> kapat() => _sunucu.close(force: true);
}

void _gonder(WebSocket soket, Map<String, dynamic> mesaj) =>
    soket.add(jsonEncode(mesaj));

/// Her hücrenin kodunu stdout çıktısı olarak geri veren, başarılı bir çalışma.
FutureOr<void> _basariliCalisma(WebSocket soket, Map<String, dynamic> mesaj) {
  if (mesaj['tur'] != 'calistir') return null;
  final id = mesaj['istekId'];
  final hucreler = (mesaj['hucreler'] as List).cast<String>();
  _gonder(soket, {
    'tur': 'basladi',
    'istekId': id,
    'hucreSayisi': hucreler.length,
  });
  for (final (i, kod) in hucreler.indexed) {
    _gonder(soket, {
      'tur': 'hucre',
      'istekId': id,
      'sira': i,
      'durum': 'ok',
      'ciktilar': [
        {'output_type': 'stream', 'name': 'stdout', 'text': '$kod\n'},
      ],
    });
  }
  _gonder(soket, {'tur': 'bitti', 'istekId': id, 'durum': 'tamamlandi'});
  return null;
}

void main() {
  late _SahteSunucu sunucu;
  String? token;

  NotebookOturumIstemcisi istemci({
    Duration calisma = const Duration(seconds: 5),
    bool wss = false,
    Uri? adres,
  }) {
    final yeni = NotebookOturumIstemcisi(
      adres: adres ?? sunucu.adres,
      tokenOku: () => token,
      baglanmaSuresi: const Duration(seconds: 2),
      calismaSuresi: calisma,
      wssZorunlu: wss,
    );
    addTearDown(yeni.dispose);
    return yeni;
  }

  setUp(() async {
    token = 'gecerli-token';
    sunucu = await _SahteSunucu.baslat();
    sunucu.yanitla = _basariliCalisma;
  });

  tearDown(() => sunucu.kapat());

  test('API adresinden WebSocket adresini türetir', () {
    expect(
      NotebookOturumIstemcisi.adresiTuret(
        Uri.parse('http://10.0.2.2:5080/api/mobil/'),
      ),
      Uri.parse('ws://10.0.2.2:5080/api/notebook/oturum'),
    );
    expect(
      NotebookOturumIstemcisi.adresiTuret(
        Uri.parse('https://ornek.test/api/mobil/?x=1'),
      ),
      Uri.parse('wss://ornek.test/api/notebook/oturum'),
    );
  });

  test(
    'token ile bağlanır, hücreleri gönderir ve sonuçları sırayla alır',
    () async {
      final oturum = istemci();
      final gelenler = <int>[];
      final sonuc = await oturum.calistir([
        'x = 1',
        'print(x)',
      ], hucreGeldi: (sira, _) => gelenler.add(sira));

      expect(sunucu.yetkiler.single, 'Bearer gecerli-token');
      expect(sunucu.alinanlar.single['tur'], 'calistir');
      expect(sunucu.alinanlar.single['hucreler'], ['x = 1', 'print(x)']);
      expect(gelenler, [0, 1]);
      expect(sonuc.tamamlandi, isTrue);
      expect(sonuc.aciklama, isNull);
      final cikti = sonuc.hucreler[1].ciktilar.single as AkisCiktisi;
      expect(cikti.metin, 'print(x)\n');
      expect(oturum.durum, NotebookOturumDurumu.hazir);
      expect(oturum.azamiHucre, 3);
    },
  );

  test('aynı bağlantı sonraki çalışmalarda yeniden kullanılır', () async {
    final oturum = istemci();
    await oturum.calistir(['1']);
    await oturum.calistir(['2']);
    expect(sunucu.soketler, hasLength(1));
    expect(sunucu.alinanlar.map((m) => m['istekId']).toSet(), hasLength(2));
  });

  test(
    'sunucunun bildirdiği hücre sınırı aşılınca istek gönderilmez',
    () async {
      final oturum = istemci();
      await expectLater(
        oturum.calistir(['1', '2', '3', '4']),
        throwsA(
          isA<NotebookOturumHatasi>().having(
            (h) => h.mesaj,
            'mesaj',
            contains('en fazla 3'),
          ),
        ),
      );
      expect(sunucu.alinanlar, isEmpty);
    },
  );

  test('giriş yapılmamışsa bağlanmadan hata verir', () async {
    token = null;
    await expectLater(
      istemci().calistir(['1']),
      throwsA(
        isA<NotebookOturumHatasi>().having(
          (h) => h.mesaj,
          'mesaj',
          contains('giriş yapın'),
        ),
      ),
    );
    expect(sunucu.yetkiler, isEmpty);
  });

  test('401 el sıkışması oturum hatası olarak bildirilir', () async {
    sunucu.durumKodu = HttpStatus.unauthorized;
    final oturum = istemci();
    await expectLater(
      oturum.calistir(['1']),
      throwsA(
        isA<NotebookOturumHatasi>().having(
          (h) => h.mesaj,
          'mesaj',
          contains('Yeniden giriş yapın'),
        ),
      ),
    );
    expect(oturum.durum, NotebookOturumDurumu.kapali);
  });

  test('yayın modunda şifresiz adres reddedilir', () async {
    await expectLater(
      istemci(wss: true).calistir(['1']),
      throwsA(
        isA<NotebookOturumHatasi>().having(
          (h) => h.mesaj,
          'mesaj',
          contains('şifreli'),
        ),
      ),
    );
    expect(sunucu.yetkiler, isEmpty);
  });

  test('sunucuya ulaşılamazsa anlaşılır hata verir', () async {
    final kapali = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = kapali.port;
    await kapali.close();
    await expectLater(
      istemci(
        adres: Uri.parse('ws://127.0.0.1:$port/api/notebook/oturum'),
      ).calistir(['1']),
      throwsA(isA<NotebookOturumHatasi>()),
    );
  });

  test(
    'sunucu hata mesajı çalışmayı hata ile bitirir, oturum açık kalır',
    () async {
      sunucu.yanitla = (soket, mesaj) {
        if (mesaj['hucreler'] case ['kotu']) {
          _gonder(soket, {
            'tur': 'hata',
            'istekId': mesaj['istekId'],
            'kod': 'mesgul',
            'mesaj': 'Önceki çalışma sürüyor.',
          });
          return null;
        }
        return _basariliCalisma(soket, mesaj);
      };
      final oturum = istemci();
      await expectLater(
        oturum.calistir(['kotu']),
        throwsA(
          isA<NotebookOturumHatasi>().having(
            (h) => h.mesaj,
            'mesaj',
            'Önceki çalışma sürüyor.',
          ),
        ),
      );
      expect((await oturum.calistir(['iyi'])).tamamlandi, isTrue);
    },
  );

  test('başka bir isteğe ait mesajlar yok sayılır', () async {
    sunucu.yanitla = (soket, mesaj) {
      _gonder(soket, {
        'tur': 'bitti',
        'istekId': 'yabanci',
        'durum': 'zaman_asimi',
      });
      return _basariliCalisma(soket, mesaj);
    };
    expect((await istemci().calistir(['1'])).durum, 'tamamlandi');
  });

  test('zaman aşımı ve altyapı durumları açıklamayla döner', () async {
    sunucu.yanitla = (soket, mesaj) {
      _gonder(soket, {
        'tur': 'bitti',
        'istekId': mesaj['istekId'],
        'durum': 'zaman_asimi',
      });
    };
    final sonuc = await istemci().calistir(['while True: pass']);
    expect(sonuc.durum, 'zaman_asimi');
    expect(sonuc.hucreler, isEmpty);
    expect(sonuc.aciklama, contains('süre sınırını'));
  });

  test('durdur mesajı gönderilir ve çalışma durduruldu olarak biter', () async {
    sunucu.yanitla = (soket, mesaj) {
      if (mesaj['tur'] == 'calistir') {
        _gonder(soket, {
          'tur': 'basladi',
          'istekId': mesaj['istekId'],
          'hucreSayisi': 1,
        });
      } else if (mesaj['tur'] == 'durdur') {
        final id = sunucu.alinanlar.firstWhere(
          (m) => m['tur'] == 'calistir',
        )['istekId'];
        _gonder(soket, {'tur': 'bitti', 'istekId': id, 'durum': 'durduruldu'});
      }
    };
    final oturum = istemci();
    final calisma = oturum.calistir(['import time; time.sleep(60)']);
    await _bekle(() => sunucu.alinanlar.isNotEmpty);
    expect(oturum.durum, NotebookOturumDurumu.calisiyor);
    await expectLater(
      oturum.calistir(['1']),
      throwsA(
        isA<NotebookOturumHatasi>().having(
          (h) => h.mesaj,
          'mesaj',
          contains('henüz bitmedi'),
        ),
      ),
    );
    await oturum.durdur();
    final sonuc = await calisma;
    expect(sonuc.durum, 'durduruldu');
    expect(sunucu.alinanlar.map((m) => m['tur']), ['calistir', 'durdur']);
  });

  test(
    'bağlantı çalışma sırasında koparsa hata verir ve sonra yeniden bağlanır',
    () async {
      var ilk = true;
      sunucu.yanitla = (soket, mesaj) async {
        if (ilk) {
          ilk = false;
          await soket.close(WebSocketStatus.goingAway);
          return;
        }
        return _basariliCalisma(soket, mesaj);
      };
      final oturum = istemci();
      await expectLater(
        oturum.calistir(['1']),
        throwsA(
          isA<NotebookOturumHatasi>().having(
            (h) => h.mesaj,
            'mesaj',
            contains('koptu'),
          ),
        ),
      );
      expect(oturum.durum, NotebookOturumDurumu.kapali);
      expect((await oturum.calistir(['2'])).tamamlandi, isTrue);
      expect(sunucu.soketler, hasLength(2));
    },
  );

  test('sunucu yanıt vermezse çalışma zaman aşımına uğrar', () async {
    sunucu.yanitla = (_, _) {};
    await expectLater(
      istemci(calisma: const Duration(milliseconds: 300)).calistir(['1']),
      throwsA(
        isA<NotebookOturumHatasi>().having(
          (h) => h.mesaj,
          'mesaj',
          contains('zamanında'),
        ),
      ),
    );
  });

  test('hazır mesajı gelmezse bağlantı zaman aşımına uğrar', () async {
    sunucu.hazirGonder = false;
    await expectLater(
      istemci().calistir(['1']),
      throwsA(
        isA<NotebookOturumHatasi>().having(
          (h) => h.mesaj,
          'mesaj',
          contains('zamanında'),
        ),
      ),
    );
  });

  test('okunamayan çıktı çalışmayı hata ile bitirir', () async {
    sunucu.yanitla = (soket, mesaj) {
      _gonder(soket, {
        'tur': 'hucre',
        'istekId': mesaj['istekId'],
        'sira': 0,
        'durum': 'ok',
        'ciktilar': [
          {'output_type': 'bilinmeyen'},
        ],
      });
    };
    await expectLater(
      istemci().calistir(['1']),
      throwsA(
        isA<NotebookOturumHatasi>().having(
          (h) => h.mesaj,
          'mesaj',
          contains('okunamadı'),
        ),
      ),
    );
  });

  test('hata çıktıları modele çevrilir', () async {
    sunucu.yanitla = (soket, mesaj) {
      _gonder(soket, {
        'tur': 'hucre',
        'istekId': mesaj['istekId'],
        'sira': 0,
        'durum': 'error',
        'ciktilar': [
          {
            'output_type': 'error',
            'ename': 'NameError',
            'evalue': "name 'y' is not defined",
            'traceback': ['...'],
          },
        ],
      });
      _gonder(soket, {
        'tur': 'bitti',
        'istekId': mesaj['istekId'],
        'durum': 'tamamlandi',
      });
    };
    final sonuc = await istemci().calistir(['y']);
    expect(sonuc.hucreler.single.hataVar, isTrue);
    expect(
      (sonuc.hucreler.single.ciktilar.single as HataCiktisi).hataAdi,
      'NameError',
    );
  });

  test('kapatılan oturumla çalıştırılamaz', () async {
    final oturum = istemci();
    await oturum.calistir(['1']);
    await oturum.kapat();
    await expectLater(
      oturum.calistir(['1']),
      throwsA(isA<NotebookOturumHatasi>()),
    );
    expect(oturum.durum, NotebookOturumDurumu.kapali);
  });

  test('oturum kapanınca geciken bağlantı çalışma göndermez', () async {
    final soket = await WebSocket.connect(sunucu.adres.toString());
    addTearDown(soket.close);
    final baglanti = Completer<WebSocket>();
    final oturum = NotebookOturumIstemcisi(
      adres: sunucu.adres,
      tokenOku: () => token,
      baglayici: (_, _) => baglanti.future,
    );
    addTearDown(oturum.dispose);

    final calisma = expectLater(
      oturum.calistir(['1']),
      throwsA(isA<NotebookOturumHatasi>()),
    );
    await oturum.kapat();
    baglanti.complete(soket);

    await calisma;
    await soket.done.timeout(const Duration(seconds: 2));
    expect(sunucu.alinanlar, isEmpty);
  });

  test('bağlantı zaman aşımından sonra gelen soket kapanır', () async {
    final soket = await WebSocket.connect(sunucu.adres.toString());
    addTearDown(soket.close);
    final baglanti = Completer<WebSocket>();
    final oturum = NotebookOturumIstemcisi(
      adres: sunucu.adres,
      tokenOku: () => token,
      baglayici: (_, _) => baglanti.future,
      baglanmaSuresi: const Duration(milliseconds: 50),
    );
    addTearDown(oturum.dispose);

    await expectLater(
      oturum.calistir(['1']),
      throwsA(isA<NotebookOturumHatasi>()),
    );
    baglanti.complete(soket);

    await soket.done.timeout(const Duration(seconds: 2));
    expect(sunucu.alinanlar, isEmpty);
  });
}

Future<void> _bekle(bool Function() kosul) async {
  for (var i = 0; i < 100 && !kosul(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(kosul(), isTrue);
}
