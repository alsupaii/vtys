# Güven Zinciri — Kalibrasyon İzlenebilirlik Veritabanı

Bir referans standart (örneğin ulusal ana referans) hatalı çıkarsa, ondan türetilen bütün kalibrasyon sertifikaları şüpheli hale gelir. Bu proje sertifikalar arasındaki güven zincirini MySQL 8 üzerinde tutar; hatalı bir sertifikadan etkilenen cihazları, sertifikaları ve müşterileri sorgularla bulur.

## ER diyagramı
![ER diyagramı](er/er.png)

```mermaid
erDiagram
  buyukluk {
    int buyukluk_id PK
    varchar ad
    varchar birim
  }
  cihaz {
    int cihaz_id PK
    varchar seri_no
    varchar model
    int tip_id FK
    enum seviye
    enum durum
  }
  cihaz_tipi {
    int tip_id PK
    varchar ad
    int buyukluk_id FK
    int varsayilan_periyot_gun
  }
  iot_okuma {
    int okuma_id PK
    int cihaz_id FK
    datetime zaman
    decimal sapma_ppm
  }
  kalibrasyon {
    int kal_id PK
    varchar sertifika_no
    int cihaz_id FK
    int teknisyen_id FK
    date tarih
    date gecerlilik_bitis
  }
  kalibrasyon_referans {
    int kal_id PK,FK
    int referans_kal_id PK,FK
  }
  musteri {
    int musteri_id PK
    varchar ad
    varchar eposta
  }
  olcum_noktasi {
    int nokta_id PK
    int kal_id FK
    decimal nominal
    decimal okunan
    decimal belirsizlik
    decimal tolerans
  }
  saha_olcumu {
    int olcum_id PK
    int kal_id FK
    int musteri_id FK
    datetime zaman
    decimal deger
  }
  teknisyen {
    int teknisyen_id PK
    varchar sicil
    varchar ad_soyad
  }
  uygunsuzluk {
    int uyg_id PK
    int kaynak_kal_id FK
    datetime acilis
    varchar aciklama
    enum durum
  }
  uygunsuzluk_etki {
    int uyg_id PK,FK
    int etkilenen_kal_id PK,FK
    int derinlik
  }
  buyukluk ||--o{ cihaz_tipi : "ölçülen büyüklük"
  cihaz ||--o{ iot_okuma : "okuma gönderir"
  cihaz ||--o{ kalibrasyon : "sertifika alır"
  cihaz_tipi ||--o{ cihaz : "sınıflandırır"
  kalibrasyon ||--o{ kalibrasyon_referans : "referans listeler"
  kalibrasyon ||--o{ kalibrasyon_referans : "referans olur"
  kalibrasyon ||--o{ olcum_noktasi : "noktaları içerir"
  kalibrasyon ||--o{ saha_olcumu : "dayanak olur"
  kalibrasyon ||--o{ uygunsuzluk : "kaynak olur"
  kalibrasyon ||--o{ uygunsuzluk_etki : "etkilenir"
  musteri ||--o{ saha_olcumu : "ölçüm sahibi"
  teknisyen ||--o{ kalibrasyon : "düzenler"
  uygunsuzluk ||--o{ uygunsuzluk_etki : "etki kaydeder"

```

## Tablolar (12)
| Tablo | Rol |
|---|---|
| buyukluk | Ölçülen büyüklük ve birimi |
| cihaz_tipi | Cihaz türü, büyüklük ve varsayılan kalibrasyon periyodu |
| cihaz | Cihaz; zincirdeki seviyesi (ULUSAL en üst) ve durumu (karantina) |
| teknisyen | Sertifikayı düzenleyen teknisyen |
| kalibrasyon | Kalibrasyon sertifikası (sonuç sütunu yok, sertifika_sonuc görünümünden hesaplanır) |
| kalibrasyon_referans | Sertifika -> dayandığı üst sertifika kenarı (güven zinciri) |
| olcum_noktasi | Sertifikanın ölçüm noktaları: nominal, okunan, belirsizlik, tolerans |
| musteri | Saha ölçümünü yaptıran müşteri |
| saha_olcumu | Sertifikaya dayanan saha ölçümü (cihaz sertifikadan türetilir) |
| iot_okuma | Cihazın IoT sensöründen ppm cinsinden sapma okuması |
| uygunsuzluk | Hata kaydı; hangi sertifikadan başladığı |
| uygunsuzluk_etki | Hatadan etkilenen sertifikalar ve kaynağa uzaklık (derinlik) |

## Sayılar (dosyalardan sayıldı)
12 tablo, 13 yabancı anahtar (ALTER TABLE ile eklenir), 3 indeks, 15 görünüm (2 çekirdek + 13 rapor), 1 tetikleyici, 0 yordam.
Örnek veri: 12 cihaz, 25 kalibrasyon, 240 IoT okuması (cihaz başına 20).

## Dosyalar (`sql/`)
| Dosya | İçinde |
|---|---|
| `01-tablolar.sql` | 12 tablo, 13 yabancı anahtar (ALTER TABLE), 3 indeks |
| `02-veriler.sql` | Örnek veri |
| `03-gorunumler.sql` | `sertifika_degismez` tetikleyicisi, `sertifika_sonuc` ve `guven_zinciri` görünümleri, 13 rapor görünümü |
| `04-islemler.sql` | 6 adım: zincir, uygunsuzluk kaydı, karantina UPDATE, etkilenen müşteriler, eski IoT DELETE, reddedilen UPDATE |
| `05-sunum.sql` | Tablo listesi, 13 ilişki, normalleştirme örnekleri |

## Kurulum
MySQL 8.0 veya üstü gerekir (WITH RECURSIVE için). Betikler veritabanı oluşturmaz; önce `kalibrasyon` adlı veritabanını oluşturun.
```
mysql -u root -p -e "CREATE DATABASE kalibrasyon CHARACTER SET utf8mb4"
mysql -u root -p kalibrasyon < sql/01-tablolar.sql
mysql -u root -p kalibrasyon < sql/02-veriler.sql
mysql -u root -p kalibrasyon < sql/03-gorunumler.sql
```
Sıra 01 -> 03'tür. Sonra `04-islemler.sql` ve `05-sunum.sql` dosyalarını çalıştırın. `04-islemler.sql` veriyi değiştirir (karantina, 12 IoT okuması silinir); son adımı bilerek hata verir (tetikleyici).

## Veritabanında zorlanan kural (`sql/03-gorunumler.sql`)
- İmzalı sertifika sonradan değiştirilemez (`sertifika_degismez`). Düzeltme için yeni sertifika düzenlenir.

## Görünümler (`sql/03-gorunumler.sql`)
- `sertifika_sonuc`: sertifika sonucunu ölçüm noktalarından CASE ile hesaplar. Sonuç saklanmaz.
- `guven_zinciri`: WITH RECURSIVE ile hatalı sertifikaya dayanan zinciri bulur; her sertifika için en kısa yol.
- 13 rapor görünümü: ders kalıplarının her biri adlı bir raporda yaşar (cihaz listesi, IoT risk, biten sertifikalar, etkilenen müşteriler ve diğerleri). Workbench'te Views altında Select Rows ile açılır.

## İndeksler (`sql/01-tablolar.sql`)
- `idx_referans`: zincir taraması referans yönünde arar.
- `idx_iot_cihaz_zaman`: IoT sorguları cihaza göre gruplar, zamana göre sıralar.
- `idx_kal_bitis`: biten sertifika sorgusu bitiş tarihiyle arar.

## Yazar
Samet Can Oruç — Doğuş Üniversitesi, Veri Tabanı Yönetim Sistemleri dersi projesi (2026 Güz)
