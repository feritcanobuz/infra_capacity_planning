# Mimari

> **Durum: taslak.** Bu belge projenin hedeflediği mimariyi gösteriyor. Parçalar ihtiyaç çıktıkça, aşağıdaki sırayla kurulacak.

## 1. Amaç

Sistem, NixOS altyapısının açık Prometheus verisini kullanarak üç soruya cevap arıyor:

- **Workload Forecasting:** Önümüzdeki saatlerde ne kadar iş gelecek? Derleme kuyruğu ve CDN trafiği tahmin ediliyor.
- **Resource Saturation Prediction:** Bir sunucu önümüzdeki saatlerde sınırına dayanacak mı?
- **Resource Capacity Planning:** Mevcut sunucular haftalar ve aylar içinde gelecek işe yetecek mi?

Veri kaynağı: [prometheus.nixos.org](https://prometheus.nixos.org)

## 2. Veri akışı

![Veri akışı](data-flow.svg)

ETL, Prometheus'tan veriyi çekip PostgreSQL'e yazıyor. Model eğitimi ve tahmin veriyi PostgreSQL'den okuyor, tahminleri yine PostgreSQL'e yazıyor. Grafana, Power BI ve raporlar hem gerçek değerleri hem tahminleri aynı veri tabanından okuyor. FastAPI de tahminleri bu tablolardan okuyup başka programlara veriyor. Prometheus'a yalnız ETL bağlanıyor.

## 3. Parçalar

| Parça | Görevi | Teknoloji | Çalıştığı yer |
|---|---|---|---|
| Geçmiş yükleme | 720 günlük geçmişi bir kez, parça parça çekip yazar | Python | Docker |
| Canlı toplama | Her dakika yeni veriyi çekip ekler | Python | Docker |
| Veri tabanı | Ölçümleri, tahminleri ve model sonuçlarını saklar | PostgreSQL | Docker |
| Model | Eğitim, değerlendirme ve tahmin | Python, scikit-learn, MLflow | Docker |
| Tahmin API | Tahminleri dışarıya sunar | FastAPI | Docker |
| Panolar | Canlı izleme | Grafana | Docker |
| İş raporu | Özet panolar | Power BI | Yerel |
| Otomatik rapor | Haftalık ve aylık rapor | n8n | Docker |
| CI | Her PR'da test ve kontrol | GitHub Actions | GitHub |

Veri toplama polling ile yapılıyor: ETL belirli aralıklarla Prometheus'a soruyor. Kafka gibi bir mesaj kuyruğu kullanılmıyor.

## 4. Kararlar

<!-- Bu bölümü proje sahibi yazacak. -->

| Karar | Gerekçe |
|---|---|
| Veri kaynağı NixOS Prometheus | Kurmak istediğim altyapıyı bu veri sağlıyor: gerçek bir üretim altyapısının açık ve ücretsiz verisi, 720 günlük geçmişi var ve iş yükü ile sunucu kaynakları aynı yerde ölçülüyor. |
| Veri dakikalık çözünürlükte tutulacak | En kısa tahmin ufku 1 saat olduğu için 15 saniyelik ince ayrıntılar tahmine bir şey katmıyor. Dakikalık veri ayrıca sunucuya giden istek sayısını azaltıyor, sorguları hızlandırıyor ve RAM ile diski rahatlatıyor. |
| CDN trafiği cache.nixos.org için veri merkezi bazında tutulacak | Yaklaşık 156 veri merkezi var ve davranışları birbirinden farklı. Model eğitimde görmediği veri merkezlerinde de test edilebilsin diye her veri merkezinin trafiği ayrı tutuluyor. Toplam trafik bundan her zaman hesaplanabilir, tersi mümkün değil. |
| Kuyruk metriği iki adla çekilip 17 Haziran 2026'da birleştirilecek | NixOS metriğin adını bu tarihte değiştirmiş. Eski ve yeni ad çakışmıyor, arada boşluk da yok. |
| Sunucu metrikleri sunucu başına tek seriye indirilerek tutulacak | Kapasite kararı çekirdek için değil sunucu için veriliyor. Çekirdek ve mod bazında tutmak seri sayısını yüzlerce kat artırırdı; 96 çekirdekli bir sunucuda yalnız CPU için 768 seri ediyor. |
| Uç değerler veriden atılmayacak, servis yeniden başlatmaları işaretlenecek | Uç değerler gerçek bir iş yığılmasını gösterebilir, bu yüzden incelenecek ve gerekirse ayrı analizlerle ele alınacak. Servis yeniden başlatmaları ise gerçek bir iş yükü düşüşü değil, işaretlenip modelde gerçek değer gibi kullanılmayacak. |
| Veri toplama polling ile yapılacak, Kafka kullanılmayacak | Polling, Prometheus'a belirli aralıklarla yeni veri olup olmadığını sormak. Dakikada bir sorgu yetiyor ve veri o kadar büyük değil. Prometheus veriyi zaten sakladığı için araya Kafka gibi bir mesaj sistemi koymaya gerek yok. |
| Sistem ücretli bulut olmadan, yerelde Docker üzerinde çalışacak | Bütün parçalar Docker konteynerlerinde ücretsiz çalışabiliyor, ücretli buluta gerek yok. Ayrıca herkes projeyi aynı Docker ayarlarıyla kendi bilgisayarında çalıştırabiliyor. |

## 5. Kurulum sırası

1. PostgreSQL'in Docker üzerinde kurulması
2. Veri tabanı şemasının tasarlanması
3. Geçmiş yükleme: 720 günlük verinin çekilmesi
4. Testler ve CI
5. Büyük veriyle EDA
6. Modeller ve MLflow
7. Canlı toplama. Başlamadan önce NixOS altyapı ekibine kısa bilgi verilecek.
8. Grafana panoları
9. Tahmin API
10. Otomatik raporlar ve Power BI

## 6. Veri kullanımı

- NixOS Prometheus verisinin yazılı bir kullanım koşulu yok.
- Prometheus'a yalnız seçilen metrikler için istek atılıyor. Canlı toplamada en fazla dakikada bir, birleştirilmiş sorgu kullanılıyor.
- Ham veri bu repoya konmuyor. Kod ve sonuçlar paylaşılıyor.
