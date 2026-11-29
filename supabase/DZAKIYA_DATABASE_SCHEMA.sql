-- DZAKIYA DATABASE SCHEMA
-- Complete, repeatable schema for a new Supabase project.
-- Existing data is not dropped. Public access is enabled for this no-login demo.

create extension if not exists pgcrypto;

-- Core tables used by the current frontend.
create table if not exists public.customers (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  phone text unique,
  address text,
  notes text,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.items (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  type text not null check (type in ('product', 'service')),
  category text not null default 'Umum',
  price numeric(12,2) not null default 0 check (price >= 0),
  stock integer not null default 0 check (stock >= 0),
  low_stock_threshold integer not null default 5 check (low_stock_threshold >= 0),
  sku text,
  barcode text,
  brand text,
  description text,
  cost_price numeric(12,2) not null default 0 check (cost_price >= 0),
  unit text not null default 'pcs',
  supplier_id uuid,
  expiry_date date,
  active boolean not null default true,
  duration_minutes integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (type = 'product' or stock = 0)
);

create table if not exists public.transactions (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete restrict,
  kind text not null check (kind in ('sale', 'grooming')),
  total numeric(14,2) not null default 0 check (total >= 0),
  invoice_number text unique,
  customer_name_snapshot text,
  customer_phone_snapshot text,
  subtotal numeric(14,2) not null default 0,
  discount numeric(14,2) not null default 0,
  paid_amount numeric(14,2) not null default 0,
  change_amount numeric(14,2) not null default 0,
  payment_status text not null default 'paid',
  payment_method text not null default 'cash',
  notes text,
  status text not null default 'posted',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.transaction_details (
  id uuid primary key default gen_random_uuid(),
  transaction_id uuid not null references public.transactions(id) on delete cascade,
  item_id uuid not null references public.items(id) on delete restrict,
  quantity integer not null check (quantity > 0),
  unit_price numeric(12,2) not null check (unit_price >= 0),
  line_total numeric(14,2) not null check (line_total >= 0)
);

-- Additive compatibility for projects that started with the earlier schema.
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
alter table public.transactions add column if not exists customer_name_snapshot text;
alter table public.transactions add column if not exists customer_phone_snapshot text;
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
create index if not exists transactions_created_at_idx on public.transactions(created_at desc);
create index if not exists transaction_details_transaction_id_idx on public.transaction_details(transaction_id);
create index if not exists transaction_details_item_id_idx on public.transaction_details(item_id);
create index if not exists items_supplier_id_idx on public.items(supplier_id);

-- A customer can have any number of independent product and grooming transactions.
do $$
declare v_constraint record; v_index record;
begin
  for v_constraint in
    select c.conname
    from pg_constraint c
    where c.conrelid='public.transactions'::regclass
      and c.contype='u'
      and exists (
        select 1
        from unnest(c.conkey) as key_column(attnum)
        join pg_attribute a on a.attrelid=c.conrelid and a.attnum=key_column.attnum
        where a.attname='customer_id'
      )
  loop
    execute format('alter table public.transactions drop constraint %I',v_constraint.conname);
  end loop;

  for v_index in
    select index_namespace.nspname as index_schema, index_relation.relname as index_name
    from pg_index i
    join pg_class index_relation on index_relation.oid=i.indexrelid
    join pg_namespace index_namespace on index_namespace.oid=index_relation.relnamespace
    where i.indrelid='public.transactions'::regclass
      and i.indisunique
      and not i.indisprimary
      and not exists(select 1 from pg_constraint c where c.conindid=i.indexrelid)
      and exists (
        select 1
        from unnest(i.indkey) as key_column(attnum)
        join pg_attribute a on a.attrelid=i.indrelid and a.attnum=key_column.attnum
        where a.attname='customer_id'
      )
  loop
    execute format('drop index %I.%I',v_index.index_schema,v_index.index_name);
  end loop;
end;
$$;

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
alter table public.pets add column if not exists updated_at timestamptz not null default now();

create table if not exists public.purchases (
  id uuid primary key default gen_random_uuid(), purchase_number text not null unique,
  supplier_id uuid not null references public.suppliers(id), purchase_date timestamptz not null default now(),
  subtotal numeric(14,2) not null default 0, discount numeric(14,2) not null default 0,
  additional_cost numeric(14,2) not null default 0, total numeric(14,2) not null default 0,
  payment_status text not null default 'unpaid', payment_method text, notes text,
  status text not null default 'posted', created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
alter table public.purchases add column if not exists paid_amount numeric(14,2) not null default 0;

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

create index if not exists pets_customer_id_idx on public.pets(customer_id);
create index if not exists purchases_supplier_date_idx on public.purchases(supplier_id,purchase_date desc);
create index if not exists purchase_items_purchase_id_idx on public.purchase_items(purchase_id);
create index if not exists sales_returns_sale_id_idx on public.sales_returns(sale_id);
create index if not exists sales_return_items_detail_id_idx on public.sales_return_items(sale_detail_id);
create index if not exists purchase_returns_purchase_id_idx on public.purchase_returns(purchase_id);
create index if not exists purchase_return_items_detail_id_idx on public.purchase_return_items(purchase_item_id);
create index if not exists stock_movements_item_created_idx on public.stock_movements(item_id,created_at desc);
create index if not exists journal_entries_date_idx on public.journal_entries(entry_date desc);
create index if not exists journal_entries_reference_idx on public.journal_entries(reference_type,reference_id);
create index if not exists journal_entry_lines_entry_id_idx on public.journal_entry_lines(journal_entry_id);

-- Accounts seed
insert into public.accounts(code,name,category,normal_balance) values
('1001','Kas','asset','debit'),('1002','Bank','asset','debit'),('1101','Persediaan Barang','asset','debit'),
('1201','Piutang Usaha','asset','debit'),('2001','Utang Usaha','liability','credit'),('3001','Modal','equity','credit'),
('4001','Pendapatan Penjualan Produk','revenue','credit'),('4002','Pendapatan Grooming','revenue','credit'),
('4003','Pendapatan Lainnya','revenue','credit'),('4004','Retur Penjualan','revenue','debit'),
('5001','Harga Pokok Penjualan','expense','debit'),('6001','Beban Listrik','expense','debit'),
('6002','Beban Air','expense','debit'),('6003','Beban Gaji','expense','debit'),
('6004','Beban Sewa','expense','debit'),('6005','Beban Operasional Lainnya','expense','debit')
on conflict(code) do nothing;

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

create or replace function public.resolve_customer(p_name text,p_phone text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare
  v_customer_id uuid;
  v_phone_owner uuid;
  v_name text:=trim(p_name);
  v_name_key text:=lower(regexp_replace(trim(p_name),'[[:space:]]+',' ','g'));
  v_phone text:=nullif(trim(p_phone),'');
begin
  if nullif(v_name,'') is null then raise exception 'Nama pelanggan wajib diisi'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_name_key,0));

  select id into v_customer_id
  from public.customers
  where lower(regexp_replace(trim(name),'[[:space:]]+',' ','g'))=v_name_key
  order by created_at,id
  limit 1
  for update;

  if v_customer_id is not null then
    if v_phone is not null then
      select id into v_phone_owner from public.customers where phone=v_phone and id<>v_customer_id;
      if v_phone_owner is null and exists(select 1 from public.customers where id=v_customer_id and phone is null) then
        update public.customers set phone=v_phone,active=true,updated_at=now() where id=v_customer_id;
      else
        update public.customers set active=true,updated_at=now() where id=v_customer_id;
      end if;
    else
      update public.customers set active=true,updated_at=now() where id=v_customer_id;
    end if;
    return v_customer_id;
  end if;

  if v_phone is not null then
    select id into v_customer_id from public.customers where phone=v_phone;
    if v_customer_id is not null then
      update public.customers set active=true,updated_at=now() where id=v_customer_id;
      return v_customer_id;
    end if;
    insert into public.customers(name,phone,active)
    values(v_name,v_phone,true)
    on conflict(phone) do update set active=true,updated_at=now()
    returning id into v_customer_id;
    return v_customer_id;
  end if;

  insert into public.customers(name,active) values(v_name,true) returning id into v_customer_id;
  return v_customer_id;
end;
$$;

create or replace function public.create_sale(p_customer_name text,p_customer_phone text,p_kind text,p_items jsonb,p_discount numeric default 0,p_paid numeric default null,p_method text default 'cash',p_notes text default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_customer uuid; v_sale uuid; v_invoice text; v_line jsonb; v_item public.items%rowtype;
declare v_qty integer; v_subtotal numeric:=0; v_total numeric; v_paid numeric; v_cost numeric:=0;
begin
  if nullif(trim(p_customer_name),'') is null then raise exception 'Nama pelanggan wajib diisi'; end if;
  if p_kind not in ('sale','grooming') then raise exception 'Jenis transaksi tidak valid'; end if;
  if coalesce(p_discount,0)<0 or coalesce(p_paid,0)<0 then raise exception 'Diskon dan pembayaran tidak boleh negatif'; end if;
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Item transaksi wajib diisi'; end if;

  v_customer:=public.resolve_customer(p_customer_name,p_customer_phone);

  v_invoice:=public.next_document_number(case p_kind when 'grooming' then 'GRM' else 'INV' end);
  insert into public.transactions(customer_id,kind,invoice_number,customer_name_snapshot,customer_phone_snapshot,status)
  values(v_customer,p_kind,v_invoice,trim(p_customer_name),nullif(trim(p_customer_phone),''),'posted')
  returning id into v_sale;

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

  if v_total>0 then
    perform public.create_journal_entry('sale',v_sale,'Penjualan '||v_invoice,jsonb_build_array(
      jsonb_build_object('account_code',case p_method when 'bank' then '1002' else '1001' end,'debit',v_total,'description','Penerimaan bersih setelah kembalian'),
      jsonb_build_object('account_code',case p_kind when 'grooming' then '4002' else '4001' end,'credit',v_total,'description','Pendapatan transaksi')));
  end if;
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
declare v_subtotal numeric:=0; v_total numeric; v_paid numeric:=coalesce(p_paid,0); v_journal_lines jsonb;
begin
  if p_items is null or jsonb_typeof(p_items)<> 'array' or jsonb_array_length(p_items)=0 then raise exception 'Item pembelian wajib diisi'; end if;
  if v_paid<0 then raise exception 'Pembayaran tidak boleh negatif'; end if;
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
  update public.purchases set subtotal=v_subtotal,total=v_total,paid_amount=v_paid,payment_status=case when v_paid>=v_total then 'paid' when v_paid>0 then 'partial' else 'unpaid' end,updated_at=now() where id=v_id;

  if v_paid>0 then
    insert into public.payments(transaction_type,transaction_id,amount,method,reference,notes)
    values('purchase',v_id,v_paid,p_method,v_number,p_notes);
  end if;

  if v_total>0 then
    v_journal_lines:=jsonb_build_array(jsonb_build_object('account_code','1101','debit',v_total,'description','Persediaan masuk'));
    if v_paid>0 then
      v_journal_lines:=v_journal_lines||jsonb_build_array(jsonb_build_object('account_code',case p_method when 'bank' then '1002' else '1001' end,'credit',v_paid,'description','Pembayaran pembelian'));
    end if;
    if v_total>v_paid then
      v_journal_lines:=v_journal_lines||jsonb_build_array(jsonb_build_object('account_code','2001','credit',v_total-v_paid,'description','Utang pembelian'));
    end if;
    perform public.create_journal_entry('purchase',v_id,'Pembelian '||v_number,v_journal_lines);
  end if;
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
declare
  v_id uuid;
  v_number text;
  v_line jsonb;
  v_detail public.transaction_details%rowtype;
  v_item public.items%rowtype;
  v_qty integer;
  v_returned integer;
  v_refund numeric:=0;
begin
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Item retur penjualan wajib diisi'; end if;
  if not exists (select 1 from public.transactions where id=p_sale_id and kind='sale' and status='posted') then
    raise exception 'Transaksi penjualan tidak valid';
  end if;
  v_number:=public.next_document_number('RET-SALE');
  insert into public.sales_returns(return_number,sale_id,reason,refund_amount,restock,status,notes)
  values(v_number,p_sale_id,p_reason,0,p_restock,'posted',p_notes) returning id into v_id;

  for v_line in select value from jsonb_array_elements(p_items)
  loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0);
    if v_qty<1 then raise exception 'Jumlah retur minimal 1'; end if;
    select * into v_detail
    from public.transaction_details
    where id=(v_line->>'sale_detail_id')::uuid and transaction_id=p_sale_id
    for update;
    if not found then raise exception 'Rincian penjualan tidak ditemukan'; end if;
    select * into v_item from public.items where id=v_detail.item_id;
    if not found or v_item.type<>'product' then raise exception 'Retur hanya berlaku untuk produk'; end if;

    select coalesce(sum(sri.quantity),0) into v_returned
    from public.sales_return_items sri
    join public.sales_returns sr on sr.id=sri.return_id
    where sri.sale_detail_id=v_detail.id and sr.status='posted';
    if v_returned+v_qty>v_detail.quantity then raise exception 'Jumlah retur melebihi sisa produk yang dapat diretur'; end if;

    insert into public.sales_return_items(return_id,sale_detail_id,item_id,quantity,unit_price,line_total)
    values(v_id,v_detail.id,v_detail.item_id,v_qty,v_detail.unit_price,v_qty*v_detail.unit_price);
    v_refund:=v_refund+(v_qty*v_detail.unit_price);

    if p_restock then
      update public.items set stock=stock+v_qty,updated_at=now() where id=v_detail.item_id;
      insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,balance_after,notes)
      values(v_detail.item_id,'sales_return','sales_return',v_id,v_qty,(select stock from public.items where id=v_detail.item_id),'Retur penjualan '||v_number);
    end if;
  end loop;

  update public.sales_returns set refund_amount=v_refund where id=v_id;
  if v_refund>0 then
    perform public.create_journal_entry('sales_return',v_id,'Retur Penjualan '||v_number,jsonb_build_array(
      jsonb_build_object('account_code','4004','debit',v_refund,'description','Retur penjualan produk'),
      jsonb_build_object('account_code','1001','credit',v_refund,'description','Pengembalian kas kepada pelanggan')));
  end if;
  return v_id;
end;
$$;

create or replace function public.create_purchase_return(p_purchase_id uuid,p_items jsonb,p_reason text default null,p_refund_or_debit text default 'decrease_debt',p_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare
  v_id uuid;
  v_number text;
  v_line jsonb;
  v_detail public.purchase_items%rowtype;
  v_item public.items%rowtype;
  v_qty integer;
  v_returned integer;
  v_amount numeric:=0;
begin
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Item retur pembelian wajib diisi'; end if;
  if p_refund_or_debit not in ('refund','decrease_debt') then raise exception 'Jenis pengurangan retur tidak valid'; end if;
  if not exists (select 1 from public.purchases where id=p_purchase_id and status='posted') then
    raise exception 'Pembelian tidak valid';
  end if;
  v_number:=public.next_document_number('RET-PUR');
  insert into public.purchase_returns(return_number,purchase_id,reason,refund_or_debit,amount,status,notes)
  values(v_number,p_purchase_id,p_reason,p_refund_or_debit,0,'posted',p_notes) returning id into v_id;

  for v_line in select value from jsonb_array_elements(p_items)
  loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0);
    if v_qty<1 then raise exception 'Jumlah retur minimal 1'; end if;
    select * into v_detail
    from public.purchase_items
    where id=(v_line->>'purchase_detail_id')::uuid and purchase_id=p_purchase_id
    for update;
    if not found then raise exception 'Rincian pembelian tidak ditemukan'; end if;
    select * into v_item from public.items where id=v_detail.item_id for update;
    if not found or v_item.type<>'product' then raise exception 'Retur hanya berlaku untuk produk'; end if;
    select coalesce(sum(pri.quantity),0) into v_returned
    from public.purchase_return_items pri
    join public.purchase_returns pr on pr.id=pri.return_id
    where pri.purchase_item_id=v_detail.id and pr.status='posted';
    if v_returned+v_qty>v_detail.quantity then raise exception 'Jumlah retur melebihi sisa produk yang dapat diretur'; end if;

    insert into public.purchase_return_items(return_id,purchase_item_id,item_id,quantity,unit_cost,line_total)
    values(v_id,v_detail.id,v_detail.item_id,v_qty,v_detail.unit_cost,v_qty*v_detail.unit_cost);
    v_amount:=v_amount+(v_qty*v_detail.unit_cost);

    update public.items set stock=stock-v_qty,updated_at=now() where id=v_detail.item_id;
    if (select stock from public.items where id=v_detail.item_id)<0 then raise exception 'Retur menyebabkan stok negatif'; end if;
    insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_out,balance_after,notes)
    values(v_detail.item_id,'purchase_return','purchase_return',v_id,v_qty,(select stock from public.items where id=v_detail.item_id),'Retur pembelian '||v_number);
  end loop;

  update public.purchase_returns set amount=v_amount where id=v_id;
  if v_amount>0 then
    perform public.create_journal_entry('purchase_return',v_id,'Retur Pembelian '||v_number,jsonb_build_array(
      jsonb_build_object('account_code',case p_refund_or_debit when 'refund' then '1001' else '2001' end,'debit',v_amount,'description',case p_refund_or_debit when 'refund' then 'Pengembalian kas dari pemasok' else 'Pengurangan utang pemasok' end),
      jsonb_build_object('account_code','1101','credit',v_amount,'description','Persediaan barang retur ke pemasok')));
  end if;
  return v_id;
end;
$$;

create or replace function public.reverse_journal_entries(p_reference_id uuid,p_reference_types text[],p_reversal_type text,p_description text)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_lines jsonb;
begin
  select jsonb_agg(jsonb_build_object(
    'account_code',account_code,
    'debit',case when debit_total>credit_total then 0 else credit_total-debit_total end,
    'credit',case when debit_total>credit_total then debit_total-credit_total else 0 end,
    'description',p_description
  )) into v_lines
  from (
    select a.code account_code,sum(l.debit) debit_total,sum(l.credit) credit_total
    from public.journal_entries e
    join public.journal_entry_lines l on l.journal_entry_id=e.id
    join public.accounts a on a.id=l.account_id
    where e.reference_id=p_reference_id and e.reference_type=any(p_reference_types)
    group by a.code
    having sum(l.debit)<>sum(l.credit)
  ) balances;
  if v_lines is null then return null; end if;
  return public.create_journal_entry(p_reversal_type,p_reference_id,p_description,v_lines);
end;
$$;

create or replace function public.update_sale(p_transaction_id uuid,p_customer_name text,p_customer_phone text,p_kind text,p_items jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  v_sale public.transactions%rowtype;
  v_line jsonb;
  v_item public.items%rowtype;
  v_customer_id uuid;
  v_quantity integer;
  v_subtotal numeric:=0;
  v_total numeric;
  v_cost numeric:=0;
  v_cash_amount numeric;
  v_receivable numeric;
begin
  if nullif(trim(p_customer_name),'') is null or p_kind is null or p_kind not in ('sale','grooming') then raise exception 'Data pelanggan atau jenis transaksi tidak valid'; end if;
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Item transaksi wajib diisi'; end if;
  select * into v_sale from public.transactions where id=p_transaction_id for update;
  if not found or v_sale.status<>'posted' then raise exception 'Transaksi tidak ditemukan atau sudah dibatalkan'; end if;
  if v_sale.kind<>p_kind then raise exception 'Jenis transaksi tidak dapat diubah; buat transaksi terpisah untuk produk atau grooming'; end if;
  if exists(select 1 from public.sales_returns where sale_id=p_transaction_id)
    or exists(select 1 from public.bookings where sale_id=p_transaction_id)
    or exists(select 1 from public.grooming_records where sale_id=p_transaction_id) then
    raise exception 'Transaksi yang memiliki retur atau terhubung ke booking tidak dapat diedit';
  end if;
  if (p_kind='sale' and exists(select 1 from jsonb_array_elements(p_items) as x(value) where not exists(select 1 from public.items i where i.id=(x.value->>'itemId')::uuid and i.type='product')))
    or (p_kind='grooming' and exists(select 1 from jsonb_array_elements(p_items) as x(value) where not exists(select 1 from public.items i where i.id=(x.value->>'itemId')::uuid and i.type='service'))) then
    raise exception 'Jenis produk atau layanan tidak sesuai dengan transaksi';
  end if;

  v_customer_id:=public.resolve_customer(p_customer_name,p_customer_phone);

  for v_item in
    select i.* from public.items i
    where i.type='product'
      and exists (select 1 from public.transaction_details d where d.transaction_id=p_transaction_id and d.item_id=i.id)
    order by i.id for update of i
  loop
    update public.items set stock=stock+(select coalesce(sum(d.quantity),0) from public.transaction_details d where d.transaction_id=p_transaction_id and d.item_id=v_item.id),updated_at=now()
    where id=v_item.id;
  end loop;
  for v_item in
    select i.* from public.items i
    where i.type='product'
      and exists (select 1 from jsonb_array_elements(p_items) as x(value) where (x.value->>'itemId')::uuid=i.id)
    order by i.id for update of i
  loop
    v_quantity:=0;
    for v_line in select value from jsonb_array_elements(p_items) where (value->>'itemId')::uuid=v_item.id
    loop v_quantity:=v_quantity+coalesce((v_line->>'quantity')::integer,0); end loop;
    if v_quantity<1 then raise exception 'Jumlah produk minimal 1'; end if;
    if v_item.stock<v_quantity then
      raise exception 'Stok produk % tidak mencukupi',v_item.name;
    end if;
  end loop;

  perform public.reverse_journal_entries(p_transaction_id,array['sale','sale_correction'],'sale_correction','Koreksi transaksi '||v_sale.invoice_number);
  perform public.reverse_journal_entries(p_transaction_id,array['sale_cogs','sale_cogs_correction'],'sale_cogs_correction','Koreksi HPP '||v_sale.invoice_number);
  for v_item in
    select i.* from public.items i
    join (select distinct item_id id from public.transaction_details where transaction_id=p_transaction_id) x on x.id=i.id
    where i.type='product' order by i.id
  loop
    insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,balance_after,notes)
    select v_item.id,'sale_correction','sale_correction',p_transaction_id,coalesce(sum(d.quantity),0),
      (select stock from public.items where id=v_item.id),'Pembalikan stok saat koreksi transaksi '||v_sale.invoice_number
    from public.transaction_details d where d.transaction_id=p_transaction_id and d.item_id=v_item.id;
  end loop;
  delete from public.transaction_details where transaction_id=p_transaction_id;

  for v_line in select value from jsonb_array_elements(p_items)
  loop
    v_quantity:=coalesce((v_line->>'quantity')::integer,0);
    if v_quantity<1 then raise exception 'Jumlah item minimal 1'; end if;
    select * into v_item from public.items where id=(v_line->>'itemId')::uuid for update;
    if not found or v_item.type <> (case when p_kind='sale' then 'product' else 'service' end) then
      raise exception 'Produk atau layanan tidak ditemukan';
    end if;
    if v_item.type='product' then
      if v_item.stock<v_quantity then raise exception 'Stok produk % tidak mencukupi',v_item.name; end if;
      update public.items set stock=stock-v_quantity,updated_at=now() where id=v_item.id returning * into v_item;
      v_cost:=v_cost+(v_item.cost_price*v_quantity);
      insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_out,balance_after,notes)
      values(v_item.id,'sale_correction','sale_correction',p_transaction_id,v_quantity,v_item.stock,'Stok transaksi hasil koreksi '||v_sale.invoice_number);
    end if;
    insert into public.transaction_details(transaction_id,item_id,quantity,unit_price,line_total)
    values(p_transaction_id,v_item.id,v_quantity,v_item.price,v_item.price*v_quantity);
    v_subtotal:=v_subtotal+(v_item.price*v_quantity);
  end loop;
  v_total:=greatest(v_subtotal-v_sale.discount,0);
  if v_total<=0 then raise exception 'Total transaksi baru harus lebih dari nol'; end if;
  v_cash_amount:=least(v_sale.paid_amount,v_total);
  v_receivable:=greatest(v_total-v_sale.paid_amount,0);
  update public.transactions set customer_id=v_customer_id,customer_name_snapshot=trim(p_customer_name),
    customer_phone_snapshot=nullif(trim(p_customer_phone),''),kind=p_kind,subtotal=v_subtotal,total=v_total,
    change_amount=greatest(v_sale.paid_amount-v_total,0),
    payment_status=case when v_sale.paid_amount>=v_total then 'paid' when v_sale.paid_amount>0 then 'partial' else 'unpaid' end,
    updated_at=now()
  where id=p_transaction_id;
  if v_cash_amount>0 then
    perform public.create_journal_entry('sale_correction',p_transaction_id,'Penjualan setelah koreksi '||v_sale.invoice_number,jsonb_build_array(
      jsonb_build_object('account_code',case v_sale.payment_method when 'bank' then '1002' else '1001' end,'debit',v_cash_amount,'description','Penerimaan penjualan setelah koreksi'),
      jsonb_build_object('account_code',case p_kind when 'grooming' then '4002' else '4001' end,'credit',v_cash_amount,'description','Pendapatan transaksi yang telah dibayar')));
  end if;
  if v_receivable>0 then
    perform public.create_journal_entry('sale_correction',p_transaction_id,'Piutang penjualan setelah koreksi '||v_sale.invoice_number,jsonb_build_array(
      jsonb_build_object('account_code','1201','debit',v_receivable,'description','Piutang transaksi setelah penambahan item'),
      jsonb_build_object('account_code',case p_kind when 'grooming' then '4002' else '4001' end,'credit',v_receivable,'description','Pendapatan transaksi yang belum dibayar')));
  end if;
  if v_cost>0 then
    perform public.create_journal_entry('sale_cogs_correction',p_transaction_id,'HPP setelah koreksi '||v_sale.invoice_number,jsonb_build_array(
      jsonb_build_object('account_code','5001','debit',v_cost,'description','HPP setelah koreksi'),
      jsonb_build_object('account_code','1101','credit',v_cost,'description','Persediaan keluar setelah koreksi')));
  end if;
  return jsonb_build_object('id',p_transaction_id,'invoice_number',v_sale.invoice_number,'total',v_total,'paid',v_sale.paid_amount);
end;
$$;

create or replace function public.delete_sale(p_transaction_id uuid)
returns void language plpgsql security definer set search_path=public as $$
declare v_sale public.transactions%rowtype; v_line record;
begin
  select * into v_sale from public.transactions where id=p_transaction_id for update;
  if not found or v_sale.status<>'posted' then raise exception 'Transaksi tidak ditemukan atau sudah dibatalkan'; end if;
  if exists(select 1 from public.sales_returns where sale_id=p_transaction_id) then
    raise exception 'Transaksi yang memiliki retur tidak dapat dihapus';
  end if;
  if v_sale.kind<>'grooming' and (
    exists(select 1 from public.bookings where sale_id=p_transaction_id)
    or exists(select 1 from public.grooming_records where sale_id=p_transaction_id)
  ) then
    raise exception 'Transaksi yang terhubung ke booking grooming tidak dapat dihapus';
  end if;
  for v_line in
    select d.item_id,sum(d.quantity)::integer quantity
    from public.transaction_details d
    join public.items i on i.id=d.item_id and i.type='product'
    where d.transaction_id=p_transaction_id
    group by d.item_id order by d.item_id
  loop
    update public.items set stock=stock+v_line.quantity,updated_at=now() where id=v_line.item_id;
    insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,balance_after,notes)
    values(v_line.item_id,'sale_cancellation','sale_cancellation',p_transaction_id,v_line.quantity,(select stock from public.items where id=v_line.item_id),'Pembatalan transaksi '||v_sale.invoice_number);
  end loop;
  perform public.reverse_journal_entries(p_transaction_id,array['sale','sale_correction'],'sale_cancellation','Pembatalan transaksi '||v_sale.invoice_number);
  perform public.reverse_journal_entries(p_transaction_id,array['sale_cogs','sale_cogs_correction'],'sale_cogs_cancellation','Pembatalan HPP '||v_sale.invoice_number);
  if v_sale.kind='grooming' then
    update public.bookings set status='cancelled',updated_at=now() where sale_id=p_transaction_id;
  end if;
  update public.transactions set status='cancelled',updated_at=now() where id=p_transaction_id;
end;
$$;

create or replace function public.update_purchase(p_purchase_id uuid,p_supplier_id uuid,p_item_id uuid,p_quantity integer,p_unit_cost numeric,p_notes text default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  v_purchase public.purchases%rowtype; v_detail public.purchase_items%rowtype;
  v_old_item public.items%rowtype; v_new_item public.items%rowtype;
  v_subtotal numeric; v_total numeric; v_journal_lines jsonb;
begin
  if p_quantity is null or p_quantity<1 or p_unit_cost is null or p_unit_cost<0 then raise exception 'Jumlah atau harga beli tidak valid'; end if;
  select * into v_purchase from public.purchases where id=p_purchase_id for update;
  if not found or v_purchase.status<>'posted' then raise exception 'Pembelian tidak ditemukan atau sudah dibatalkan'; end if;
  if exists(select 1 from public.purchase_returns where purchase_id=p_purchase_id) then raise exception 'Pembelian yang memiliki retur tidak dapat diedit'; end if;
  select * into v_detail from public.purchase_items where purchase_id=p_purchase_id for update;
  if not found or (select count(*) from public.purchase_items where purchase_id=p_purchase_id)<>1 then raise exception 'Edit hanya tersedia untuk pembelian dengan satu rincian produk'; end if;
  select * into v_old_item from public.items where id=v_detail.item_id for update;
  select * into v_new_item from public.items where id=p_item_id and type='product' for update;
  if not found then raise exception 'Produk pembelian tidak ditemukan'; end if;
  if v_old_item.stock<v_detail.quantity then raise exception 'Stok tersedia tidak cukup untuk mengoreksi pembelian ini'; end if;
  if v_old_item.id=v_new_item.id then
    update public.items set stock=stock-v_detail.quantity,updated_at=now() where id=v_old_item.id returning * into v_old_item;
    if v_old_item.stock+p_quantity<0 then raise exception 'Stok tidak mencukupi'; end if;
    update public.items set stock=stock+p_quantity,cost_price=p_unit_cost,updated_at=now() where id=v_new_item.id returning * into v_new_item;
  else
    update public.items set stock=stock-v_detail.quantity,updated_at=now() where id=v_old_item.id returning * into v_old_item;
    update public.items set stock=stock+p_quantity,cost_price=p_unit_cost,updated_at=now() where id=v_new_item.id returning * into v_new_item;
  end if;
  insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_out,balance_after,notes)
  values(v_detail.item_id,'purchase_correction','purchase_correction',p_purchase_id,v_detail.quantity,(select stock from public.items where id=v_detail.item_id),'Pembalikan stok saat koreksi pembelian '||v_purchase.purchase_number);
  insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,balance_after,notes)
  values(p_item_id,'purchase_correction','purchase_correction',p_purchase_id,p_quantity,(select stock from public.items where id=p_item_id),'Stok pembelian hasil koreksi '||v_purchase.purchase_number);
  update public.purchase_items set item_id=p_item_id,quantity=p_quantity,unit_cost=p_unit_cost,line_total=p_quantity*p_unit_cost where id=v_detail.id;
  v_subtotal:=v_purchase.subtotal-v_detail.line_total+(p_quantity*p_unit_cost);
  v_total:=greatest(v_subtotal-v_purchase.discount+v_purchase.additional_cost,0);
  if v_total<=0 or v_purchase.paid_amount>v_total then raise exception 'Total baru harus lebih dari pembayaran yang sudah tercatat dan lebih dari nol'; end if;
  perform public.reverse_journal_entries(p_purchase_id,array['purchase','purchase_correction'],'purchase_correction','Koreksi pembelian '||v_purchase.purchase_number);
  update public.purchases set supplier_id=p_supplier_id,subtotal=v_subtotal,total=v_total,notes=p_notes,
    payment_status=case when paid_amount>=v_total then 'paid' when paid_amount>0 then 'partial' else 'unpaid' end,updated_at=now()
  where id=p_purchase_id;
  v_journal_lines:=jsonb_build_array(jsonb_build_object('account_code','1101','debit',v_total,'description','Persediaan pembelian setelah koreksi'));
  if v_purchase.paid_amount>0 then
    v_journal_lines:=v_journal_lines||jsonb_build_array(jsonb_build_object('account_code',case v_purchase.payment_method when 'bank' then '1002' else '1001' end,'credit',v_purchase.paid_amount,'description','Pembayaran pemasok'));
  end if;
  if v_total>v_purchase.paid_amount then
    v_journal_lines:=v_journal_lines||jsonb_build_array(jsonb_build_object('account_code','2001','credit',v_total-v_purchase.paid_amount,'description','Utang pemasok'));
  end if;
  perform public.create_journal_entry('purchase_correction',p_purchase_id,'Pembelian setelah koreksi '||v_purchase.purchase_number,v_journal_lines);
  return jsonb_build_object('id',p_purchase_id,'purchase_number',v_purchase.purchase_number,'total',v_total,'paid',v_purchase.paid_amount);
end;
$$;

create or replace function public.delete_purchase(p_purchase_id uuid)
returns void language plpgsql security definer set search_path=public as $$
declare v_purchase public.purchases%rowtype; v_line record; v_item public.items%rowtype;
begin
  select * into v_purchase from public.purchases where id=p_purchase_id for update;
  if not found or v_purchase.status<>'posted' then raise exception 'Pembelian tidak ditemukan atau sudah dibatalkan'; end if;
  if exists(select 1 from public.purchase_returns where purchase_id=p_purchase_id) then raise exception 'Pembelian yang memiliki retur tidak dapat dihapus'; end if;
  for v_line in select item_id,sum(quantity)::integer quantity from public.purchase_items where purchase_id=p_purchase_id group by item_id order by item_id
  loop
    select * into v_item from public.items where id=v_line.item_id for update;
    if v_item.stock<v_line.quantity then raise exception 'Stok produk tidak cukup untuk membatalkan pembelian'; end if;
    update public.items set stock=stock-v_line.quantity,updated_at=now() where id=v_line.item_id;
    insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_out,balance_after,notes)
    values(v_line.item_id,'purchase_cancellation','purchase_cancellation',p_purchase_id,v_line.quantity,(select stock from public.items where id=v_line.item_id),'Pembatalan pembelian '||v_purchase.purchase_number);
  end loop;
  perform public.reverse_journal_entries(p_purchase_id,array['purchase','purchase_correction'],'purchase_cancellation','Pembatalan pembelian '||v_purchase.purchase_number);
  update public.purchases set status='cancelled',updated_at=now() where id=p_purchase_id;
end;
$$;

create or replace function public.update_sales_return(p_return_id uuid,p_sale_detail_id uuid,p_quantity integer,p_reason text,p_restock boolean)
returns void language plpgsql security definer set search_path=public as $$
declare
  v_return public.sales_returns%rowtype; v_old public.sales_return_items%rowtype;
  v_detail public.transaction_details%rowtype; v_item public.items%rowtype;
  v_returned integer; v_amount numeric;
begin
  if p_quantity is null or p_quantity<1 or p_restock is null then raise exception 'Jumlah atau kondisi stok retur tidak valid'; end if;
  select * into v_return from public.sales_returns where id=p_return_id for update;
  if not found or v_return.status<>'posted' then raise exception 'Retur tidak ditemukan atau sudah dibatalkan'; end if;
  select * into v_old from public.sales_return_items where return_id=p_return_id for update;
  if not found or (select count(*) from public.sales_return_items where return_id=p_return_id)<>1 then raise exception 'Edit hanya tersedia untuk retur dengan satu rincian produk'; end if;
  select * into v_detail from public.transaction_details where id=p_sale_detail_id and transaction_id=v_return.sale_id for update;
  if not found or not exists(select 1 from public.items where id=v_detail.item_id and type='product') then raise exception 'Produk tidak sesuai dengan transaksi asal'; end if;
  select coalesce(sum(quantity),0) into v_returned from public.sales_return_items where sale_detail_id=p_sale_detail_id and return_id<>p_return_id
    and return_id in (select id from public.sales_returns where status='posted');
  if v_returned+p_quantity>v_detail.quantity then raise exception 'Jumlah retur melebihi sisa transaksi asal'; end if;
  select * into v_item from public.items where id=v_old.item_id for update;
  if v_return.restock and v_item.stock<v_old.quantity then raise exception 'Stok tidak cukup untuk membalikkan retur sebelumnya'; end if;
  if v_return.restock then update public.items set stock=stock-v_old.quantity,updated_at=now() where id=v_old.item_id; end if;
  if p_restock then update public.items set stock=stock+p_quantity,updated_at=now() where id=v_detail.item_id; end if;
  insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_out,quantity_in,balance_after,notes)
  values(v_old.item_id,'sales_return_correction','sales_return_correction',p_return_id,
    case when v_return.restock then v_old.quantity else 0 end,0,(select stock from public.items where id=v_old.item_id),'Pembalikan retur sebelum koreksi');
  if p_restock then
    insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,balance_after,notes)
    values(v_detail.item_id,'sales_return_correction','sales_return_correction',p_return_id,p_quantity,(select stock from public.items where id=v_detail.item_id),'Stok retur setelah koreksi');
  end if;
  v_amount:=p_quantity*v_detail.unit_price;
  update public.sales_return_items set sale_detail_id=v_detail.id,item_id=v_detail.item_id,quantity=p_quantity,unit_price=v_detail.unit_price,line_total=v_amount where id=v_old.id;
  update public.sales_returns set reason=p_reason,restock=p_restock,refund_amount=v_amount where id=p_return_id;
  perform public.reverse_journal_entries(p_return_id,array['sales_return','sales_return_correction'],'sales_return_correction','Koreksi retur penjualan '||v_return.return_number);
  if v_amount>0 then
    perform public.create_journal_entry('sales_return_correction',p_return_id,'Retur penjualan setelah koreksi '||v_return.return_number,jsonb_build_array(
      jsonb_build_object('account_code','4004','debit',v_amount,'description','Retur penjualan produk'),
      jsonb_build_object('account_code','1001','credit',v_amount,'description','Pengembalian kas kepada pelanggan')));
  end if;
end;
$$;

create or replace function public.delete_sales_return(p_return_id uuid)
returns void language plpgsql security definer set search_path=public as $$
declare v_return public.sales_returns%rowtype; v_line record;
begin
  select * into v_return from public.sales_returns where id=p_return_id for update;
  if not found or v_return.status<>'posted' then raise exception 'Retur tidak ditemukan atau sudah dibatalkan'; end if;
  if v_return.restock then
    for v_line in select item_id,sum(quantity)::integer quantity from public.sales_return_items where return_id=p_return_id group by item_id
    loop
      if (select stock from public.items where id=v_line.item_id for update)<v_line.quantity then raise exception 'Stok tidak cukup untuk membatalkan retur ini'; end if;
      update public.items set stock=stock-v_line.quantity,updated_at=now() where id=v_line.item_id;
      insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_out,balance_after,notes)
      values(v_line.item_id,'sales_return_cancellation','sales_return_cancellation',p_return_id,v_line.quantity,(select stock from public.items where id=v_line.item_id),'Pembatalan retur penjualan '||v_return.return_number);
    end loop;
  end if;
  perform public.reverse_journal_entries(p_return_id,array['sales_return','sales_return_correction'],'sales_return_cancellation','Pembatalan retur penjualan '||v_return.return_number);
  update public.sales_returns set status='cancelled' where id=p_return_id;
end;
$$;

create or replace function public.update_purchase_return(p_return_id uuid,p_purchase_detail_id uuid,p_quantity integer,p_reason text)
returns void language plpgsql security definer set search_path=public as $$
declare
  v_return public.purchase_returns%rowtype; v_old public.purchase_return_items%rowtype;
  v_detail public.purchase_items%rowtype; v_item public.items%rowtype;
  v_returned integer; v_amount numeric;
begin
  if p_quantity is null or p_quantity<1 then raise exception 'Jumlah retur minimal 1'; end if;
  select * into v_return from public.purchase_returns where id=p_return_id for update;
  if not found or v_return.status<>'posted' then raise exception 'Retur tidak ditemukan atau sudah dibatalkan'; end if;
  select * into v_old from public.purchase_return_items where return_id=p_return_id for update;
  if not found or (select count(*) from public.purchase_return_items where return_id=p_return_id)<>1 then raise exception 'Edit hanya tersedia untuk retur dengan satu rincian produk'; end if;
  select * into v_detail from public.purchase_items where id=p_purchase_detail_id and purchase_id=v_return.purchase_id for update;
  if not found or not exists(select 1 from public.items where id=v_detail.item_id and type='product') then raise exception 'Produk tidak sesuai dengan pembelian asal'; end if;
  select coalesce(sum(quantity),0) into v_returned from public.purchase_return_items where purchase_item_id=p_purchase_detail_id and return_id<>p_return_id
    and return_id in (select id from public.purchase_returns where status='posted');
  if v_returned+p_quantity>v_detail.quantity then raise exception 'Jumlah retur melebihi sisa pembelian asal'; end if;
  update public.items set stock=stock+v_old.quantity,updated_at=now() where id=v_old.item_id;
  select * into v_item from public.items where id=v_detail.item_id for update;
  if v_item.stock<p_quantity then raise exception 'Stok tidak cukup untuk jumlah retur yang dipilih'; end if;
  update public.items set stock=stock-p_quantity,updated_at=now() where id=v_detail.item_id;
  insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,balance_after,notes)
  values(v_old.item_id,'purchase_return_correction','purchase_return_correction',p_return_id,v_old.quantity,(select stock from public.items where id=v_old.item_id),'Pembalikan retur sebelum koreksi');
  insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_out,balance_after,notes)
  values(v_detail.item_id,'purchase_return_correction','purchase_return_correction',p_return_id,p_quantity,(select stock from public.items where id=v_detail.item_id),'Stok retur setelah koreksi');
  v_amount:=p_quantity*v_detail.unit_cost;
  update public.purchase_return_items set purchase_item_id=v_detail.id,item_id=v_detail.item_id,quantity=p_quantity,unit_cost=v_detail.unit_cost,line_total=v_amount where id=v_old.id;
  update public.purchase_returns set reason=p_reason,amount=v_amount where id=p_return_id;
  perform public.reverse_journal_entries(p_return_id,array['purchase_return','purchase_return_correction'],'purchase_return_correction','Koreksi retur pembelian '||v_return.return_number);
  perform public.create_journal_entry('purchase_return_correction',p_return_id,'Retur pembelian setelah koreksi '||v_return.return_number,jsonb_build_array(
    jsonb_build_object('account_code',case v_return.refund_or_debit when 'refund' then '1001' else '2001' end,'debit',v_amount,'description','Pengembalian atau pengurangan utang pemasok'),
    jsonb_build_object('account_code','1101','credit',v_amount,'description','Persediaan barang retur ke pemasok')));
end;
$$;

create or replace function public.delete_purchase_return(p_return_id uuid)
returns void language plpgsql security definer set search_path=public as $$
declare v_return public.purchase_returns%rowtype; v_line record;
begin
  select * into v_return from public.purchase_returns where id=p_return_id for update;
  if not found or v_return.status<>'posted' then raise exception 'Retur tidak ditemukan atau sudah dibatalkan'; end if;
  for v_line in select item_id,sum(quantity)::integer quantity from public.purchase_return_items where return_id=p_return_id group by item_id
  loop
    update public.items set stock=stock+v_line.quantity,updated_at=now() where id=v_line.item_id;
    insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,balance_after,notes)
    values(v_line.item_id,'purchase_return_cancellation','purchase_return_cancellation',p_return_id,v_line.quantity,(select stock from public.items where id=v_line.item_id),'Pembatalan retur pembelian '||v_return.return_number);
  end loop;
  perform public.reverse_journal_entries(p_return_id,array['purchase_return','purchase_return_correction'],'purchase_return_cancellation','Pembatalan retur pembelian '||v_return.return_number);
  update public.purchase_returns set status='cancelled' where id=p_return_id;
end;
$$;

-- Seed data
insert into public.suppliers(code,name,contact_name,phone,email,address,notes,active) values
('SUP-001','PT Makanan Pawindo','Deni','021-5551001','deni@pawindo.example','Jl. Raya Hewan 10, Jakarta','Pemasok makanan',true),
('SUP-002','CV Bersih Kucing','Maya','021-5551002','maya@bersih.example','Jl. Kebersihan 23, Bandung','Pemasok kebersihan',true),
('SUP-003','Grooming Tools Indonesia','Rudi','021-5551003','rudi@groomtools.example','Jl. Perawatan 8, Bekasi','Pemasok alat grooming',true)
on conflict(code) do nothing;

insert into public.items(name,type,category,brand,description,sku,barcode,price,cost_price,stock,low_stock_threshold,unit,supplier_id,expiry_date,duration_minutes,active)
select 'Snack Kucing Salmon','product','Makanan','Pawindo','Snack kucing rasa salmon','SKU-SNACK-001','899100001001',25000,18000,24,6,'pcs',id,current_date+180,0,true
from public.suppliers s
where s.code='SUP-001' and not exists (select 1 from public.items where sku='SKU-SNACK-001');

insert into public.items(name,type,category,brand,description,sku,barcode,price,cost_price,stock,low_stock_threshold,unit,supplier_id,expiry_date,duration_minutes,active)
select 'Shampoo Grooming Sensitif','product','Perawatan','GroomTools','Shampoo kulit sensitif','SKU-SHAMPOO-001','899100001002',45000,30000,8,3,'botol',id,current_date+365,0,true
from public.suppliers s
where s.code='SUP-003' and not exists (select 1 from public.items where sku='SKU-SHAMPOO-001');

insert into public.items(name,type,category,brand,description,sku,price,cost_price,stock,low_stock_threshold,unit,duration_minutes,active)
select seed.name,seed.type,seed.category,seed.brand,seed.description,seed.sku,seed.price,seed.cost_price,seed.stock,seed.low_stock_threshold,seed.unit,seed.duration_minutes,seed.active
from (values
  ('Grooming Kucing Kecil','service','Grooming','Dzakiya','Mandi, kering, sikat, dan potong kuku','SRV-GRM-001',95000::numeric,0::numeric,0,0,'layanan',60,true),
  ('Potong Bulu & Styling','service','Grooming','Dzakiya','Potong bulu sesuai permintaan','SRV-GRM-002',150000::numeric,0::numeric,0,0,'layanan',90,true)
) as seed(name,type,category,brand,description,sku,price,cost_price,stock,low_stock_threshold,unit,duration_minutes,active)
where not exists (select 1 from public.items i where i.sku=seed.sku);

insert into public.customers(name,phone,address,notes,active)
values
('Salsabila','081234567801','Jl. Mawar 12, Jakarta','Pelanggan grooming rutin',true),
('Andi Pratama','081234567802','Jl. Melati 5, Bekasi','Pemilik kucing Persia',true)
on conflict(phone) do nothing;

insert into public.pets(customer_id,name,species,breed,sex,birth_date,weight_kg,allergies,special_notes,active)
select c.id,'Milo','Kucing','Domestic Short Hair','Jantan',current_date - interval '730 days',4.2,'Tidak ada','Takut pengering',true
from public.customers c where c.phone='081234567801'
and not exists (select 1 from public.pets p where p.customer_id=c.id and p.name='Milo');

insert into public.pets(customer_id,name,species,breed,sex,birth_date,weight_kg,allergies,special_notes,active)
select c.id,'Luna','Kucing','Persia','Betina',current_date - interval '480 days',3.8,'Parfum kuat','Bulu mudah kusut',true
from public.customers c where c.phone='081234567802'
and not exists (select 1 from public.pets p where p.customer_id=c.id and p.name='Luna');

insert into public.settings(key,value) values
('business',jsonb_build_object('name','Dzakiya Petshop & Grooming','address','Jl. Contoh Petshop No. 1','phone','0812-0000-0000','email','hello@dzakiya.example')),
('receipt',jsonb_build_object('footer','Terima kasih atas kunjungan Anda','show_logo',true)),
('invoice',jsonb_build_object('sale_prefix','INV','purchase_prefix','PUR','booking_prefix','BOOK','expense_prefix','EXP'))
on conflict(key) do nothing;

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
grant select, insert, update, delete on
  public.customers, public.items, public.suppliers, public.settings
to anon, authenticated;
grant update, delete on public.pets to anon, authenticated;
grant select on
  public.transactions, public.transaction_details, public.pets, public.purchases, public.purchase_items,
  public.payments, public.stock_movements, public.stock_adjustments, public.sales_returns,
  public.sales_return_items, public.purchase_returns, public.purchase_return_items, public.bookings,
  public.grooming_records, public.expenses, public.accounts, public.journal_entries,
  public.journal_entry_lines
to anon, authenticated;

revoke all on function public.next_document_number(text) from public, anon, authenticated;
revoke all on function public.create_journal_entry(text,uuid,text,jsonb) from public, anon, authenticated;
revoke all on function public.resolve_customer(text,text) from public, anon, authenticated;
revoke all on function public.create_supplier(text,text,text,text,text,text,text) from public, anon, authenticated;
revoke all on function public.create_pet(uuid,text,text,text,text,date,numeric,text,text) from public, anon, authenticated;
revoke all on function public.create_booking(uuid,uuid,uuid,timestamptz,text) from public, anon, authenticated;
revoke all on function public.record_expense(text,text,numeric,text,text,text) from public, anon, authenticated;
revoke all on function public.create_purchase(uuid,jsonb,numeric,numeric,numeric,text,text) from public, anon, authenticated;
revoke all on function public.create_sale(text,text,text,jsonb,numeric,numeric,text,text) from public, anon, authenticated;
revoke all on function public.adjust_stock(uuid,integer,text) from public, anon, authenticated;
revoke all on function public.complete_booking(uuid,jsonb) from public, anon, authenticated;
revoke all on function public.create_sales_return(uuid,jsonb,text,boolean,text) from public, anon, authenticated;
revoke all on function public.create_purchase_return(uuid,jsonb,text,text,text) from public, anon, authenticated;
revoke all on function public.reverse_journal_entries(uuid,text[],text,text) from public, anon, authenticated;
revoke all on function public.update_sale(uuid,text,text,text,jsonb) from public, anon, authenticated;
revoke all on function public.delete_sale(uuid) from public, anon, authenticated;
revoke all on function public.update_purchase(uuid,uuid,uuid,integer,numeric,text) from public, anon, authenticated;
revoke all on function public.delete_purchase(uuid) from public, anon, authenticated;
revoke all on function public.update_sales_return(uuid,uuid,integer,text,boolean) from public, anon, authenticated;
revoke all on function public.delete_sales_return(uuid) from public, anon, authenticated;
revoke all on function public.update_purchase_return(uuid,uuid,integer,text) from public, anon, authenticated;
revoke all on function public.delete_purchase_return(uuid) from public, anon, authenticated;

grant execute on function public.create_pet(uuid,text,text,text,text,date,numeric,text,text) to anon, authenticated;
grant execute on function public.create_booking(uuid,uuid,uuid,timestamptz,text) to anon, authenticated;
grant execute on function public.record_expense(text,text,numeric,text,text,text) to anon, authenticated;
grant execute on function public.create_purchase(uuid,jsonb,numeric,numeric,numeric,text,text) to anon, authenticated;
grant execute on function public.create_sale(text,text,text,jsonb,numeric,numeric,text,text) to anon, authenticated;
grant execute on function public.create_sales_return(uuid,jsonb,text,boolean,text) to anon, authenticated;
grant execute on function public.create_purchase_return(uuid,jsonb,text,text,text) to anon, authenticated;
grant execute on function public.update_sale(uuid,text,text,text,jsonb) to anon, authenticated;
grant execute on function public.delete_sale(uuid) to anon, authenticated;
grant execute on function public.update_purchase(uuid,uuid,uuid,integer,numeric,text) to anon, authenticated;
grant execute on function public.delete_purchase(uuid) to anon, authenticated;
grant execute on function public.update_sales_return(uuid,uuid,integer,text,boolean) to anon, authenticated;
grant execute on function public.delete_sales_return(uuid) to anon, authenticated;
grant execute on function public.update_purchase_return(uuid,uuid,integer,text) to anon, authenticated;
grant execute on function public.delete_purchase_return(uuid) to anon, authenticated;
