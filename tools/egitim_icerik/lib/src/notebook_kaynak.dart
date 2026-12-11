import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;

const notebookBoyutSiniri = 2 * 1024 * 1024;
const _dislananlar = {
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
};

class NotebookKaynak {
  final String yol, goreliYol, dersKodu, baslik;
  final Map<String, dynamic> icerik;
  final int? notebookId;
  NotebookKaynak(
    this.yol,
    this.goreliYol,
    this.dersKodu,
    this.baslik,
    this.icerik,
    this.notebookId,
  );
  Map<String, dynamic> paket(int egitimId) => {
    'baslik': baslik,
    'icerik': icerik,
    'egitimId': egitimId,
  };
}

/// Sadece doğrular; bilinmeyen alanlar dahil özgün JSON ağacını değiştirmez.
Map<String, dynamic> notebookOku(File dosya) {
  Never hata(String alan) =>
      throw FormatException('${dosya.path} | Geçersiz notebook: $alan.');
  if (dosya.lengthSync() > notebookBoyutSiniri) hata('2 MiB sınırı');
  dynamic veri;
  try {
    final metin = utf8.decode(dosya.readAsBytesSync());
    veri = jsonDecode(metin);
    _yinelenenJsonAnahtarlariniReddet(metin);
    // Büyük üsler Infinity'ye dönüşebilir; API'ye JSON olarak gidemez.
    jsonEncode(veri);
  } on FormatException {
    hata('UTF-8 veya JSON');
  } on JsonUnsupportedObjectError {
    hata('sonlu olmayan JSON sayısı');
  }
  if (veri is! Map<String, dynamic> ||
      veri['nbformat'] is! int ||
      veri['nbformat'] != 4 ||
      veri['nbformat_minor'] is! int ||
      veri['nbformat_minor'] < 0 ||
      veri['metadata'] is! Map ||
      veri['cells'] is! List) {
    hata('nbformat 4 / temel alanlar');
  }
  bool metin(dynamic v) =>
      v is String || (v is List && v.every((e) => e is String));
  final kimlikler = <String>{};
  for (final (i, dynamic h) in (veri['cells'] as List).indexed) {
    final alan = 'cells[$i]';
    if (h is! Map ||
        !{'code', 'markdown', 'raw'}.contains(h['cell_type']) ||
        h['metadata'] is! Map ||
        !metin(h['source'])) {
      hata(alan);
    }
    final id = h['id'];
    if (id != null || veri['nbformat_minor'] >= 5) {
      if (id is! String ||
          !RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(id) ||
          !kimlikler.add(id)) {
        hata('$alan.id');
      }
    }
    if (h.containsKey('attachments') && h['attachments'] is! Map) {
      hata('$alan.attachments');
    }
    if (h['cell_type'] != 'code') continue;
    if (!h.containsKey('execution_count') ||
        !(h['execution_count'] == null ||
            h['execution_count'] is int && h['execution_count'] >= 0) ||
        h['outputs'] is! List) {
      hata('$alan.outputs/execution_count');
    }
    for (final dynamic o in h['outputs']) {
      if (o is! Map) hata('$alan.outputs');
      switch (o['output_type']) {
        case 'stream':
          if (!{'stdout', 'stderr'}.contains(o['name']) || !metin(o['text'])) {
            hata('$alan.stream');
          }
        case 'display_data':
        case 'execute_result':
          if (o['data'] is! Map || o['metadata'] is! Map) {
            hata('$alan.data/metadata');
          }
          if (o['output_type'] == 'execute_result' &&
              (!o.containsKey('execution_count') ||
                  !(o['execution_count'] == null ||
                      o['execution_count'] is int &&
                          o['execution_count'] >= 0))) {
            hata('$alan.execution_count');
          }
        case 'error':
          if (o['ename'] is! String ||
              o['evalue'] is! String ||
              o['traceback'] is! List ||
              !(o['traceback'] as List).every((s) => s is String)) {
            hata('$alan.error');
          }
        default:
          hata('$alan.output_type');
      }
    }
  }
  return veri;
}

// jsonDecode yinelenen anahtarların ilk değerini sessizce atar. Geçerli JSON
// üzerinde nesne anahtarlarını ayrıca denetleyerek bu veri kaybını reddederiz.
void _yinelenenJsonAnahtarlariniReddet(String metin) {
  final yigin = <_JsonNesnesi?>[];
  for (final eslesme in RegExp(
    r'"(?:\\.|[^"\\])*"|[{}\[\]:,]',
  ).allMatches(metin)) {
    final token = eslesme.group(0)!;
    if (token == '{') {
      yigin.add(_JsonNesnesi());
    } else if (token == '[') {
      yigin.add(null);
    } else if (token == '}' || token == ']') {
      yigin.removeLast();
    } else if (yigin.isNotEmpty && yigin.last != null) {
      final nesne = yigin.last!;
      if (token == ',') {
        nesne.anahtarBekleniyor = true;
      } else if (token == ':') {
        nesne.anahtarBekleniyor = false;
      } else if (nesne.anahtarBekleniyor &&
          !nesne.anahtarlar.add(jsonDecode(token) as String)) {
        throw const FormatException('Yinelenen JSON anahtarı.');
      }
    }
  }
}

class _JsonNesnesi {
  final anahtarlar = <String>{};
  bool anahtarBekleniyor = true;
}

List<NotebookKaynak> notebooklariBul(
  String kaynak, {
  String? eslemeYolu,
  Set<String>? dersler,
}) {
  final kok = Directory(kaynak).resolveSymbolicLinksSync();
  if (_dislananlar.contains(p.basename(kok).toLowerCase())) {
    throw FormatException('$kaynak | Dışlanan kaynak klasörü taranmaz.');
  }
  final esleme = <String, Map<String, dynamic>>{};
  if (eslemeYolu != null) {
    dynamic ham;
    try {
      ham = jsonDecode(File(eslemeYolu).readAsStringSync(encoding: utf8));
    } on FormatException {
      throw FormatException('$eslemeYolu | Geçersiz UTF-8/JSON eşleme.');
    }
    if (ham is! Map) {
      throw FormatException('$eslemeYolu | Eşleme nesne olmalı.');
    }
    for (final e in ham.entries) {
      final yol = e.key;
      final v = e.value;
      if (yol is! String ||
          yol.contains('\\') ||
          p.posix.isAbsolute(yol) ||
          p.windows.isAbsolute(yol) ||
          p.posix.normalize(yol) != yol ||
          yol.split('/').contains('..') ||
          !yol.toLowerCase().endsWith('.ipynb') ||
          v is! Map ||
          v.keys.any(
            (k) => !{'dersKodu', 'baslik', 'notebookId'}.contains(k),
          ) ||
          v['dersKodu'] is! String ||
          v.containsKey('baslik') && v['baslik'] is! String ||
          v.containsKey('notebookId') &&
              (v['notebookId'] is! int ||
                  v['notebookId'] < 1 ||
                  v['notebookId'] > 2147483647)) {
        throw FormatException(
          '$eslemeYolu | Geçersiz göreli yol/eşleme: $yol.',
        );
      }
      esleme[yol] = Map<String, dynamic>.from(v);
    }
  }
  final dosyalar = <File>[];
  void tara(Directory dizin) {
    final ogeler = dizin.listSync(followLinks: false)
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final oge in ogeler) {
      if (oge is Link) continue;
      if (oge is Directory &&
          !_dislananlar.contains(p.basename(oge.path).toLowerCase())) {
        tara(oge);
      }
      if (oge is File &&
          oge.path.toLowerCase().endsWith('.ipynb') &&
          !{
            'cevaplar.ipynb',
            'referans.ipynb',
          }.contains(p.basename(oge.path).toLowerCase())) {
        dosyalar.add(oge);
      }
    }
  }

  tara(Directory(kok));
  final bulunanYollar = dosyalar
      .map((d) => p.split(p.relative(d.path, from: kok)).join('/'))
      .toSet();
  if (esleme.keys.any((k) => !bulunanYollar.contains(k))) {
    throw FormatException(
      '$eslemeYolu | Eşlenen dosya bulunamadı veya güvenli tarama dışında.',
    );
  }
  final sonuc = <NotebookKaynak>[];
  final kullanilanIdler = <int>{};
  final basliklar = <String>{};
  final kodBicimi = RegExp(r'^[A-Z][A-Z0-9-]*-\d+$');
  for (final dosya in dosyalar) {
    final goreli = p.split(p.relative(dosya.path, from: kok)).join('/');
    final ataKodlari = [
      p.basename(kok),
      ...p.posix.split(p.posix.dirname(goreli)),
    ].where(kodBicimi.hasMatch).toSet();
    final e = esleme[goreli];
    final kod =
        e?['dersKodu'] ?? (ataKodlari.length == 1 ? ataKodlari.single : null);
    if (kod is! String || !kodBicimi.hasMatch(kod)) {
      throw FormatException(
        '${dosya.path} | Ders eşlemesi eksik/belirsiz; --esleme kullanın.',
      );
    }
    if (dersler != null && !dersler.contains(kod)) continue;
    final baslik =
        (e?['baslik'] as String? ?? p.basenameWithoutExtension(dosya.path))
            .trim();
    if (baslik.isEmpty || baslik.length > 150) {
      throw FormatException('${dosya.path} | Başlık 1–150 karakter olmalı.');
    }
    if (!basliklar.add('$kod\u0000$baslik') ||
        e?['notebookId'] != null &&
            !kullanilanIdler.add(e!['notebookId'] as int)) {
      throw FormatException(
        '${dosya.path} | Aynı derste yinelenen başlık veya birden çok dosyada aynı notebookId.',
      );
    }
    final belge = notebookOku(dosya);
    final n = NotebookKaynak(
      dosya.path,
      goreli,
      kod,
      baslik,
      belge,
      e?['notebookId'] as int?,
    );
    // En büyük SQL int kimliği/sürümüyle JSON zarfını da boyut sınırına kat.
    if (utf8
            .encode(jsonEncode({...n.paket(2147483647), 'surum': 2147483646}))
            .length >
        notebookBoyutSiniri) {
      throw FormatException(
        '${dosya.path} | Notebook ve API zarfı 2 MiB sınırını aşıyor.',
      );
    }
    sonuc.add(n);
  }
  if (dersler != null &&
      dersler.difference(sonuc.map((n) => n.dersKodu).toSet()).isNotEmpty) {
    throw const FormatException(
      'Seçilen derslerin bazılarında notebook bulunamadı.',
    );
  }
  if (sonuc.isEmpty) {
    throw FormatException('$kaynak | Aktarılacak notebook bulunamadı.');
  }
  return sonuc;
}
