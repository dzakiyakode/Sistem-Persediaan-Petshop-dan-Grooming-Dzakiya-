-- Simple seed data for every upgraded Dzakiya module.
-- Safe to run multiple times.

-- Suppliers
insert into public.suppliers(code,name,contact_name,phone,email,address,notes,active)
values
('SUP-001','PT Makanan Pawindo','Deni','021-5551001','deni@pawindo.example','Jl. Raya Hewan 10, Jakarta','Pemasok makanan kering dan makanan basah',true),
('SUP-002','CV Bersih Kucing','Maya','021-5551002','maya@bersih.example','Jl. Kebersihan 23, Bandung','Pemasok pasir, tisu, dan perlengkapan kebersihan',true),
('SUP-003','Grooming Tools Indonesia','Rudi','021-5551003','rudi@groomtools.example','Jl. Perawatan 8, Bekasi','Pemasok alat grooming dan perlengkapan salon',true)
on conflict(code) do update set name=excluded.name,contact_name=excluded.contact_name,phone=excluded.phone,email=excluded.email,address=excluded.address,notes=excluded.notes,active=excluded.active;

-- Link existing/new products to suppliers
update public.items set supplier_id=(select id from public.suppliers where code='SUP-001')
where type='product' and lower(category) in ('makanan','hewan');
update public.items set supplier_id=(select id from public.suppliers where code='SUP-002')
where type='product' and lower(category) in ('kebersihan','aksesori');

-- Create missing simple products for inventory examples
insert into public.items(name,type,category,brand,description,sku,barcode,price,cost_price,stock,low_stock_threshold,unit,supplier_id,expiry_date,duration_minutes,active)
select 'Snack Kucing Salmon','product','Makanan','Pawindo','Snack kucing rasa salmon','SKU-SNACK-001','899100001001',25000,18000,24,6,'pcs',(select id from public.suppliers where code='SUP-001'),current_date+interval '180 days',0,true
where not exists (select 1 from public.items where sku='SKU-SNACK-001');

insert into public.items(name,type,category,brand,description,sku,barcode,price,cost_price,stock,low_stock_threshold,unit,supplier_id,expiry_date,duration_minutes,active)
select 'Shampoo Grooming Sensitif','product','Perawatan','GroomTools','Shampoo khusus kulit sensitif','SKU-SHAMPOO-001','899100001002',45000,30000,8,3,'botol',(select id from public.suppliers where code='SUP-003'),current_date+interval '365 days',0,true
where not exists (select 1 from public.items where sku='SKU-SHAMPOO-001');

insert into public.items(name,type,category,brand,description,sku,price,cost_price,stock,low_stock_threshold,unit,duration_minutes,active)
select 'Grooming Kucing Kecil','service','Grooming','Dzakiya','Mandi, kering, sikat bulu, dan potong kuku','SRV-GRM-001',95000,0,0,0,'layanan',60,true
where not exists (select 1 from public.items where sku='SRV-GRM-001');

insert into public.items(name,type,category,brand,description,sku,price,cost_price,stock,low_stock_threshold,unit,duration_minutes,active)
select 'Potong Bulu & Styling','service','Grooming','Dzakiya','Potongan bulu sesuai bentuk yang disepakati','SRV-GRM-002',150000,0,0,0,'layanan',90,true
where not exists (select 1 from public.items where sku='SRV-GRM-002');

-- Customers/pets
insert into public.customers(name,phone,address,notes,active)
values
('Salsabila','081234567801','Jl. Mawar 12, Jakarta','Pelanggan grooming rutin',true),
('Andi Pratama','081234567802','Jl. Melati 5, Bekasi','Pemilik kucing Persia',true)
on conflict(phone) do update set name=excluded.name,address=excluded.address,notes=excluded.notes,active=excluded.active;

insert into public.pets(customer_id,name,species,breed,sex,birth_date,weight_kg,allergies,special_notes,active)
select c.id,'Milo','Kucing','Domestic Short Hair','Jantan',current_date-interval '2 years',4.2,'Tidak ada','Suka takut dengan pengering',true
from public.customers c where c.phone='081234567801'
and not exists (select 1 from public.pets p where p.customer_id=c.id and p.name='Milo');

insert into public.pets(customer_id,name,species,breed,sex,birth_date,weight_kg,allergies,special_notes,active)
select c.id,'Luna','Kucing','Persia','Betina',current_date-interval '1 year 4 months',3.8,'Parfum kuat','Bulu mudah kusut',true
from public.customers c where c.phone='081234567802'
and not exists (select 1 from public.pets p where p.customer_id=c.id and p.name='Luna');

-- Purchases and purchase items
insert into public.purchases(purchase_number,supplier_id,purchase_date,subtotal,discount,additional_cost,total,payment_status,payment_method,notes,status)
select 'PUR-DEMO-001',s.id,now()-interval '3 days',53000,3000,5000,55000,'paid','transfer','Pembelian contoh makanan dan perlengkapan','posted'
from public.suppliers s where s.code='SUP-001'
and not exists (select 1 from public.purchases p where p.purchase_number='PUR-DEMO-001');

insert into public.purchase_items(purchase_id,item_id,quantity,unit_cost,discount,line_total)
select pu.id,i.id,2,i.cost_price,3000,2*i.cost_price-3000
from public.purchases pu
join public.items i on i.sku='SKU-SNACK-001'
where pu.purchase_number='PUR-DEMO-001'
and not exists (select 1 from public.purchase_items pi where pi.purchase_id=pu.id and pi.item_id=i.id);

-- Stock movements as simple historical data
insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,quantity_out,balance_after,notes)
select i.id,'purchase','purchase',pu.id,2,0,i.stock,'Pembelian contoh SUP-001'
from public.items i
join public.purchases pu on pu.purchase_number='PUR-DEMO-001'
where i.sku='SKU-SNACK-001'
and not exists (select 1 from public.stock_movements sm where sm.reference_type='purchase' and sm.reference_id=pu.id and sm.item_id=i.id);

-- Booking grooming
insert into public.bookings(booking_number,customer_id,pet_id,item_id,booking_at,estimated_minutes,price,status,notes)
select 'BOOK-DEMO-001',c.id,pet.id,i.id,now()+interval '1 day',60,95000,'confirmed','Booking contoh mandi dan grooming'
from public.customers c
join public.pets pet on pet.customer_id=c.id and pet.name='Milo'
join public.items i on i.sku='SRV-GRM-001'
where c.phone='081234567801'
and not exists (select 1 from public.bookings b where b.booking_number='BOOK-DEMO-001');

insert into public.bookings(booking_number,customer_id,pet_id,item_id,booking_at,estimated_minutes,price,status,notes)
select 'BOOK-DEMO-002',c.id,pet.id,i.id,now()+interval '2 days',90,150000,'waiting','Booking contoh potong bulu'
from public.customers c
join public.pets pet on pet.customer_id=c.id and pet.name='Luna'
join public.items i on i.sku='SRV-GRM-002'
where c.phone='081234567802'
and not exists (select 1 from public.bookings b where b.booking_number='BOOK-DEMO-002');

-- Operational expenses
insert into public.expenses(expense_number,expense_date,category,description,amount,payment_method,notes,status)
values
('EXP-DEMO-001',now()-interval '2 days','Listrik','Pembayaran listrik periode contoh',850000,'bank','Tagihan contoh', 'posted'),
('EXP-DEMO-002',now()-interval '1 day','Perlengkapan','Pembelian kain lap dan tissue',125000,'cash','Pembelian contoh operasional','posted')
on conflict(expense_number) do update set category=excluded.category,description=excluded.description,amount=excluded.amount,payment_method=excluded.payment_method,notes=excluded.notes,status=excluded.status;

-- Sales and purchase returns are left as visible empty examples only when there is no source transaction.
-- This seed does not invent sales-return data that would distort accounting without a valid source sale.

-- Simple settings
insert into public.settings(key,value) values
('business',jsonb_build_object('name','Dzakiya Petshop & Grooming','address','Jl. Contoh Petshop No. 1','phone','0812-0000-0000','email','hello@dzakiya.example')),
('receipt',jsonb_build_object('footer','Terima kasih atas kunjungan Anda','show_logo',true)),
('invoice',jsonb_build_object('sale_prefix','INV','purchase_prefix','PUR','booking_prefix','BOOK','expense_prefix','EXP'))
on conflict(key) do update set value=excluded.value,updated_at=now();

-- A simple stock adjustment example without changing stock unexpectedly.
insert into public.stock_adjustments(adjustment_number,item_id,previous_stock,actual_stock,difference,reason,adjusted_at)
select 'ADJ-DEMO-001',i.id,i.stock,i.stock,0,'Opname contoh: jumlah sesuai fisik',now()-interval '1 day'
from public.items i where i.sku='SKU-SNACK-001'
and not exists (select 1 from public.stock_adjustments sa where sa.adjustment_number='ADJ-DEMO-001');
