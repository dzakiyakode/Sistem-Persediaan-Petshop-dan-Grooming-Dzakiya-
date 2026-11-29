-- DZAKIYA SUPABASE READY
-- Paste this entire file into Supabase Dashboard > SQL Editor > Run.
-- This script is repeatable and does not require Supabase Auth login.

create extension if not exists pgcrypto;

-- Existing tables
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

create unique index if not exists items_sku_unique on public.items(sku) where sku is not null;
create unique index if not exists items_barcode_unique on public.items(barcode) where barcode is not null;
create unique index if not exists transactions_invoice_unique on public.transactions(invoice_number) where invoice_number is not null;

create table if not exists public.suppliers (
  id uuid primary key default gen_random_uuid(), code text unique, name text not null,
  contact_name text, phone text, email text, address text, notes text,
  active boolean not null default true, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

alter table public.items drop constraint if exists items_supplier_id_fkey;
alter table public.items add constraint items_supplier_id_fkey foreign key (supplier_id) references public.suppliers(id);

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
  credit numeric(14,2) not null default 0, description text,
  check ((debit > 0 and credit = 0) or (credit > 0 and debit = 0))
);

create table if not exists public.settings (
  key text primary key, value jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

-- Accounts seed
insert into public.accounts(code,name,category,normal_balance) values
('1001','Kas','asset','debit'),('1002','Bank','asset','debit'),('1101','Persediaan Barang','asset','debit'),
('1201','Piutang Usaha','asset','debit'),('2001','Utang Usaha','liability','credit'),('3001','Modal','equity','credit'),
('4001','Pendapatan Penjualan Produk','revenue','credit'),('4002','Pendapatan Grooming','revenue','credit'),
('4003','Pendapatan Lainnya','revenue','credit'),('4004','Retur Penjualan','revenue','debit'),
('5001','Harga Pokok Penjualan','expense','debit'),('6001','Beban Listrik','expense','debit'),
('6002','Beban Air','expense','debit'),('6003','Beban Gaji','expense','debit'),
('6004','Beban Sewa','expense','debit'),('6005','Beban Operasional Lainnya','expense','debit')
on conflict(code) do update set name=excluded.name,category=excluded.category,normal_balance=excluded.normal_balance;

-- Helper numbering and journal functions
create or replace function public.next_document_number(p_prefix text)
returns text
language plpgsql
security definer
set search_path=public
as $$
declare v_number text;
begin
  v_number := p_prefix || '-' || to_char(now(),'YYYYMMDD') || '-' || lpad((floor(random()*900000)+100000)::text,6,'0');
  return v_number;
end;
$$;

create or replace function public.create_journal_entry(p_reference_type text,p_reference_id uuid,p_description text,p_lines jsonb)
returns uuid
language plpgsql
security definer
set search_path=public
as $$
declare v_entry uuid; v_line jsonb; v_account uuid; v_debit numeric; v_credit numeric;
declare v_total_debit numeric := 0; v_total_credit numeric := 0;
begin
  insert into public.journal_entries(journal_number,reference_type,reference_id,description)
  values(public.next_document_number('JRN'),p_reference_type,p_reference_id,p_description)
  returning id into v_entry;

  for v_line in select value from jsonb_array_elements(p_lines)
  loop
    select id into v_account from public.accounts where code=(v_line->>'account_code');
    if v_account is null then raise exception 'Akun tidak ditemukan: %',(v_line->>'account_code'); end if;
    v_debit := coalesce((v_line->>'debit')::numeric,0);
    v_credit := coalesce((v_line->>'credit')::numeric,0);
    if (v_debit <= 0 and v_credit <= 0) or (v_debit > 0 and v_credit > 0) then raise exception 'Baris jurnal tidak valid'; end if;
    insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
    values(v_entry,v_account,v_debit,v_credit,v_line->>'description');
    v_total_debit := v_total_debit + v_debit;
    v_total_credit := v_total_credit + v_credit;
  end loop;

  if v_total_debit <> v_total_credit then raise exception 'Jurnal tidak balance'; end if;
  return v_entry;
end;
$$;

-- Public CRUD RPC functions
create or replace function public.create_supplier(p_code text,p_name text,p_contact_name text default null,p_phone text default null,p_email text default null,p_address text default null,p_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid;
begin
  if nullif(trim(p_name),'') is null then raise exception 'Nama supplier wajib diisi'; end if;
  insert into public.suppliers(code,name,contact_name,phone,email,address,notes,active)
  values(nullif(trim(p_code),''),trim(p_name),p_contact_name,p_phone,p_email,p_address,p_notes,true)
  on conflict(code) do update set name=excluded.name,contact_name=excluded.contact_name,phone=excluded.phone,email=excluded.email,address=excluded.address,notes=excluded.notes,active=true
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
declare v_id uuid; v_number text; v_item public.items%rowtype;
begin
  select * into v_item from public.items where id=p_item_id and type='service' and active=true;
  if not found then raise exception 'Layanan grooming tidak ditemukan'; end if;
  v_number:=public.next_document_number('BOOK');
  insert into public.bookings(booking_number,customer_id,pet_id,item_id,booking_at,estimated_minutes,price,status,notes)
  values(v_number,p_customer_id,p_pet_id,p_item_id,p_booking_at,v_item.duration_minutes,v_item.price,'waiting',p_notes)
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.record_expense(p_category text,p_description text,p_amount numeric,p_method text default 'cash',p_notes text default null,p_receipt_url text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_number text; v_account text;
begin
  if nullif(trim(p_description),'') is null or p_amount <= 0 then raise exception 'Pengeluaran tidak valid'; end if;
  v_number:=public.next_document_number('EXP');
  insert into public.expenses(expense_number,category,description,amount,payment_method,receipt_url,notes,status)
  values(v_number,p_category,p_description,p_amount,p_method,p_receipt_url,p_notes,'posted') returning id into v_id;

  v_account := case p_category when 'Listrik' then '6001' when 'Air' then '6002' when 'Gaji' then '6003' when 'Sewa' then '6004' else '6005' end;
  perform public.create_journal_entry('expense',v_id,'Pengeluaran '||v_number,jsonb_build_array(
    jsonb_build_object('account_code',v_account,'debit',p_amount,'description',p_description),
    jsonb_build_object('account_code',case p_method when 'bank' then '1002' else '1001' end,'credit',p_amount,'description','Pembayaran pengeluaran')));
  return v_id;
end;
$$;

create or replace function public.create_sale(p_customer_name text,p_customer_phone text,p_kind text,p_items jsonb,p_discount numeric default 0,p_paid numeric default null,p_method text default 'cash',p_notes text default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_customer uuid; v_sale uuid; v_invoice text; v_line jsonb; v_item public.items%rowtype;
declare v_qty integer; v_subtotal numeric:=0; v_total numeric; v_paid numeric; v_cost numeric:=0;
begin
  if nullif(trim(p_customer_name),'') is null then raise exception 'Nama pelanggan wajib diisi'; end if;
  if p_kind not in ('sale','grooming') then raise exception 'Jenis transaksi tidak valid'; end if;
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Item transaksi wajib diisi'; end if;

  if nullif(trim(p_customer_phone),'') is null then
    select id into v_customer from public.customers where lower(name)=lower(trim(p_customer_name)) order by created_at limit 1;
    if v_customer is null then insert into public.customers(name) values(trim(p_customer_name)) returning id into v_customer; end if;
  else
    insert into public.customers(name,phone) values(trim(p_customer_name),trim(p_customer_phone))
    on conflict(phone) do update set name=excluded.name,updated_at=now() returning id into v_customer;
  end if;

  v_invoice:=public.next_document_number(case p_kind when 'grooming' then 'GRM' else 'INV' end);
  insert into public.transactions(customer_id,kind,invoice_number,status) values(v_customer,p_kind,v_invoice,'posted') returning id into v_sale;

  for v_line in select value from jsonb_array_elements(p_items)
  loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0);
    if v_qty<1 then raise exception 'Jumlah item minimal 1'; end if;
    select * into v_item from public.items where id=(v_line->>'itemId')::uuid for update;
    if not found then raise exception 'Produk atau layanan tidak ditemukan'; end if;
    if not v_item.active then raise exception 'Item tidak aktif'; end if;
    if (p_kind='sale' and v_item.type<> 'product') or (p_kind='grooming' and v_item.type<> 'service') then raise exception 'Jenis item tidak sesuai transaksi'; end if;
    if v_item.type='product' and v_item.stock<v_qty then raise exception 'Stok tidak mencukupi'; end if;

    insert into public.transaction_details(transaction_id,item_id,quantity,unit_price,line_total)
    values(v_sale,v_item.id,v_qty,v_item.price,v_item.price*v_qty);
    v_subtotal:=v_subtotal+(v_item.price*v_qty);
    if v_item.type='product' then
      update public.items set stock=stock-v_qty,updated_at=now() where id=v_item.id;
      v_cost:=v_cost+(coalesce(v_item.cost_price,0)*v_qty);
      insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_out,balance_after,notes)
      values(v_item.id,'sale','sale',v_sale,v_qty,(select stock from public.items where id=v_item.id),'Penjualan '||v_invoice);
    end if;
  end loop;

  v_total:=greatest(v_subtotal-coalesce(p_discount,0),0);
  v_paid:=coalesce(p_paid,v_total);
  if v_paid<v_total then raise exception 'Pembayaran tidak boleh kurang dari total'; end if;
  update public.transactions set subtotal=v_subtotal,discount=p_discount,total=v_total,paid_amount=v_paid,change_amount=v_paid-v_total,payment_status='paid',payment_method=p_method,notes=p_notes,updated_at=now() where id=v_sale;
  insert into public.payments(transaction_type,transaction_id,amount,method,reference,notes)
  values('sale',v_sale,v_paid,p_method,v_invoice,p_notes);

  perform public.create_journal_entry('sale',v_sale,'Penjualan '||v_invoice,jsonb_build_array(
    jsonb_build_object('account_code',case p_method when 'bank' then '1002' else '1001' end,'debit',v_paid,'description','Pembayaran penjualan'),
    jsonb_build_object('account_code',case p_kind when 'grooming' then '4002' else '4001' end,'credit',v_total,'description','Pendapatan transaksi')));
  if v_cost>0 then
    perform public.create_journal_entry('sale_cogs',v_sale,'HPP '||v_invoice,jsonb_build_array(
      jsonb_build_object('account_code','5001','debit',v_cost,'description','HPP'),
      jsonb_build_object('account_code','1101','credit',v_cost,'description','Persediaan keluar')));
  end if;
  return jsonb_build_object('id',v_sale,'invoice_number',v_invoice,'total',v_total,'paid',v_paid,'change',v_paid-v_total);
end;
$$;

create or replace function public.create_purchase(p_supplier_id uuid,p_items jsonb,p_discount numeric default 0,p_additional_cost numeric default 0,p_paid numeric default 0,p_method text default 'cash',p_notes text default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_number text; v_line jsonb; v_item public.items%rowtype; v_qty integer; v_cost numeric;
declare v_subtotal numeric:=0; v_total numeric; v_paid numeric:=coalesce(p_paid,0);
begin
  if p_items is null or jsonb_typeof(p_items)<> 'array' or jsonb_array_length(p_items)=0 then raise exception 'Item pembelian wajib diisi'; end if;
  v_number:=public.next_document_number('PUR');
  insert into public.purchases(purchase_number,supplier_id,discount,additional_cost,payment_method,notes,status)
  values(v_number,p_supplier_id,coalesce(p_discount,0),coalesce(p_additional_cost,0),p_method,p_notes,'posted') returning id into v_id;

  for v_line in select value from jsonb_array_elements(p_items)
  loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0);
    v_cost:=coalesce((v_line->>'unit_cost')::numeric,0);
    if v_qty<1 or v_cost<0 then raise exception 'Rincian pembelian tidak valid'; end if;
    select * into v_item from public.items where id=(v_line->>'item_id')::uuid for update;
    if not found or v_item.type<> 'product' then raise exception 'Produk pembelian tidak ditemukan'; end if;

    insert into public.purchase_items(purchase_id,item_id,quantity,unit_cost,line_total)
    values(v_id,v_item.id,v_qty,v_cost,v_qty*v_cost);
    v_subtotal:=v_subtotal+(v_qty*v_cost);
    update public.items set stock=stock+v_qty,cost_price=v_cost,updated_at=now() where id=v_item.id;
    insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,balance_after,notes)
    values(v_item.id,'purchase','purchase',v_id,v_qty,(select stock from public.items where id=v_item.id),'Pembelian '||v_number);
  end loop;

  v_total:=greatest(v_subtotal-coalesce(p_discount,0)+coalesce(p_additional_cost,0),0);
  if v_paid>v_total then raise exception 'Pembayaran melebihi total pembelian'; end if;
  update public.purchases set subtotal=v_subtotal,total=v_total,payment_status=case when v_paid>=v_total then 'paid' when v_paid>0 then 'partial' else 'unpaid' end,updated_at=now() where id=v_id;

  if v_paid>0 then
    insert into public.payments(transaction_type,transaction_id,amount,method,reference,notes)
    values('purchase',v_id,v_paid,p_method,v_number,p_notes);
  end if;

  perform public.create_journal_entry('purchase',v_id,'Pembelian '||v_number,jsonb_build_array(
    jsonb_build_object('account_code','1101','debit',v_total,'description','Persediaan masuk'),
    jsonb_build_object('account_code',case p_method when 'bank' then '1002' else '1001' end,'credit',v_paid,'description','Pembayaran pembelian'),
    jsonb_build_object('account_code','2001','credit',greatest(v_total-v_paid,0),'description','Utang pembelian')));
  return jsonb_build_object('id',v_id,'purchase_number',v_number,'total',v_total,'paid',v_paid);
end;
$$;

create or replace function public.adjust_stock(p_item_id uuid,p_actual_stock integer,p_reason text)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_item public.items%rowtype; v_id uuid; v_number text; v_diff integer;
begin
  if p_actual_stock<0 or nullif(trim(p_reason),'') is null then raise exception 'Stok dan alasan wajib diisi'; end if;
  select * into v_item from public.items where id=p_item_id and type='product' for update;
  if not found then raise exception 'Produk tidak ditemukan'; end if;
  v_diff:=p_actual_stock-v_item.stock;
  v_number:=public.next_document_number('ADJ');
  insert into public.stock_adjustments(adjustment_number,item_id,previous_stock,actual_stock,difference,reason)
  values(v_number,p_item_id,v_item.stock,p_actual_stock,v_diff,p_reason) returning id into v_id;
  update public.items set stock=p_actual_stock,updated_at=now() where id=p_item_id;
  insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,quantity_out,balance_after,notes)
  values(p_item_id,'adjustment','adjustment',v_id,case when v_diff>0 then v_diff else 0 end,case when v_diff<0 then abs(v_diff) else 0 end,p_actual_stock,p_reason);
  return v_id;
end;
$$;

create or replace function public.complete_booking(p_booking_id uuid,p_consumables jsonb default '[]'::jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_booking public.bookings%rowtype; v_sale jsonb; v_record uuid;
begin
  select * into v_booking from public.bookings where id=p_booking_id for update;
  if not found then raise exception 'Booking tidak ditemukan'; end if;
  if v_booking.status='completed' then raise exception 'Booking sudah selesai'; end if;
  if v_booking.status='cancelled' then raise exception 'Booking dibatalkan'; end if;

  select public.create_sale(c.name,c.phone,'grooming',jsonb_build_array(jsonb_build_object('itemId',v_booking.item_id,'quantity',1)),0,coalesce(v_booking.price,0),'cash','Pembayaran booking '||v_booking.booking_number)
  into v_sale
  from public.customers c where c.id=v_booking.customer_id;

  insert into public.grooming_records(booking_id,pet_id,customer_id,item_id,completed_at,consumables,sale_id)
  values(p_booking_id,v_booking.pet_id,v_booking.customer_id,v_booking.item_id,now(),coalesce(p_consumables,'[]'::jsonb),(v_sale->>'id')::uuid)
  returning id into v_record;

  update public.bookings set status='completed',sale_id=(v_sale->>'id')::uuid,updated_at=now() where id=p_booking_id;
  return v_sale;
end;
$$;

create or replace function public.create_sales_return(p_sale_id uuid,p_items jsonb,p_reason text default null,p_restock boolean default true,p_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_number text; v_line jsonb; v_detail public.transaction_details%rowtype; v_qty integer; v_refund numeric:=0;
begin
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Item retur penjualan wajib diisi'; end if;
  v_number:=public.next_document_number('RET-SALE');
  insert into public.sales_returns(return_number,sale_id,reason,refund_amount,restock,status,notes)
  values(v_number,p_sale_id,p_reason,0,p_restock,'posted',p_notes) returning id into v_id;

  for v_line in select value from jsonb_array_elements(p_items)
  loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0);
    select * into v_detail from public.transaction_details where id=(v_line->>'sale_detail_id')::uuid and transaction_id=p_sale_id;
    if not found or v_qty<1 then raise exception 'Rincian penjualan atau jumlah retur tidak valid'; end if;

    insert into public.sales_return_items(return_id,sale_detail_id,item_id,quantity,unit_price,line_total)
    values(v_id,v_detail.id,v_detail.item_id,v_qty,v_detail.unit_price,v_qty*v_detail.unit_price);
    v_refund:=v_refund+(v_qty*v_detail.unit_price);

    if p_restock and v_detail.item_id is not null then
      update public.items set stock=stock+v_qty,updated_at=now() where id=v_detail.item_id;
      insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,balance_after,notes)
      values(v_detail.item_id,'sales_return','sales_return',v_id,v_qty,(select stock from public.items where id=v_detail.item_id),'Retur penjualan '||v_number);
    end if;
  end loop;

  update public.sales_returns set refund_amount=v_refund where id=v_id;
  return v_id;
end;
$$;

create or replace function public.create_purchase_return(p_purchase_id uuid,p_items jsonb,p_reason text default null,p_refund_or_debit text default 'decrease_debt',p_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_number text; v_line jsonb; v_detail public.purchase_items%rowtype; v_qty integer; v_amount numeric:=0;
begin
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Item retur pembelian wajib diisi'; end if;
  v_number:=public.next_document_number('RET-PUR');
  insert into public.purchase_returns(return_number,purchase_id,reason,refund_or_debit,amount,status,notes)
  values(v_number,p_purchase_id,p_reason,p_refund_or_debit,0,'posted',p_notes) returning id into v_id;

  for v_line in select value from jsonb_array_elements(p_items)
  loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0);
    select * into v_detail from public.purchase_items where id=(v_line->>'purchase_detail_id')::uuid and purchase_id=p_purchase_id;
    if not found or v_qty<1 then raise exception 'Rincian pembelian atau jumlah retur tidak valid'; end if;
    if v_detail.quantity<v_qty then raise exception 'Jumlah retur melebihi pembelian'; end if;

    insert into public.purchase_return_items(return_id,purchase_item_id,item_id,quantity,unit_cost,line_total)
    values(v_id,v_detail.id,v_detail.item_id,v_qty,v_detail.unit_cost,v_qty*v_detail.unit_cost);
    v_amount:=v_amount+(v_qty*v_detail.unit_cost);

    update public.items set stock=stock-v_qty,updated_at=now() where id=v_detail.item_id;
    if (select stock from public.items where id=v_detail.item_id)<0 then raise exception 'Retur menyebabkan stok negatif'; end if;
    insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_out,balance_after,notes)
    values(v_detail.item_id,'purchase_return','purchase_return',v_id,v_qty,(select stock from public.items where id=v_detail.item_id),'Retur pembelian '||v_number);
  end loop;

  update public.purchase_returns set amount=v_amount where id=v_id;
  return v_id;
end;
$$;

-- Seed data
insert into public.suppliers(code,name,contact_name,phone,email,address,notes,active) values
('SUP-001','PT Makanan Pawindo','Deni','021-5551001','deni@pawindo.example','Jl. Raya Hewan 10, Jakarta','Pemasok makanan',true),
('SUP-002','CV Bersih Kucing','Maya','021-5551002','maya@bersih.example','Jl. Kebersihan 23, Bandung','Pemasok kebersihan',true),
('SUP-003','Grooming Tools Indonesia','Rudi','021-5551003','rudi@groomtools.example','Jl. Perawatan 8, Bekasi','Pemasok alat grooming',true)
on conflict(code) do update set name=excluded.name,contact_name=excluded.contact_name,phone=excluded.phone,email=excluded.email,address=excluded.address,notes=excluded.notes,active=true;

insert into public.items(name,type,category,brand,description,sku,barcode,price,cost_price,stock,low_stock_threshold,unit,supplier_id,expiry_date,duration_minutes,active)
select 'Snack Kucing Salmon','product','Makanan','Pawindo','Snack kucing rasa salmon','SKU-SNACK-001','899100001001',25000,18000,24,6,'pcs',id,current_date+180,0,true
from public.suppliers where code='SUP-001'
on conflict(sku) do update set name=excluded.name,price=excluded.price,cost_price=excluded.cost_price,stock=excluded.stock,active=true;

insert into public.items(name,type,category,brand,description,sku,barcode,price,cost_price,stock,low_stock_threshold,unit,supplier_id,expiry_date,duration_minutes,active)
select 'Shampoo Grooming Sensitif','product','Perawatan','GroomTools','Shampoo kulit sensitif','SKU-SHAMPOO-001','899100001002',45000,30000,8,3,'botol',id,current_date+365,0,true
from public.suppliers where code='SUP-003'
on conflict(sku) do update set name=excluded.name,price=excluded.price,cost_price=excluded.cost_price,stock=excluded.stock,active=true;

insert into public.items(name,type,category,brand,description,sku,price,cost_price,stock,low_stock_threshold,unit,duration_minutes,active)
values
('Grooming Kucing Kecil','service','Grooming','Dzakiya','Mandi, kering, sikat, dan potong kuku','SRV-GRM-001',95000,0,0,0,'layanan',60,true),
('Potong Bulu & Styling','service','Grooming','Dzakiya','Potong bulu sesuai permintaan','SRV-GRM-002',150000,0,0,0,'layanan',90,true)
on conflict(sku) do update set name=excluded.name,price=excluded.price,duration_minutes=excluded.duration_minutes,active=true;

insert into public.customers(name,phone,address,notes,active)
values
('Salsabila','081234567801','Jl. Mawar 12, Jakarta','Pelanggan grooming rutin',true),
('Andi Pratama','081234567802','Jl. Melati 5, Bekasi','Pemilik kucing Persia',true)
on conflict(phone) do update set name=excluded.name,address=excluded.address,notes=excluded.notes,active=true;

insert into public.pets(customer_id,name,species,breed,sex,birth_date,weight_kg,allergies,special_notes,active)
select c.id,'Milo','Kucing','Domestic Short Hair','Jantan',current_date - interval '730 days',4.2,'Tidak ada','Takut pengering',true
from public.customers c where c.phone='081234567801'
and not exists (select 1 from public.pets p where p.customer_id=c.id and p.name='Milo');

insert into public.pets(customer_id,name,species,breed,sex,birth_date,weight_kg,allergies,special_notes,active)
select c.id,'Luna','Kucing','Persia','Betina',current_date - interval '480 days',3.8,'Parfum kuat','Bulu mudah kusut',true
from public.customers c where c.phone='081234567802'
and not exists (select 1 from public.pets p where p.customer_id=c.id and p.name='Luna');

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

insert into public.expenses(expense_number,expense_date,category,description,amount,payment_method,notes,status)
values
('EXP-DEMO-001',now()-interval '2 days','Listrik','Pembayaran listrik periode contoh',850000,'bank','Tagihan contoh','posted'),
('EXP-DEMO-002',now()-interval '1 day','Perlengkapan','Pembelian kain lap dan tissue',125000,'cash','Pembelian operasional','posted')
on conflict(expense_number) do update set category=excluded.category,description=excluded.description,amount=excluded.amount,payment_method=excluded.payment_method,notes=excluded.notes,status=excluded.status;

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

insert into public.settings(key,value) values
('business',jsonb_build_object('name','Dzakiya Petshop & Grooming','address','Jl. Contoh Petshop No. 1','phone','0812-0000-0000','email','hello@dzakiya.example')),
('receipt',jsonb_build_object('footer','Terima kasih atas kunjungan Anda','show_logo',true)),
('invoice',jsonb_build_object('sale_prefix','INV','purchase_prefix','PUR','booking_prefix','BOOK','expense_prefix','EXP'))
on conflict(key) do update set value=excluded.value,updated_at=now();

-- RLS off for direct public website access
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

-- Public REST and RPC grants
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on all tables in schema public to anon, authenticated;
grant usage, select on all sequences in schema public to anon, authenticated;
grant execute on function public.next_document_number(text) to anon, authenticated;
grant execute on function public.create_journal_entry(text,uuid,text,jsonb) to anon, authenticated;
grant execute on function public.create_supplier(text,text,text,text,text,text,text) to anon, authenticated;
grant execute on function public.create_pet(uuid,text,text,text,text,date,numeric,text,text) to anon, authenticated;
grant execute on function public.create_booking(uuid,uuid,uuid,timestamptz,text) to anon, authenticated;
grant execute on function public.record_expense(text,text,numeric,text,text,text) to anon, authenticated;
grant execute on function public.create_purchase(uuid,jsonb,numeric,numeric,numeric,text,text) to anon, authenticated;
grant execute on function public.create_sale(text,text,text,jsonb,numeric,numeric,text,text) to anon, authenticated;
grant execute on function public.adjust_stock(uuid,integer,text) to anon, authenticated;
grant execute on function public.complete_booking(uuid,jsonb) to anon, authenticated;
grant execute on function public.create_sales_return(uuid,jsonb,text,boolean,text) to anon, authenticated;
grant execute on function public.create_purchase_return(uuid,jsonb,text,text,text) to anon, authenticated;
