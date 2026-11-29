-- Dzakiya full upgrade migration
create extension if not exists pgcrypto;

alter table public.customers add column if not exists address text;
alter table public.customers add column if not exists notes text;
alter table public.customers add column if not exists active boolean not null default true;
alter table public.customers add column if not exists updated_at timestamptz not null default now();

alter table public.items add column if not exists sku text;
alter table public.items add column if not exists barcode text;
alter table public.items add column if not exists brand text;
alter table public.items add column if not exists description text;
alter table public.items add column if not exists cost_price numeric(12,2) not null default 0 check (cost_price >= 0);
alter table public.items add column if not exists unit text not null default 'pcs';
alter table public.items add column if not exists supplier_id uuid;
alter table public.items add column if not exists expiry_date date;
alter table public.items add column if not exists active boolean not null default true;
alter table public.items add column if not exists duration_minutes integer not null default 0 check (duration_minutes >= 0);
alter table public.items add column if not exists updated_at timestamptz not null default now();

create unique index if not exists items_sku_unique on public.items(sku) where sku is not null;
create unique index if not exists items_barcode_unique on public.items(barcode) where barcode is not null;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  role text not null default 'staff' check (role in ('owner','admin','staff')),
  phone text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.suppliers (
  id uuid primary key default gen_random_uuid(),
  code text unique,
  name text not null,
  contact_name text,
  phone text,
  email text,
  address text,
  notes text,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.items drop constraint if exists items_supplier_id_fkey;
alter table public.items add constraint items_supplier_id_fkey foreign key (supplier_id) references public.suppliers(id);

create table if not exists public.pets (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete restrict,
  name text not null,
  species text,
  breed text,
  sex text,
  birth_date date,
  weight_kg numeric(8,2) check (weight_kg >= 0),
  allergies text,
  special_notes text,
  photo_url text,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.purchases (
  id uuid primary key default gen_random_uuid(),
  purchase_number text not null unique,
  supplier_id uuid not null references public.suppliers(id),
  purchase_date timestamptz not null default now(),
  subtotal numeric(14,2) not null default 0 check (subtotal >= 0),
  discount numeric(14,2) not null default 0 check (discount >= 0),
  additional_cost numeric(14,2) not null default 0 check (additional_cost >= 0),
  total numeric(14,2) not null default 0 check (total >= 0),
  payment_status text not null default 'unpaid' check (payment_status in ('paid','partial','unpaid')),
  payment_method text,
  notes text,
  status text not null default 'posted' check (status in ('draft','posted','cancelled')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.purchase_items (
  id uuid primary key default gen_random_uuid(),
  purchase_id uuid not null references public.purchases(id) on delete restrict,
  item_id uuid not null references public.items(id),
  quantity integer not null check (quantity > 0),
  unit_cost numeric(12,2) not null check (unit_cost >= 0),
  discount numeric(12,2) not null default 0 check (discount >= 0),
  line_total numeric(14,2) not null check (line_total >= 0)
);

alter table public.transactions add column if not exists invoice_number text;
alter table public.transactions add column if not exists subtotal numeric(14,2) not null default 0;
alter table public.transactions add column if not exists discount numeric(14,2) not null default 0;
alter table public.transactions add column if not exists paid_amount numeric(14,2) not null default 0;
alter table public.transactions add column if not exists change_amount numeric(14,2) not null default 0;
alter table public.transactions add column if not exists payment_status text not null default 'paid';
alter table public.transactions add column if not exists payment_method text not null default 'cash';
alter table public.transactions add column if not exists notes text;
alter table public.transactions add column if not exists status text not null default 'posted';
alter table public.transactions add column if not exists created_by uuid references auth.users(id);
alter table public.transactions add column if not exists updated_at timestamptz not null default now();

create unique index if not exists transactions_invoice_unique on public.transactions(invoice_number) where invoice_number is not null;

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  transaction_type text not null check (transaction_type in ('sale','purchase','expense','booking')),
  transaction_id uuid not null,
  amount numeric(14,2) not null check (amount >= 0),
  method text not null,
  reference text,
  paid_at timestamptz not null default now(),
  notes text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.stock_movements (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references public.items(id),
  movement_type text not null,
  reference_type text,
  reference_id uuid,
  quantity_in integer not null default 0 check (quantity_in >= 0),
  quantity_out integer not null default 0 check (quantity_out >= 0),
  balance_after integer not null check (balance_after >= 0),
  notes text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  constraint stock_movement_direction check ((quantity_in = 0) <> (quantity_out = 0))
);

create table if not exists public.stock_adjustments (
  id uuid primary key default gen_random_uuid(),
  adjustment_number text not null unique,
  item_id uuid not null references public.items(id),
  previous_stock integer not null,
  actual_stock integer not null check (actual_stock >= 0),
  difference integer not null,
  reason text not null,
  adjusted_at timestamptz not null default now(),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.sales_returns (
  id uuid primary key default gen_random_uuid(),
  return_number text not null unique,
  sale_id uuid not null references public.transactions(id),
  return_date timestamptz not null default now(),
  reason text,
  refund_amount numeric(14,2) not null default 0 check (refund_amount >= 0),
  restock boolean not null default true,
  status text not null default 'posted' check (status in ('draft','posted','cancelled')),
  notes text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.sales_return_items (
  id uuid primary key default gen_random_uuid(),
  return_id uuid not null references public.sales_returns(id) on delete restrict,
  sale_detail_id uuid not null references public.transaction_details(id),
  item_id uuid not null references public.items(id),
  quantity integer not null check (quantity > 0),
  unit_price numeric(12,2) not null check (unit_price >= 0),
  line_total numeric(14,2) not null check (line_total >= 0)
);

create table if not exists public.purchase_returns (
  id uuid primary key default gen_random_uuid(),
  return_number text not null unique,
  purchase_id uuid not null references public.purchases(id),
  return_date timestamptz not null default now(),
  reason text,
  refund_or_debit text not null default 'decrease_debt' check (refund_or_debit in ('refund','decrease_debt')),
  amount numeric(14,2) not null default 0 check (amount >= 0),
  status text not null default 'posted' check (status in ('draft','posted','cancelled')),
  notes text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.purchase_return_items (
  id uuid primary key default gen_random_uuid(),
  return_id uuid not null references public.purchase_returns(id) on delete restrict,
  purchase_item_id uuid not null references public.purchase_items(id),
  item_id uuid not null references public.items(id),
  quantity integer not null check (quantity > 0),
  unit_cost numeric(12,2) not null check (unit_cost >= 0),
  line_total numeric(14,2) not null check (line_total >= 0)
);

create table if not exists public.bookings (
  id uuid primary key default gen_random_uuid(),
  booking_number text not null unique,
  customer_id uuid not null references public.customers(id),
  pet_id uuid references public.pets(id),
  item_id uuid not null references public.items(id),
  booking_at timestamptz not null,
  estimated_minutes integer not null default 60,
  price numeric(12,2) not null check (price >= 0),
  status text not null default 'waiting' check (status in ('waiting','confirmed','in_progress','completed','cancelled')),
  notes text,
  sale_id uuid references public.transactions(id),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.grooming_records (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null unique references public.bookings(id),
  pet_id uuid not null references public.pets(id),
  customer_id uuid not null references public.customers(id),
  item_id uuid not null references public.items(id),
  weight_kg numeric(8,2),
  condition_notes text,
  completed_at timestamptz,
  consumables jsonb not null default '[]'::jsonb,
  sale_id uuid references public.transactions(id),
  created_at timestamptz not null default now()
);

create table if not exists public.expenses (
  id uuid primary key default gen_random_uuid(),
  expense_number text not null unique,
  expense_date timestamptz not null default now(),
  category text not null,
  description text not null,
  amount numeric(14,2) not null check (amount >= 0),
  payment_method text not null default 'cash',
  receipt_url text,
  notes text,
  status text not null default 'posted' check (status in ('draft','posted','cancelled')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.accounts (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  category text not null check (category in ('asset','liability','equity','revenue','expense')),
  normal_balance text not null check (normal_balance in ('debit','credit')),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.journal_entries (
  id uuid primary key default gen_random_uuid(),
  journal_number text not null unique,
  entry_date timestamptz not null default now(),
  reference_type text,
  reference_id uuid,
  description text,
  posted boolean not null default true,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.journal_entry_lines (
  id uuid primary key default gen_random_uuid(),
  journal_entry_id uuid not null references public.journal_entries(id) on delete cascade,
  account_id uuid not null references public.accounts(id),
  debit numeric(14,2) not null default 0 check (debit >= 0),
  credit numeric(14,2) not null default 0 check (credit >= 0),
  description text,
  constraint journal_line_amount check ((debit > 0 and credit = 0) or (credit > 0 and debit = 0))
);

create table if not exists public.settings (
  key text primary key,
  value jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);

insert into public.accounts(code,name,category,normal_balance) values
('1001','Kas','asset','debit'),('1002','Bank','asset','debit'),('1101','Persediaan Barang','asset','debit'),('1201','Piutang Usaha','asset','debit'),
('2001','Utang Usaha','liability','credit'),('3001','Modal','equity','credit'),('4001','Pendapatan Penjualan Produk','revenue','credit'),
('4002','Pendapatan Grooming','revenue','credit'),('4003','Pendapatan Lainnya','revenue','credit'),('4004','Retur Penjualan','revenue','debit'),
('5001','Harga Pokok Penjualan','expense','debit'),('6001','Beban Listrik','expense','debit'),('6002','Beban Air','expense','debit'),
('6003','Beban Gaji','expense','debit'),('6004','Beban Sewa','expense','debit'),('6005','Beban Operasional Lainnya','expense','debit')
on conflict(code) do update set name=excluded.name,category=excluded.category,normal_balance=excluded.normal_balance;

insert into public.settings(key,value) values
('business',jsonb_build_object('name','Dzakiya Petshop & Grooming','address','','phone','','email','')),
('receipt',jsonb_build_object('footer','Terima kasih atas kunjungan Anda','show_logo',true)),
('invoice',jsonb_build_object('sale_prefix','INV','purchase_prefix','PUR'))
on conflict(key) do nothing;

create or replace function public.next_document_number(p_prefix text)
returns text language plpgsql security definer set search_path=public as $$
declare result text;
begin
  result := p_prefix || '-' || to_char(now(),'YYYYMMDD') || '-' || lpad((floor(random()*900000)+100000)::text,6,'0');
  return result;
end $$;

create or replace function public.create_journal_entry(p_reference_type text,p_reference_id uuid,p_description text,p_lines jsonb)
returns uuid language plpgsql security definer set search_path=public as $$
declare
  v_entry_id uuid; v_line jsonb; v_account uuid; v_debit numeric; v_credit numeric; v_total_debit numeric:=0; v_total_credit numeric:=0;
begin
  insert into public.journal_entries(journal_number,reference_type,reference_id,description,created_by)
  values(next_document_number('JRN'),p_reference_type,p_reference_id,p_description,auth.uid()) returning id into v_entry_id;
  for v_line in select value from jsonb_array_elements(p_lines) loop
    v_account := (select id from public.accounts where code=v_line->>'account_code');
    if v_account is null then raise exception 'Akun % tidak ditemukan',(v_line->>'account_code'); end if;
    v_debit := coalesce((v_line->>'debit')::numeric,0); v_credit := coalesce((v_line->>'credit')::numeric,0);
    if v_debit=0 and v_credit=0 then continue; end if;
    if v_debit>0 and v_credit>0 then raise exception 'Baris jurnal tidak valid'; end if;
    insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
    values(v_entry_id,v_account,v_debit,v_credit,v_line->>'description');
    v_total_debit := v_total_debit+v_debit; v_total_credit := v_total_credit+v_credit;
  end loop;
  if v_total_debit <> v_total_credit then raise exception 'Jurnal tidak balance: debit=%, kredit=%',v_total_debit,v_total_credit; end if;
  return v_entry_id;
end $$;

create or replace function public.create_sale(p_customer_name text,p_customer_phone text,p_kind text,p_items jsonb,p_discount numeric default 0,p_paid numeric default null,p_method text default 'cash',p_notes text default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  v_customer uuid; v_sale uuid; v_invoice text; v_line jsonb; v_item public.items%rowtype; v_qty integer; v_subtotal numeric:=0; v_total numeric; v_paid numeric; v_cost numeric:=0; v_detail uuid;
begin
  if nullif(trim(p_customer_name),'') is null then raise exception 'Nama pelanggan wajib diisi'; end if;
  if p_kind not in ('sale','grooming') then raise exception 'Jenis transaksi tidak valid'; end if;
  if jsonb_typeof(p_items)<> 'array' or jsonb_array_length(p_items)=0 then raise exception 'Item transaksi wajib diisi'; end if;
  if p_discount<0 then raise exception 'Diskon tidak boleh negatif'; end if;

  if nullif(trim(p_customer_phone),'') is null then
    select id into v_customer from public.customers where lower(name)=lower(trim(p_customer_name)) order by created_at limit 1;
    if v_customer is null then insert into public.customers(name) values(trim(p_customer_name)) returning id into v_customer; end if;
  else
    insert into public.customers(name,phone) values(trim(p_customer_name),trim(p_customer_phone))
    on conflict(phone) do update set name=excluded.name,updated_at=now() returning id into v_customer;
  end;

  v_invoice := next_document_number(case p_kind when 'grooming' then 'GRM' else 'INV' end);
  insert into public.transactions(customer_id,kind,invoice_number,status) values(v_customer,p_kind,v_invoice,'posted') returning id into v_sale;

  for v_line in select value from jsonb_array_elements(p_items) loop
    v_qty := coalesce((v_line->>'quantity')::integer,0);
    if v_qty<1 then raise exception 'Jumlah item minimal 1'; end if;
    select * into v_item from public.items where id=(v_line->>'itemId')::uuid for update;
    if not found then raise exception 'Item tidak ditemukan'; end if;
    if not v_item.active then raise exception 'Item tidak aktif'; end if;
    if (p_kind='sale' and v_item.type<>'product') or (p_kind='grooming' and v_item.type<>'service') then raise exception 'Jenis item tidak sesuai transaksi'; end if;
    if v_item.type='product' and v_item.stock<v_qty then raise exception 'Stok % tidak mencukupi (tersedia %)',v_item.name,v_item.stock; end if;

    insert into public.transaction_details(transaction_id,item_id,quantity,unit_price,line_total)
    values(v_sale,v_item.id,v_qty,v_item.price,v_item.price*v_qty) returning id into v_detail;
    v_subtotal:=v_subtotal+v_item.price*v_qty;
    if v_item.type='product' then
      update public.items set stock=stock-v_qty,updated_at=now() where id=v_item.id;
      v_cost:=v_cost+coalesce(v_item.cost_price,0)*v_qty;
      insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_out,balance_after,notes,created_by)
      values(v_item.id,'sale','sale',v_sale,v_qty,(select stock from public.items where id=v_item.id),'Penjualan '||v_invoice,auth.uid());
    end;
  end loop;

  v_total := greatest(v_subtotal-p_discount,0); v_paid := coalesce(p_paid,v_total);
  if v_paid<v_total then raise exception 'Pembayaran tidak boleh kurang dari total'; end if;
  update public.transactions set subtotal=v_subtotal,discount=p_discount,total=v_total,paid_amount=v_paid,change_amount=v_paid-v_total,payment_status='paid',payment_method=p_method,notes=p_notes,updated_at=now() where id=v_sale;
  insert into public.payments(transaction_type,transaction_id,amount,method,reference,notes,created_by) values('sale',v_sale,v_paid,p_method,v_invoice,p_notes,auth.uid());

  perform public.create_journal_entry('sale',v_sale,'Penjualan '||v_invoice,
    case p_kind
      when 'grooming' then jsonb_build_array(jsonb_build_object('account_code',case p_method when 'bank' then '1002' else '1001' end,'debit',v_paid,'description','Kas/Bank penjualan grooming'),jsonb_build_object('account_code','4002','credit',v_total,'description','Pendapatan grooming'))
      else jsonb_build_array(jsonb_build_object('account_code',case p_method when 'bank' then '1002' else '1001' end,'debit',v_paid,'description','Kas/Bank penjualan produk'),jsonb_build_object('account_code','4001','credit',v_total,'description','Pendapatan produk'))
    end);
  if v_cost>0 then perform public.create_journal_entry('sale_cogs',v_sale,'HPP '||v_invoice,jsonb_build_array(jsonb_build_object('account_code','5001','debit',v_cost,'description','HPP penjualan'),jsonb_build_object('account_code','1101','credit',v_cost,'description','Persediaan keluar'))); end if;

  return jsonb_build_object('id',v_sale,'invoice_number',v_invoice,'subtotal',v_subtotal,'total',v_total,'paid',v_paid,'change',v_paid-v_total);
end $$;

create or replace function public.create_purchase(p_supplier_id uuid,p_items jsonb,p_discount numeric default 0,p_additional_cost numeric default 0,p_paid numeric default null,p_method text default 'cash',p_notes text default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_purchase uuid; v_number text; v_line jsonb; v_item public.items%rowtype; v_qty integer; v_cost numeric; v_subtotal numeric:=0; v_total numeric; v_paid numeric;
begin
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Item pembelian wajib diisi'; end if;
  v_number:=next_document_number('PUR');
  insert into public.purchases(purchase_number,supplier_id,discount,additional_cost,payment_method,notes,created_by)
  values(v_number,p_supplier_id,coalesce(p_discount,0),coalesce(p_additional_cost,0),p_method,p_notes,auth.uid()) returning id into v_purchase;
  for v_line in select value from jsonb_array_elements(p_items) loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0); v_cost:=coalesce((v_line->>'unitCost')::numeric,0);
    if v_qty<1 or v_cost<0 then raise exception 'Rincian pembelian tidak valid'; end if;
    select * into v_item from public.items where id=(v_line->>'itemId')::uuid for update;
    if not found or v_item.type<>'product' then raise exception 'Produk pembelian tidak ditemukan'; end if;
    insert into public.purchase_items(purchase_id,item_id,quantity,unit_cost,line_total) values(v_purchase,v_item.id,v_qty,v_cost,v_qty*v_cost);
    v_subtotal:=v_subtotal+v_qty*v_cost;
    update public.items set stock=stock+v_qty,cost_price=v_cost,updated_at=now() where id=v_item.id;
    insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,balance_after,notes,created_by)
    values(v_item.id,'purchase','purchase',v_purchase,v_qty,(select stock from public.items where id=v_item.id),'Pembelian '||v_number,auth.uid());
  end loop;
  v_total:=greatest(v_subtotal-coalesce(p_discount,0)+coalesce(p_additional_cost,0),0); v_paid:=coalesce(p_paid,0);
  if v_paid>v_total then raise exception 'Pembayaran melebihi total pembelian'; end if;
  update public.purchases set subtotal=v_subtotal,total=v_total,payment_status=case when v_paid>=v_total then 'paid' when v_paid>0 then 'partial' else 'unpaid' end,updated_at=now() where id=v_purchase;
  if v_paid>0 then insert into public.payments(transaction_type,transaction_id,amount,method,reference,notes,created_by) values('purchase',v_purchase,v_paid,p_method,v_number,p_notes,auth.uid()); end if;
  perform public.create_journal_entry('purchase',v_purchase,'Pembelian '||v_number,jsonb_build_array(
    jsonb_build_object('account_code','1101','debit',v_total,'description','Persediaan masuk'),
    jsonb_build_object('account_code',case p_method when 'bank' then '1002' else '1001' end,'credit',v_paid,'description','Pembayaran pembelian'),
    jsonb_build_object('account_code','2001','credit',greatest(v_total-v_paid,0),'description','Utang pembelian')));
  return jsonb_build_object('id',v_purchase,'purchase_number',v_number,'subtotal',v_subtotal,'total',v_total,'paid',v_paid);
end $$;

create or replace function public.adjust_stock(p_item_id uuid,p_actual_stock integer,p_reason text)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_item public.items%rowtype; v_adjust uuid; v_number text; v_difference integer;
begin
  if p_actual_stock<0 or nullif(trim(p_reason),'') is null then raise exception 'Jumlah aktual dan alasan wajib diisi'; end if;
  select * into v_item from public.items where id=p_item_id for update;
  if not found or v_item.type<>'product' then raise exception 'Produk tidak ditemukan'; end if;
  v_difference:=p_actual_stock-v_item.stock; v_number:=next_document_number('ADJ');
  insert into public.stock_adjustments(adjustment_number,item_id,previous_stock,actual_stock,difference,reason,created_by)
  values(v_number,p_item_id,v_item.stock,p_actual_stock,v_difference,p_reason,auth.uid()) returning id into v_adjust;
  update public.items set stock=p_actual_stock,updated_at=now() where id=p_item_id;
  insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,quantity_out,balance_after,notes,created_by)
  values(p_item_id,'adjustment','stock_adjustment',v_adjust,case when v_difference>0 then v_difference else 0 end,case when v_difference<0 then abs(v_difference) else 0 end,p_actual_stock,p_reason,auth.uid());
  if v_difference<>0 then perform public.create_journal_entry('stock_adjustment',v_adjust,'Penyesuaian stok '||v_number,case when v_difference>0 then jsonb_build_array(jsonb_build_object('account_code','1101','debit',abs(v_difference)*coalesce(v_item.cost_price,0),'description','Penyesuaian stok masuk'),jsonb_build_object('account_code','6005','credit',abs(v_difference)*coalesce(v_item.cost_price,0),'description','Penyesuaian stok')) else jsonb_build_array(jsonb_build_object('account_code','6005','debit',abs(v_difference)*coalesce(v_item.cost_price,0),'description','Penyesuaian stok'),jsonb_build_object('account_code','1101','credit',abs(v_difference)*coalesce(v_item.cost_price,0),'description','Penyesuaian stok keluar')) end); end if;
  return v_adjust;
end $$;

create or replace function public.complete_booking(p_booking_id uuid,p_consumables jsonb default '[]'::jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_booking public.bookings%rowtype; v_sale jsonb; v_record uuid; v_line jsonb; v_item public.items%rowtype; v_qty integer;
begin
  select * into v_booking from public.bookings where id=p_booking_id for update;
  if not found then raise exception 'Booking tidak ditemukan'; end if;
  if v_booking.status='cancelled' then raise exception 'Booking dibatalkan'; end if;
  if v_booking.status='completed' then raise exception 'Booking sudah selesai'; end if;
  v_sale:=public.create_sale((select name from public.customers where id=v_booking.customer_id),(select phone from public.customers where id=v_booking.customer_id),'grooming',jsonb_build_array(jsonb_build_object('itemId',v_booking.item_id,'quantity',1)),0,null,'cash','Pembayaran booking '||v_booking.booking_number);
  insert into public.grooming_records(booking_id,pet_id,customer_id,item_id,completed_at,consumables,sale_id)
  values(p_booking_id,v_booking.pet_id,v_booking.customer_id,v_booking.item_id,now(),coalesce(p_consumables,'[]'::jsonb),(v_sale->>'id')::uuid) returning id into v_record;
  for v_line in select value from jsonb_array_elements(coalesce(p_consumables,'[]'::jsonb)) loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0);
    select * into v_item from public.items where id=(v_line->>'itemId')::uuid for update;
    if not found or v_item.type<>'product' or v_item.stock<v_qty then raise exception 'Bahan habis pakai tidak mencukupi'; end if;
    update public.items set stock=stock-v_qty,updated_at=now() where id=v_item.id;
    insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_out,balance_after,notes,created_by)
    values(v_item.id,'grooming_consumable','grooming_record',v_record,v_qty,(select stock from public.items where id=v_item.id),'Pemakaian bahan grooming',auth.uid());
  end loop;
  update public.bookings set status='completed',sale_id=(v_sale->>'id')::uuid,updated_at=now() where id=p_booking_id;
  return v_sale;
end $$;

create or replace function public.record_expense(p_category text,p_description text,p_amount numeric,p_method text default 'cash',p_notes text default null,p_receipt_url text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_expense uuid; v_number text;
begin
  if nullif(trim(p_description),'') is null or p_amount<0 then raise exception 'Pengeluaran tidak valid'; end if;
  v_number:=next_document_number('EXP');
  insert into public.expenses(expense_number,category,description,amount,payment_method,receipt_url,notes,created_by)
  values(v_number,p_category,p_description,p_amount,p_method,p_receipt_url,p_notes,auth.uid()) returning id into v_expense;
  perform public.create_journal_entry('expense',v_expense,'Pengeluaran '||v_number,jsonb_build_array(
    jsonb_build_object('account_code',case p_category when 'Listrik' then '6001' when 'Air' then '6002' when 'Gaji' then '6003' when 'Sewa' then '6004' else '6005' end,'debit',p_amount,'description',p_description),
    jsonb_build_object('account_code',case p_method when 'bank' then '1002' else '1001' end,'credit',p_amount,'description','Pembayaran pengeluaran')));
  return v_expense;
end $$;

-- RLS: all operational tables require an authenticated Supabase user.
alter table public.profiles enable row level security;
alter table public.suppliers enable row level security;
alter table public.pets enable row level security;
alter table public.purchases enable row level security;
alter table public.purchase_items enable row level security;
alter table public.payments enable row level security;
alter table public.stock_movements enable row level security;
alter table public.stock_adjustments enable row level security;
alter table public.sales_returns enable row level security;
alter table public.sales_return_items enable row level security;
alter table public.purchase_returns enable row level security;
alter table public.purchase_return_items enable row level security;
alter table public.bookings enable row level security;
alter table public.grooming_records enable row level security;
alter table public.expenses enable row level security;
alter table public.accounts enable row level security;
alter table public.journal_entries enable row level security;
alter table public.journal_entry_lines enable row level security;
alter table public.settings enable row level security;
alter table public.customers enable row level security;
alter table public.items enable row level security;
alter table public.transactions enable row level security;
alter table public.transaction_details enable row level security;

create or replace function public.is_signed_in() returns boolean language sql stable security definer set search_path=public as $$ select auth.uid() is not null $$;

do $$ declare t text; begin
  foreach t in array array['customers','items','transactions','transaction_details','suppliers','pets','purchases','purchase_items','payments','stock_movements','stock_adjustments','sales_returns','sales_return_items','purchase_returns','purchase_return_items','bookings','grooming_records','expenses','accounts','journal_entries','journal_entry_lines','settings'] loop
    execute format('drop policy if exists %I on public.%I', 'authenticated_all', t);
    execute format('create policy %I on public.%I for all to authenticated using (public.is_signed_in()) with check (public.is_signed_in())', 'authenticated_all', t);
  end loop;
end $$;

drop policy if exists profile_self on public.profiles;
create policy profile_self on public.profiles for all to authenticated using (id=auth.uid()) with check (id=auth.uid());

create or replace function public.handle_new_user() returns trigger language plpgsql security definer set search_path=public as $$
begin insert into public.profiles(id,full_name) values(new.id,coalesce(new.raw_user_meta_data->>'full_name','')) on conflict(id) do nothing; return new; end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();

revoke all on function public.create_sale(text,text,text,jsonb,numeric,numeric,text,text) from public,anon;
revoke all on function public.create_purchase(uuid,jsonb,numeric,numeric,numeric,text,text) from public,anon;
revoke all on function public.adjust_stock(uuid,integer,text) from public,anon;
revoke all on function public.complete_booking(uuid,jsonb) from public,anon;
revoke all on function public.record_expense(text,text,numeric,text,text,text) from public,anon;
grant execute on function public.create_sale(text,text,text,jsonb,numeric,numeric,text,text) to authenticated;
grant execute on function public.create_purchase(uuid,jsonb,numeric,numeric,numeric,text,text) to authenticated;
grant execute on function public.adjust_stock(uuid,integer,text) to authenticated;
grant execute on function public.complete_booking(uuid,jsonb) to authenticated;
grant execute on function public.record_expense(text,text,numeric,text,text,text) to authenticated;
