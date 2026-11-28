import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../modeller/notebook.dart';

/// 6.3: API'deki notebook oturumuna (`/api/notebook/oturum`) WebSocket ile bağlanır.
/// Mesaj sözleşmesi BLM4581 deposundaki docs/NOTEBOOK_OTURUMU.md dosyasındadır.

class NotebookOturumHatasi implements Exception {
  final String mesaj;
  const NotebookOturumHatasi(this.mesaj);
  @override
  String toString() => mesaj;
}

/// Bir hücrenin çalışma sonucu: `ok`, `error` veya `aborted`.
class HucreSonucu {
  final String durum;
  final List<NotebookCiktisi> ciktilar;
  const HucreSonucu(this.durum, this.ciktilar);

  bool get hataVar => durum != 'ok';
}

/// Bir çalışmanın sonucu. [durum]: tamamlandi, cikti_siniri, zaman_asimi,
/// durduruldu veya altyapi_yok.
class NotebookCalismaSonucu {
  final String durum;
  final List<HucreSonucu> hucreler;
  const NotebookCalismaSonucu(this.durum, this.hucreler);

  bool get tamamlandi => durum == 'tamamlandi';

  String? get aciklama => switch (durum) {
    'tamamlandi' => null,
    'cikti_siniri' => 'Çıktı sınırı aşıldı; çıktının bir kısmı gösteriliyor.',
    'zaman_asimi' => 'Çalışma süre sınırını (20 sn) aştı.',
    'durduruldu' => 'Çalışma durduruldu.',
    'altyapi_yok' => 'Notebook çalıştırma servisi şu anda kullanılamıyor.',
    _ => 'Çalışma tamamlanamadı.',
  };
}

enum NotebookOturumDurumu { kapali, baglaniyor, hazir, calisiyor }

/// Ekranın bağımlı olduğu arayüz; testlerde sahtesi kullanılır.
abstract class NotebookCalistirici implements Listenable {
  NotebookOturumDurumu get durum;
  int get azamiHucre;

  /// Hücreleri aynı çekirdekte sırayla çalıştırır. Her hücre sonucu geldikçe
  /// [hucreGeldi] çağrılır.
  Future<NotebookCalismaSonucu> calistir(
    List<String> hucreler, {
    void Function(int sira, HucreSonucu sonuc)? hucreGeldi,
  });

  Future<void> durdur();
  Future<void> kapat();
}

typedef WebSocketBaglayici =
    Future<WebSocket> Function(Uri adres, Map<String, String> basliklar);

class NotebookOturumIstemcisi extends ChangeNotifier
    implements NotebookCalistirici {
  final Uri adres;
  final String? Function() tokenOku;
  final WebSocketBaglayici _baglan;
  final Duration baglanmaSuresi;
  final Duration calismaSuresi;
  final bool wssZorunlu;

  WebSocket? _soket;
  StreamSubscription<dynamic>? _abonelik;
  Completer<void>? _hazir;
  _Calisma? _calisma;
  NotebookOturumDurumu _durum = NotebookOturumDurumu.kapali;
  int _azamiHucre = 32;
  int _sayac = 0;
  bool _kapatildi = false;

  NotebookOturumIstemcisi({
    required this.adres,
    required this.tokenOku,
    WebSocketBaglayici? baglayici,
    this.baglanmaSuresi = const Duration(seconds: 10),
    // Sunucu 20 sn'de keser; kuyrukta bekleme ve konteyner açılışı için pay bırakılır.
    this.calismaSuresi = const Duration(seconds: 90),
    this.wssZorunlu = kReleaseMode,
  }) : _baglan = baglayici ?? _varsayilanBaglayici;

  /// `http://sunucu:5080/api/mobil/` → `ws://sunucu:5080/api/notebook/oturum`.
  static Uri adresiTuret(Uri apiAdresi) => Uri(
    scheme: apiAdresi.scheme == 'https' ? 'wss' : 'ws',
    host: apiAdresi.host,
    port: apiAdresi.hasPort ? apiAdresi.port : null,
    path: '/api/notebook/oturum',
  );

  static Future<WebSocket> _varsayilanBaglayici(
    Uri adres,
    Map<String, String> basliklar,
  ) => WebSocket.connect(adres.toString(), headers: basliklar);

  @override
  NotebookOturumDurumu get durum => _durum;

  @override
  int get azamiHucre => _azamiHucre;

  @override
  Future<NotebookCalismaSonucu> calistir(
    List<String> hucreler, {
    void Function(int sira, HucreSonucu sonuc)? hucreGeldi,
  }) async {
    if (_kapatildi) throw const NotebookOturumHatasi('Oturum kapatıldı.');
    if (_calisma != null) {
      throw const NotebookOturumHatasi('Önceki çalışma henüz bitmedi.');
    }
    if (hucreler.isEmpty) {
      throw const NotebookOturumHatasi('Çalıştırılacak kod hücresi yok.');
    }
    await _baglantiyiHazirla();
    if (_kapatildi) throw const NotebookOturumHatasi('Oturum kapatıldı.');
    if (hucreler.length > _azamiHucre) {
      throw NotebookOturumHatasi(
        'Bir seferde en fazla $_azamiHucre kod hücresi çalıştırılabilir.',
      );
    }

    final calisma = _Calisma('m${++_sayac}', hucreler.length, hucreGeldi);
    _calisma = calisma;
    _durumDegistir(NotebookOturumDurumu.calisiyor);
    _gonder({'tur': 'calistir', 'istekId': calisma.id, 'hucreler': hucreler});
    try {
      return await calisma.tamam.future.timeout(
        calismaSuresi,
        onTimeout: () {
          // Sunucu yanıt vermiyorsa bağlantı bozuk kabul edilir; sonraki çalışma yeniden bağlanır.
          _baglantiyiKopar();
          throw const NotebookOturumHatasi(
            'Sunucu çalışmayı zamanında bitirmedi. Tekrar deneyin.',
          );
        },
      );
    } finally {
      if (identical(_calisma, calisma)) _calisma = null;
      if (_soket != null) _durumDegistir(NotebookOturumDurumu.hazir);
    }
  }

  @override
  Future<void> durdur() async {
    if (_calisma != null && _soket != null) _gonder({'tur': 'durdur'});
  }

  @override
  Future<void> kapat() async {
    _kapatildi = true;
    await _baglantiyiKopar();
  }

  @override
  void dispose() {
    _kapatildi = true;
    _baglantiyiKopar(bildir: false);
    super.dispose();
  }

  Future<void> _baglantiyiHazirla() async {
    if (_hazir case final hazir?) return hazir.future;
    final token = tokenOku();
    if (token == null) {
      throw const NotebookOturumHatasi(
        'Notebook çalıştırmak için giriş yapın.',
      );
    }
    if (!['ws', 'wss'].contains(adres.scheme) ||
        adres.host.isEmpty ||
        (wssZorunlu && adres.scheme != 'wss')) {
      throw const NotebookOturumHatasi(
        'Sunucu adresi geçersiz. Yayın ortamında şifreli bağlantı gereklidir.',
      );
    }

    final hazir = Completer<void>();
    _hazir = hazir;
    _durumDegistir(NotebookOturumDurumu.baglaniyor);
    var baglantiHazir = false;
    try {
      await _baglan(adres, {'Authorization': 'Bearer $token'})
          .then((soket) {
            if (!identical(_hazir, hazir)) {
              unawaited(soket.close(WebSocketStatus.normalClosure));
              throw const NotebookOturumHatasi('Oturum kapatıldı.');
            }
            _soket = soket;
            _abonelik = soket.listen(
              _mesajGeldi,
              onDone: () => _baglantiKapandi(soket),
              onError: (Object _) => _baglantiKapandi(soket),
              cancelOnError: true,
            );
          })
          .timeout(baglanmaSuresi);
      await hazir.future.timeout(baglanmaSuresi);
      baglantiHazir = true;
    } on WebSocketException catch (hata) {
      throw NotebookOturumHatasi(switch (hata.httpStatusCode) {
        401 => 'Oturumun süresi dolmuş olabilir. Yeniden giriş yapın.',
        429 => 'Çok sık istek gönderdiniz. Bir dakika sonra tekrar deneyin.',
        _ => 'Notebook oturumu açılamadı.',
      });
    } on TimeoutException {
      throw const NotebookOturumHatasi(
        'Sunucu zamanında yanıt vermedi. Tekrar deneyin.',
      );
    } on SocketException {
      throw const NotebookOturumHatasi(
        'Sunucuya ulaşılamıyor. Bağlantınızı kontrol edin.',
      );
    } on HttpException {
      throw const NotebookOturumHatasi('Notebook oturumu açılamadı.');
    } finally {
      if (!baglantiHazir && identical(_hazir, hazir)) _baglantiyiKopar();
    }
  }

  void _mesajGeldi(dynamic ham) {
    if (ham is! String) return;
    final Map<String, dynamic> mesaj;
    try {
      final cozulen = jsonDecode(ham);
      if (cozulen is! Map<String, dynamic>) return;
      mesaj = cozulen;
    } on FormatException {
      return;
    }

    if (mesaj['tur'] == 'hazir') {
      if (mesaj['azamiHucre'] case final int sinir when sinir > 0) {
        _azamiHucre = sinir;
      }
      _durumDegistir(NotebookOturumDurumu.hazir);
      if (_hazir case final hazir? when !hazir.isCompleted) hazir.complete();
      return;
    }

    final calisma = _calisma;
    if (calisma == null || mesaj['istekId'] != calisma.id) return;
    switch (mesaj['tur']) {
      case 'hucre':
        final sira = mesaj['sira'];
        if (sira is! int || sira < 0 || sira >= calisma.hucreSayisi) return;
        final HucreSonucu sonuc;
        try {
          sonuc = HucreSonucu(
            mesaj['durum'] is String ? mesaj['durum'] as String : 'error',
            [
              for (final (i, cikti) in (mesaj['ciktilar'] as List).indexed)
                NotebookCiktisi.fromJson(
                  Map<String, dynamic>.from(cikti as Map),
                  yol: 'hucre[$sira].ciktilar[$i]',
                ),
            ],
          );
        } on Object {
          calisma.hata(
            const NotebookOturumHatasi('Sunucunun gönderdiği çıktı okunamadı.'),
          );
          return;
        }
        calisma.sonuclar[sira] = sonuc;
        calisma.hucreGeldi?.call(sira, sonuc);
      case 'bitti':
        calisma.bitir(
          mesaj['durum'] is String ? mesaj['durum'] as String : 'bilinmiyor',
        );
      case 'hata':
        calisma.hata(
          NotebookOturumHatasi(
            mesaj['mesaj'] is String
                ? mesaj['mesaj'] as String
                : 'İstek işlenemedi.',
          ),
        );
    }
  }

  void _baglantiKapandi(WebSocket soket) {
    if (!identical(soket, _soket)) return;
    final hazir = _hazir;
    final kod = soket.closeCode;
    _baglantiyiKopar();
    final hata = NotebookOturumHatasi(switch (kod) {
      WebSocketStatus.messageTooBig => 'Notebook çok büyük; daha az hücre seç.',
      WebSocketStatus.normalClosure when _kapatildi => 'Oturum kapatıldı.',
      _ => 'Notebook oturumu koptu. Tekrar deneyin.',
    });
    if (hazir != null && !hazir.isCompleted) hazir.completeError(hata);
  }

  Future<void> _baglantiyiKopar({bool bildir = true}) async {
    final calisma = _calisma;
    final hazir = _hazir;
    final kapanis = _soket?.close(WebSocketStatus.normalClosure);
    _abonelik?.cancel();
    _abonelik = null;
    _soket = null;
    _hazir = null;
    _calisma = null;
    if (_kapatildi && hazir != null && !hazir.isCompleted) hazir.complete();
    calisma?.hata(
      const NotebookOturumHatasi('Notebook oturumu koptu. Tekrar deneyin.'),
    );
    if (bildir) _durumDegistir(NotebookOturumDurumu.kapali);
    await kapanis;
  }

  void _gonder(Map<String, dynamic> mesaj) => _soket?.add(jsonEncode(mesaj));

  void _durumDegistir(NotebookOturumDurumu yeni) {
    if (_durum == yeni) return;
    _durum = yeni;
    notifyListeners();
  }
}

class _Calisma {
  final String id;
  final int hucreSayisi;
  final void Function(int, HucreSonucu)? hucreGeldi;
  final Map<int, HucreSonucu> sonuclar = {};
  final Completer<NotebookCalismaSonucu> tamam = Completer();

  _Calisma(this.id, this.hucreSayisi, this.hucreGeldi);

  void bitir(String durum) {
    if (tamam.isCompleted) return;
    final liste = <HucreSonucu>[];
    for (var i = 0; i < hucreSayisi && sonuclar.containsKey(i); i++) {
      liste.add(sonuclar[i]!);
    }
    tamam.complete(NotebookCalismaSonucu(durum, liste));
  }

  void hata(NotebookOturumHatasi hata) {
    if (!tamam.isCompleted) tamam.completeError(hata);
  }
}
