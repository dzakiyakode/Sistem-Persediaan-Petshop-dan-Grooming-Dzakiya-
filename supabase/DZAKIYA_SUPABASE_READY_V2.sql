-- DZAKIYA SUPABASE - VERSION 2
-- Paste entire file in Supabase SQL Editor and press Run.
-- No authentication/login and no ON CONFLICT clause are required.

create extension if not exists pgcrypto;

alter table public.customers add column if not exists address text;
alter table public.customers add column if not exists notes text;
alter table public.customers add column if not exists active boolean not null default true;
alter table public.customers add column if not exists updated_at timestamptz not null default now();

alter table public.items add column if not exists sku text;
alter table public.items add column if not exists barcode text;
alter table public.items add column if not exists brand text;
alter table public.items add column if not exists description text;
alter table public.items add column if not exists cost_price numeric(12,2) not null default 0;
alter table public.items add column if not exists unit text not null default 'pcs';
alter table public.items add column if not exists supplier_id uuid;
alter table public.items add column if not exists expiry_date date;
alter table public.items add column if not exists active boolean not null default true;
alter table public.items add column if not exists duration_minutes integer not null default 0;
alter table public.items add column if not exists updated_at timestamptz not null default now();

alter table public.transactions add column if not exists invoice_number text;
alter table public.transactions add column if not exists subtotal numeric(14,2) not null default 0;
alter table public.transactions add column if not exists discount numeric(14,2) not null default 0;
alter table public.transactions add column if not exists paid_amount numeric(14,2) not null default 0;
alter table public.transactions add column if not exists change_amount numeric(14,2) not null default 0;
alter table public.transactions add column if not exists payment_status text not null default 'paid';
alter table public.transactions add column if not exists payment_method text not null default 'cash';
alter table public.transactions add column if not exists notes text;
alter table public.transactions add column if not exists status text not null default 'posted';
alter table public.transactions add column if not exists updated_at timestamptz not null default now();

create table if not exists public.suppliers (
  id uuid primary key default gen_random_uuid(), code text unique, name text not null,
  contact_name text, phone text, email text, address text, notes text, active boolean not null default true,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.pets (
  id uuid primary key default gen_random_uuid(), customer_id uuid not null references public.customers(id) on delete restrict,
  name text not null, species text, breed text, sex text, birth_date date, weight_kg numeric(8,2),
  allergies text, special_notes text, photo_url text, active boolean not null default true,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.purchases (
  id uuid primary key default gen_random_uuid(), purchase_number text not null unique,
  supplier_id uuid not null references public.suppliers(id), purchase_date timestamptz not null default now(),
  subtotal numeric(14,2) not null default 0, discount numeric(14,2) not null default 0,
  additional_cost numeric(14,2) not null default 0, total numeric(14,2) not null default 0,
  payment_status text not null default 'unpaid', payment_method text, notes text,
  status text not null default 'posted', created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.purchase_items (
  id uuid primary key default gen_random_uuid(), purchase_id uuid not null references public.purchases(id) on delete restrict,
  item_id uuid not null references public.items(id), quantity integer not null check(quantity > 0),
  unit_cost numeric(12,2) not null check(unit_cost >= 0), discount numeric(12,2) not null default 0,
  line_total numeric(14,2) not null check(line_total >= 0)
);

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(), transaction_type text not null,
  transaction_id uuid not null, amount numeric(14,2) not null default 0,
  method text not null default 'cash', reference text, paid_at timestamptz not null default now(),
  notes text, created_at timestamptz not null default now()
);

create table if not exists public.stock_movements (
  id uuid primary key default gen_random_uuid(), item_id uuid not null references public.items(id),
  movement_type text not null, reference_type text, reference_id uuid,
  quantity_in integer not null default 0, quantity_out integer not null default 0,
  balance_after integer not null default 0, notes text, created_at timestamptz not null default now()
);

create table if not exists public.stock_adjustments (
  id uuid primary key default gen_random_uuid(), adjustment_number text not null unique,
  item_id uuid not null references public.items(id), previous_stock integer not null,
  actual_stock integer not null, difference integer not null, reason text not null,
  adjusted_at timestamptz not null default now(), created_at timestamptz not null default now()
);

create table if not exists public.sales_returns (
  id uuid primary key default gen_random_uuid(), return_number text not null unique,
  sale_id uuid not null references public.transactions(id), return_date timestamptz not null default now(),
  reason text, refund_amount numeric(14,2) not null default 0, restock boolean not null default true,
  status text not null default 'posted', notes text, created_at timestamptz not null default now()
);

create table if not exists public.sales_return_items (
  id uuid primary key default gen_random_uuid(), return_id uuid not null references public.sales_returns(id) on delete restrict,
  sale_detail_id uuid not null references public.transaction_details(id), item_id uuid not null references public.items(id),
  quantity integer not null check(quantity > 0), unit_price numeric(12,2) not null,
  line_total numeric(14,2) not null
);

create table if not exists public.purchase_returns (
  id uuid primary key default gen_random_uuid(), return_number text not null unique,
  purchase_id uuid not null references public.purchases(id), return_date timestamptz not null default now(),
  reason text, refund_or_debit text not null default 'decrease_debt', amount numeric(14,2) not null default 0,
  status text not null default 'posted', notes text, created_at timestamptz not null default now()
);

create table if not exists public.purchase_return_items (
  id uuid primary key default gen_random_uuid(), return_id uuid not null references public.purchase_returns(id) on delete restrict,
  purchase_item_id uuid not null references public.purchase_items(id), item_id uuid not null references public.items(id),
  quantity integer not null check(quantity > 0), unit_cost numeric(12,2) not null,
  line_total numeric(14,2) not null
);

create table if not exists public.bookings (
  id uuid primary key default gen_random_uuid(), booking_number text not null unique,
  customer_id uuid not null references public.customers(id), pet_id uuid references public.pets(id),
  item_id uuid not null references public.items(id), booking_at timestamptz not null,
  estimated_minutes integer not null default 60, price numeric(12,2) not null default 0,
  status text not null default 'waiting', notes text, sale_id uuid references public.transactions(id),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.grooming_records (
  id uuid primary key default gen_random_uuid(), booking_id uuid not null unique references public.bookings(id),
  pet_id uuid references public.pets(id), customer_id uuid not null references public.customers(id),
  item_id uuid not null references public.items(id), weight_kg numeric(8,2), condition_notes text,
  completed_at timestamptz, consumables jsonb not null default '[]'::jsonb,
  sale_id uuid references public.transactions(id), created_at timestamptz not null default now()
);

create table if not exists public.expenses (
  id uuid primary key default gen_random_uuid(), expense_number text not null unique,
  expense_date timestamptz not null default now(), category text not null, description text not null,
  amount numeric(14,2) not null check(amount >= 0), payment_method text not null default 'cash',
  receipt_url text, notes text, status text not null default 'posted',
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table if not exists public.accounts (
  id uuid primary key default gen_random_uuid(), code text not null unique, name text not null,
  category text not null, normal_balance text not null, active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.journal_entries (
  id uuid primary key default gen_random_uuid(), journal_number text not null unique,
  entry_date timestamptz not null default now(), reference_type text, reference_id uuid,
  description text, posted boolean not null default true, created_at timestamptz not null default now()
);

create table if not exists public.journal_entry_lines (
  id uuid primary key default gen_random_uuid(), journal_entry_id uuid not null references public.journal_entries(id) on delete cascade,
  account_id uuid not null references public.accounts(id), debit numeric(14,2) not null default 0,
  credit numeric(14,2) not null default 0, description text
);

create table if not exists public.settings (
  key text primary key, value jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create or replace function public.next_document_number(p_prefix text)
returns text language plpgsql security definer set search_path=public as $$
begin
  return p_prefix || '-' || to_char(now(),'YYYYMMDD') || '-' || lpad((floor(random()*900000)+100000)::text,6,'0');
end;
$$;

create or replace function public.create_supplier(p_name text,p_contact_name text default null,p_phone text default null,p_email text default null,p_address text default null,p_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid;
begin
  if nullif(trim(p_name),'') is null then raise exception 'Nama supplier wajib diisi'; end if;
  insert into public.suppliers(code,name,contact_name,phone,email,address,notes,active)
  values('SUP-' || lpad(floor(random()*1000000)::text,6,'0'),trim(p_name),p_contact_name,p_phone,p_email,p_address,p_notes,true)
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.create_pet(p_customer_id uuid,p_name text,p_species text default null,p_breed text default null,p_sex text default null,p_birth_date date default null,p_weight_kg numeric default null,p_allergies text default null,p_special_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid;
begin
  if p_customer_id is null or nullif(trim(p_name),'') is null then raise exception 'Pemilik dan nama hewan wajib diisi'; end if;
  insert into public.pets(customer_id,name,species,breed,sex,birth_date,weight_kg,allergies,special_notes,active)
  values(p_customer_id,trim(p_name),p_species,p_breed,p_sex,p_birth_date,p_weight_kg,p_allergies,p_special_notes,true)
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.create_booking(p_customer_id uuid,p_pet_id uuid,p_item_id uuid,p_booking_at timestamptz,p_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_item public.items%rowtype;
begin
  select * into v_item from public.items where id=p_item_id and type='service' and active=true;
  if not found then raise exception 'Layanan grooming tidak ditemukan'; end if;
  insert into public.bookings(booking_number,customer_id,pet_id,item_id,booking_at,estimated_minutes,price,status,notes)
  values(public.next_document_number('BOOK'),p_customer_id,p_pet_id,p_item_id,p_booking_at,v_item.duration_minutes,v_item.price,'waiting',p_notes)
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.record_expense(p_category text,p_description text,p_amount numeric,p_method text default 'cash',p_notes text default null,p_receipt_url text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid;
begin
  if nullif(trim(p_description),'') is null or p_amount<=0 then raise exception 'Pengeluaran tidak valid'; end if;
  insert into public.expenses(expense_number,category,description,amount,payment_method,receipt_url,notes,status)
  values(public.next_document_number('EXP'),p_category,p_description,p_amount,p_method,p_receipt_url,p_notes,'posted')
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.create_purchase(p_supplier_id uuid,p_items jsonb,p_discount numeric default 0,p_additional_cost numeric default 0,p_paid numeric default 0,p_method text default 'cash',p_notes text default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_number text; v_line jsonb; v_item public.items%rowtype;
declare v_qty integer; v_cost numeric; v_subtotal numeric:=0; v_total numeric;
begin
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Item pembelian wajib diisi'; end if;
  v_number:=public.next_document_number('PUR');
  insert into public.purchases(purchase_number,supplier_id,discount,additional_cost,payment_method,notes,status)
  values(v_number,p_supplier_id,p_discount,p_additional_cost,p_method,p_notes,'posted') returning id into v_id;

  for v_line in select value from jsonb_array_elements(p_items)
  loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0);
    v_cost:=coalesce((v_line->>'unit_cost')::numeric,0);
    if v_qty<1 or v_cost<0 then raise exception 'Rincian pembelian tidak valid'; end if;
    select * into v_item from public.items where id=(v_line->>'item_id')::uuid;
    if not found or v_item.type<>'product' then raise exception 'Produk pembelian tidak ditemukan'; end if;
    insert into public.purchase_items(purchase_id,item_id,quantity,unit_cost,line_total)
    values(v_id,v_item.id,v_qty,v_cost,v_qty*v_cost);
    v_subtotal:=v_subtotal+(v_qty*v_cost);
    update public.items set stock=stock+v_qty,cost_price=v_cost,updated_at=now() where id=v_item.id;
    insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,balance_after,notes)
    values(v_item.id,'purchase','purchase',v_id,v_qty,(select stock from public.items where id=v_item.id),'Pembelian '||v_number);
  end loop;

  v_total:=greatest(v_subtotal-p_discount+p_additional_cost,0);
  if p_paid>v_total then raise exception 'Pembayaran melebihi total pembelian'; end if;
  update public.purchases set subtotal=v_subtotal,total=v_total,payment_status=case when p_paid>=v_total then 'paid' when p_paid>0 then 'partial' else 'unpaid' end,updated_at=now() where id=v_id;
  return jsonb_build_object('id',v_id,'purchase_number',v_number,'total',v_total);
end;
$$;

-- Simple seed suppliers
insert into public.suppliers(code,name,contact_name,phone,email,address,notes,active)
select 'SUP-001','PT Makanan Pawindo','Deni','021-5551001','deni@pawindo.example','Jl. Raya Hewan 10, Jakarta','Pemasok makanan',true
where not exists (select 1 from public.suppliers where code='SUP-001');
insert into public.suppliers(code,name,contact_name,phone,email,address,notes,active)
select 'SUP-002','CV Bersih Kucing','Maya','021-5551002','maya@bersih.example','Jl. Kebersihan 23, Bandung','Pemasok kebersihan',true
where not exists (select 1 from public.suppliers where code='SUP-002');
insert into public.suppliers(code,name,contact_name,phone,email,address,notes,active)
select 'SUP-003','Grooming Tools Indonesia','Rudi','021-5551003','rudi@groomtools.example','Jl. Perawatan 8, Bekasi','Pemasok alat grooming',true
where not exists (select 1 from public.suppliers where code='SUP-003');

-- Simple seed products and services
insert into public.items(name,type,category,brand,description,sku,barcode,price,cost_price,stock,low_stock_threshold,unit,expiry_date,duration_minutes,active)
select 'Snack Kucing Salmon','product','Makanan','Pawindo','Snack kucing rasa salmon','SKU-SNACK-001','899100001001',25000,18000,24,6,'pcs',current_date+180,0,true
where not exists (select 1 from public.items where sku='SKU-SNACK-001');
insert into public.items(name,type,category,brand,description,sku,barcode,price,cost_price,stock,low_stock_threshold,unit,expiry_date,duration_minutes,active)
select 'Shampoo Grooming Sensitif','product','Perawatan','GroomTools','Shampoo kulit sensitif','SKU-SHAMPOO-001','899100001002',45000,30000,8,3,'botol',current_date+365,0,true
where not exists (select 1 from public.items where sku='SKU-SHAMPOO-001');
insert into public.items(name,type,category,brand,description,sku,price,cost_price,stock,low_stock_threshold,unit,duration_minutes,active)
select 'Grooming Kucing Kecil','service','Grooming','Dzakiya','Mandi, kering, sikat, dan potong kuku','SRV-GRM-001',95000,0,0,0,'layanan',60,true
where not exists (select 1 from public.items where sku='SRV-GRM-001');
insert into public.items(name,type,category,brand,description,sku,price,cost_price,stock,low_stock_threshold,unit,duration_minutes,active)
select 'Potong Bulu & Styling','service','Grooming','Dzakiya','Potong bulu sesuai permintaan','SRV-GRM-002',150000,0,0,0,'layanan',90,true
where not exists (select 1 from public.items where sku='SRV-GRM-002');

-- Simple seed customers
insert into public.customers(name,phone,address,notes,active)
select 'Salsabila','081234567801','Jl. Mawar 12, Jakarta','Pelanggan grooming rutin',true
where not exists (select 1 from public.customers where phone='081234567801');
insert into public.customers(name,phone,address,notes,active)
select 'Andi Pratama','081234567802','Jl. Melati 5, Bekasi','Pemilik kucing Persia',true
where not exists (select 1 from public.customers where phone='081234567802');

-- Simple seed pets
insert into public.pets(customer_id,name,species,breed,sex,birth_date,weight_kg,allergies,special_notes,active)
select c.id,'Milo','Kucing','Domestic Short Hair','Jantan',current_date-730,c_weight_kg,'Tidak ada','Takut pengering',true
from public.customers c cross join (select 4.2::numeric as c_weight_kg) w
where c.phone='081234567801'
and not exists (select 1 from public.pets p where p.customer_id=c.id and p.name='Milo');

-- Simple seed second pet
insert into public.pets(customer_id,name,species,breed,sex,birth_date,weight_kg,allergies,special_notes,active)
select c.id,'Luna','Kucing','Persia','Betina',current_date-480,3.8,'Parfum kuat','Bulu mudah kusut',true
from public.customers c
where c.phone='081234567802'
and not exists (select 1 from public.pets p where p.customer_id=c.id and p.name='Luna');

-- Simple purchase
insert into public.purchases(purchase_number,supplier_id,purchase_date,subtotal,discount,additional_cost,total,payment_status,payment_method,notes,status)
select 'PUR-DEMO-001',s.id,now()-interval '3 days',36000,3000,5000,38000,'paid','transfer','Pembelian contoh','posted'
from public.suppliers s where s.code='SUP-001'
and not exists (select 1 from public.purchases p where p.purchase_number='PUR-DEMO-001');

insert into public.purchase_items(purchase_id,item_id,quantity,unit_cost,discount,line_total)
select pu.id,i.id,2,i.cost_price,0,2*i.cost_price
from public.purchases pu join public.items i on i.sku='SKU-SNACK-001'
where pu.purchase_number='PUR-DEMO-001'
and not exists (select 1 from public.purchase_items pi where pi.purchase_id=pu.id and pi.item_id=i.id);

insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,quantity_out,balance_after,notes)
select i.id,'purchase','purchase',pu.id,2,0,i.stock,'Pembelian contoh SUP-001'
from public.items i join public.purchases pu on pu.purchase_number='PUR-DEMO-001'
where i.sku='SKU-SNACK-001'
and not exists (select 1 from public.stock_movements sm where sm.reference_type='purchase' and sm.reference_id=pu.id);

-- Simple bookings
insert into public.bookings(booking_number,customer_id,pet_id,item_id,booking_at,estimated_minutes,price,status,notes)
select 'BOOK-DEMO-001',c.id,p.id,i.id,now()+interval '1 day',60,95000,'confirmed','Booking contoh mandi dan grooming'
from public.customers c join public.pets p on p.customer_id=c.id and p.name='Milo'
join public.items i on i.sku='SRV-GRM-001' where c.phone='081234567801'
and not exists (select 1 from public.bookings b where b.booking_number='BOOK-DEMO-001');

insert into public.bookings(booking_number,customer_id,pet_id,item_id,booking_at,estimated_minutes,price,status,notes)
select 'BOOK-DEMO-002',c.id,p.id,i.id,now()+interval '2 days',90,150000,'waiting','Booking contoh potong bulu'
from public.customers c join public.pets p on p.customer_id=c.id and p.name='Luna'
join public.items i on i.sku='SRV-GRM-002' where c.phone='081234567802'
and not exists (select 1 from public.bookings b where b.booking_number='BOOK-DEMO-002');

-- Simple expenses
insert into public.expenses(expense_number,expense_date,category,description,amount,payment_method,notes,status)
select 'EXP-DEMO-001',now()-interval '2 days','Listrik','Pembayaran listrik periode contoh',850000,'bank','Tagihan contoh','posted'
where not exists (select 1 from public.expenses where expense_number='EXP-DEMO-001');
insert into public.expenses(expense_number,expense_date,category,description,amount,payment_method,notes,status)
select 'EXP-DEMO-002',now()-interval '1 day','Perlengkapan','Pembelian kain lap dan tissue',125000,'cash','Pembelian operasional','posted'
where not exists (select 1 from public.expenses where expense_number='EXP-DEMO-002');

-- Simple seed settings
insert into public.settings(key,value)
select 'business',jsonb_build_object('name','Dzakiya Petshop & Grooming','address','Jl. Contoh Petshop No. 1','phone','0812-0000-0000','email','hello@dzakiya.example')
where not exists (select 1 from public.settings where key='business');

-- Enable direct public access
alter table public.customers disable row level security;
alter table public.items disable row level security;
alter table public.transactions disable row level security;
alter table public.transaction_details disable row level security;
alter table public.suppliers disable row level security;
alter table public.pets disable row level security;
alter table public.purchases disable row level security;
alter table public.purchase_items disable row level security;
alter table public.payments disable row level security;
alter table public.stock_movements disable row level security;
alter table public.stock_adjustments disable row level security;
alter table public.sales_returns disable row level security;
alter table public.sales_return_items disable row level security;
alter table public.purchase_returns disable row level security;
alter table public.purchase_return_items disable row level security;
alter table public.bookings disable row level security;
alter table public.grooming_records disable row level security;
alter table public.expenses disable row level security;
alter table public.accounts disable row level security;
alter table public.journal_entries disable row level security;
alter table public.journal_entry_lines disable row level security;
alter table public.settings disable row level security;

grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on all tables in schema public to anon, authenticated;
grant usage, select on all sequences in schema public to anon, authenticated;
grant execute on function public.next_document_number(text) to anon, authenticated;
grant execute on function public.create_supplier(text,text,text,text,text,text) to anon, authenticated;
grant execute on function public.create_pet(uuid,text,text,text,text,date,numeric,text,text) to anon, authenticated;
grant execute on function public.create_booking(uuid,uuid,uuid,timestamptz,text) to anon, authenticated;
grant execute on function public.record_expense(text,text,numeric,text,text,text) to anon, authenticated;
grant execute on function public.create_purchase(uuid,jsonb,numeric,numeric,numeric,text,text) to anon, authenticated;
