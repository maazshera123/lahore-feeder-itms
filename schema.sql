-- Lahore Feeder Bus ITMS – PostgreSQL schema (PostGIS optional)
CREATE TABLE routes (
  route_id      VARCHAR(10) PRIMARY KEY,         -- FR-01 / EX-92 / PR-105 / SB-116
  name          TEXT NOT NULL,
  phase         VARCHAR(5) NOT NULL,             -- I..VIII
  route_type    VARCHAR(12) CHECK (route_type IN ('Feeder','Express','Periphery','Suburban')),
  bus_type      VARCHAR(10) CHECK (bus_type IN ('Standard','Mini')),
  length_km     NUMERIC(5,1) NOT NULL,
  commercial_speed_kmh NUMERIC(4,1) NOT NULL,
  round_trip_min INT NOT NULL,
  headway_min   INT NOT NULL,
  buses_required INT NOT NULL,
  geometry      TEXT                              -- GeoJSON LineString / PostGIS geometry
);
CREATE TABLE stops (
  stop_id   SERIAL PRIMARY KEY,
  name      TEXT NOT NULL,
  lat       NUMERIC(9,6), lon NUMERIC(9,6)
);
CREATE TABLE route_stops (
  route_id  VARCHAR(10) REFERENCES routes,
  stop_id   INT REFERENCES stops,
  seq       INT NOT NULL,
  PRIMARY KEY (route_id, seq)
);
CREATE TABLE drivers (
  driver_id SERIAL PRIMARY KEY, name TEXT NOT NULL, cnic VARCHAR(15) UNIQUE, licence_no TEXT, phone TEXT, active BOOLEAN DEFAULT TRUE
);
CREATE TABLE buses (
  bus_id     VARCHAR(10) PRIMARY KEY,            -- LFB-0001
  reg_no     TEXT UNIQUE, bus_type VARCHAR(10), capacity INT,
  route_id   VARCHAR(10) REFERENCES routes,
  avl_device_id TEXT,
  status     VARCHAR(15) DEFAULT 'In Service'    -- In Service / Breakdown / Depot / Maintenance
);
CREATE TABLE trips (
  trip_id   BIGSERIAL PRIMARY KEY,
  bus_id    VARCHAR(10) REFERENCES buses, driver_id INT REFERENCES drivers, route_id VARCHAR(10) REFERENCES routes,
  direction SMALLINT, sched_start TIMESTAMPTZ, actual_start TIMESTAMPTZ, actual_end TIMESTAMPTZ,
  passengers INT, on_time BOOLEAN
);
CREATE TABLE gps_log (
  id BIGSERIAL PRIMARY KEY, bus_id VARCHAR(10) REFERENCES buses, trip_id BIGINT REFERENCES trips,
  ts TIMESTAMPTZ NOT NULL DEFAULT now(), lat NUMERIC(9,6), lon NUMERIC(9,6), speed_kmh NUMERIC(5,1), heading SMALLINT
);
CREATE INDEX gps_bus_ts ON gps_log (bus_id, ts DESC);
CREATE TABLE alerts (
  alert_id BIGSERIAL PRIMARY KEY, ts TIMESTAMPTZ DEFAULT now(),
  type VARCHAR(20) CHECK (type IN ('Bunching','Speeding','Off-route','Breakdown','Headway gap','Panic')),
  severity VARCHAR(5) CHECK (severity IN ('info','warn','bad')),
  bus_id VARCHAR(10) REFERENCES buses, route_id VARCHAR(10) REFERENCES routes,
  detail TEXT, acknowledged_by TEXT, acknowledged_at TIMESTAMPTZ
);
CREATE TABLE kpi_daily (
  day DATE, route_id VARCHAR(10) REFERENCES routes, trips INT, km NUMERIC(8,1), passengers INT,
  on_time_pct NUMERIC(5,2), avg_speed_kmh NUMERIC(4,1), alerts INT, PRIMARY KEY (day, route_id)
);

-- Seed: all 122 routes, Phases I–VIII (IPTN Lahore route sheet)
INSERT INTO routes (route_id,name,phase,route_type,bus_type,length_km,commercial_speed_kmh,round_trip_min,headway_min,buses_required) VALUES
('FR-01','Railway Station – Bhatti Chowk','I','Feeder','Standard',6,18,50,5,13),
('FR-02','Samanabad Morr – Bhatti Chowk','I','Feeder','Standard',10,18,77,5,15),
('FR-03','Railway Station – Shahdara Lari Adda','I','Feeder','Standard',8,18,65,5,13),
('FR-04','R.A Bazar – Chungi Amar Sidhu','I','Feeder','Standard',8,18,62,5,13),
('FR-05','Shadbagh Underpass – Bhatti Chowk','I','Feeder','Mini',8,18,63,5,12),
('FR-06','Babu Sabu – Raj Garh Chowk','I','Feeder','Mini',7,18,55,5,10),
('FR-07','Bagrian – Chungi Amar Sidhu','I','Feeder','Standard',9,18,68,5,16),
('FR-08','Doctor Hospital – Canal','I','Feeder','Standard',8,18,63,5,12),
('FR-09','Railway Station – Sham Nagar','I','Feeder','Mini',6,18,53,5,16),
('FR-10','Multan Chungi – Qartaba Chowk','I','Feeder','Standard',10,18,74,5,16),
('FR-11','Babu Sabu – Main Market Gulberg','I','Feeder','Standard',12,18,88,5,16),
('FR-12','R.A Bazar – Civil Secretariat','I','Feeder','Standard',12,18,91,5,16),
('FR-13','Bagrian – Kalma Chowk','I','Feeder','Standard',13,18,100,5,16),
('FR-14','R.A Bazar – Chungi Amar Sidhu (via Bhatta Chowk)','I','Feeder','Standard',12,18,90,5,16),
('FR-15','Qartaba Chowk – Babu Sabu','II','Feeder','Mini',7,18,58,5,12),
('FR-16','Railway Station – Bhatti Chowk (Circular Road)','II','Feeder','Mini',4,18,35,5,7),
('FR-17','Canal – Railway Station','II','Feeder','Standard',8,18,66,5,13),
('FR-18','Bhatti Chowk – Shimla Pahari','II','Feeder','Mini',4,18,33,5,7),
('FR-19','Main Market – Bhatti Chowk','II','Feeder','Mini',9,18,72,5,14),
('FR-20','Jain Mandar – Chowk Yateem Khana','II','Feeder','Mini',5,18,40,5,8),
('FR-21','Depot Chowk – Thokar Niaz Baig (Canal Bank)','II','Feeder','Standard',12,18,91,5,18),
('FR-22','Depot Chowk – Thokar Niaz Baig (Sutlej Avenue)','II','Feeder','Standard',8,18,66,5,13),
('FR-23','Valencia – Thokar Niaz Baig','II','Feeder','Mini',11,18,85,5,17),
('FR-24','Multan Chungi – Ghazi Chowk','II','Feeder','Standard',10,18,78,5,16),
('FR-25','R.A Bazar – Railway Station','II','Feeder','Standard',11,18,83,5,18),
('FR-26','R.A Bazar – Daroghawala','II','Feeder','Standard',11,18,85,5,18),
('FR-27','Bata Pur – Daroghawala','II','Feeder','Mini',10,18,77,5,15),
('FR-28','Quaid-e-Azam Interchange – Airport','II','Feeder','Mini',12,18,87,5,17),
('FR-29','Niazi Interchange – Salamat Pura','II','Feeder','Standard',13,18,97,5,19),
('FR-30','Daroghawala – Airport','II','Feeder','Standard',13,18,97,5,19),
('FR-31','Daroghawala – Lari Adda','II','Feeder','Mini',9,18,70,5,14),
('FR-32','Shimla Pahari – Ek Moriya','II','Feeder','Mini',6,18,50,5,10),
('FR-33','Cooper Store – Mughalpura','II','Feeder','Mini',4,18,34,5,7),
('FR-34','Singhpura – Mughalpura','II','Feeder','Mini',3,18,31,5,6),
('FR-35','R.A Bazar – Shalimar Chowk','III','Feeder','Standard',7,18,59,5,12),
('FR-36','Mughalpura – Railway Station','III','Feeder','Standard',7,18,55,5,11),
('FR-37','Babu Sabu – Multan Chungi','III','Feeder','Standard',8,18,62,5,12),
('FR-38','Karim Block – Matam Chowk','III','Feeder','Mini',7,18,56,5,11),
('FR-39','Qayyum Park – Thokar Niaz Baig','III','Feeder','Mini',7,18,58,5,12),
('FR-40','Niazi Hospital – Multan Chungi','III','Feeder','Standard',6,18,51,5,10),
('FR-41','Chamra Mandi – Sabzi Mandi Singhpura','III','Feeder','Mini',4,18,36,5,7),
('FR-42','Mehmood Booti Interchange – Sukh Nehar GT Road','III','Feeder','Mini',3,18,30,5,6),
('FR-43','Boghiwal Interchange – Shalimar Chowk','III','Feeder','Standard',5,18,42,5,9),
('FR-44','Shadbagh Underpass – Chamra Mandi','III','Feeder','Mini',4,18,39,5,8),
('FR-45','Shalimar Chowk – Taj Bagh Pull Canal Road','III','Feeder','Standard',6,18,47,5,9),
('FR-46','Ring Road – Shalimar Chowk','III','Feeder','Mini',3,18,33,5,7),
('FR-47','Faiz Ahmad Faiz Road – Kalma Chowk','III','Feeder','Standard',11,18,83,5,17),
('FR-48','Shaukat Khanum Hospital – Phattak Mandi','III','Feeder','Mini',11,18,82,5,16),
('FR-49','Kalma Chowk – Khayaban-e-Jinnah Chowk Raiwind Road','III','Feeder','Standard',16,18,114,5,23),
('FR-50','R.A Bazar – Main Market (Jinnah Flyover)','III','Feeder','Standard',8,18,65,5,13),
('FR-51','Chungi Amar Sidhu – Bhatta Chowk','III','Feeder','Mini',13,18,94,5,19),
('FR-52','Chungi Amar Sidhu – Kahna Kacha/Defence Road','III','Feeder','Mini',8,18,62,5,13),
('FR-53','Babu Sabu – MAO College','IV','Feeder','Mini',6,18,48,5,10),
('FR-54','Bobatian Chowk – Gajjumata','IV','Feeder','Standard',13,18,99,5,21),
('FR-55','Dar-ul-Shifa Chowk – Khokhar Chowk','IV','Feeder','Mini',11,18,81,5,16),
('FR-56','Marian Stop – Ittefaq Hospital','IV','Feeder','Mini',5,18,42,5,9),
('FR-57','Bagrian – Arfa Karim Tower','IV','Feeder','Standard',9,18,68,5,14),
('FR-58','General Hospital – Ghazi Chowk','IV','Feeder','Mini',5,18,43,5,9),
('FR-59','Kacha Jail Road Phatak – Aashiana Housing Scheme','IV','Feeder','Standard',7,18,56,5,11),
('FR-60','Qaddafi Stadium Metro – Chenab Block Park','IV','Feeder','Mini',4,18,38,5,8),
('FR-61','Pak Arab Housing Scheme – Chungi Amar Sidhu','IV','Feeder','Standard',3,18,33,5,7),
('FR-62','Ring Road – Bhatti Chowk','IV','Feeder','Mini',3,18,27,5,7),
('FR-63','Sharif Park (Ichra Metro) – Bhatti Chowk','IV','Feeder','Mini',7,18,59,5,12),
('FR-64','Dharampura – Bhatti Chowk','IV','Feeder','Mini',7,18,54,5,12),
('FR-65','Saddar Bazar – Sherpao Bridge','IV','Feeder','Mini',9,18,71,5,14),
('FR-66','R.A Bazar – Dharampura','IV','Feeder','Standard',8,18,63,5,13),
('FR-67','Valencia – Depot Chowk','IV','Feeder','Mini',7,18,54,5,12),
('FR-68','Model Town Outer Circle Road','IV','Feeder','Mini',8,18,63,5,13),
('FR-69','7-Up Stop – Faisal Ghuman Shaheed Chowk','IV','Feeder','Standard',5,18,45,5,9),
('FR-70','Girja Chowk – Defence Morr','IV','Feeder','Mini',5,18,42,5,9),
('FR-71','Doctor Hospital – Expo Center','V','Feeder','Mini',5,18,42,5,9),
('FR-72','Depot Chowk – Rehmat Chowk Abaseen Avenue','V','Feeder','Standard',7,18,55,5,11),
('FR-73','R.A Bazar – Main Market (Shami Road)','V','Feeder','Mini',6,18,53,5,11),
('FR-74','R.A Bazar – Main Market (MM Alam Road)','V','Feeder','Standard',7,18,54,5,11),
('FR-75','7-Up Stop – Mall/Canal Road Underpass','V','Feeder','Mini',6,18,50,5,10),
('FR-76','R.A Bazar – Airport (Bedian Road)','V','Feeder','Standard',7,18,59,5,12),
('FR-77','R.A Bazar – Bedian Interchange','V','Feeder','Standard',10,18,78,5,16),
('FR-78','Jail-Canal Road Underpass – Airport','V','Feeder','Mini',12,18,91,5,18),
('FR-79','Kacha Ferozpur Road – Bhekewal Morr','V','Feeder','Mini',5,18,42,5,8),
('FR-80','BRB Canal – Mughalpura','V','Feeder','Standard',12,18,87,5,18),
('FR-81','Rehmat Chowk – Ali Akbar Road','V','Feeder','Standard',5,18,41,5,8),
('FR-82','Gol Bagh – Lari Adda','V','Feeder','Mini',3,18,32,5,6),
('FR-83','Band Road Shahdara – Lari Adda','V','Feeder','Mini',6,18,48,5,10),
('FR-84','Bagrian Pind – Model Town Link Road','V','Feeder','Mini',8,18,63,5,14),
('FR-85','GPO – Lari Adda','V','Feeder','Mini',4,18,38,5,8),
('FR-86','7-Up Stop – Main Market','V','Feeder','Standard',4,18,37,5,7),
('FR-87','Shadbagh Underpass – Boghiwal Road','V','Feeder','Standard',4,18,36,5,7),
('FR-88','Lalpull – Zarar Shaheed Road','V','Feeder','Standard',5,18,41,5,9),
('FR-89','Al-Hamra Art Council – Railway Station','V','Feeder','Standard',4,18,39,5,8),
('FR-90','Ghazi Chowk – Fortress Stadium','V','Feeder','Mini',7,18,54,5,11),
('FR-91','Doctor Hospital – Ameer Chowk','V','Feeder','Standard',8,18,64,5,14),
('EX-92','R.A Bazar – Thokar Niaz Baig (Peco Road)','VI','Express','Standard',20,25,107,5,21),
('EX-93','Lari Adda – Thokar Niaz Baig (Band Road)','VI','Express','Standard',22,25,114,5,23),
('EX-94','Thokar Niaz Baig – Lari Adda (Motorway/Ring Road)','VI','Express','Standard',24,25,126,5,25),
('EX-95','R.A Bazar – Bhatti Chowk (Saddar/Mall Road)','VI','Express','Standard',15,25,84,5,17),
('EX-96','R.A Bazar – Bhatti Chowk (Shami Road/Mall Road)','VI','Express','Standard',13,25,74,5,15),
('EX-97','Thokar Niaz Baig – G.T Road/Ring Road Intersection','VI','Express','Standard',27,25,138,5,28),
('EX-98','Lari Adda – Airport (Ring Road)','VI','Express','Standard',26,25,137,5,27),
('EX-99','Civil Secretariat – Valencia','VI','Express','Standard',24,25,127,5,25),
('EX-100','BRB Canal – Thokar Niaz Baig (Canal Bank Road)','VI','Express','Standard',29,25,149,5,30),
('EX-101','R.A Bazar – Thokar Niaz Baig (Kalma Chowk/Canal)','VI','Express','Standard',18,25,94,5,19),
('EX-102','Lari Adda – Airport (Railway Station/Allama Iqbal Road)','VI','Express','Standard',16,25,85,5,17),
('EX-103','R.A Bazar – Scheme Morr','VI','Express','Standard',11,25,64,5,13),
('EX-104','R.A Bazar – Depot Chowk','VI','Express','Standard',13,25,73,5,15),
('PR-105','Mohlanwal – Thokar Niaz Baig','VII','Periphery','Standard',11,25,64,5,13),
('PR-106','Kala Shah Kaku – Shahdara Lari Adda','VII','Periphery','Standard',10,25,58,5,12),
('PR-107','Kahna Purana – Gajjumata','VII','Periphery','Standard',5,25,34,5,7),
('PR-108','M2 Interchange – Shahdara','VII','Periphery','Standard',8,25,49,5,10),
('PR-109','Goal – Shahdara','VII','Periphery','Standard',15,25,81,5,16),
('PR-110','Wagha – Ring Road/G.T Road Interchange','VII','Periphery','Standard',12,25,69,5,14),
('PR-111','Airport – Barki','VII','Periphery','Standard',14,25,79,5,16),
('PR-112','Ring Road/Bedian Interchange – Ahmad Colony','VII','Periphery','Standard',8,25,48,5,10),
('PR-113','Fazal Town – Shahdara','VII','Periphery','Standard',10,25,59,5,12),
('PR-114','Khayaban-e-Jinnah – Lake City','VII','Periphery','Standard',7,25,44,5,9),
('PR-115','Kot Abdul Malik – Bhatti Chowk','VII','Periphery','Standard',11,25,63,5,13),
('SB-116','Lari Adda – Jamal Pur','VIII','Suburban','Standard',28,40,94,15,6),
('SB-117','Lari Adda – Kasur','VIII','Suburban','Standard',56,40,179,15,12),
('SB-118','Lari Adda – Sharaqpur Shareef','VIII','Suburban','Standard',32,40,107,15,7),
('SB-119','Lari Adda – Sheikhupura','VIII','Suburban','Standard',35,40,116,15,8),
('SB-120','Railway Station – Raiwind','VIII','Suburban','Standard',43,40,138,15,9),
('SB-121','Lari Adda – Maraka','VIII','Suburban','Standard',30,40,101,15,7),
('SB-122','Lari Adda – Muridke','VIII','Suburban','Standard',35,40,114,15,8);
