# Premium arayüzü — Aşama 2

`ProScreen` mevcut `/pro` yönlendirmesinde Gümüş, Altın ve Platin paketlerini gösterir.
Bu aşama hak doğrulaması, tüketim, dönem yenilemesi veya üyelik kaydı yapmaz.

## Mevcut bağlantı

- `StorePremiumUiController` yalnızca yeni üç ürünün mağaza kataloğunu okur.
- Android'de tek fiyat fazlı, otomatik yenilenen `P1M` ana plan; Apple StoreKit 1/2'de gerçek bir aylık dönem doğrulanır.
- Deneme/indirim fazı, yıllık/prepaid plan, eksik ürün ve belirsiz birden fazla ana plan gösterim için seçilmez.
- Fiyat ve para birimi mağazanın `ProductDetails` verisidir. Eksik/hatalı yanıtta eski fiyat tutulmaz.
- Mevcut Pro/hediye bilgisi ve geri yükleme `ProService` üzerinden okunur. Ürün listesi, doğrulaması ve yerel hakları değiştirilmez.
- Yeni ürünler hiçbir koşulda eski `ProService.buy` metoduna aktarılmaz.
- Yeni paketlerin satın alma düğmeleri doğrulanmış hesap ve yetkili checkout adaptörü bulunmadığından pasiftir.
- Ücretsiz hesap kotası mevcut serviste bulunmadığından yeni ücretsiz kapsam ayrı bilgi olarak sunulur; kullanılan/kalan değerler üretilmez.
- Profil ekranı bulunmadığı için kullanım özeti Premium ekranında, gerçek veri verildiğinde görünür.

## Aşama 3 bağlantısı

`PremiumAccountBridge` güvenli hesap/satın alma servisi tarafından uygulanmalıdır:

1. `account`: doğrulanmış paket/durum, gerçek dönem sonu ve sunucudan alınan toplam/kullanılan/kalan değerler. `null` bilinmeyen hesaptır; `plan: null` doğrulanmış ücretsiz hesaptır.
2. `purchasablePlans`: mevcut hesabın satın alabileceği/değiştirebileceği planlar. Bu izin mağaza fiyatının bulunmasından türetilmez.
3. `refresh`, `purchase`, `restore`: sunucu doğrulaması ve uygun mağaza akışı. Satın alma tamamlandığında istemciden Pro bayrağı veya hak yazılmamalıdır.
4. Durum değişince `notifyListeners` çağrılır. Adaptörün ömrünü onu oluşturan katman yönetir.
5. `ProScreen(controller: StorePremiumUiController(accountBridge: ...))` üzerinden bağlanabilir. Dışarıdan verilen controller'ın sahibi onu dispose etmelidir.

`PremiumUsageSummary` mevcut veya ileride eklenecek profil ekranında yeniden kullanılabilir.
`PremiumLimitNotice` yalnızca gerçek kotanın `remaining: 0` yanıtında yönlendirme gösterir.
Yakın arama ve fiyat ekranlarına otomatik engel, popup veya hak tüketimi eklenmemiştir.

## Doğrulama

Widget testleri gerçek satın alma çağrısı yapmayan controller ve mağaza metadata fixture'ları kullanır.
Android ve StoreKit metadata dönüşümü, açık/koyu tema, 320/1024 piksel ekranlar,
1,8 yazı ölçeği, eksik fiyat, kullanım özeti, eski Pro/hediye görünümü, restore ve geri gezinme kontrol edilir.
Gerçek mağaza ürünü, sandbox ödeme ve fiziksel cihaz görünümü bu testlerle doğrulanmış sayılmaz.
