-- 07-explain.sql : indeks kapali / acik EXPLAIN ANALYZE; R1, R3, R5 GUNCEL v_r* gorunumleri uzerinden olculur.
-- Calistirma: mysql -t kalibrasyon < sql/07-explain.sql
-- Gorunumun icine IGNORE INDEX yazilamaz; indeks ALTER INDEX ... INVISIBLE ile kapatilir, sonda VISIBLE'a doner.
-- (Not: R5 tek cihaz sorgusu gorunumun bilesik filtresi degil, ayni pencere govdesinin cihaz bazli kullanimidir.)
SET @hatali_kal = (SELECT kal_id FROM kalibrasyon WHERE sertifika_no = 'AN-2026-001');
SET @bugun = '2026-12-13';
SET @esik_ppm = 50;

SELECT '=== R1 v_r1_zincir (kok = AN-2026-001): INDEKS KAPALI ===' AS adim;
ALTER TABLE kalibrasyon_referans ALTER INDEX ix_ref_referans INVISIBLE;
EXPLAIN ANALYZE
SELECT kal_id, sertifika_no, seri_no, seviye, derinlik, yol FROM v_r1_zincir WHERE kok_kal_id = @hatali_kal ORDER BY derinlik, kal_id;

SELECT '=== R1 v_r1_zincir (kok = AN-2026-001): INDEKS ACIK ===' AS adim;
ALTER TABLE kalibrasyon_referans ALTER INDEX ix_ref_referans VISIBLE;
EXPLAIN ANALYZE
SELECT kal_id, sertifika_no, seri_no, seviye, derinlik, yol FROM v_r1_zincir WHERE kok_kal_id = @hatali_kal ORDER BY derinlik, kal_id;

SELECT '=== R3 v_r3_bitecek (30 gun penceresi): INDEKS KAPALI ===' AS adim;
ALTER TABLE kalibrasyon ALTER INDEX ix_kal_bitis INVISIBLE;
EXPLAIN ANALYZE
SELECT sertifika_no, seri_no, gecerlilik_bitis FROM v_r3_bitecek
WHERE gecerlilik_bitis BETWEEN @bugun AND DATE_ADD(@bugun, INTERVAL 30 DAY) ORDER BY gecerlilik_bitis;

SELECT '=== R3 v_r3_bitecek (30 gun penceresi): INDEKS ACIK ===' AS adim;
ALTER TABLE kalibrasyon ALTER INDEX ix_kal_bitis VISIBLE;
EXPLAIN ANALYZE
SELECT sertifika_no, seri_no, gecerlilik_bitis FROM v_r3_bitecek
WHERE gecerlilik_bitis BETWEEN @bugun AND DATE_ADD(@bugun, INTERVAL 30 DAY) ORDER BY gecerlilik_bitis;

SELECT '=== R5 v_r5_kayma (tum cihazlar): INDEKS KAPALI ===' AS adim;
ALTER TABLE iot_okuma ALTER INDEX ix_iot_cihaz_zaman INVISIBLE;
EXPLAIN ANALYZE
SELECT seri_no, son_okuma, onceki_ppm, son_ppm, hareketli_ort_ppm FROM v_r5_kayma WHERE mutlak_ort_ppm > @esik_ppm ORDER BY mutlak_ort_ppm DESC;

SELECT '=== R5 v_r5_kayma (tum cihazlar): INDEKS ACIK ===' AS adim;
ALTER TABLE iot_okuma ALTER INDEX ix_iot_cihaz_zaman VISIBLE;
EXPLAIN ANALYZE
SELECT seri_no, son_okuma, onceki_ppm, son_ppm, hareketli_ort_ppm FROM v_r5_kayma WHERE mutlak_ort_ppm > @esik_ppm ORDER BY mutlak_ort_ppm DESC;

-- Tek cihazin kaymasi (R5 govdesinin cihaz bazli kullanimi): indeks WHERE + siralama icin kullanilir.
SET @kayan_cihaz = (SELECT cihaz_id FROM iot_okuma GROUP BY cihaz_id ORDER BY AVG(sapma_ppm) DESC LIMIT 1);

SELECT '=== R5 tek cihaz: INDEKS KAPALI ===' AS adim;
ALTER TABLE iot_okuma ALTER INDEX ix_iot_cihaz_zaman INVISIBLE;
EXPLAIN ANALYZE
WITH hesap AS (
  SELECT cihaz_id, zaman, sapma_ppm,
         LAG(sapma_ppm) OVER (PARTITION BY cihaz_id ORDER BY zaman) AS onceki_ppm,
         AVG(sapma_ppm) OVER (PARTITION BY cihaz_id ORDER BY zaman ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) AS hareketli_ort
  FROM iot_okuma
  WHERE cihaz_id = @kayan_cihaz
) SELECT MAX(hareketli_ort) FROM hesap;

SELECT '=== R5 tek cihaz: INDEKS ACIK ===' AS adim;
ALTER TABLE iot_okuma ALTER INDEX ix_iot_cihaz_zaman VISIBLE;
EXPLAIN ANALYZE
WITH hesap AS (
  SELECT cihaz_id, zaman, sapma_ppm,
         LAG(sapma_ppm) OVER (PARTITION BY cihaz_id ORDER BY zaman) AS onceki_ppm,
         AVG(sapma_ppm) OVER (PARTITION BY cihaz_id ORDER BY zaman ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) AS hareketli_ort
  FROM iot_okuma
  WHERE cihaz_id = @kayan_cihaz
) SELECT MAX(hareketli_ort) FROM hesap;

