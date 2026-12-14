# Hafta 09 — Nisa Ataizi

## Yaptıklarım
- 9.2 kapsamında kullanım kılavuzunu ve CLI yardımını güncelledim. Yerel SHA-256 kaydı, sunucu fark kontrolü ve notebook sürüm yönetimini belgeledim.
- Çoklu artımlı aktarımda yönetici oturumunu yeniden kullandım. Her ders için CSRF kontrolü ve süresi dolan oturum için tek yeniden giriş ekledim. Aktarım POST'u otomatik tekrarlanmıyor.
- İzole .NET Kestrel ve bellekte SQLite ile tek komutta üç yeni C# dersini aktardım. Bir web girişi, üç CSRF kontrolü ve üç aktarım isteğiyle 21 görevi geri okuyarak doğruladım. İkinci çalıştırmada üç ders de atlandı.
- Python, TM-DEMO, C# ve notebook dry-run kontrolleri geçti. Format ve analiz temiz. Sekiz yeni testle birlikte 119 test geçti, Windows sembolik bağlantı izni nedeniyle bir test atlandı.

## Commit'ler / PR
- [9.2 kılavuz ve ilk düzeltmeler](https://github.com/MrSqy/BLM4587/commit/d8b60f4a9137b30acc7db401cadd00525e2573bb). Oturum düzeltmesi henüz commit edilmedi.

## Karşılaştığım sorunlar
- İlk yerel aktarımda ikinci giriş HTTP 302 döndürdü. Dersler ayrı oturumlarda aktarıldı ve JWT yapılandırması sonrası geri okuma tamamlandı. Düzeltme izole ortamda sınandı.
- Plandaki `dotnet-junior-backend` yerine C# dili kaynağının CS-01–CS-03 dersleri doğrulandı. API çalıştırılabilir C# görevlerini desteklemiyor. Kodlar Markdown içinde korunuyor.

## Gelecek hafta
- Kaynak notebooklar sağlandığında gerçek notebook entegrasyonunu ayrıca denemek.
