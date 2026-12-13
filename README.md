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
| kalibrasyon | Kalibrasyon sertifikası (sonuç sütunu yok, v_kal_sonuc'tan hesaplanır) |
| kalibrasyon_referans | Sertifika -> dayandığı üst sertifika kenarı (güven zinciri) |
| olcum_noktasi | Sertifikanın ölçüm noktaları: nominal, okunan, belirsizlik, tolerans |
| musteri | Saha ölçümünü yaptıran müşteri |
| saha_olcumu | Sertifikaya dayanan saha ölçümü (cihaz sertifikadan türetilir) |
| iot_okuma | Cihazın IoT sensöründen ppm cinsinden sapma okuması |
| uygunsuzluk | Hata kaydı; hangi sertifikadan başladığı |
| uygunsuzluk_etki | Hatadan etkilenen sertifikalar ve kaynağa uzaklık (derinlik) |

## Sayılar (dosyalardan sayıldı)
12 tablo, 13 yabancı anahtar, 12 trigger, 5 stored procedure, 6 view (v_kal_sonuc + v_r1..v_r5), 3 index (`sql/04-index.sql`).

## Kurulum
MySQL 8.0 veya üstü gerekir (CTE, pencere fonksiyonu, EXPLAIN ANALYZE). Betikler veritabanı oluşturmaz; önce `kalibrasyon` adlı veritabanını oluşturun. `02-kurallar.sql` trigger ve procedure için `DELIMITER` kullanır; `mysql` istemcisi bunu doğrudan anlar.
```
mysql -u root -p -e "CREATE DATABASE kalibrasyon CHARACTER SET utf8mb4"
mysql -u root -p kalibrasyon < sql/01-sema.sql
mysql -u root -p kalibrasyon < sql/02-kurallar.sql
mysql -u root -p kalibrasyon < sql/03-rapor.sql
mysql -u root -p kalibrasyon < sql/04-index.sql
mysql -u root -p kalibrasyon < sql/05-veri.sql
```
Sıra 01 -> 05'tir. `06-er-mermaid.sql` information_schema'dan yukarıdaki Mermaid ER metnini üretir; `07-explain.sql` indeks ölçümlerini yapar (`mysql -t -u root -p kalibrasyon < sql/07-explain.sql`).

## Veritabanında zorlanan iş kuralları (`sql/02-kurallar.sql`)
- Bir sertifika kendisine referans veremez; kullanımdaki sertifikaya sonradan referans eklenemez.
- Referans cihazın seviyesi, sertifikalanan cihazdan kesinlikle yüksek olmalıdır.
- Referans cihaz AKTİF olmalı (karantina veya hurda cihaz referans olamaz).
- Referans sertifikanın sonucu UYGUN olmalı, açık bir uygunsuzluktan etkilenmemeli ve tarihi geçerlilik aralığına düşmelidir.
- Saha ölçümü yalnızca UYGUN sonuçlu, geçerli, açık uygunsuzluktan etkilenmeyen sertifikayla ve AKTİF cihazla girilebilir.
- Saha ölçümü ve sertifika kayıtları değiştirilemez/silinemez; kullanımdaki sertifikanın ölçüm noktaları kilitlidir. Düzeltme için yeni sertifika düzenlenir.
- ULUSAL olmayan cihaz için en az bir referans sertifika gerekir; sertifikası olan cihazın seviyesi değiştirilemez.

## Raporlar ve görünümler (`sql/03-rapor.sql`)
- `v_kal_sonuc`: sertifika sonucunu ölçüm noktalarından hesaplar (tek doğru kaynak).
- `v_r1_zincir`: hatalı sertifikaya dayanan tüm zincir; her sertifika için en kısa yol.
- `v_r2_musteri`: etkilenen müşteriler, ölçüm sayısı, ilk/son tarih.
- `v_r3_bitecek`: geçerliliği bitecek ve henüz yenilenmemiş sertifikalar.
- `v_r4_teknisyen`: teknisyenlerin sertifika sayısına göre RANK sıralaması.
- `v_r5_kayma`: IoT kayması; LAG ve 7 okumalık hareketli ortalama.

## İndeks ölçümleri (`sql/07-explain.sql`, EXPLAIN ANALYZE)
| Sorgu | İndeks kapalı | İndeks açık (incelenen satır) |
|---|---|---|
| R1 zincir | 100 | 52 |
| R3 biten sertifikalar | 25 | 1 |
| R5 tek cihaz | 10 000 | 833 |

Dürüst not: R5'in tüm cihazları tarayan sorgusunda MySQL indeksi kullanmamayı seçti (tam tarama); indeks bu sorguyu hızlandırmadı, yalnızca tek cihaz sorgusunda işe yaradı.

## Yazar
Samet Can Oruç — Doğuş Üniversitesi, Veri Tabanı Yönetim Sistemleri dersi projesi (2026 Güz)
