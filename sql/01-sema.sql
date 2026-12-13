-- 01-sema.sql : 12 tablo, PK/FK/CHECK/UNIQUE. Indexler 04-index.sql dosyasinda.
-- Sayisal alanlarda DECIMAL(p,s) acik yazildi; yazilmazsa MySQL kesirleri yuvarlar ve tolerans kontrolu bozulur.

-- Olculen buyukluk ve birimi: birim buyukluge bagli oldugu icin ayri tablo (3NF).
CREATE TABLE buyukluk (
  buyukluk_id INT AUTO_INCREMENT PRIMARY KEY,
  ad VARCHAR(40) NOT NULL UNIQUE,
  birim VARCHAR(10) NOT NULL
);

-- Cihaz turleri: olculen buyukluk ve varsayilan kalibrasyon periyodu burada tutulur.
CREATE TABLE cihaz_tipi (
  tip_id INT AUTO_INCREMENT PRIMARY KEY,
  ad VARCHAR(60) NOT NULL UNIQUE,
  buyukluk_id INT NOT NULL,
  varsayilan_periyot_gun INT NOT NULL,
  CONSTRAINT fk_tip_buyukluk FOREIGN KEY (buyukluk_id) REFERENCES buyukluk (buyukluk_id),
  CONSTRAINT ck_tip_periyot CHECK (varsayilan_periyot_gun > 0)
);

-- Cihaz: seviye zincirdeki yeri (ULUSAL en ust), durum karantina bilgisini tutar.
CREATE TABLE cihaz (
  cihaz_id INT AUTO_INCREMENT PRIMARY KEY,
  seri_no VARCHAR(30) NOT NULL UNIQUE,
  model VARCHAR(60) NOT NULL,
  tip_id INT NOT NULL,
  seviye ENUM('ULUSAL','ANA_REFERANS','REFERANS','SAHA') NOT NULL,
  durum ENUM('AKTIF','KARANTINA','HURDA') NOT NULL DEFAULT 'AKTIF',
  CONSTRAINT fk_cihaz_tip FOREIGN KEY (tip_id) REFERENCES cihaz_tipi (tip_id)
);

-- Sertifikayi duzenleyen teknisyen.
CREATE TABLE teknisyen (
  teknisyen_id INT AUTO_INCREMENT PRIMARY KEY,
  sicil VARCHAR(20) NOT NULL UNIQUE,
  ad_soyad VARCHAR(80) NOT NULL
);

-- Kalibrasyon sertifikasi. Sonuc sutunu YOK: sonuc v_kal_sonuc gorunumunden hesaplanir (tek dogru kaynak).
CREATE TABLE kalibrasyon (
  kal_id INT AUTO_INCREMENT PRIMARY KEY,
  sertifika_no VARCHAR(30) NOT NULL UNIQUE,
  cihaz_id INT NOT NULL,
  teknisyen_id INT NOT NULL,
  tarih DATE NOT NULL,
  gecerlilik_bitis DATE NOT NULL,
  CONSTRAINT fk_kal_cihaz FOREIGN KEY (cihaz_id) REFERENCES cihaz (cihaz_id),
  CONSTRAINT fk_kal_tekn FOREIGN KEY (teknisyen_id) REFERENCES teknisyen (teknisyen_id),
  CONSTRAINT ck_kal_tarih CHECK (gecerlilik_bitis > tarih)
);

-- Sertifika -> sertifika kenari: hangi sertifika hangi ust sertifikaya dayanarak verildi (guven zinciri).
CREATE TABLE kalibrasyon_referans (
  kal_id INT NOT NULL,
  referans_kal_id INT NOT NULL,
  PRIMARY KEY (kal_id, referans_kal_id),
  CONSTRAINT fk_ref_kal FOREIGN KEY (kal_id) REFERENCES kalibrasyon (kal_id),
  CONSTRAINT fk_ref_ref FOREIGN KEY (referans_kal_id) REFERENCES kalibrasyon (kal_id)
);

-- Sertifikanin olcum noktalari: nominal deger, okunan deger, belirsizlik ve tolerans.
CREATE TABLE olcum_noktasi (
  nokta_id INT AUTO_INCREMENT PRIMARY KEY,
  kal_id INT NOT NULL,
  nominal DECIMAL(14,6) NOT NULL,
  okunan DECIMAL(14,6) NOT NULL,
  belirsizlik DECIMAL(14,6) NOT NULL,
  tolerans DECIMAL(14,6) NOT NULL,
  CONSTRAINT fk_nokta_kal FOREIGN KEY (kal_id) REFERENCES kalibrasyon (kal_id),
  CONSTRAINT ck_nokta_bel CHECK (belirsizlik >= 0),
  CONSTRAINT ck_nokta_tol CHECK (tolerans > 0)
);

-- Saha olcumunu yaptiran musteri.
CREATE TABLE musteri (
  musteri_id INT AUTO_INCREMENT PRIMARY KEY,
  ad VARCHAR(80) NOT NULL,
  eposta VARCHAR(80) NOT NULL UNIQUE
);

-- Saha olcumu: cihaz sertifikadan turetilir (cihaz_id yok, 3NF), hangi sertifikayla olculdugu kal_id ile bilinir.
CREATE TABLE saha_olcumu (
  olcum_id INT AUTO_INCREMENT PRIMARY KEY,
  kal_id INT NOT NULL,
  musteri_id INT NOT NULL,
  zaman DATETIME NOT NULL,
  deger DECIMAL(14,6) NOT NULL,
  CONSTRAINT fk_olcum_kal FOREIGN KEY (kal_id) REFERENCES kalibrasyon (kal_id),
  CONSTRAINT fk_olcum_musteri FOREIGN KEY (musteri_id) REFERENCES musteri (musteri_id)
);

-- IoT sensor okumasi: cihazin ppm cinsinden sapmasi (R5 kayma analizi icin).
CREATE TABLE iot_okuma (
  okuma_id INT AUTO_INCREMENT PRIMARY KEY,
  cihaz_id INT NOT NULL,
  zaman DATETIME NOT NULL,
  sapma_ppm DECIMAL(10,3) NOT NULL,
  CONSTRAINT fk_iot_cihaz FOREIGN KEY (cihaz_id) REFERENCES cihaz (cihaz_id)
);

-- Uygunsuzluk (hata) kaydi: hangi sertifikadan basladi.
CREATE TABLE uygunsuzluk (
  uyg_id INT AUTO_INCREMENT PRIMARY KEY,
  kaynak_kal_id INT NOT NULL,
  acilis DATETIME NOT NULL,
  aciklama VARCHAR(255) NOT NULL,
  durum ENUM('ACIK','KAPALI') NOT NULL DEFAULT 'ACIK',
  CONSTRAINT fk_uyg_kal FOREIGN KEY (kaynak_kal_id) REFERENCES kalibrasyon (kal_id)
);

-- Uygunsuzlugun etkiledigi sertifikalar ve kaynaga en kisa uzaklik (derinlik).
CREATE TABLE uygunsuzluk_etki (
  uyg_id INT NOT NULL,
  etkilenen_kal_id INT NOT NULL,
  derinlik INT NOT NULL,
  PRIMARY KEY (uyg_id, etkilenen_kal_id),
  CONSTRAINT fk_etki_uyg FOREIGN KEY (uyg_id) REFERENCES uygunsuzluk (uyg_id),
  CONSTRAINT fk_etki_kal FOREIGN KEY (etkilenen_kal_id) REFERENCES kalibrasyon (kal_id)
);
