-- 04-index.sql : 3 index. Her biri belirli bir sorguyu hizlandirir.

-- Ozyinelemeli zincir taramasi "referans_kal_id = ?" ile arar; PK (kal_id, referans_kal_id) bu yonde kullanilamaz.
CREATE INDEX ix_ref_referans ON kalibrasyon_referans (referans_kal_id, kal_id);

-- R5 ve IoT sorgulari cihaza gore gruplayip zamana gore siralar (pencere fonksiyonlari).
CREATE INDEX ix_iot_cihaz_zaman ON iot_okuma (cihaz_id, zaman);

-- R3 (sona erecek sertifikalar) gecerlilik_bitis araligiyla arar; cihaz_id dis anahtari kendi dolayli indeksini korur.
CREATE INDEX ix_kal_bitis ON kalibrasyon (gecerlilik_bitis);
