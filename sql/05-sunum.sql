-- Workbench icin: veritabani secimi (kur.ps1 ve testler bu satiri atlar)
USE kalibrasyon;

-- tablolar
SHOW FULL TABLES WHERE Table_type = 'BASE TABLE';

SELECT 'buyukluk' AS tablo, COUNT(*) AS satir FROM buyukluk
UNION ALL SELECT 'cihaz_tipi', COUNT(*) FROM cihaz_tipi
UNION ALL SELECT 'cihaz', COUNT(*) FROM cihaz
UNION ALL SELECT 'teknisyen', COUNT(*) FROM teknisyen
UNION ALL SELECT 'kalibrasyon', COUNT(*) FROM kalibrasyon
UNION ALL SELECT 'kalibrasyon_referans', COUNT(*) FROM kalibrasyon_referans
UNION ALL SELECT 'olcum_noktasi', COUNT(*) FROM olcum_noktasi
UNION ALL SELECT 'musteri', COUNT(*) FROM musteri
UNION ALL SELECT 'saha_olcumu', COUNT(*) FROM saha_olcumu
UNION ALL SELECT 'iot_okuma', COUNT(*) FROM iot_okuma
UNION ALL SELECT 'uygunsuzluk', COUNT(*) FROM uygunsuzluk
UNION ALL SELECT 'uygunsuzluk_etki', COUNT(*) FROM uygunsuzluk_etki;

-- iliskiler
SELECT TABLE_NAME AS tablo, COLUMN_NAME AS sutun, REFERENCED_TABLE_NAME AS bagli_tablo, REFERENCED_COLUMN_NAME AS bagli_sutun
FROM information_schema.KEY_COLUMN_USAGE
WHERE TABLE_SCHEMA = DATABASE() AND REFERENCED_TABLE_NAME IS NOT NULL
ORDER BY TABLE_NAME, COLUMN_NAME;

-- normallestirme birim buyukluge bagli bir kez saklanir
SELECT c.seri_no, t.ad AS tip, b.ad AS buyukluk, b.birim
FROM cihaz c
JOIN cihaz_tipi t ON t.tip_id = c.tip_id
JOIN buyukluk b ON b.buyukluk_id = t.buyukluk_id
ORDER BY c.cihaz_id;

-- saha olcumunde cihaz yok sertifikadan gelir
SELECT o.olcum_id, o.zaman, o.deger, k.sertifika_no, c.seri_no
FROM saha_olcumu o
JOIN kalibrasyon k ON k.kal_id = o.kal_id
JOIN cihaz c ON c.cihaz_id = k.cihaz_id
ORDER BY o.olcum_id
LIMIT 5;
