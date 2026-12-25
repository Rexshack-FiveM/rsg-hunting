-- rsg-hunting creates this table by itself (Config.AutoDatabase). Import it by hand only when that is off.
CREATE TABLE IF NOT EXISTS rsg_hunting (citizenid VARCHAR(20) NOT NULL PRIMARY KEY, licence_until INT UNSIGNED NOT NULL DEFAULT 0, animals INT UNSIGNED NOT NULL DEFAULT 0, perfect INT UNSIGNED NOT NULL DEFAULT 0, earned INT UNSIGNED NOT NULL DEFAULT 0);
