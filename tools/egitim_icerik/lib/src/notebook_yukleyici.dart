import 'dart:convert';
import 'api_yukleyici.dart';
import 'artimli_aktarim.dart';
import 'notebook_durum.dart';
import 'notebook_kaynak.dart';
import 'yukleme_plani.dart';

String notebookOzeti(Map<String, dynamic> paket) =>
    paketOzeti(paket, dersSiralamasi: false);

class NotebookYukleyici {
  final Uri temel;
  final HttpGonder gonder;
  final NotebookDurum durum;
  final String kaynak;
  final void Function(String) yaz;
  String? _token;
  NotebookYukleyici(this.temel, this.gonder, this.durum, this.kaynak, this.yaz);

  Future<HttpYaniti> _istek(
    String metot,
    String yol, [
    Map<String, dynamic>? veri,
  ]) => gonder(metot, temel.resolve(yol), {
    if (_token != null) 'Authorization': 'Bearer $_token',
    if (veri != null) 'content-type': 'application/json',
  }, veri == null ? null : jsonEncode(veri));

  void _bekle(HttpYaniti y, int kod) {
    if (y.durum == kod) return;
    final neden = switch (y.durum) {
      401 => 'JWT oturumu geçersiz',
      403 => 'yönetici yetkisi gerekli',
      409 => 'sunucu sürüm çakışması; üzerine yazılmadı',
      413 => '2 MiB istek sınırı',
      429 => 'istek sınırı',
      _ => 'istek başarısız; sunucu hata gövdesi gizlendi',
    };
    throw YuklemeHatasi(
      'Notebook API HTTP ${y.durum}: $neden. Otomatik tekrar yok.',
    );
  }

  dynamic _json(HttpYaniti y) {
    try {
      return jsonDecode(y.govde);
    } on FormatException {
      throw YuklemeHatasi(
        'Notebook API geçersiz JSON döndürdü; gövde gizlendi.',
      );
    }
  }

  Map<String, dynamic> _nesne(dynamic v) {
    if (v is! Map<String, dynamic>) {
      throw YuklemeHatasi('Notebook API nesne beklenen yanıtı geçersiz.');
    }
    return v;
  }

  Future<Map<String, dynamic>> _detay(int id) async {
    final y = await _istek('GET', 'api/notebooklar/$id');
    _bekle(y, 200);
    final d = _nesne(_json(y));
    if (d['id'] != id ||
        d['surum'] is! int ||
        d['surum'] < 1 ||
        d['baslik'] is! String ||
        d['icerik'] is! Map ||
        d['egitimId'] is! int) {
      throw YuklemeHatasi(
        'Notebook $id: geri okuma alanları/ilişkisi geçersiz.',
      );
    }
    return d;
  }

  String _detayOzeti(Map<String, dynamic> d) => notebookOzeti({
    for (final k in ['baslik', 'icerik', 'egitimId']) k: d[k],
  });

  Future<int> _dersId(String kod) async {
    final bulunan = <int>{};
    for (var sayfa = 1; sayfa <= 1000000; sayfa++) {
      final y = await _istek(
        'GET',
        'api/egitimler?q=${Uri.encodeQueryComponent(kod)}&sayfa=$sayfa&sayfaBoyutu=100',
      );
      _bekle(y, 200);
      final d = _nesne(_json(y));
      if (d['egitimler'] is! List || d['toplam'] is! int || d['toplam'] < 0) {
        throw YuklemeHatasi('$kod: ders listesi geçersiz.');
      }
      final liste = d['egitimler'] as List;
      for (final dynamic e in liste) {
        if (e is! Map ||
            e['kod'] is! String ||
            e['id'] is! int ||
            e['id'] < 1) {
          throw YuklemeHatasi('$kod: ders kimliği geçersiz.');
        }
        if (e['kod'] == kod) bulunan.add(e['id'] as int);
      }
      if (sayfa * 100 >= d['toplam']) break;
      if (liste.isEmpty || sayfa == 1000000) {
        throw YuklemeHatasi('$kod: ders sayfalaması tutarsız.');
      }
    }
    if (bulunan.length != 1) {
      throw YuklemeHatasi(
        '$kod: tam kodla tek ders bulunamadı; notebook aktarılmadı.',
      );
    }
    return bulunan.single;
  }

  Future<void> _baslikBos(int egitimId, String baslik) async {
    for (var sayfa = 1; sayfa <= 1000000; sayfa++) {
      final y = await _istek(
        'GET',
        'api/notebooklar?egitimId=$egitimId&sayfa=$sayfa&sayfaBoyutu=100',
      );
      _bekle(y, 200);
      final liste = _json(y);
      if (liste is! List || liste.length > 100) {
        throw YuklemeHatasi('Notebook listesi geçersiz.');
      }
      for (final dynamic n in liste) {
        if (n is! Map ||
            n['egitimId'] != egitimId ||
            n['baslik'] is! String ||
            n['id'] is! int) {
          throw YuklemeHatasi('Notebook liste ilişkisi geçersiz.');
        }
        if (n['baslik'] == baslik) {
          throw YuklemeHatasi(
            'Aynı derste aynı başlıklı notebook var. Kopya oluşturulmadı; --esleme içinde notebookId ile açıkça bağlayın.',
          );
        }
      }
      if (liste.length < 100) return;
    }
    throw YuklemeHatasi('Notebook sayfalama sınırı aşıldı.');
  }

  Map<String, dynamic> _kayit(
    NotebookKaynak n,
    int egitimId,
    String hash,
    Map<String, dynamic> d,
  ) => {
    'durum': 'dogrulandi',
    'dersKodu': n.dersKodu,
    'egitimId': egitimId,
    'id': d['id'],
    'surum': d['surum'],
    'ozet': hash,
    'hedefOzeti': hash,
  };

  Future<void> yukle(
    List<NotebookKaynak> notebooklar, {
    required String eposta,
    required String sifre,
    bool artimli = false,
  }) async {
    if (!yerelAdres(temel)) {
      throw YuklemeHatasi(
        'Notebook yazımı yalnız loopback hedefte desteklenir.',
      );
    }
    if (eposta.isEmpty || sifre.isEmpty) {
      throw YuklemeHatasi(
        'EGITIM_EPOSTA ve EGITIM_SIFRE süreç ortamında gerekli.',
      );
    }
    await durum.kilitli(() async {
      durum.oku();
      final giris = await _istek('POST', 'api/hesap/giris', {
        'eposta': eposta,
        'sifre': sifre,
      });
      _bekle(giris, 200);
      final jwt = _nesne(_json(giris));
      if (jwt['tokenType'] != 'Bearer' ||
          jwt['accessToken'] is! String ||
          !RegExp(
            r'^[A-Za-z0-9_.-]+$',
          ).hasMatch(jwt['accessToken'] as String)) {
        throw YuklemeHatasi('JWT yanıtı geçersiz.');
      }
      _token = jwt['accessToken'] as String;
      final idler = <String, int>{};
      final kullanilanIdler = <int>{};
      final basliklar = <String>{};
      for (final n in notebooklar) {
        idler[n.dersKodu] ??= await _dersId(n.dersKodu);
        final egitimId = idler[n.dersKodu]!;
        if (!basliklar.add('$egitimId\u0000${n.baslik}')) {
          throw YuklemeHatasi('Aynı derste yinelenen notebook başlığı.');
        }
        final key = durum.anahtar(temel, kaynak, n.goreliYol);
        final eski = durum.kayit(key);
        if (eski != null &&
            (eski['egitimId'] != egitimId || eski['dersKodu'] != n.dersKodu)) {
          throw YuklemeHatasi(
            '${n.goreliYol}: ders ilişkisi değişmiş; otomatik taşıma yapılmaz.',
          );
        }
        if (n.notebookId != null &&
            eski?['id'] != null &&
            n.notebookId != eski!['id']) {
          throw YuklemeHatasi('${n.goreliYol}: notebookId kayıtla çelişiyor.');
        }
        final id = n.notebookId ?? eski?['id'] as int?;
        final paket = n.paket(egitimId);
        final hash = notebookOzeti(paket);
        if (id == null && eski?['durum'] == 'olusturma-belirsiz') {
          throw YuklemeHatasi(
            '${n.goreliYol}: önceki POST sonucu belirsiz. Tekrar POST engellendi. API kaydını kontrol edip --esleme notebookId ile doğrulayın; kayıt yoksa incelemeden sonra yeni durum dosyası kullanın.',
          );
        }
        if (id != null) {
          if (!kullanilanIdler.add(id)) {
            throw YuklemeHatasi(
              'Aynı notebookId iki kaynak dosyaya bağlanamaz.',
            );
          }
          final uzak = await _detay(id);
          if (uzak['egitimId'] != egitimId) {
            throw YuklemeHatasi('${n.goreliYol}: notebook başka derse bağlı.');
          }
          final uzakHash = _detayOzeti(uzak);
          if (uzakHash == hash && (artimli || eski?['durum'] != 'dogrulandi')) {
            durum.yaz(key, _kayit(n, egitimId, hash, uzak));
            yaz('ATLANDI ${n.goreliYol}: sunucudan doğrulandı; değişmemiş.');
            continue;
          }
          if (eski == null ||
              eski['ozet'] == null ||
              (uzakHash != eski['ozet'] && uzakHash != hash) ||
              (uzakHash != hash && uzak['surum'] != eski['surum'])) {
            throw YuklemeHatasi(
              '${n.goreliYol}: sunucu içeriği/sürümü yerel kayıtla çelişiyor. Üzerine yazılmadı. Açık notebookId bağlama yalnız aynı içeriği doğrular.',
            );
          }
          final onceki = _kayit(n, egitimId, uzakHash, uzak);
          durum.yaz(key, {
            ...onceki,
            'durum': 'yazma-bekliyor',
            'hedefOzeti': hash,
          });
          final yanit = await _istek('PUT', 'api/notebooklar/$id', {
            'baslik': n.baslik,
            'icerik': n.icerik,
            'surum': uzak['surum'],
          });
          if ({400, 401, 403, 404, 409, 413, 422, 429}.contains(yanit.durum)) {
            durum.yaz(key, onceki);
          }
          _bekle(yanit, 204);
          final son = await _detay(id);
          if (_detayOzeti(son) != hash ||
              son['surum'] != (uzak['surum'] as int) + 1) {
            throw YuklemeHatasi(
              '${n.goreliYol}: güncelleme geri okuması uyuşmuyor; güncel işaretlenmedi.',
            );
          }
          durum.yaz(key, _kayit(n, egitimId, hash, son));
          yaz(
            'GÜNCELLENDİ ${n.goreliYol}: notebook $id, geri okuma doğrulandı.',
          );
        } else {
          await _baslikBos(egitimId, n.baslik);
          // Niyet önce kalıcı olur: süreç/yanıt kaybında kör POST tekrarı yok.
          durum.yaz(key, {
            'durum': 'olusturma-belirsiz',
            'dersKodu': n.dersKodu,
            'egitimId': egitimId,
            'hedefOzeti': hash,
          });
          final yanit = await _istek('POST', 'api/notebooklar', paket);
          if ({400, 401, 403, 404, 409, 413, 422, 429}.contains(yanit.durum)) {
            durum.yaz(key, null);
          }
          _bekle(yanit, 201);
          final d = _nesne(_json(yanit));
          if (d['id'] is! int ||
              d['id'] < 1 ||
              d['surum'] is! int ||
              d['surum'] < 1) {
            throw YuklemeHatasi(
              'Oluşturma yanıtı kimliği geçersiz; tekrar POST engellendi.',
            );
          }
          final yeniId = d['id'] as int;
          if (!kullanilanIdler.add(yeniId)) {
            throw YuklemeHatasi('Sunucu yinelenen notebook kimliği döndürdü.');
          }
          durum.yaz(key, {
            ..._kayit(n, egitimId, hash, d),
            'durum': 'yazma-bekliyor',
          });
          final son = await _detay(yeniId);
          if (_detayOzeti(son) != hash || son['surum'] != d['surum']) {
            throw YuklemeHatasi(
              '${n.goreliYol}: oluşturma geri okuması uyuşmuyor; güncel işaretlenmedi.',
            );
          }
          durum.yaz(key, _kayit(n, egitimId, hash, son));
          yaz(
            'OLUŞTURULDU ${n.goreliYol}: notebook $yeniId, geri okuma doğrulandı.',
          );
        }
      }
    });
  }
}
