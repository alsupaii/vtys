-- Workbench icin: veritabani secimi (kur.ps1 ve testler bu satiri atlar)
USE kalibrasyon;

-- sonuc saklanmaz noktalardan hesaplanir
CREATE VIEW sertifika_sonuc AS
SELECT k.kal_id,
    CASE
        WHEN EXISTS (SELECT 1 FROM olcum_noktasi n WHERE n.kal_id = k.kal_id
                     AND ABS(n.okunan - n.nominal) + n.belirsizlik > n.tolerans) THEN 'UYGUN_DEGIL'
        WHEN EXISTS (SELECT 1 FROM olcum_noktasi n WHERE n.kal_id = k.kal_id)
             AND (c.seviye = 'ULUSAL'
                  OR EXISTS (SELECT 1 FROM kalibrasyon_referans r WHERE r.kal_id = k.kal_id)) THEN 'UYGUN'
        ELSE 'EKSIK'
    END AS sonuc
FROM kalibrasyon k
JOIN cihaz c ON c.cihaz_id = k.cihaz_id;

-- zincir en kisa yolla tek satir
CREATE VIEW guven_zinciri AS
WITH RECURSIVE z (kok_kal_id, kal_id, derinlik) AS (
    SELECT kal_id, kal_id, 0 FROM kalibrasyon
    UNION ALL
    SELECT z.kok_kal_id, r.kal_id, z.derinlik + 1
    FROM z JOIN kalibrasyon_referans r ON r.referans_kal_id = z.kal_id
)
SELECT z.kok_kal_id, z.kal_id, k.sertifika_no, c.seri_no, c.seviye, MIN(z.derinlik) AS derinlik
FROM z
JOIN kalibrasyon k ON k.kal_id = z.kal_id
JOIN cihaz c ON c.cihaz_id = k.cihaz_id
GROUP BY z.kok_kal_id, z.kal_id, k.sertifika_no, c.seri_no, c.seviye;

-- imzali sertifika degistirilemez
CREATE TRIGGER sertifika_degismez BEFORE UPDATE ON kalibrasyon
FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'sertifika degistirilemez';

-- her cihazin son sertifikasi tipi ve buyuklugu ile
CREATE VIEW cihaz_listesi AS
SELECT c.seri_no, t.ad AS tip, b.ad AS buyukluk, b.birim, k.sertifika_no, k.gecerlilik_bitis
FROM cihaz c
INNER JOIN cihaz_tipi t ON t.tip_id = c.tip_id
INNER JOIN buyukluk b ON b.buyukluk_id = t.buyukluk_id
INNER JOIN kalibrasyon k ON k.cihaz_id = c.cihaz_id
WHERE k.tarih = (SELECT MAX(y.tarih) FROM kalibrasyon y WHERE y.cihaz_id = c.cihaz_id);

-- hangi seviyede hangi durumda cihaz var
CREATE VIEW seviye_durum AS
SELECT DISTINCT seviye, durum FROM cihaz ORDER BY seviye;

-- toleransin yarisini asan olcum noktalari
CREATE VIEW sinira_yakin_noktalar AS
SELECT kal_id, nominal, ABS(okunan - nominal) AS sapma, tolerans,
    ROUND((ABS(okunan - nominal) + belirsizlik) / tolerans * 100, 1) AS tolerans_kullanim_yuzde
FROM olcum_noktasi
WHERE ABS(okunan - nominal) > tolerans / 2 AND belirsizlik > 0
ORDER BY tolerans_kullanim_yuzde DESC;

-- bugunden 90 gun icinde biten sertifikalar
CREATE VIEW bitecek_sertifikalar AS
SELECT sertifika_no, gecerlilik_bitis, DATEDIFF(gecerlilik_bitis, CURDATE()) AS kalan_gun
FROM kalibrasyon
WHERE gecerlilik_bitis BETWEEN CURDATE() AND DATE_ADD(CURDATE(), INTERVAL 90 DAY)
ORDER BY gecerlilik_bitis;

-- fluke olmayan saha cihazlari
CREATE VIEW saha_cihazlari AS
SELECT seri_no, model, durum
FROM cihaz
WHERE seri_no LIKE 'SAH-%' AND model NOT LIKE 'Fluke%';

-- ortalama mutlak sapmasi 4 ppm uzeri cihazlar
CREATE VIEW iot_risk AS
SELECT c.seri_no, COUNT(*) AS okuma_sayisi, AVG(ABS(i.sapma_ppm)) AS ort_mutlak_ppm,
    SUM(ABS(i.sapma_ppm)) AS toplam_mutlak_ppm, MIN(i.zaman) AS ilk_okuma, MAX(i.zaman) AS son_okuma
FROM iot_okuma i
INNER JOIN cihaz c ON c.cihaz_id = i.cihaz_id
GROUP BY c.cihaz_id, c.seri_no
HAVING AVG(ABS(i.sapma_ppm)) > 4;

-- sertifikasi olmayan teknisyen dahil herkesin sertifika sayisi
CREATE VIEW teknisyen_ozeti AS
SELECT t.ad_soyad, COUNT(k.kal_id) AS sertifika_sayisi
FROM kalibrasyon k
RIGHT JOIN teknisyen t ON t.teknisyen_id = k.teknisyen_id
GROUP BY t.teknisyen_id, t.ad_soyad;

-- saha olcumu hic yapilmamis sertifikalar
CREATE VIEW olcumsuz_sertifikalar AS
SELECT k.sertifika_no, k.cihaz_id
FROM kalibrasyon k
LEFT JOIN saha_olcumu o ON o.kal_id = k.kal_id
WHERE o.olcum_id IS NULL;

-- her musterinin olcum sayisi sifir dahil
CREATE VIEW musteri_olcum_sayisi AS
SELECT m.ad, COUNT(o.olcum_id) AS olcum_sayisi
FROM musteri m
LEFT JOIN saha_olcumu o ON o.musteri_id = m.musteri_id
GROUP BY m.musteri_id, m.ad;

-- en son 10 saha olcumu
CREATE VIEW son_saha_olcumleri AS
SELECT o.zaman, m.ad AS musteri, o.deger
FROM saha_olcumu o
INNER JOIN musteri m ON m.musteri_id = o.musteri_id
ORDER BY o.zaman DESC
LIMIT 10;

-- ulusal ve ana referans cihazlarin sertifikalari
CREATE VIEW ust_seviye_sertifikalar AS
SELECT sertifika_no, cihaz_id
FROM kalibrasyon
WHERE cihaz_id IN (SELECT cihaz_id FROM cihaz WHERE seviye IN ('ULUSAL', 'ANA_REFERANS'));

-- ayni cihaz icin sonradan yenisi alinmis sertifikalar
CREATE VIEW yenilenmis_sertifikalar AS
SELECT k.sertifika_no, k.cihaz_id, k.tarih
FROM kalibrasyon k
WHERE EXISTS (SELECT 1 FROM kalibrasyon y WHERE y.cihaz_id = k.cihaz_id AND y.tarih > k.tarih);

-- uygunsuzluktan etkilenen musteriler bos baslar
CREATE VIEW etkilenen_musteriler AS
SELECT m.musteri_id, m.ad, COUNT(DISTINCT o.olcum_id) AS olcum_sayisi,
    COUNT(DISTINCT e.etkilenen_kal_id) AS etkilenen_sertifika
FROM uygunsuzluk_etki e
INNER JOIN saha_olcumu o ON o.kal_id = e.etkilenen_kal_id
INNER JOIN musteri m ON m.musteri_id = o.musteri_id
GROUP BY m.musteri_id, m.ad;
