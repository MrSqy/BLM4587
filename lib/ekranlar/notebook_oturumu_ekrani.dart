import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../servisler/api_istemcisi.dart';
import '../servisler/oturum_servisi.dart';

class NotebookOturumuEkrani extends StatefulWidget {
  const NotebookOturumuEkrani({super.key});

  @override
  State<NotebookOturumuEkrani> createState() => _NotebookOturumuEkraniState();
}

class _NotebookOturumuEkraniState extends State<NotebookOturumuEkrani> {
  late final _oturum = oturumServisi;
  late String? _token;
  Future<dynamic>? _notebooklar;
  int? _notebookId;
  WebSocket? _soket;
  StreamSubscription<dynamic>? _dinleyici;
  Timer? _ping;
  Timer? _yanit;
  String? _oturumId;
  String? _hata;
  bool _baglaniyor = false;
  int _deneme = 0;

  @override
  void initState() {
    super.initState();
    _token = _oturum.token;
    if (_token != null) {
      _notebooklar = apiIstemcisi.iste('notebooklar?sayfaBoyutu=100');
    }
    _oturum.addListener(_oturumDegisti);
  }

  void _oturumDegisti() {
    if (_token == _oturum.token) return;
    _token = _oturum.token;
    _kapat();
    setState(() {
      _notebookId = null;
      _hata = null;
      _notebooklar = _token == null
          ? null
          : apiIstemcisi.iste('notebooklar?sayfaBoyutu=100');
    });
  }

  Future<void> _baglan() async {
    final deneme = ++_deneme;
    setState(() {
      _baglaniyor = true;
      _hata = null;
    });
    try {
      final soket = await apiIstemcisi.notebookBaglan(notebookId: _notebookId);
      if (!mounted || deneme != _deneme) {
        unawaited(soket.close());
        return;
      }
      _soket = soket;
      _dinleyici = soket.listen(
        _mesaj,
        onDone: () => _kapat('Sunucu bağlantıyı kapattı.'),
        onError: (Object hata) => _kapat('Notebook bağlantısı kesildi.'),
      );
      _yanitiBekle();
    } on ApiHatasi catch (e) {
      if (mounted && deneme == _deneme) _kapat(e.mesaj);
    }
  }

  void _yanitiBekle() {
    _yanit?.cancel();
    _yanit = Timer(
      const Duration(seconds: 10),
      () => _kapat('Sunucu yanıt vermedi.'),
    );
  }

  void _mesaj(dynamic veri) {
    try {
      final mesaj = veri is String ? jsonDecode(veri) : null;
      final id = mesaj is Map ? mesaj['oturumId'] : null;
      if (id is! String || id.isEmpty) throw const FormatException();
      if (_oturumId == null &&
          mesaj['tur'] == 'baglandi' &&
          mesaj['notebookId'] == _notebookId) {
        _yanit?.cancel();
        setState(() {
          _oturumId = id;
          _baglaniyor = false;
        });
        _ping = Timer.periodic(const Duration(seconds: 25), (_) {
          if (_soket?.readyState != WebSocket.open) {
            _kapat('Notebook bağlantısı kesildi.');
            return;
          }
          _soket!.add('{"tur":"ping"}');
          _yanitiBekle();
        });
      } else if (mesaj['tur'] == 'pong' && id == _oturumId) {
        _yanit?.cancel();
      } else {
        throw const FormatException();
      }
    } on FormatException {
      _kapat('Sunucu oturum yanıtı geçersiz.');
    }
  }

  void _kapat([String? mesaj]) {
    _baglantiyiTemizle();
    if (mounted) setState(() => _hata = mesaj);
  }

  void _baglantiyiTemizle() {
    _deneme++;
    _yanit?.cancel();
    _ping?.cancel();
    unawaited(_dinleyici?.cancel());
    unawaited(_soket?.close(WebSocketStatus.normalClosure));
    _dinleyici = null;
    _soket = null;
    _oturumId = null;
    _baglaniyor = false;
  }

  @override
  void dispose() {
    _oturum.removeListener(_oturumDegisti);
    _baglantiyiTemizle();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notebook oturumu')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (_token == null)
          const Text('Notebook oturumu açmak için giriş yapın.')
        else ...[
          FutureBuilder(
            future: _notebooklar,
            builder: (context, snapshot) {
              final veri = snapshot.data;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (snapshot.hasError)
                    const Text(
                      'Notebook listesi yüklenemedi. Bağlantıyı tekrar deneyebilirsiniz.',
                    ),
                  DropdownButtonFormField<int>(
                    key: ValueKey(_notebooklar),
                    initialValue: _notebookId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Notebook'),
                    items: [
                      const DropdownMenuItem<int>(
                        value: null,
                        child: Text('Notebook seçmeden bağlan'),
                      ),
                      if (veri is List)
                        for (final kayit in veri)
                          DropdownMenuItem<int>(
                            value: kayit['id'] as int,
                            child: Text(
                              kayit['baslik'] as String,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                    ],
                    onChanged: _baglaniyor || _oturumId != null
                        ? null
                        : (id) => setState(() => _notebookId = id),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          Text(
            _oturumId != null
                ? 'Bağlandı'
                : _baglaniyor
                ? 'Bağlanıyor…'
                : 'Bağlantı kapalı',
          ),
          if (_hata != null)
            Text(
              _hata!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _oturumId != null || _baglaniyor
                ? () => _kapat()
                : _baglan,
            child: Text(
              _oturumId != null || _baglaniyor ? 'Bağlantıyı kapat' : 'Bağlan',
            ),
          ),
        ],
      ],
    ),
  );
}
