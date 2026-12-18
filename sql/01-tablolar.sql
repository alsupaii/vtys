-- Workbench icin: veritabanini sifirdan kurar (kur.ps1 ve testler bu 3 satiri atlar)
DROP DATABASE IF EXISTS kalibrasyon;
CREATE DATABASE kalibrasyon CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE kalibrasyon;

CREATE TABLE buyukluk (
    buyukluk_id INT AUTO_INCREMENT PRIMARY KEY,
    ad VARCHAR(40) NOT NULL UNIQUE,
    birim VARCHAR(10) NOT NULL
);

CREATE TABLE cihaz_tipi (
    tip_id INT AUTO_INCREMENT PRIMARY KEY,
    ad VARCHAR(60) NOT NULL UNIQUE,
    buyukluk_id INT NOT NULL,
    varsayilan_periyot_gun INT NOT NULL,
    CHECK (varsayilan_periyot_gun > 0)
);

CREATE TABLE cihaz (
    cihaz_id INT AUTO_INCREMENT PRIMARY KEY,
    seri_no VARCHAR(30) NOT NULL UNIQUE,
    model VARCHAR(60) NOT NULL,
    tip_id INT NOT NULL,
    seviye ENUM('ULUSAL','ANA_REFERANS','REFERANS','SAHA') NOT NULL,
    durum ENUM('AKTIF','KARANTINA','HURDA') NOT NULL DEFAULT 'AKTIF'
);

CREATE TABLE teknisyen (
    teknisyen_id INT AUTO_INCREMENT PRIMARY KEY,
    sicil VARCHAR(20) NOT NULL UNIQUE,
    ad_soyad VARCHAR(80) NOT NULL
);

CREATE TABLE kalibrasyon (
    kal_id INT AUTO_INCREMENT PRIMARY KEY,
    sertifika_no VARCHAR(30) NOT NULL UNIQUE,
    cihaz_id INT NOT NULL,
    teknisyen_id INT NOT NULL,
    tarih DATE NOT NULL,
    gecerlilik_bitis DATE NOT NULL,
    CHECK (gecerlilik_bitis > tarih)
);

CREATE TABLE kalibrasyon_referans (
    kal_id INT NOT NULL,
    referans_kal_id INT NOT NULL,
    PRIMARY KEY (kal_id, referans_kal_id)
);

CREATE TABLE olcum_noktasi (
    nokta_id INT AUTO_INCREMENT PRIMARY KEY,
    kal_id INT NOT NULL,
    nominal DECIMAL(14,6) NOT NULL,
    okunan DECIMAL(14,6) NOT NULL,
    belirsizlik DECIMAL(14,6) NOT NULL,
    tolerans DECIMAL(14,6) NOT NULL,
    CHECK (belirsizlik >= 0),
    CHECK (tolerans > 0)
);

CREATE TABLE musteri (
    musteri_id INT AUTO_INCREMENT PRIMARY KEY,
    ad VARCHAR(80) NOT NULL,
    eposta VARCHAR(80) NOT NULL UNIQUE
);

CREATE TABLE saha_olcumu (
    olcum_id INT AUTO_INCREMENT PRIMARY KEY,
    kal_id INT NOT NULL,
    musteri_id INT NOT NULL,
    zaman DATETIME NOT NULL,
    deger DECIMAL(14,6) NOT NULL
);

CREATE TABLE iot_okuma (
    okuma_id INT AUTO_INCREMENT PRIMARY KEY,
    cihaz_id INT NOT NULL,
    zaman DATETIME NOT NULL,
    sapma_ppm DECIMAL(10,3) NOT NULL
);

CREATE TABLE uygunsuzluk (
    uyg_id INT AUTO_INCREMENT PRIMARY KEY,
    kaynak_kal_id INT NOT NULL,
    acilis DATETIME NOT NULL,
    aciklama VARCHAR(255) NOT NULL,
    durum ENUM('ACIK','KAPALI') NOT NULL DEFAULT 'ACIK'
);

CREATE TABLE uygunsuzluk_etki (
    uyg_id INT NOT NULL,
    etkilenen_kal_id INT NOT NULL,
    derinlik INT NOT NULL,
    PRIMARY KEY (uyg_id, etkilenen_kal_id)
);

ALTER TABLE cihaz_tipi ADD CONSTRAINT fk_cihaz_tipi_buyukluk_id
    FOREIGN KEY (buyukluk_id) REFERENCES buyukluk (buyukluk_id);

ALTER TABLE cihaz ADD CONSTRAINT fk_cihaz_tip_id
    FOREIGN KEY (tip_id) REFERENCES cihaz_tipi (tip_id);

ALTER TABLE kalibrasyon ADD CONSTRAINT fk_kalibrasyon_cihaz_id
    FOREIGN KEY (cihaz_id) REFERENCES cihaz (cihaz_id);

ALTER TABLE kalibrasyon ADD CONSTRAINT fk_kalibrasyon_teknisyen_id
    FOREIGN KEY (teknisyen_id) REFERENCES teknisyen (teknisyen_id);

ALTER TABLE kalibrasyon_referans ADD CONSTRAINT fk_kalibrasyon_referans_kal_id
    FOREIGN KEY (kal_id) REFERENCES kalibrasyon (kal_id);

ALTER TABLE kalibrasyon_referans ADD CONSTRAINT fk_kalibrasyon_referans_referans_kal_id
    FOREIGN KEY (referans_kal_id) REFERENCES kalibrasyon (kal_id);

ALTER TABLE olcum_noktasi ADD CONSTRAINT fk_olcum_noktasi_kal_id
    FOREIGN KEY (kal_id) REFERENCES kalibrasyon (kal_id);

ALTER TABLE saha_olcumu ADD CONSTRAINT fk_saha_olcumu_kal_id
    FOREIGN KEY (kal_id) REFERENCES kalibrasyon (kal_id);

ALTER TABLE saha_olcumu ADD CONSTRAINT fk_saha_olcumu_musteri_id
    FOREIGN KEY (musteri_id) REFERENCES musteri (musteri_id);

ALTER TABLE iot_okuma ADD CONSTRAINT fk_iot_okuma_cihaz_id
    FOREIGN KEY (cihaz_id) REFERENCES cihaz (cihaz_id);

ALTER TABLE uygunsuzluk ADD CONSTRAINT fk_uygunsuzluk_kaynak_kal_id
    FOREIGN KEY (kaynak_kal_id) REFERENCES kalibrasyon (kal_id);

ALTER TABLE uygunsuzluk_etki ADD CONSTRAINT fk_uygunsuzluk_etki_uyg_id
    FOREIGN KEY (uyg_id) REFERENCES uygunsuzluk (uyg_id);

ALTER TABLE uygunsuzluk_etki ADD CONSTRAINT fk_uygunsuzluk_etki_etkilenen_kal_id
    FOREIGN KEY (etkilenen_kal_id) REFERENCES kalibrasyon (kal_id);

-- zincir taramasi referans yonunde arar
CREATE INDEX idx_referans ON kalibrasyon_referans (referans_kal_id, kal_id);
-- iot sorgulari cihaza gore gruplayip zamana gore siralar
CREATE INDEX idx_iot_cihaz_zaman ON iot_okuma (cihaz_id, zaman);
-- biten sertifika sorgusu bitis tarihiyle arar
CREATE INDEX idx_kal_bitis ON kalibrasyon (gecerlilik_bitis);
