import 'dart:convert';
import 'dart:io';
import 'package:egitim_icerik/src/api_yukleyici.dart';
import 'package:egitim_icerik/src/notebook_durum.dart';
import 'package:egitim_icerik/src/notebook_kaynak.dart';
import 'package:egitim_icerik/src/notebook_komutu.dart';
import 'package:egitim_icerik/src/notebook_yukleyici.dart';
import 'package:egitim_icerik/src/yukleme_plani.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Map<String, dynamic> belge() => {
  'nbformat': 4,
  'nbformat_minor': 5,
  'metadata': {
    'ozel': {
      'gorevler': ['ikinci', 'ilk'],
    },
    'kernelspec': {'name': 'python3'},
  },
  'ozgunAlan': {'koru': true},
  'cells': [
    {
      'cell_type': 'markdown',
      'id': 'metin',
      'metadata': {'etiket': 'Türkçe'},
      'source': ['# Konu\n', 'Çağla'],
      'attachments': {
        'resim': {'image/png': 'AA=='},
      },
    },
    {
      'cell_type': 'code',
      'id': 'kod',
      'metadata': {},
      'source': '  print("İyi")\n',
      'execution_count': 1,
      'outputs': [
        {
          'output_type': 'stream',
          'name': 'stdout',
          'text': ['İyi\n'],
        },
        {
          'output_type': 'display_data',
          'data': {'text/html': '<table></table>'},
          'metadata': {},
        },
        {
          'output_type': 'execute_result',
          'execution_count': 1,
          'data': {'text/plain': '1'},
          'metadata': {},
        },
        {
          'output_type': 'error',
          'ename': 'ValueError',
          'evalue': 'Örnek',
          'traceback': ['iz'],
        },
      ],
    },
    {'cell_type': 'raw', 'id': 'ham', 'metadata': {}, 'source': 'ham'},
  ],
};

class NotebookApi {
  final kayitlar = <int, Map<String, dynamic>>{};
  final istekler = <String>[];
  final gonderilen = <Map<String, dynamic>>[];
  int sonraki = 80, postDurum = 201, putDurum = 204;
  bool kayipPost = false,
      kayipPut = false,
      bozukOkuma = false,
      dersYok = false,
      ciftDers = false,
      yetkisiz = false;
  int get post => istekler.where((s) => s == 'POST /api/notebooklar').length;
  int get put =>
      istekler.where((s) => s.startsWith('PUT /api/notebooklar/')).length;
  Future<HttpYaniti> gonder(
    String m,
    Uri u,
    Map<String, String> h,
    String? b,
  ) async {
    istekler.add('$m ${u.path}');
    HttpYaniti yanit(dynamic v, int kod) => HttpYaniti(kod, jsonEncode(v));
    if (u.path == '/api/hesap/giris') {
      return yanit({'tokenType': 'Bearer', 'accessToken': 'sahte.jwt'}, 200);
    }
    expect(h['Authorization'], 'Bearer sahte.jwt');
    if (u.path == '/api/egitimler') {
      return yanit({
        'toplam': dersYok
            ? 0
            : ciftDers
            ? 2
            : 1,
        'egitimler': dersYok
            ? []
            : [
                {'id': 42, 'kod': u.queryParameters['q']},
                if (ciftDers) {'id': 43, 'kod': u.queryParameters['q']},
              ],
      }, 200);
    }
    if (u.path == '/api/notebooklar' && m == 'GET') {
      final id = int.parse(u.queryParameters['egitimId']!);
      return yanit(
        kayitlar.values
            .where((d) => d['egitimId'] == id)
            .map(
              (d) => {
                for (final k in ['id', 'egitimId', 'baslik', 'surum']) k: d[k],
              },
            )
            .toList(),
        200,
      );
    }
    if (u.path == '/api/notebooklar' && m == 'POST') {
      if (yetkisiz) return HttpYaniti(403, 'gizli-yanit');
      if (postDurum != 201) return HttpYaniti(postDurum, 'gizli-yanit');
      final paket = jsonDecode(b!) as Map<String, dynamic>;
      gonderilen.add(paket);
      final d = <String, dynamic>{...paket, 'id': sonraki++, 'surum': 1};
      kayitlar[d['id'] as int] = d;
      if (kayipPost) throw YuklemeHatasi('Test bağlantısı koptu.');
      return yanit(d, 201);
    }
    final id = int.tryParse(u.path.split('/').last);
    final d = kayitlar[id];
    if (d == null) return HttpYaniti(404, '');
    if (m == 'GET') {
      return yanit({...d, if (bozukOkuma) 'baslik': 'bozuk'}, 200);
    }
    if (m == 'PUT') {
      if (putDurum != 204) return HttpYaniti(putDurum, 'gizli-yanit');
      final paket = jsonDecode(b!) as Map<String, dynamic>;
      expect(paket.keys.toSet(), {'baslik', 'icerik', 'surum'});
      if (paket['surum'] != d['surum']) return HttpYaniti(409, '');
      kayitlar[id!] = {...d, ...paket, 'surum': (d['surum'] as int) + 1};
      if (kayipPut) throw YuklemeHatasi('Test PUT yanıtı kayboldu.');
      return HttpYaniti(204, '');
    }
    throw StateError('Beklenmeyen API isteği');
  }
}

void main() {
  late Directory temp, kaynak;
  late String durumYolu;
  late NotebookApi api;
  late List<String> cikti;
  File yaz(String yol, dynamic veri) {
    final f = File(p.join(kaynak.path, yol))
      ..parent.createSync(recursive: true);
    f.writeAsStringSync(veri is String ? veri : jsonEncode(veri));
    return f;
  }

  List<String> args({bool dry = false, bool artimli = true, String? esleme}) =>
      [
        '--kaynak',
        kaynak.path,
        '--api',
        'http://localhost:5080',
        '--durum-dosyasi',
        durumYolu,
        if (dry) '--dry-run',
        if (artimli) '--artimli',
        if (esleme != null) ...['--esleme', esleme],
      ];
  Future<int> calis({bool dry = false, bool artimli = true, String? esleme}) =>
      notebookKomutu(
        args(dry: dry, artimli: artimli, esleme: esleme),
        ortam: {
          'EGITIM_EPOSTA': 'test@example.test',
          'EGITIM_SIFRE': 'test-sirri',
        },
        gonder: api.gonder,
        yaz: cikti.add,
      );
  Map<String, dynamic> kayit() {
    final d = NotebookDurum(durumYolu, kaynak: kaynak.path)..oku();
    return d.kayit(
      d.anahtar(
        Uri.parse('http://localhost:5080'),
        kaynak.path,
        'dersler/PY-01/ornek.ipynb',
      ),
    )!;
  }

  setUp(() {
    temp = Directory.systemTemp.createTempSync('notebook-aktarim-');
    kaynak = Directory(p.join(temp.path, 'kaynak'))..createSync();
    durumYolu = p.join(temp.path, 'durum', 'notebook.json');
    api = NotebookApi();
    cikti = [];
  });
  tearDown(() => temp.deleteSync(recursive: true));

  test('Mevcut örnek fixture değişmeden doğrulanıp aktarılır', () async {
    final f = File('test/fixtures/notebooklar/ornek.ipynb');
    final ham = f.readAsStringSync();
    yaz('dersler/PY-01/ornek.ipynb', ham);
    expect(await calis(), 0);
    expect(api.kayitlar[80]!['icerik'], jsonDecode(ham));
    expect(f.readAsStringSync(), ham);
  });
  test('Yinelenen JSON alanları ve sonlu olmayan sayılar reddedilir', () {
    final ham = jsonEncode(belge());
    for (final bozuk in [
      ham.replaceFirst('"nbformat":4', '"nbformat":3,"nbformat":4'),
      ham.replaceFirst('"ozel":', '"tekrar":1,"tekrar":2,"ozel":'),
      ham.replaceFirst('"ozel":', '"sayi":1e999,"ozel":'),
    ]) {
      expect(() => notebookOku(yaz('x.ipynb', bozuk)), throwsFormatException);
    }
  });
  test('Sembolik notebook ve klasör bağı taranmaz', () {
    yaz('dersler/PY-01/ornek.ipynb', belge());
    final hedef = yaz('dersler/PY-02/asli.ipynb', belge());
    final link = Link(p.join(kaynak.path, 'dersler/PY-01/bag.ipynb'));
    try {
      link.createSync(hedef.path);
    } on FileSystemException {
      markTestSkipped('Windows sembolik bağlantı oluşturma izni yok.');
      return;
    }
    Link(
      p.join(kaynak.path, 'dersler/PY-01/klasor-bagi'),
    ).createSync(hedef.parent.path);
    expect(notebooklariBul(kaynak.path).length, 2);
  });
  test('Yinelenen başlık/ID ve dışlanmış kök klasör reddedilir', () {
    yaz('dersler/PY-01/a/ornek.ipynb', belge());
    yaz('dersler/PY-01/b/ornek.ipynb', belge());
    expect(() => notebooklariBul(kaynak.path), throwsFormatException);
    final es = yaz('esleme.json', {
      'dersler/PY-01/a/ornek.ipynb': {
        'dersKodu': 'PY-01',
        'baslik': 'A',
        'notebookId': 7,
      },
      'dersler/PY-01/b/ornek.ipynb': {
        'dersKodu': 'PY-01',
        'baslik': 'B',
        'notebookId': 7,
      },
    });
    expect(
      () => notebooklariBul(kaynak.path, eslemeYolu: es.path),
      throwsFormatException,
    );
    yaz('solutions/ornek.ipynb', belge());
    expect(
      () => notebooklariBul(p.join(kaynak.path, 'solutions')),
      throwsFormatException,
    );
  });
  test('Silinmiş sunucu kaydı otomatik yeniden oluşturulmaz', () async {
    yaz('dersler/PY-01/ornek.ipynb', belge());
    await calis();
    api.kayitlar.clear();
    expect(await calis(), 1);
    expect(api.post, 1);
  });
  test('Durum yazılamadan oluşturma POST gönderilmez', () async {
    yaz('dersler/PY-01/ornek.ipynb', belge());
    Future<HttpYaniti> gonder(
      String m,
      Uri u,
      Map<String, String> h,
      String? b,
    ) async {
      final yanit = await api.gonder(m, u, h, b);
      if (m == 'GET' && u.path == '/api/notebooklar') {
        Directory(durumYolu).createSync();
      }
      return yanit;
    }

    expect(
      await notebookKomutu(
        args(),
        ortam: {'EGITIM_EPOSTA': 'e', 'EGITIM_SIFRE': 'p'},
        gonder: gonder,
        yaz: cikti.add,
      ),
      1,
    );
    expect(api.post, 0);
    expect(api.put, 0);
  });

  test(
    'Kararlı keşif; çözümler, checkpoint, ortam, referans dosyaları dışlanır',
    () {
      yaz('dersler/PY-02/z.ipynb', belge());
      yaz('dersler/PY-01/a.ipynb', belge());
      for (final dizin in [
        'cozumler',
        'çözümler',
        'solutions',
        '.git',
        '__pycache__',
        '.venv',
        'venv',
        'build',
        'dist',
        '.ipynb_checkpoints',
      ]) {
        yaz('dersler/PY-01/$dizin/cevap.ipynb', 'bozuk');
      }
      yaz('dersler/PY-01/referans.ipynb', 'bozuk');
      yaz('dersler/PY-01/CEVAPLAR.ipynb', 'bozuk');
      final liste = notebooklariBul(kaynak.path);
      expect(liste.map((n) => n.dersKodu), ['PY-01', 'PY-02']);
      expect(liste.first.icerik, belge());
      expect(notebooklariBul(kaynak.path, dersler: {'PY-02'}).length, 1);
    },
  );
  test(
    'Örnek nbformat kayıpsız; JSON boşluğu/anahtar sırası hash değiştirmez',
    () {
      final f = yaz('dersler/PY-01/ornek.ipynb', belge());
      final n = notebooklariBul(kaynak.path).single;
      expect(n.icerik, belge());
      expect(f.readAsStringSync(), jsonEncode(belge()));
      expect(
        notebookOzeti(n.paket(42)),
        notebookOzeti({'egitimId': 42, 'icerik': belge(), 'baslik': 'ornek'}),
      );
      final fark = belge();
      (fark['cells'] as List).insert(0, (fark['cells'] as List).removeLast());
      expect(
        notebookOzeti({'icerik': belge()}),
        isNot(notebookOzeti({'icerik': fark})),
      );
      final metadata = belge();
      metadata['metadata']['ozel']['gorevler'] = ['ilk', 'ikinci'];
      expect(
        notebookOzeti({'icerik': belge()}),
        isNot(notebookOzeti({'icerik': metadata})),
      );
    },
  );
  test('Geçerli eski alt sürüm kimliksiz hücre ve boş notebook', () {
    final b = belge()..['nbformat_minor'] = 4;
    for (final dynamic h in b['cells']) {
      h.remove('id');
    }
    expect(notebookOku(yaz('x.ipynb', b)), b);
    b['cells'] = [];
    expect(notebookOku(yaz('x.ipynb', b)), b);
  });
  test('UTF-8 ve JSON hataları yolu içerir; içerik/gizli değer yazılmaz', () {
    final f = yaz('x.ipynb', 'gizli-yanit');
    expect(
      () => notebookOku(f),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'mesaj',
          allOf(contains(f.path), isNot(contains('gizli-yanit'))),
        ),
      ),
    );
    f.writeAsBytesSync([0xff]);
    expect(() => notebookOku(f), throwsFormatException);
  });
  test('Notebook sürüm/hücre/id/kod/çıktı temel hataları reddedilir', () {
    final degistir = <void Function(Map<String, dynamic>)>[
      (b) => b['nbformat'] = 3,
      (b) => b['nbformat'] = 4.0,
      (b) => b['nbformat_minor'] = -1,
      (b) => b['metadata'] = [],
      (b) => b['cells'] = {},
      (b) => b['cells'][0]['source'] = 12,
      (b) => b['cells'][0]['cell_type'] = 'bilinmeyen',
      (b) => b['cells'][0].remove('id'),
      (b) => b['cells'][1]['id'] = 'metin',
      (b) => b['cells'][0]['id'] = 'geçersiz id',
      (b) => b['cells'][0]['attachments'] = [],
      (b) => b['cells'][1].remove('execution_count'),
      (b) => b['cells'][1]['outputs'] = {},
      (b) => b['cells'][1]['outputs'][0]['text'] = 7,
      (b) => b['cells'][1]['outputs'][1]['data'] = [],
      (b) => b['cells'][1]['outputs'][2].remove('execution_count'),
      (b) => b['cells'][1]['outputs'][3]['traceback'] = 'iz',
      (b) => b['cells'][1]['outputs'][0]['output_type'] = 'bilinmeyen',
    ];
    for (final degis in degistir) {
      final b = belge();
      degis(b);
      expect(() => notebookOku(yaz('x.ipynb', b)), throwsFormatException);
    }
  });
  test('Başlık ve zarf dahil 2 MiB sınırı', () {
    yaz('dersler/PY-01/ornek.ipynb', belge());
    final es = yaz('esleme.json', {
      'dersler/PY-01/ornek.ipynb': {'dersKodu': 'PY-01', 'baslik': 'x' * 151},
    });
    expect(
      () => notebooklariBul(kaynak.path, eslemeYolu: es.path),
      throwsFormatException,
    );
    final b = belge();
    b['cells'][0]['source'] = 'x' * notebookBoyutSiniri;
    expect(() => notebookOku(yaz('x.ipynb', b)), throwsFormatException);
    // UTF-8 dosyası sığarken JSON zarfı sığmayabilir.
    final kucuk = belge();
    kucuk['cells'][0]['source'] =
        'x' * (notebookBoyutSiniri - utf8.encode(jsonEncode(kucuk)).length - 5);
    yaz('dersler/PY-01/ornek.ipynb', kucuk);
    File(p.join(kaynak.path, 'x.ipynb')).deleteSync();
    expect(() => notebooklariBul(kaynak.path), throwsFormatException);
  });
  test(
    'Belirsiz ders eşlemesi tahmin edilmez; açık eşleme ve başlık kullanılır',
    () {
      yaz('ornek.ipynb', belge());
      expect(() => notebooklariBul(kaynak.path), throwsFormatException);
      final es = yaz('esleme.json', {
        'ornek.ipynb': {'dersKodu': 'PY-01', 'baslik': 'Türkçe'},
      });
      final n = notebooklariBul(kaynak.path, eslemeYolu: es.path).single;
      expect(n.dersKodu, 'PY-01');
      expect(n.baslik, 'Türkçe');
      es.writeAsStringSync(
        jsonEncode({
          '../ornek.ipynb': {'dersKodu': 'PY-01'},
        }),
      );
      expect(
        () => notebooklariBul(kaynak.path, eslemeYolu: es.path),
        throwsFormatException,
      );
    },
  );
  test(
    'İç içe ders kodu belirsizliği, bulunmayan eşleme ve boş seçim hatası',
    () {
      yaz('PY-01/PY-02/x.ipynb', belge());
      expect(() => notebooklariBul(kaynak.path), throwsFormatException);
      final es = yaz('esleme.json', {
        'yok.ipynb': {'dersKodu': 'PY-01'},
      });
      expect(
        () => notebooklariBul(kaynak.path, eslemeYolu: es.path),
        throwsFormatException,
      );
      File(p.join(kaynak.path, 'PY-01/PY-02/x.ipynb')).deleteSync();
      expect(() => notebooklariBul(kaynak.path), throwsFormatException);
    },
  );
  test('Dry-run sıfır HTTP; kayıt/kilit/üst klasör oluşturmaz', () async {
    yaz('dersler/PY-01/ornek.ipynb', belge());
    expect(await calis(dry: true), 0);
    expect(api.istekler, isEmpty);
    expect(Directory(p.dirname(durumYolu)).existsSync(), isFalse);
    expect(cikti.join('\n'), contains('YENİ'));
  });
  test(
    'Oluşturma gerçek ders IDsiyle; GET ile tüm belge ve ilişki korunur',
    () async {
      yaz('dersler/PY-01/ornek.ipynb', belge());
      expect(await calis(), 0);
      expect(api.post, 1);
      expect(api.put, 0);
      expect(api.gonderilen.single, {
        'egitimId': 42,
        'baslik': 'ornek',
        'icerik': belge(),
      });
      expect(kayit()['durum'], 'dogrulandi');
      expect(kayit()['id'], 80);
      expect(File(durumYolu).readAsStringSync(), isNot(contains('test-sirri')));
      expect(File(durumYolu).readAsStringSync(), isNot(contains('sahte.jwt')));
    },
  );
  test(
    'Değişmeyen atlanır; sunucu GET ile doğrulanır; dry-run dosyası değişmez',
    () async {
      yaz('dersler/PY-01/ornek.ipynb', belge());
      await calis();
      final once = File(durumYolu).readAsStringSync();
      api.istekler.clear();
      expect(await calis(dry: true), 0);
      expect(api.istekler, isEmpty);
      expect(File(durumYolu).readAsStringSync(), once);
      expect(await calis(), 0);
      expect(api.post, 0);
      expect(api.put, 0);
      expect(api.istekler, contains('GET /api/notebooklar/80'));
    },
  );
  test(
    'Değişmiş notebook aynı IDye sürümlü PUT; tam kip aynı veriyi de yeniler',
    () async {
      yaz('dersler/PY-01/ornek.ipynb', belge());
      await calis();
      final b = belge();
      b['cells'][1]['source'] = 'print(2)\n';
      yaz('dersler/PY-01/ornek.ipynb', b);
      expect(await calis(), 0);
      expect(api.post, 1);
      expect(api.put, 1);
      expect(api.kayitlar[80]!['icerik'], b);
      expect(kayit()['surum'], 2);
      expect(await calis(artimli: false), 0);
      expect(api.put, 2);
      expect(kayit()['surum'], 3);
    },
  );
  test('API ders eksik veya çift ise notebook POST gönderilmez', () async {
    yaz('dersler/PY-01/ornek.ipynb', belge());
    api.dersYok = true;
    expect(await calis(), 1);
    expect(api.post, 0);
    api.dersYok = false;
    api.ciftDers = true;
    expect(await calis(), 1);
    expect(api.post, 0);
  });
  test(
    '409 sürüm çakışması güncel sayılmaz, otomatik PUT tekrarı yok',
    () async {
      yaz('dersler/PY-01/ornek.ipynb', belge());
      await calis();
      final once = File(durumYolu).readAsStringSync();
      final b = belge();
      b['ozgunAlan'] = 'değişti';
      yaz('dersler/PY-01/ornek.ipynb', b);
      api.putDurum = 409;
      expect(await calis(), 1);
      expect(api.put, 1);
      expect(File(durumYolu).readAsStringSync(), once);
      api.putDurum = 204;
      expect(await calis(), 0);
      expect(api.put, 2);
    },
  );
  test(
    'Sunucuda dış düzenleme veya ilişki değişimi üzerine yazılmaz',
    () async {
      yaz('dersler/PY-01/ornek.ipynb', belge());
      await calis();
      api.kayitlar[80]!['baslik'] = 'Başkasının düzenlemesi';
      api.kayitlar[80]!['surum'] = 2;
      expect(await calis(), 1);
      expect(api.put, 0);
      api.kayitlar[80]!['egitimId'] = 99;
      expect(await calis(), 1);
      expect(api.put, 0);
    },
  );
  test(
    '403 reddedilen oluşturma yeniden denenebilir; hata gövdesi gizlidir',
    () async {
      yaz('dersler/PY-01/ornek.ipynb', belge());
      api.yetkisiz = true;
      expect(await calis(), 1);
      expect(cikti.join('\n'), isNot(contains('gizli-yanit')));
      api.yetkisiz = false;
      expect(await calis(), 0);
      expect(api.post, 2);
    },
  );
  test(
    'Yanıtı kaybolan POST yeniden gönderilmez; açık ID ile GET doğrulanır',
    () async {
      yaz('dersler/PY-01/ornek.ipynb', belge());
      api.kayipPost = true;
      expect(await calis(), 1);
      expect(kayit()['durum'], 'olusturma-belirsiz');
      api.kayipPost = false;
      expect(await calis(), 1);
      expect(api.post, 1);
      final es = yaz('esleme.json', {
        'dersler/PY-01/ornek.ipynb': {'dersKodu': 'PY-01', 'notebookId': 80},
      });
      expect(await calis(esleme: es.path), 0);
      expect(api.post, 1);
      expect(api.put, 0);
      expect(kayit()['durum'], 'dogrulandi');
    },
  );
  test('500 oluşturma belirsiz sayılır; tekrar POST engellenir', () async {
    yaz('dersler/PY-01/ornek.ipynb', belge());
    api.postDurum = 500;
    expect(await calis(), 1);
    expect(await calis(), 1);
    expect(api.post, 1);
  });
  test(
    'POST başarılı ama GET hatalıysa güncel değil; aynı IDden tekrar okunur',
    () async {
      yaz('dersler/PY-01/ornek.ipynb', belge());
      api.bozukOkuma = true;
      expect(await calis(), 1);
      expect(kayit()['durum'], 'yazma-bekliyor');
      api.bozukOkuma = false;
      expect(await calis(), 0);
      expect(api.post, 1);
    },
  );
  test('PUT yanıt kaybı GET ile kurtarılır, ikinci PUT gerekmez', () async {
    yaz('dersler/PY-01/ornek.ipynb', belge());
    await calis();
    final b = belge();
    b['metadata']['yeni'] = {'koru': true};
    yaz('dersler/PY-01/ornek.ipynb', b);
    api.kayipPut = true;
    expect(await calis(), 1);
    expect(kayit()['durum'], 'yazma-bekliyor');
    api.kayipPut = false;
    expect(await calis(), 0);
    expect(api.put, 1);
  });
  test(
    'Mevcut aynı başlıklı kayda kör POST yok; açık ID farklı içeriği ezmez',
    () async {
      yaz('dersler/PY-01/ornek.ipynb', belge());
      api.kayitlar[77] = {
        'id': 77,
        'egitimId': 42,
        'baslik': 'ornek',
        'icerik': {'farkli': true},
        'surum': 1,
      };
      expect(await calis(), 1);
      expect(api.post, 0);
      final es = yaz('esleme.json', {
        'dersler/PY-01/ornek.ipynb': {'dersKodu': 'PY-01', 'notebookId': 77},
      });
      expect(await calis(esleme: es.path), 1);
      expect(api.put, 0);
    },
  );
  test('Kısmi başarısızlık başarılı dosyayı tekrar POST etmez', () async {
    yaz('dersler/PY-01/ornek.ipynb', belge());
    yaz('dersler/PY-02/z.ipynb', belge());
    Future<HttpYaniti> gonder(
      String m,
      Uri u,
      Map<String, String> h,
      String? b,
    ) {
      if (m == 'POST' &&
          u.path == '/api/notebooklar' &&
          jsonDecode(b!)['baslik'] == 'z') {
        return Future.value(HttpYaniti(403, ''));
      }
      return api.gonder(m, u, h, b);
    }

    expect(
      await notebookKomutu(
        args(),
        ortam: {'EGITIM_EPOSTA': 'e', 'EGITIM_SIFRE': 'p'},
        gonder: gonder,
        yaz: cikti.add,
      ),
      1,
    );
    expect(api.post, 1);
    expect(kayit()['durum'], 'dogrulandi');
    expect(await calis(), 0);
    expect(api.post, 2);
  });
  test(
    'Hedef, kaynak kökü ayrımı ve yanlış/bozuk durum kaydı korunur',
    () async {
      final d = NotebookDurum(durumYolu, kaynak: kaynak.path);
      final h = Uri.parse('http://localhost:5080/');
      expect(
        d.anahtar(h, kaynak.path, 'a.ipynb'),
        d.anahtar(Uri.parse('http://localhost:5080'), kaynak.path, 'a.ipynb'),
      );
      expect(
        d.anahtar(h, kaynak.path, 'a.ipynb'),
        isNot(
          d.anahtar(Uri.parse('http://localhost:5081'), kaynak.path, 'a.ipynb'),
        ),
      );
      expect(
        d.anahtar(h, kaynak.path, 'a.ipynb'),
        isNot(d.anahtar(h, temp.path, 'a.ipynb')),
      );
      yaz('dersler/PY-01/ornek.ipynb', belge());
      final f = File(durumYolu)..parent.createSync(recursive: true);
      for (final metin in ['bozuk', '{"semaSurumu":1,"hedefler":{}}']) {
        f.writeAsStringSync(metin);
        expect(await calis(), 1);
        expect(f.readAsStringSync(), metin);
      }
      expect(api.istekler, isEmpty);
    },
  );
  test(
    'Kaynak içine durum yazımı, uzak hedef ve eksik kimlik engellenir',
    () async {
      yaz('dersler/PY-01/ornek.ipynb', belge());
      final normal = durumYolu;
      durumYolu = p.join(kaynak.path, 'durum.json');
      expect(await calis(dry: true), 1);
      expect(api.istekler, isEmpty);
      durumYolu = normal;
      final uzak = args();
      uzak[uzak.indexOf('http://localhost:5080')] = 'https://example.test';
      expect(await notebookKomutu(uzak, gonder: api.gonder, yaz: cikti.add), 1);
      expect(
        await notebookKomutu(
          args(),
          ortam: {},
          gonder: api.gonder,
          yaz: cikti.add,
        ),
        1,
      );
      expect(api.istekler, isEmpty);
    },
  );
}
