-- ============================================================
--  SmartPark – Complete Database Setup Script
--  Run this in MySQL to create and initialize all tables
-- ============================================================

CREATE DATABASE IF NOT EXISTS parkingdb;
USE parkingdb;

-- ── USERS TABLE ──────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS users (
    id       INT AUTO_INCREMENT PRIMARY KEY,
    name     VARCHAR(100) NOT NULL,
    email    VARCHAR(150) NOT NULL UNIQUE,
    password VARCHAR(64)  NOT NULL   -- SHA-256 hex hash
);

-- ── PARKING SLOTS TABLE ──────────────────────────────────────
CREATE TABLE IF NOT EXISTS parking_slots (
    slot_id      INT PRIMARY KEY,
    vehicle_type VARCHAR(5)  NOT NULL DEFAULT '4W',    -- '2W' or '4W'
    status       VARCHAR(20) NOT NULL DEFAULT 'Available',
    booked_by    INT NULL,
    FOREIGN KEY (booked_by) REFERENCES users(id) ON DELETE SET NULL
);

-- ── BOOKING HISTORY TABLE ────────────────────────────────────
-- start_datetime / end_datetime power the auto-expiry feature:
-- parking.jsp runs an UPDATE on load that releases any slot
-- whose end_datetime has passed and checkout_time is still NULL.
CREATE TABLE IF NOT EXISTS booking_history (
    id             INT AUTO_INCREMENT PRIMARY KEY,
    user_id        INT NOT NULL,
    slot_id        INT NOT NULL,
    vehicle_type   VARCHAR(5)  DEFAULT '4W',
    days           INT         DEFAULT 0,
    hours          INT         DEFAULT 1,
    amount         DOUBLE      DEFAULT 0,
    advance_fee    DOUBLE      DEFAULT 0,
    booking_date   VARCHAR(20),
    booked_at      DATETIME,
    start_datetime DATETIME    NULL DEFAULT NULL,  -- when slot usage begins
    end_datetime   DATETIME    NULL DEFAULT NULL,  -- when slot auto-expires
    checkin_time   DATETIME    NULL DEFAULT NULL,
    checkout_time  DATETIME    NULL DEFAULT NULL,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

-- ── ALTER TABLE for existing databases ───────────────────────
-- Run only if upgrading an existing database that lacks these columns.
-- Safe to run: ALTER IGNORE / IF NOT EXISTS is not standard MySQL, so
-- wrapped in a procedure to avoid duplicate-column errors.
DROP PROCEDURE IF EXISTS sp_add_datetime_cols;
DELIMITER $$
CREATE PROCEDURE sp_add_datetime_cols()
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'parkingdb'
          AND table_name   = 'booking_history'
          AND column_name  = 'start_datetime'
    ) THEN
        ALTER TABLE booking_history
            ADD COLUMN start_datetime DATETIME NULL DEFAULT NULL AFTER booked_at;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'parkingdb'
          AND table_name   = 'booking_history'
          AND column_name  = 'end_datetime'
    ) THEN
        ALTER TABLE booking_history
            ADD COLUMN end_datetime DATETIME NULL DEFAULT NULL AFTER start_datetime;
    END IF;
END$$
DELIMITER ;
CALL sp_add_datetime_cols();
DROP PROCEDURE IF EXISTS sp_add_datetime_cols;

-- ── SEED: 2-Wheeler Slots (1–10) ─────────────────────────────
INSERT IGNORE INTO parking_slots (slot_id, vehicle_type, status) VALUES
(1,  '2W', 'Available'),
(2,  '2W', 'Available'),
(3,  '2W', 'Available'),
(4,  '2W', 'Available'),
(5,  '2W', 'Available'),
(6,  '2W', 'Available'),
(7,  '2W', 'Available'),
(8,  '2W', 'Available'),
(9,  '2W', 'Available'),
(10, '2W', 'Available');

-- ── SEED: 4-Wheeler Slots (11–20) ────────────────────────────
INSERT IGNORE INTO parking_slots (slot_id, vehicle_type, status) VALUES
(11, '4W', 'Available'),
(12, '4W', 'Available'),
(13, '4W', 'Available'),
(14, '4W', 'Available'),
(15, '4W', 'Available'),
(16, '4W', 'Available'),
(17, '4W', 'Available'),
(18, '4W', 'Available'),
(19, '4W', 'Available'),
(20, '4W', 'Available');

-- ── VERIFY ───────────────────────────────────────────────────
SELECT 'Setup complete!' AS status;
DESCRIBE users;
DESCRIBE parking_slots;
DESCRIBE booking_history;
SELECT * FROM parking_slots;
-- ============================================================
--  SmartPark – Migration Script
--  Run ONCE on your existing parkingdb to add new columns
--  Safe to run: uses IF NOT EXISTS checks
-- ============================================================

USE parkingdb;

-- ── ADD payment_status to booking_history ────────────────────
--    'Pending'   → booking saved, payment not yet processed
--    'Confirmed' → payment done, booking active
--    'Failed'    → payment failed, slot should be released
--    'Refunded'  → cancelled advance booking
DROP PROCEDURE IF EXISTS sp_add_payment_status;
DELIMITER $$
CREATE PROCEDURE sp_add_payment_status()
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'parkingdb'
          AND table_name   = 'booking_history'
          AND column_name  = 'payment_status'
    ) THEN
        ALTER TABLE booking_history
            ADD COLUMN payment_status VARCHAR(20) NOT NULL DEFAULT 'Confirmed'
            AFTER checkout_time;
    END IF;
END$$
DELIMITER ;
CALL sp_add_payment_status();
DROP PROCEDURE IF EXISTS sp_add_payment_status;

-- ── ADD booking_status to booking_history ────────────────────
--    'Upcoming'  → start_datetime is in the future
--    'Active'    → NOW() is between start and end
--    'Completed' → end_datetime has passed OR checkout_time is set
--    NOTE: this is a derived/computed status; we store it for fast querying.
--    It is updated by the auto-release trigger or on page load.
DROP PROCEDURE IF EXISTS sp_add_booking_status;
DELIMITER $$
CREATE PROCEDURE sp_add_booking_status()
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'parkingdb'
          AND table_name   = 'booking_history'
          AND column_name  = 'booking_status'
    ) THEN
        ALTER TABLE booking_history
            ADD COLUMN booking_status VARCHAR(20) NOT NULL DEFAULT 'Active'
            AFTER payment_status;
    END IF;
END$$
DELIMITER ;
CALL sp_add_booking_status();
DROP PROCEDURE IF EXISTS sp_add_booking_status;

-- ── Back-fill existing rows ───────────────────────────────────
-- Disable safe-update mode temporarily so we can UPDATE without a KEY WHERE clause
SET SQL_SAFE_UPDATES = 0;

UPDATE booking_history
SET booking_status = CASE
    WHEN checkout_time IS NOT NULL  THEN 'Completed'
    WHEN end_datetime  < NOW()      THEN 'Completed'
    WHEN start_datetime > NOW()     THEN 'Upcoming'
    ELSE 'Active'
END,
payment_status = 'Confirmed'
WHERE id > 0;  -- all rows (id is the PRIMARY KEY — satisfies safe-update requirement)

SET SQL_SAFE_UPDATES = 1;  -- re-enable safe updates

-- ── VERIFY ───────────────────────────────────────────────────
SELECT 'Migration complete!' AS status;
DESCRIBE booking_history;
