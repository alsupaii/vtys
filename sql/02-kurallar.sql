-- 02-kurallar.sql : gorunum, tetikleyiciler, prosedurler. Is kurallari veritabaninda zorlanir.
-- Seviye karsilastirmasi: ENUM sutunu +0 ile sira numarasi verir (ULUSAL=1 ... SAHA=4); kucuk sayi = ust seviye.

-- Sertifika sonucu saklanmaz, her seferinde noktalardan hesaplanir; boylece tutarsiz veri olusamaz.
CREATE VIEW v_kal_sonuc AS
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

DELIMITER $$

-- Referans eklerken zincir kurallarini kontrol eder: kendine, alt seviyeye, pasif cihaza, uygun olmayan veya tarihi uymayan sertifikaya referans verilemez.
CREATE TRIGGER trg_ref_ekle BEFORE INSERT ON kalibrasyon_referans
FOR EACH ROW
BEGIN
  DECLARE v_yeni_sev INT;
  DECLARE v_yeni_tarih DATE;
  DECLARE v_ref_sev INT;
  DECLARE v_ref_durum VARCHAR(10);
  DECLARE v_ref_tarih DATE;
  DECLARE v_ref_bitis DATE;
  DECLARE v_sonuc VARCHAR(20);

  IF NEW.kal_id = NEW.referans_kal_id THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bir sertifika kendisine referans veremez.';
  END IF;
  IF EXISTS (SELECT 1 FROM kalibrasyon_referans WHERE referans_kal_id = NEW.kal_id)
     OR EXISTS (SELECT 1 FROM saha_olcumu WHERE kal_id = NEW.kal_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Sertifika kullanımda; sonradan referans eklenemez.';
  END IF;

  SELECT c.seviye + 0, k.tarih INTO v_yeni_sev, v_yeni_tarih
  FROM kalibrasyon k JOIN cihaz c ON c.cihaz_id = k.cihaz_id WHERE k.kal_id = NEW.kal_id;
  SELECT c.seviye + 0, c.durum, k.tarih, k.gecerlilik_bitis INTO v_ref_sev, v_ref_durum, v_ref_tarih, v_ref_bitis
  FROM kalibrasyon k JOIN cihaz c ON c.cihaz_id = k.cihaz_id WHERE k.kal_id = NEW.referans_kal_id;
  SELECT sonuc INTO v_sonuc FROM v_kal_sonuc WHERE kal_id = NEW.referans_kal_id;

  IF v_ref_sev >= v_yeni_sev THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Referans cihazın seviyesi, sertifikalanan cihazdan kesinlikle yüksek olmalı.';
  END IF;
  IF v_ref_durum <> 'AKTIF' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Referans cihaz AKTIF değil (karantina veya hurda).';
  END IF;
  IF IFNULL(v_sonuc, '') <> 'UYGUN' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Referans sertifikanın sonucu UYGUN değil.';
  END IF;
  IF EXISTS (SELECT 1 FROM uygunsuzluk_etki e JOIN uygunsuzluk u ON u.uyg_id = e.uyg_id
             WHERE e.etkilenen_kal_id = NEW.referans_kal_id AND u.durum = 'ACIK') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Referans sertifika açık bir uygunsuzluktan etkileniyor.';
  END IF;
  IF v_yeni_tarih NOT BETWEEN v_ref_tarih AND v_ref_bitis THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Sertifika tarihi, referans sertifikanın geçerlilik aralığında değil.';
  END IF;
END$$

-- Saha olcumu girerken sertifika UYGUN, cihaz AKTIF, sertifika acik uygunsuzluktan etkilenmemis ve olcum zamani gecerlilik icinde olmali.
CREATE TRIGGER trg_olcum_ekle BEFORE INSERT ON saha_olcumu
FOR EACH ROW
BEGIN
  DECLARE v_sonuc VARCHAR(20);
  DECLARE v_durum VARCHAR(10);
  DECLARE v_tarih DATE;
  DECLARE v_bitis DATE;

  SELECT sonuc INTO v_sonuc FROM v_kal_sonuc WHERE kal_id = NEW.kal_id;
  SELECT c.durum, k.tarih, k.gecerlilik_bitis INTO v_durum, v_tarih, v_bitis
  FROM kalibrasyon k JOIN cihaz c ON c.cihaz_id = k.cihaz_id WHERE k.kal_id = NEW.kal_id;

  IF IFNULL(v_sonuc, '') <> 'UYGUN' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Sertifika sonucu UYGUN değil; saha ölçümü girilemez.';
  END IF;
  IF v_durum <> 'AKTIF' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cihaz AKTIF değil; saha ölçümü girilemez.';
  END IF;
  IF EXISTS (SELECT 1 FROM uygunsuzluk_etki e JOIN uygunsuzluk u ON u.uyg_id = e.uyg_id
             WHERE e.etkilenen_kal_id = NEW.kal_id AND u.durum = 'ACIK') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Sertifika açık bir uygunsuzluktan etkileniyor; saha ölçümü girilemez.';
  END IF;
  IF DATE(NEW.zaman) NOT BETWEEN v_tarih AND v_bitis THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ölçüm zamanı sertifikanın geçerlilik aralığında değil.';
  END IF;
END$$

-- Ortak kilit mantigi: sertifikaya referans verilmis veya olcum girilmisse noktalari degistirilemez.
CREATE PROCEDURE sp_nokta_kilit_kontrol(IN p_kal INT)
BEGIN
  IF EXISTS (SELECT 1 FROM kalibrasyon_referans WHERE referans_kal_id = p_kal)
     OR EXISTS (SELECT 1 FROM saha_olcumu WHERE kal_id = p_kal) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Sertifika kullanımda (referans veya ölçüm var); ölçüm noktaları değiştirilemez.';
  END IF;
END$$

-- Nokta ekleme: sertifika kullanimdaysa reddedilir (ortak prosedur).
CREATE TRIGGER trg_nokta_kilit_ins BEFORE INSERT ON olcum_noktasi
FOR EACH ROW CALL sp_nokta_kilit_kontrol(NEW.kal_id)$$

-- Nokta guncelleme: eski ve yeni sertifika icin kilit kontrolu (nokta baska sertifikaya tasinabilir).
CREATE TRIGGER trg_nokta_kilit_upd BEFORE UPDATE ON olcum_noktasi
FOR EACH ROW
BEGIN
  CALL sp_nokta_kilit_kontrol(OLD.kal_id);
  CALL sp_nokta_kilit_kontrol(NEW.kal_id);
END$$

-- Nokta silme: sertifika kullanimdaysa reddedilir (ortak prosedur).
CREATE TRIGGER trg_nokta_kilit_del BEFORE DELETE ON olcum_noktasi
FOR EACH ROW CALL sp_nokta_kilit_kontrol(OLD.kal_id)$$

-- Saha olcumleri degismez kayittir: kok neden ve etki analizi olcum kaydina dayanir.
CREATE TRIGGER trg_olcum_upd BEFORE UPDATE ON saha_olcumu
FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Saha ölçümü kayıtları değiştirilemez/silinemez.'$$

CREATE TRIGGER trg_olcum_del BEFORE DELETE ON saha_olcumu
FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Saha ölçümü kayıtları değiştirilemez/silinemez.'$$

-- Sertifikalar degismez kayittir (denetim izi); duzeltme icin yeni sertifika verilir.
CREATE TRIGGER trg_kal_upd BEFORE UPDATE ON kalibrasyon
FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Sertifika kayıtları değiştirilemez/silinemez; yeni sertifika düzenleyin.'$$

-- Sertifika silme yasak: zincirdeki izler kaybolmasin.
CREATE TRIGGER trg_kal_del BEFORE DELETE ON kalibrasyon
FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Sertifika kayıtları değiştirilemez/silinemez; yeni sertifika düzenleyin.'$$

-- Referans kenari degismez: zincir gecmisi korunur.
CREATE TRIGGER trg_ref_upd BEFORE UPDATE ON kalibrasyon_referans
FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Sertifika kayıtları değiştirilemez/silinemez; yeni sertifika düzenleyin.'$$

-- Referans kenari silinemez: zincir gecmisi korunur.
CREATE TRIGGER trg_ref_del BEFORE DELETE ON kalibrasyon_referans
FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Sertifika kayıtları değiştirilemez/silinemez; yeni sertifika düzenleyin.'$$

-- Sertifikasi olan cihazin seviyesi degistirilemez (gecmis sertifikalar zincirde tutarsiz kalir); durum degisebilir.
CREATE TRIGGER trg_cihaz_upd BEFORE UPDATE ON cihaz
FOR EACH ROW
BEGIN
  IF NEW.seviye <> OLD.seviye
     AND EXISTS (SELECT 1 FROM kalibrasyon WHERE cihaz_id = OLD.cihaz_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Sertifikası olan cihazın seviyesi değiştirilemez.';
  END IF;
END$$

-- Sertifika verir: sertifika + 1-2 referans tek islemde; herhangi bir hatada hepsi geri alinir.
CREATE PROCEDURE sp_sertifika_ver(IN p_sertifika_no VARCHAR(30), IN p_cihaz INT, IN p_teknisyen INT,
                                  IN p_tarih DATE, IN p_gun INT, IN p_ref1_kal INT, IN p_ref2_kal INT)
BEGIN
  DECLARE v_seviye VARCHAR(20);
  DECLARE v_varsayilan INT;
  DECLARE v_kal INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;
  -- p_gun NULL ise cihaz turunun varsayilan periyodu kullanilir.
  SELECT c.seviye, t.varsayilan_periyot_gun INTO v_seviye, v_varsayilan
  FROM cihaz c JOIN cihaz_tipi t ON t.tip_id = c.tip_id WHERE c.cihaz_id = p_cihaz;
  IF v_seviye <> 'ULUSAL' AND p_ref1_kal IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ULUSAL olmayan cihaz için en az bir referans sertifika gerekir.';
  END IF;

  INSERT INTO kalibrasyon (sertifika_no, cihaz_id, teknisyen_id, tarih, gecerlilik_bitis)
  VALUES (p_sertifika_no, p_cihaz, p_teknisyen, p_tarih, DATE_ADD(p_tarih, INTERVAL IFNULL(p_gun, v_varsayilan) DAY));
  SET v_kal = LAST_INSERT_ID();

  IF p_ref1_kal IS NOT NULL THEN
    INSERT INTO kalibrasyon_referans (kal_id, referans_kal_id) VALUES (v_kal, p_ref1_kal);
  END IF;
  IF p_ref2_kal IS NOT NULL THEN
    INSERT INTO kalibrasyon_referans (kal_id, referans_kal_id) VALUES (v_kal, p_ref2_kal);
  END IF;
  COMMIT;
  SELECT v_kal AS kal_id;
END$$

-- Olcum noktasi ekler; kisitlar ve kilit tetikleyicisi zaten korur, bu yuzden duz INSERT yeterli.
CREATE PROCEDURE sp_nokta_ekle(IN p_kal INT, IN p_nominal DECIMAL(14,6), IN p_okunan DECIMAL(14,6),
                               IN p_belirsizlik DECIMAL(14,6), IN p_tolerans DECIMAL(14,6))
BEGIN
  INSERT INTO olcum_noktasi (kal_id, nominal, okunan, belirsizlik, tolerans)
  VALUES (p_kal, p_nominal, p_okunan, p_belirsizlik, p_tolerans);
END$$

-- Hatali sertifikadan etkilenen tum zinciri bulur, kaydeder ve gecerli sertifikasi etkilenen cihazlari karantinaya alir.
CREATE PROCEDURE sp_uygunsuzluk_ac(IN p_kal_id INT, IN p_aciklama VARCHAR(255))
BEGIN
  DECLARE v_uyg INT;
  DECLARE v_karantina INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;
  INSERT INTO uygunsuzluk (kaynak_kal_id, acilis, aciklama) VALUES (p_kal_id, NOW(), p_aciklama);
  SET v_uyg = LAST_INSERT_ID();

  -- Ozyinelemeli tarama: kaynak sertifikaya dayanan tum sertifikalar; derinlik < 10 sonsuz donguyu onler.
  INSERT INTO uygunsuzluk_etki (uyg_id, etkilenen_kal_id, derinlik)
  WITH RECURSIVE z (kal_id, derinlik) AS (
    SELECT p_kal_id, 0
    UNION ALL
    SELECT r.kal_id, z.derinlik + 1
    FROM z JOIN kalibrasyon_referans r ON r.referans_kal_id = z.kal_id
    WHERE z.derinlik < 10
  )
  SELECT v_uyg, kal_id, MIN(derinlik) FROM z GROUP BY kal_id;  -- elmas (iki yol) tek satira iner

  -- Karantina: yalnizca su an gecerli (en yeni) sertifikasi etkilenen cihazlar; temiz yenilemesi olan cihaz AKTIF kalir.
  UPDATE cihaz SET durum = 'KARANTINA'
  WHERE durum = 'AKTIF' AND cihaz_id IN (
    SELECT k.cihaz_id
    FROM kalibrasyon k JOIN uygunsuzluk_etki e ON e.etkilenen_kal_id = k.kal_id
    WHERE e.uyg_id = v_uyg
      AND k.kal_id = (SELECT k2.kal_id FROM kalibrasyon k2
                      WHERE k2.cihaz_id = k.cihaz_id AND CURDATE() BETWEEN k2.tarih AND k2.gecerlilik_bitis
                      ORDER BY k2.tarih DESC, k2.kal_id DESC LIMIT 1));
  SET v_karantina = ROW_COUNT();
  COMMIT;

  SELECT v_uyg AS uyg_id,
         (SELECT COUNT(*) FROM uygunsuzluk_etki WHERE uyg_id = v_uyg) AS etkilenen_sertifika,
         v_karantina AS karantinaya_alinan_cihaz,
         (SELECT COUNT(*) FROM saha_olcumu o JOIN uygunsuzluk_etki e ON e.etkilenen_kal_id = o.kal_id
          WHERE e.uyg_id = v_uyg) AS etkilenen_olcum;
END$$

-- Deterministik IoT verisi: 10000 okuma, RAND yok; 8 numarali cihaz zamanla yukari kayar (R5 icin).
-- shortcut: cihaz numaralari 1..12 varsayildi (05-veri.sql), baska veriyle FK hatasi verir.
CREATE PROCEDURE sp_iot_tohum()
BEGIN
  DECLARE i INT DEFAULT 1;
  DECLARE v_cihaz INT;
  DECLARE v_sapma DECIMAL(10,3);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;
  WHILE i <= 10000 DO
    SET v_cihaz = 1 + MOD(i, 12);
    SET v_sapma = ROUND(5 * SIN(i * 0.7) + MOD(i, 7) - 3, 3);
    IF v_cihaz = 8 THEN
      SET v_sapma = v_sapma + (i DIV 12) * 0.1;
    END IF;
    INSERT INTO iot_okuma (cihaz_id, zaman, sapma_ppm)
    VALUES (v_cihaz, DATE_ADD('2026-09-01 00:00:00', INTERVAL i * 15 MINUTE), v_sapma);
    SET i = i + 1;
  END WHILE;
  COMMIT;
END$$

DELIMITER ;
