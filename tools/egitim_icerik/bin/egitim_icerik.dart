import 'dart:io';
import 'package:egitim_icerik/src/yukleme_komutu.dart';
import 'package:egitim_icerik/egitim_icerik.dart';
import 'package:egitim_icerik/src/notebook_komutu.dart';

Future<void> main(List<String> arguments) async {
  if (arguments.isNotEmpty && arguments.first == 'notebook-yukle') {
    exitCode = await notebookKomutu(arguments.skip(1).toList());
    return;
  }
  if (arguments.isNotEmpty && arguments.first == 'yukle') {
    exitCode = await yuklemeKomutu(arguments.skip(1).toList());
    return;
  }
  const yardim =
      'Kullanım: dart run bin/egitim_icerik.dart <kaynak-klasoru> <cikti.json> [--ders CS-01,CS-02]\n'
      'Kaynak: Python, C# veya teknik-mulakat-v2.json içeren TM-DEMO deposu.\n'
      'Yalnız kaynak verilirse dersleri listeler. --help: bu yardım. Python çalıştırılmaz.';
  if (arguments.length == 1 && {'--help', '-h'}.contains(arguments.first)) {
    stdout.writeln(yardim);
    stdout.writeln(yuklemeYardimi);
    stdout.writeln(notebookYardimi);
    return;
  }
  final secim = arguments.length == 4 && arguments[2] == '--ders';
  if (arguments.isEmpty ||
      (!secim && arguments.length > 2) ||
      arguments.take(2).any((a) => a.startsWith('--'))) {
    stderr.writeln(yardim);
    exitCode = 1;
    return;
  }
  try {
    if (arguments.length == 1) {
      final dersler = dersKlasorleriniBul(arguments.first);
      for (final ders in dersler) {
        stdout.writeln(ders.path);
      }
      stdout.writeln('Toplam ${dersler.length} ders bulundu.');
      return;
    }
    final veri = egitimleriAktar(
      arguments.first,
      dersKodlari: secim
          ? arguments[3].split(',').map((k) => k.trim()).toSet()
          : null,
    );
    jsonYaz(arguments.first, arguments[1], veri);
    final dersler = veri['egitimler'] as List;
    var gorev = 0;
    var test = 0;
    var kontrol = 0;
    for (final ders in dersler) {
      gorev += (ders['gorevler'] as List).length;
      test += (ders['testler'] as List).length;
      kontrol += (ders['gorevler'] as List)
          .where((dynamic g) => g['kontrol'] != null)
          .length;
    }
    for (final uyari in veri['uyarilar'] as List) {
      stderr.writeln('Uyarı: $uyari');
    }
    stdout.writeln(
      '${dersler.length} ders, $gorev görev, $test test_gorev_N tanımı, $kontrol çıktı kontrolü. JSON: ${arguments[1]}',
    );
  } on FileSystemException catch (hata) {
    stderr.writeln('${hata.message} Yol: ${hata.path}');
    exitCode = 1;
  } on FormatException catch (hata) {
    stderr.writeln('İçerik hatası: ${hata.message}');
    exitCode = 1;
  }
}
