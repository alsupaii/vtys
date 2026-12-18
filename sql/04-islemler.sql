-- Workbench icin: veritabani secimi (kur.ps1 ve testler bu satiri atlar)
USE kalibrasyon;

-- adim 1 hatali sertifikaya bagli zincir
SELECT kal_id, sertifika_no, seri_no, seviye, derinlik
FROM guven_zinciri
WHERE kok_kal_id = 2
ORDER BY derinlik, kal_id;

-- adim 2 uygunsuzluk kaydi ve etkilenen sertifikalar
INSERT INTO uygunsuzluk (kaynak_kal_id, acilis, aciklama)
VALUES (2, NOW(), 'Referans kalibratörde sapma');
INSERT INTO uygunsuzluk_etki (uyg_id, etkilenen_kal_id, derinlik)
SELECT 1, kal_id, derinlik FROM guven_zinciri WHERE kok_kal_id = 2;
SELECT COUNT(*) AS etkilenen_sertifika FROM uygunsuzluk_etki WHERE uyg_id = 1;

-- adim 3 gecerli sertifikasi etkilenen cihazlar karantinaya
UPDATE cihaz SET durum = 'KARANTINA'
WHERE durum = 'AKTIF' AND cihaz_id IN (
    SELECT k.cihaz_id
    FROM kalibrasyon k
    JOIN uygunsuzluk_etki e ON e.etkilenen_kal_id = k.kal_id
    WHERE '2026-12-16' BETWEEN k.tarih AND k.gecerlilik_bitis);
SELECT ROW_COUNT() AS karantinaya_alinan_cihaz;

-- adim 4 etkilenen musteriler
SELECT * FROM etkilenen_musteriler ORDER BY olcum_sayisi DESC;
SELECT COUNT(*) AS musteri_sayisi, SUM(olcum_sayisi) AS olcum_sayisi FROM etkilenen_musteriler;

-- adim 5 120 gunden eski iot okumalari silinir
DELETE FROM iot_okuma WHERE zaman < DATE_SUB('2026-12-16', INTERVAL 120 DAY);
SELECT ROW_COUNT() AS silinen_okuma;

-- adim 6 sertifika degistirme reddedilir beklenen hata
UPDATE kalibrasyon SET gecerlilik_bitis = '2030-01-01' WHERE sertifika_no = 'AN-2026-001';
