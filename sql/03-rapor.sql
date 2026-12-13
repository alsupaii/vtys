-- 03-rapor.sql : R1-R5 raporlari. Mantik v_r* gorunumlerinde; testler ayni gorunumleri okur (kopya sorgu yok).
-- Oturum degiskenleriyle suzulur; veri yokken de hatasiz calisir.
-- Demo hata: AN-2026-001 (ANA_REFERANS A1 sertifikasi, kal_id 2). Farkli sertifika icin: SET @hatali_kal = <kal_id>;

SET @hatali_kal = IFNULL(@hatali_kal, (SELECT kal_id FROM kalibrasyon WHERE sertifika_no = 'AN-2026-001'));
SET @bugun = IFNULL(@bugun, CURDATE());
SET @esik_ppm = IFNULL(@esik_ppm, 50);

-- R1: her sertifikayi kok alip ona dayanan zincir; her (kok, sertifika) icin en kisa derinlikteki yol tek satir.
CREATE VIEW v_r1_zincir AS
WITH RECURSIVE z (kok_kal_id, kal_id, derinlik, yol) AS (
  SELECT kal_id, kal_id, 0, CAST(sertifika_no AS CHAR(500)) FROM kalibrasyon
  UNION ALL
  SELECT z.kok_kal_id, k.kal_id, z.derinlik + 1, CAST(CONCAT(z.yol, ' > ', k.sertifika_no) AS CHAR(500))
  FROM z
  JOIN kalibrasyon_referans r ON r.referans_kal_id = z.kal_id
  JOIN kalibrasyon k ON k.kal_id = r.kal_id
  WHERE z.derinlik < 10
), sirali AS (
  SELECT z.*, ROW_NUMBER() OVER (PARTITION BY kok_kal_id, kal_id ORDER BY derinlik) AS sira FROM z
)
SELECT s.kok_kal_id, s.kal_id, k.sertifika_no, c.seri_no, c.seviye, s.derinlik, s.yol
FROM sirali s
JOIN kalibrasyon k ON k.kal_id = s.kal_id
JOIN cihaz c ON c.cihaz_id = k.cihaz_id
WHERE s.sira = 1;

SELECT kal_id, sertifika_no, seri_no, seviye, derinlik, yol
FROM v_r1_zincir WHERE kok_kal_id = @hatali_kal ORDER BY derinlik, kal_id;

-- R2: etkilenen musteriler; R1 kumesindeki sertifikalarla yapilmis olcum sayisi ve ilk/son tarih.
CREATE VIEW v_r2_musteri AS
SELECT z.kok_kal_id, m.musteri_id, m.ad, COUNT(*) AS olcum_sayisi, MIN(o.zaman) AS ilk_olcum, MAX(o.zaman) AS son_olcum
FROM v_r1_zincir z
JOIN saha_olcumu o ON o.kal_id = z.kal_id
JOIN musteri m ON m.musteri_id = o.musteri_id
GROUP BY z.kok_kal_id, m.musteri_id, m.ad;

SELECT musteri_id, ad, olcum_sayisi, ilk_olcum, son_olcum
FROM v_r2_musteri WHERE kok_kal_id = @hatali_kal ORDER BY olcum_sayisi DESC;

-- R3: gecerliligi bitecek sertifikalar; ayni cihaz icin daha yeni sertifika verilmisse (yenilenmis) listelenmez.
CREATE VIEW v_r3_bitecek AS
SELECT k.sertifika_no, c.seri_no, k.gecerlilik_bitis
FROM kalibrasyon k
JOIN cihaz c ON c.cihaz_id = k.cihaz_id
WHERE NOT EXISTS (SELECT 1 FROM kalibrasyon y WHERE y.cihaz_id = k.cihaz_id AND y.tarih > k.tarih);

SELECT sertifika_no, seri_no, gecerlilik_bitis, DATEDIFF(gecerlilik_bitis, @bugun) AS kalan_gun
FROM v_r3_bitecek
WHERE gecerlilik_bitis BETWEEN @bugun AND DATE_ADD(@bugun, INTERVAL 30 DAY)
ORDER BY gecerlilik_bitis;

-- R4: teknisyen siralamasi; sertifika sayisina gore RANK (esitlikte ayni sira).
CREATE VIEW v_r4_teknisyen AS
SELECT t.ad_soyad, COUNT(k.kal_id) AS sertifika_sayisi,
       RANK() OVER (ORDER BY COUNT(k.kal_id) DESC) AS sira
FROM teknisyen t
LEFT JOIN kalibrasyon k ON k.teknisyen_id = t.teknisyen_id
GROUP BY t.teknisyen_id, t.ad_soyad;

SELECT * FROM v_r4_teknisyen ORDER BY sira, ad_soyad;

-- R5: IoT kayma; her cihazin son okumasi icin LAG (onceki okuma) ve 7 okumalik hareketli ortalama.
-- Yalniz tam 7 okumalik pencere sayilir; kayma yonunden bagimsiz olmasi icin esik |ortalama| uzerinden.
CREATE VIEW v_r5_kayma AS
WITH hesap AS (
  SELECT cihaz_id, zaman, sapma_ppm,
         LAG(sapma_ppm) OVER (PARTITION BY cihaz_id ORDER BY zaman) AS onceki_ppm,
         AVG(sapma_ppm) OVER (PARTITION BY cihaz_id ORDER BY zaman ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) AS hareketli_ort,
         COUNT(*) OVER (PARTITION BY cihaz_id ORDER BY zaman ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) AS pencere_n,
         ROW_NUMBER() OVER (PARTITION BY cihaz_id ORDER BY zaman DESC) AS sira
  FROM iot_okuma
)
SELECT c.seri_no, h.zaman AS son_okuma, h.onceki_ppm, h.sapma_ppm AS son_ppm,
       ROUND(h.hareketli_ort, 3) AS hareketli_ort_ppm, ABS(h.hareketli_ort) AS mutlak_ort_ppm
FROM hesap h
JOIN cihaz c ON c.cihaz_id = h.cihaz_id
WHERE h.sira = 1 AND h.pencere_n = 7;

SELECT seri_no, son_okuma, onceki_ppm, son_ppm, hareketli_ort_ppm
FROM v_r5_kayma WHERE mutlak_ort_ppm > @esik_ppm ORDER BY mutlak_ort_ppm DESC;
