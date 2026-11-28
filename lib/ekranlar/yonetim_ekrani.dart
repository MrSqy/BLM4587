import 'package:flutter/material.dart';

import '../servisler/api_istemcisi.dart';
import '../servisler/oturum_servisi.dart';

const _dersYolu = 'yonetim/egitimler';

class YonetimEkrani extends StatefulWidget {
  final int? egitimId;
  const YonetimEkrani({super.key, this.egitimId});

  @override
  State<YonetimEkrani> createState() => _YonetimEkraniState();
}

class _YonetimEkraniState extends State<YonetimEkrani> {
  bool get _gorev => widget.egitimId != null;
  String get _yol =>
      _gorev ? '$_dersYolu/${widget.egitimId}/gorevler' : _dersYolu;
  bool _siliyor = false;
  late var _kayitlar = _yukle();

  Future<List<Map<String, dynamic>>> _yukle() async {
    if (!oturumServisi.yonetici) return [];
    return (await oturumServisi.api.iste(_gorev ? _yol : 'egitimler') as List)
        .cast<Map<String, dynamic>>();
  }

  void _yenile() {
    final istek = _yukle();
    setState(() {
      _kayitlar = istek;
    });
  }

  Future<void> _duzenle([Map<String, dynamic>? kayit]) async {
    final yenile = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _YonetimFormu(egitimId: widget.egitimId, kayit: kayit),
      ),
    );
    if (mounted && yenile == true) _yenile();
  }

  Future<void> _sil(Map<String, dynamic> kayit) async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_gorev ? 'Görevi pasifleştir' : 'Dersi sil'),
        content: Text(
          _gorev
              ? '${kayit['baslik']} öğrencilere gösterilmeyecek.'
              : '${kayit['baslik']} dersini silmek istiyor musunuz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_gorev ? 'Pasifleştir' : 'Sil'),
          ),
        ],
      ),
    );
    if (onay != true || !mounted || !oturumServisi.yonetici) return;
    setState(() => _siliyor = true);
    try {
      await oturumServisi.api.iste('$_yol/${kayit['id']}', metot: 'DELETE');
      if (mounted) _yenile();
    } on ApiHatasi catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.mesaj)));
      }
    } finally {
      if (mounted) setState(() => _siliyor = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: oturumServisi,
    builder: (context, _) {
      final yetkili = oturumServisi.yonetici;
      return Scaffold(
        appBar: AppBar(
          title: Text(_gorev ? 'Görev yönetimi' : 'Ders yönetimi'),
          actions: [
            if (yetkili)
              IconButton(
                tooltip: 'Yenile',
                onPressed: _siliyor ? null : _yenile,
                icon: const Icon(Icons.refresh),
              ),
          ],
        ),
        floatingActionButton: yetkili
            ? FloatingActionButton.extended(
                onPressed: _siliyor ? null : () => _duzenle(),
                icon: const Icon(Icons.add),
                label: Text(_gorev ? 'Görev ekle' : 'Ders ekle'),
              )
            : null,
        body: !yetkili
            ? const Center(child: Text('Yönetici oturumu gerekli.'))
            : FutureBuilder(
                future: _kayitlar,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done ||
                      _siliyor) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    final hata = snapshot.error;
                    return Center(
                      child: Text(
                        hata is ApiHatasi ? hata.mesaj : 'Liste okunamadı.',
                      ),
                    );
                  }
                  final kayitlar = snapshot.data!;
                  if (kayitlar.isEmpty) {
                    return Center(
                      child: Text(
                        _gorev
                            ? 'Henüz görev bulunmuyor.'
                            : 'Henüz ders bulunmuyor.',
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: kayitlar.length,
                    itemBuilder: (context, i) {
                      final kayit = kayitlar[i];
                      return ListTile(
                        title: Text(kayit['baslik'] as String),
                        subtitle: Text(
                          _gorev
                              ? "${kayit['no']} · ${kayit['tur']}${kayit['aktif'] == true ? '' : ' · Pasif'}"
                              : kayit['kod'] as String,
                        ),
                        onTap: () => _duzenle(kayit),
                        trailing: PopupMenuButton<String>(
                          tooltip: 'İşlemler',
                          itemBuilder: (context) => [
                            const PopupMenuItem(
                              value: 'duzenle',
                              child: Text('Düzenle'),
                            ),
                            if (!_gorev)
                              const PopupMenuItem(
                                value: 'gorevler',
                                child: Text('Görevleri yönet'),
                              ),
                            if (!_gorev || kayit['aktif'] == true)
                              PopupMenuItem(
                                value: 'sil',
                                child: Text(_gorev ? 'Pasifleştir' : 'Sil'),
                              ),
                          ],
                          onSelected: (islem) {
                            switch (islem) {
                              case 'duzenle':
                                _duzenle(kayit);
                              case 'gorevler':
                                Navigator.of(context).push<void>(
                                  MaterialPageRoute(
                                    builder: (_) => YonetimEkrani(
                                      egitimId: kayit['id'] as int,
                                    ),
                                  ),
                                );
                              case 'sil':
                                _sil(kayit);
                            }
                          },
                        ),
                      );
                    },
                  );
                },
              ),
      );
    },
  );
}

class _YonetimFormu extends StatefulWidget {
  final int? egitimId;
  final Map<String, dynamic>? kayit;
  const _YonetimFormu({required this.egitimId, required this.kayit});

  @override
  State<_YonetimFormu> createState() => _YonetimFormuState();
}

class _YonetimFormuState extends State<_YonetimFormu> {
  static const _turler = {
    'kod': 'Kod',
    'aciklama': 'Açıklama',
    'eski-pytest': 'Eski pytest',
  };
  final _form = GlobalKey<FormState>();
  final _alanlar = <String, TextEditingController>{};
  late final Future<void> _hazir = _yukle();
  late List<Map<String, dynamic>> _kategoriler;
  int? _kategori;
  String _tur = 'kod';
  bool _aktif = true;
  bool _kaydediliyor = false;
  String? _hata;
  bool get _gorev => widget.egitimId != null;
  int? get _id => widget.kayit?['id'] as int?;

  Future<void> _yukle() async {
    var kayit = widget.kayit ?? <String, dynamic>{};
    if (!_gorev) {
      _kategoriler = (await oturumServisi.api.iste('kategoriler') as List)
          .cast<Map<String, dynamic>>();
      if (_id != null) {
        kayit =
            await oturumServisi.api.iste('$_dersYolu/$_id')
                as Map<String, dynamic>;
      }
      _kategori = kayit['kategoriId'] as int?;
    } else {
      _tur = kayit['tur'] as String? ?? 'kod';
      _aktif = kayit['aktif'] as bool? ?? true;
    }
    if (!mounted) return;
    final kontrol = kayit['kontrol'] as Map? ?? {};
    final degerler = <String, dynamic>{
      'no': 1,
      'sira': 0,
      ...kayit,
      'beklenenCikti': kontrol['beklenenCikti'],
      'girdi': kontrol['girdi'],
      'beklenenCikisKodu': kontrol['beklenenCikisKodu'] ?? 0,
      'yasaklar': (kontrol['kullanilmamali'] as List?)?.join('\n'),
    };
    for (final alan in [
      'kod',
      'baslik',
      'sira',
      'icerikMarkdown',
      'baslangicKodu',
      'testKodu',
      'no',
      'aciklama',
      'baslangicDosyasi',
      'beklenenCikti',
      'girdi',
      'beklenenCikisKodu',
      'yasaklar',
    ]) {
      _alanlar[alan] = TextEditingController(
        text: degerler[alan]?.toString() ?? '',
      );
    }
  }

  String _metin(String a) => _alanlar[a]!.text;
  int? _sayi(String a) => int.tryParse(_metin(a));
  Widget _alan(
    String a,
    String etiket,
    int sinir, {
    int? alt,
    int? ust,
    bool zorunlu = false,
    int satir = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: _alanlar[a],
      decoration: InputDecoration(
        labelText: etiket,
        border: const OutlineInputBorder(),
      ),
      minLines: satir,
      maxLines: satir == 1 ? 1 : satir + 3,
      keyboardType: alt == null ? null : TextInputType.number,
      validator: (v) {
        final metin = v ?? '';
        if (zorunlu && metin.trim().isEmpty) return 'Bu alan gerekli.';
        if (metin.length > sinir) return 'En fazla $sinir karakter.';
        if (alt != null &&
            (_sayi(a) == null || _sayi(a)! < alt || _sayi(a)! > ust!)) {
          return '$alt ile $ust arasında bir sayı girin.';
        }
        return null;
      },
    ),
  );

  Future<void> _kaydet() async {
    if (!oturumServisi.yonetici || !_form.currentState!.validate()) return;
    final kok = _gorev ? '$_dersYolu/${widget.egitimId}/gorevler' : _dersYolu;
    final kodGorevi = _tur == 'kod';
    final veri = _gorev
        ? {
            'egitimId': widget.egitimId,
            'no': _sayi('no'),
            'baslik': _metin('baslik').trim(),
            'aciklama': _metin('aciklama'),
            'tur': _tur,
            'aktif': _aktif,
            if (kodGorevi) ...{
              'baslangicDosyasi': _metin('baslangicDosyasi').trim(),
              'baslangicKodu': _metin('baslangicKodu'),
              'beklenenCikti': _metin('beklenenCikti'),
              'girdi': _metin('girdi'),
              'beklenenCikisKodu': _sayi('beklenenCikisKodu'),
              'yasaklar': _metin('yasaklar'),
            },
          }
        : {
            'kategoriId': _kategori,
            'kod': _metin('kod').trim(),
            'baslik': _metin('baslik').trim(),
            'sira': _sayi('sira'),
            'icerikMarkdown': _metin('icerikMarkdown'),
            'baslangicKodu': _metin('baslangicKodu'),
            'testKodu': _metin('testKodu'),
          };
    setState(() {
      _kaydediliyor = true;
      _hata = null;
    });
    try {
      await oturumServisi.api.iste(
        _id == null ? kok : '$kok/$_id',
        veri: veri,
        metot: _id == null ? 'POST' : 'PUT',
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiHatasi catch (e) {
      if (mounted) setState(() => _hata = e.mesaj);
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  @override
  void dispose() {
    for (final alan in _alanlar.values) {
      alan.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: oturumServisi,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: Text(_gorev ? 'Görev bilgileri' : 'Ders bilgileri'),
      ),
      body: !oturumServisi.yonetici
          ? const Center(child: Text('Yönetici oturumu gerekli.'))
          : FutureBuilder(
              future: _hazir,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  final hata = snapshot.error;
                  return Center(
                    child: Text(
                      hata is ApiHatasi ? hata.mesaj : 'Form açılamadı.',
                    ),
                  );
                }
                return Form(
                  key: _form,
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      _alan(
                        'baslik',
                        'Başlık',
                        _gorev ? 200 : 150,
                        zorunlu: true,
                      ),
                      if (_gorev) ...[
                        _alan('no', 'Görev numarası', 3, alt: 1, ust: 100),
                        DropdownButtonFormField<String>(
                          initialValue: _tur,
                          decoration: const InputDecoration(
                            labelText: 'Görev türü',
                          ),
                          items: [
                            for (final tur in _turler.entries)
                              DropdownMenuItem(
                                value: tur.key,
                                child: Text(tur.value),
                              ),
                          ],
                          onChanged: _kaydediliyor
                              ? null
                              : (v) => setState(() => _tur = v!),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Aktif'),
                          value: _aktif,
                          onChanged: _kaydediliyor
                              ? null
                              : (v) => setState(() => _aktif = v),
                        ),
                        _alan(
                          'aciklama',
                          'Açıklama (Markdown)',
                          50000,
                          satir: 3,
                        ),
                        if (_tur == 'kod') ...[
                          _alan(
                            'baslangicDosyasi',
                            'Başlangıç dosyası (gorevler/ad.py)',
                            200,
                            zorunlu: true,
                          ),
                          _alan(
                            'baslangicKodu',
                            'Başlangıç kodu',
                            100000,
                            satir: 3,
                          ),
                          _alan(
                            'beklenenCikti',
                            'Beklenen çıktı',
                            64000,
                            satir: 2,
                          ),
                          _alan('girdi', 'Standart girdi', 32000, satir: 2),
                          _alan(
                            'beklenenCikisKodu',
                            'Beklenen çıkış kodu',
                            3,
                            alt: 0,
                            ust: 255,
                          ),
                          _alan(
                            'yasaklar',
                            'Kullanılmaması gereken ifadeler (satır başına bir)',
                            3100,
                            satir: 2,
                          ),
                        ],
                      ] else ...[
                        DropdownButtonFormField<int>(
                          initialValue:
                              _kategoriler.any((k) => k['id'] == _kategori)
                              ? _kategori
                              : null,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Kategori',
                          ),
                          items: [
                            for (final k in _kategoriler)
                              DropdownMenuItem(
                                value: k['id'] as int,
                                child: Text(k['ad'] as String),
                              ),
                          ],
                          onChanged: _kaydediliyor
                              ? null
                              : (v) => setState(() => _kategori = v),
                          validator: (v) =>
                              v == null ? 'Kategori seçin.' : null,
                        ),
                        const SizedBox(height: 12),
                        _alan('kod', 'Ders kodu', 20, zorunlu: true),
                        _alan('sira', 'Sıra', 10, alt: 0, ust: 2147483647),
                        _alan(
                          'icerikMarkdown',
                          'Ders içeriği (Markdown)',
                          200000,
                          satir: 4,
                        ),
                        _alan(
                          'baslangicKodu',
                          'Başlangıç kodu',
                          100000,
                          satir: 3,
                        ),
                        _alan('testKodu', 'Eski pytest kodu', 100000, satir: 3),
                      ],
                      if (_hata != null)
                        Text(
                          _hata!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      FilledButton(
                        onPressed: _kaydediliyor ? null : _kaydet,
                        child: Text(_kaydediliyor ? 'Kaydediliyor…' : 'Kaydet'),
                      ),
                    ],
                  ),
                );
              },
            ),
    ),
  );
}
