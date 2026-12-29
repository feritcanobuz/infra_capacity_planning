# Veri Tabanı

> **Durum: taslak.** Tablolar ilk migration yazılırken kesinleşecek. `models` ve `forecasts` tabloları modelleme aşamasında değişebilir.

## 1. Amaç

Veri tabanı, Prometheus'tan çekilen ölçümleri, modellerin tahminlerini ve ETL çalışmalarının kaydını saklıyor. Grafana, Power BI, n8n ve FastAPI veriyi buradan okuyor.

Veri tabanı PostgreSQL üzerinde çalışıyor ve zaman serisi için TimescaleDB eklentisini kullanıyor.

## 2. Şemalar

| Şema | İçerik |
|---|---|
| `metrics` | Ölçülen şeyler ve ölçümler: `servers`, `cdn_pops`, `series`, `measurements` |
| `ml` | Modeller ve tahminler: `models`, `forecasts` |
| `ops` | ETL çalışmalarının kaydı: `ingest_runs` |
| `reporting` | ML ve Power BI için view'lar |

## 3. İlişkiler

```mermaid
erDiagram
    servers ||--o{ series : "server_id"
    cdn_pops ||--o{ series : "cdn_pop_id"
    series ||--o{ measurements : "series_id"
    series ||--o{ forecasts : "series_id"
    models ||--o{ forecasts : "model_id"
```

`ingest_runs` tablosu diğer tablolara bağlı değil.

## 4. Tablolar

### metrics.servers

Her satır bir sunucuyu temsil ediyor.

| Kolon | Tip | Açıklama |
|---|---|---|
| `server_id` | integer | primary key |
| `name` | text | sunucunun adı, eşsiz |
| `cores` | integer | çekirdek sayısı |
| `os` | text | işletim sistemi: linux ya da macos |

### metrics.cdn_pops

Her satır bir CDN veri merkezini (PoP) temsil ediyor.

| Kolon | Tip | Açıklama |
|---|---|---|
| `cdn_pop_id` | integer | primary key |
| `code` | text | veri merkezinin kodu (FRA, AMS), eşsiz |
| `city` | text | şehir |
| `country` | text | ülke |

### metrics.series

Her satır ölçülen bir şeyi temsil ediyor; örneğin bir sunucunun load1 metriği ya da bir CDN veri merkezinin istek sayısı.

| Kolon | Tip | Açıklama |
|---|---|---|
| `series_id` | integer | primary key |
| `entity_type` | text | server, queue ya da cdn |
| `entity` | text | ölçülen şeyin adı |
| `metric` | text | metriğin adı |
| `server_id` | integer | foreign key → `servers`; yalnız sunucu serilerinde dolu |
| `cdn_pop_id` | integer | foreign key → `cdn_pops`; yalnız CDN serilerinde dolu |

`(entity_type, entity, metric)` üçlüsü eşsiz. Kuyruk tek bir tane olduğu için ayrı bir tablosu yok. Kuyruk metriğinin eski ve yeni adı ETL'de aynı seriye yazılıyor; böylece ad değişikliği tabloya yansımıyor.

### metrics.measurements

Her satır bir serinin bir dakikadaki değerini temsil ediyor. TimescaleDB ile zamana göre parçalanıyor ve eski veri sıkıştırılıyor.

| Kolon | Tip | Açıklama |
|---|---|---|
| `series_id` | integer | foreign key → `series` |
| `ts` | timestamptz | ölçüm anı (UTC) |
| `value` | double precision | ölçülen değer |

Primary key: `(series_id, ts)`.

### ml.models

Her satır eğitilmiş bir modeli temsil ediyor. "Son değer" gibi basit rakip yöntemler de bu tabloda birer model olarak duruyor.

| Kolon | Tip | Açıklama |
|---|---|---|
| `model_id` | integer | primary key |
| `name` | text | yöntemin adı: ridge, last_value; `(name, horizon, version)` eşsiz |
| `version` | integer | aynı yöntemin kaçıncı eğitimi |
| `horizon` | interval | modelin kaç saat sonrası için eğitildiği |
| `trained_at` | timestamptz | eğitim anı |
| `train_start`, `train_end` | timestamptz | eğitim verisinin tarih aralığı |
| `mlflow_run_id` | text | MLflow'daki kaydın numarası |

Parametreler, girdi değişkenleri ve test metrikleri MLflow'da tutuluyor.

### ml.forecasts

Her satır bir tahmini temsil ediyor.

| Kolon | Tip | Açıklama |
|---|---|---|
| `model_id` | integer | foreign key → `models` |
| `series_id` | integer | foreign key → `series` |
| `issued_at` | timestamptz | tahminin yapıldığı an |
| `target_ts` | timestamptz | tahmin edilen an |
| `predicted_value` | double precision | tahmin edilen değer |

Primary key: `(model_id, series_id, issued_at, target_ts)`. Tahminin başarısı bu tabloya yazılmıyor; `target_ts` üzerinden `measurements` ile birleştirilerek hesaplanıyor.

### ops.ingest_runs

Her satır ETL'in bir çalışmasını temsil ediyor.

| Kolon | Tip | Açıklama |
|---|---|---|
| `run_id` | integer | primary key, otomatik artan |
| `job` | text | backfill ya da live |
| `range_start`, `range_end` | timestamptz | çekilen zaman aralığı |
| `started_at`, `finished_at` | timestamptz | çalışmanın başlangıç ve bitiş anı |
| `rows_written` | integer | yazılan satır sayısı |
| `status` | text | running, success ya da failed |
| `error` | text | hata mesajı |

## 5. Adlandırma

- Adlar İngilizce, küçük harfle ve alt çizgiyle yazılıyor (snake_case).
- Tablo adları çoğul.
- Primary key adı `tablo_adı_id` biçiminde.
- Zaman kolonları `_at` ile bitiyor. Ölçüm anını gösteren `ts` ve `target_ts` bu kurala istisna; zaman serisi tablolarında bu ad yaygın.

## 6. Kararlar

<!-- Gerekçeleri proje sahibi kendi cümleleriyle düzenleyecek. -->

| Karar | Gerekçe |
|---|---|
| Ölçümler uzun biçimde saklanacak, geniş biçim view olarak sunulacak | Sunucu, kuyruk ve CDN metrikleri aynı türde değil ve bazı metrikler bazı varlıklarda yok; PSI Mac'lerde ölçülmüyor. Uzun biçimde hepsi aynı tabloya giriyor ve yeni metrik eklemek tabloyu değiştirmiyor. ML ve Power BI veriyi geniş biçimde istediği için view'lar bu biçimi sağlıyor. |
| Tanım bilgileri kendi tablolarında tutulacak | Sunucunun adı ve çekirdek sayısı gibi bilgiler zamanla değişmiyor. Ölçüm tablosunda her satırda tekrar etseydi değiştiklerinde milyonlarca satırın güncellenmesi gerekirdi. |
| TimescaleDB kullanılacak | Ölçüm tablosu yaklaşık 382 milyon satıra ulaşacak. TimescaleDB tabloyu zamana göre otomatik parçalıyor ve eski veriyi sıkıştırıyor. Zaman serisini PostgreSQL'de saklayan şirketlerde yaygın ve ücretsiz. |
| Tablolar konuya göre şemalara ayrılacak | Tablolar çoğaldıkça neyin nerede olduğu belli kalıyor. Power BI'a yalnız `reporting` şemasını okuma izni verilebiliyor. |
| Şema değişiklikleri numaralı migration dosyalarıyla yapılacak | Veri tabanı sıfırdan kurulsa bile dosyalar sırayla çalışıp aynı tabloları oluşturuyor. SQL elle yazılıyor. |
