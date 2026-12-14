-- Только для учебной БД. Все сведения вымышлены.
BEGIN;
SET LOCAL search_path=scrap,public;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;
-- Демонстрационные пароли известны: не использовать в рабочем окружении.
-- Spring Security BCryptPasswordEncoder совместим с bcrypt ($2a$).
INSERT INTO users(role_id,username,password_hash,full_name)
SELECT id, CASE code WHEN 'administrator' THEN 'admin' ELSE code END,
  public.crypt('ScrapDemo!2026',public.gen_salt('bf',10)),name FROM roles;
INSERT INTO clients(name,phone,email,address) VALUES
 ('ООО «Демо Север»','+7 000 000-00-01','north@example.test','Новосибирск, учебный адрес 1'),
 ('ООО «Демо Транс»','+7 000 000-00-02','trans@example.test','Омск, учебный адрес 2');
INSERT INTO locations(city,address) VALUES ('Новосибирск','Учебный склад А'),('Омск','Учебный склад Б'),('Томск','Учебный склад В');
INSERT INTO routes(name,origin_id,destination_id,distance_km)
SELECT 'Новосибирск — Омск',a.id,b.id,650 FROM locations a,locations b WHERE a.city='Новосибирск' AND b.city='Омск';
INSERT INTO routes(name,origin_id,destination_id,distance_km)
SELECT 'Новосибирск — Томск',a.id,b.id,270 FROM locations a,locations b WHERE a.city='Новосибирск' AND b.city='Томск';
INSERT INTO trucks(make,model,registration_number,vin,manufacture_year,mileage_km) VALUES
 ('КамАЗ','54901','ДЕМО-001','XTC00000000000001',2022,150000),
 ('Scania','R450','ДЕМО-002','YS200000000000002',2021,240000);
INSERT INTO trailers(type_id,make,model,registration_number,capacity_kg,capacity_m3,inner_length_m,inner_width_m,inner_height_m)
SELECT id,'Демо','Тент 92','ПП-ДЕМО-001',20000,92,13.6,2.45,2.75 FROM trailer_types WHERE name='Тентованный';
INSERT INTO trailers(type_id,make,model,registration_number,capacity_kg,capacity_m3,inner_length_m,inner_width_m,inner_height_m)
SELECT id,'Демо','Реф 82','ПП-ДЕМО-002',18000,82,13.3,2.45,2.6 FROM trailer_types WHERE name='Рефрижератор';
INSERT INTO drivers(full_name,phone,experience_since) VALUES ('Демо Водитель Один','+7 000 000-00-03',current_date-2000),('Демо Водитель Два','+7 000 000-00-04',current_date-1500);
INSERT INTO driver_licenses(driver_id,license_number,category,issued_on,expires_on)
SELECT id,'DEMO-'||id,'CE',current_date-365,current_date+3650 FROM drivers;
DO $$ DECLARE base_time timestamptz:=date_trunc('day',now()); cid bigint; oid bigint; cat bigint; BEGIN
 SELECT id INTO cid FROM clients WHERE name='ООО «Демо Север»';
 SELECT id INTO cat FROM cargo_categories WHERE name='Генеральный груз';
 CALL create_order('SCRAP-0001',cid,85000,base_time,base_time+interval '4 days','Учебный рейс');
 SELECT id INTO oid FROM orders WHERE order_number='SCRAP-0001';
 INSERT INTO cargo(order_id,category_id,name,mass_kg,volume_m3,length_m,width_m,height_m) VALUES(oid,cat,'Паллеты с грузом',8000,35,1.2,0.8,1.5);
 CALL assign_shipment(oid,(SELECT id FROM routes WHERE name='Новосибирск — Омск'),(SELECT min(id) FROM drivers),
 (SELECT id FROM trucks WHERE registration_number='ДЕМО-001'),(SELECT id FROM trailers WHERE registration_number='ПП-ДЕМО-001'),base_time,base_time+interval '1 day');
 INSERT INTO payments(order_id,amount_rub,method) VALUES(oid,35000,'bank_transfer');
 INSERT INTO expenses(shipment_id,category_id,amount_rub) SELECT s.id,c.id,12000 FROM shipments s,expense_categories c WHERE s.order_id=oid AND c.name='Топливо';
 CALL create_order('SCRAP-0002',cid,55000,base_time,base_time+interval '5 days','Ожидает назначения');
 SELECT id INTO oid FROM orders WHERE order_number='SCRAP-0002';
 INSERT INTO cargo(order_id,category_id,name,mass_kg,volume_m3) VALUES(oid,cat,'Упакованное оборудование',4000,15);
END $$;
COMMIT;
