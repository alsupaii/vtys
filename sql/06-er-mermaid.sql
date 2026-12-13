-- 06-er-mermaid.sql : information_schema'dan Mermaid erDiagram metni uretir (tablolar, sutunlar, PK/FK, iliski satirlari).
-- Calistirma: mysql -N -B kalibrasyon < sql/06-er-mermaid.sql ; son satir FK sayisidir, gerisi gorseller/er.mmd olur.
SELECT satir FROM (
  SELECT 0 AS grp, '' AS tablo, 0 AS sira, 'erDiagram' AS satir
  UNION ALL
  SELECT 1, TABLE_NAME, 0, CONCAT('  ', TABLE_NAME, ' {')
  FROM information_schema.TABLES WHERE TABLE_SCHEMA = 'kalibrasyon' AND TABLE_TYPE = 'BASE TABLE'
  UNION ALL
  SELECT 1, c.TABLE_NAME, c.ORDINAL_POSITION,
         CONCAT('    ', c.DATA_TYPE, ' ', c.COLUMN_NAME,
                CASE WHEN c.COLUMN_KEY = 'PRI' AND f.COLUMN_NAME IS NOT NULL THEN ' PK,FK'
                     WHEN c.COLUMN_KEY = 'PRI' THEN ' PK'
                     WHEN f.COLUMN_NAME IS NOT NULL THEN ' FK' ELSE '' END)
  FROM information_schema.COLUMNS c
  JOIN information_schema.TABLES t ON t.TABLE_SCHEMA = c.TABLE_SCHEMA AND t.TABLE_NAME = c.TABLE_NAME AND t.TABLE_TYPE = 'BASE TABLE'
  LEFT JOIN (SELECT DISTINCT TABLE_NAME, COLUMN_NAME FROM information_schema.KEY_COLUMN_USAGE
             WHERE TABLE_SCHEMA = 'kalibrasyon' AND REFERENCED_TABLE_NAME IS NOT NULL) f
         ON f.TABLE_NAME = c.TABLE_NAME AND f.COLUMN_NAME = c.COLUMN_NAME
  WHERE c.TABLE_SCHEMA = 'kalibrasyon'
  UNION ALL
  SELECT 1, TABLE_NAME, 1000, '  }'
  FROM information_schema.TABLES WHERE TABLE_SCHEMA = 'kalibrasyon' AND TABLE_TYPE = 'BASE TABLE'
  UNION ALL
  SELECT 2, REFERENCED_TABLE_NAME, ORDINAL_POSITION,
         CONCAT('  ', REFERENCED_TABLE_NAME, ' ||--o{ ', TABLE_NAME, ' : "',
                CASE CONCAT(TABLE_NAME, '.', COLUMN_NAME)
                  WHEN 'cihaz.tip_id' THEN 'sınıflandırır'
                  WHEN 'cihaz_tipi.buyukluk_id' THEN 'ölçülen büyüklük'
                  WHEN 'kalibrasyon.cihaz_id' THEN 'sertifika alır'
                  WHEN 'kalibrasyon.teknisyen_id' THEN 'düzenler'
                  WHEN 'kalibrasyon_referans.kal_id' THEN 'referans listeler'
                  WHEN 'kalibrasyon_referans.referans_kal_id' THEN 'referans olur'
                  WHEN 'olcum_noktasi.kal_id' THEN 'noktaları içerir'
                  WHEN 'saha_olcumu.kal_id' THEN 'dayanak olur'
                  WHEN 'saha_olcumu.musteri_id' THEN 'ölçüm sahibi'
                  WHEN 'iot_okuma.cihaz_id' THEN 'okuma gönderir'
                  WHEN 'uygunsuzluk.kaynak_kal_id' THEN 'kaynak olur'
                  WHEN 'uygunsuzluk_etki.uyg_id' THEN 'etki kaydeder'
                  WHEN 'uygunsuzluk_etki.etkilenen_kal_id' THEN 'etkilenir'
                  ELSE 'ilişkili' END, '"')
  FROM information_schema.KEY_COLUMN_USAGE
  WHERE TABLE_SCHEMA = 'kalibrasyon' AND REFERENCED_TABLE_NAME IS NOT NULL
) m ORDER BY grp, tablo, sira, satir;

-- FK sayisi (resimdeki iliski satirlariyla ayni olmali).
SELECT COUNT(*) AS fk_sayisi FROM information_schema.KEY_COLUMN_USAGE
WHERE TABLE_SCHEMA = 'kalibrasyon' AND REFERENCED_TABLE_NAME IS NOT NULL;
