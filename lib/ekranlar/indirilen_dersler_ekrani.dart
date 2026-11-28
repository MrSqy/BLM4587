import 'package:flutter/material.dart';

import '../bilesenler/ders_icerigi.dart';
import '../modeller/egitim.dart';
import '../servisler/indirilen_ders_deposu.dart';
import '../servisler/oturum_servisi.dart';

class IndirilenDerslerEkrani extends StatelessWidget {
  final OturumServisi? oturum;
  final IndirilenDersDeposu depo;

  const IndirilenDerslerEkrani({
    super.key,
    this.oturum,
    this.depo = const IndirilenDersDeposu(),
  });

  @override
  Widget build(BuildContext context) {
    final oturum = this.oturum ?? oturumServisi;
    return Scaffold(
      appBar: AppBar(title: const Text('İndirilenler')),
      body: ListenableBuilder(
        listenable: oturum,
        builder: (context, _) {
          final hesap = oturum.kullaniciId;
          return _DersListesi(
            key: ValueKey(hesap),
            hesap: hesap,
            oturum: oturum,
            depo: depo,
          );
        },
      ),
    );
  }
}

class _DersListesi extends StatefulWidget {
  final String? hesap;
  final OturumServisi oturum;
  final IndirilenDersDeposu depo;

  const _DersListesi({
    super.key,
    required this.hesap,
    required this.oturum,
    required this.depo,
  });

  @override
  State<_DersListesi> createState() => _DersListesiState();
}

class _DersListesiState extends State<_DersListesi> {
  late var _sonuc = _yukle();

  Future<({List<Egitim> dersler, int okunamayan})> _yukle() =>
      widget.depo.liste(widget.oturum.api.adres.toString(), widget.hesap);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _sonuc,
    builder: (context, durum) {
      if (durum.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (durum.hasError) {
        return Center(
          child: OutlinedButton(
            onPressed: () => setState(() => _sonuc = _yukle()),
            child: const Text('Dersler okunamadı. Tekrar dene.'),
          ),
        );
      }
      final sonuc = durum.data!;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (sonuc.okunamayan > 0)
            Text('${sonuc.okunamayan} ders okunamadı. Dersi yeniden indir.'),
          if (sonuc.dersler.isEmpty)
            const Text(
              'İndirilen ders yok. Çevrimiçiyken bir dersi açıp indir.',
            ),
          for (final ders in sonuc.dersler)
            Card(
              child: ListTile(
                leading: const Icon(Icons.offline_pin_outlined),
                title: Text(ders.baslik),
                subtitle: Text(ders.kod),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _CevrimdisiDers(
                      ders: ders,
                      oturum: widget.oturum,
                      hesap: widget.hesap,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _CevrimdisiDers extends StatelessWidget {
  final Egitim ders;
  final OturumServisi oturum;
  final String? hesap;

  const _CevrimdisiDers({
    required this.ders,
    required this.oturum,
    required this.hesap,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: oturum,
    builder: (context, _) {
      final erisimVar = oturum.kullaniciId == hesap;
      return Scaffold(
        appBar: AppBar(title: Text(erisimVar ? ders.kod : 'Çevrimdışı ders')),
        body: !erisimVar
            ? const Center(
                child: Text('Dersi görmek için aynı hesapla giriş yap.'),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
                children: [
                  Text(
                    ders.baslik,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Çevrimdışı okuma · Çalıştırma ve test için bağlantı gerekir.',
                  ),
                  const SizedBox(height: 20),
                  if (ders.icerikMarkdown.isNotEmpty)
                    DersIcerigi(metin: ders.icerikMarkdown, cevrimdisi: true),
                  if (ders.baslangicKodu.isNotEmpty)
                    _baslangicKodu(context, ders.baslangicKodu),
                  for (final gorev in ders.gorevler)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text('${gorev.no}. ${gorev.baslik}'),
                      children: [
                        DersIcerigi(metin: gorev.aciklama, cevrimdisi: true),
                        if (gorev.baslangicKodu.isNotEmpty)
                          _baslangicKodu(context, gorev.baslangicKodu),
                      ],
                    ),
                ],
              ),
      );
    },
  );

  Widget _baslangicKodu(BuildContext context, String kod) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SelectableText(
          kod,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(fontFamily: 'monospace'),
        ),
      ),
    ),
  );
}
