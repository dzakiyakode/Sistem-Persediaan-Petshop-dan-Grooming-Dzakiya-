-- Run this file in Supabase SQL Editor after DZAKIYA_SUPABASE_READY_V2.sql

alter table public.transactions
  add column if not exists customer_name_snapshot text,
  add column if not exists customer_phone_snapshot text;

update public.transactions t
set customer_name_snapshot = c.name,
    customer_phone_snapshot = c.phone
from public.customers c
where t.customer_id = c.id
  and t.customer_name_snapshot is null;

create or replace function public.create_sale(
  p_customer_name text,
  p_customer_phone text,
  p_kind text,
  p_items jsonb,
  p_discount numeric default 0,
  p_paid numeric default null,
  p_method text default 'cash',
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path=public
as $$
declare
  v_customer_id uuid;
  v_sale_id uuid;
  v_invoice text;
  v_line jsonb;
  v_item public.items%rowtype;
  v_quantity integer;
  v_subtotal numeric(14,2) := 0;
  v_total numeric(14,2);
  v_paid numeric(14,2);
  v_journal_id uuid;
  v_revenue_code text;
  v_cash_code text;
begin
  if nullif(trim(p_customer_name),'') is null then
    raise exception 'Nama pelanggan wajib diisi';
  end if;

  if p_kind not in ('sale','grooming') then
    raise exception 'Jenis transaksi tidak valid';
  end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Item transaksi wajib diisi';
  end if;

  if coalesce(p_discount,0) < 0 then
    raise exception 'Diskon tidak boleh negatif';
  end if;

  if nullif(trim(p_customer_phone),'') is null then
    select id into v_customer_id
    from public.customers
    where lower(name) = lower(trim(p_customer_name))
    order by created_at
    limit 1;

    if v_customer_id is null then
      insert into public.customers(name) values(trim(p_customer_name))
      returning id into v_customer_id;
    end if;
  else
    select id into v_customer_id
    from public.customers
    where phone = trim(p_customer_phone)
    limit 1;

    if v_customer_id is null then
      insert into public.customers(name,phone) values(trim(p_customer_name),trim(p_customer_phone))
      returning id into v_customer_id;
    else
      update public.customers
      set name=trim(p_customer_name),updated_at=now()
      where id=v_customer_id;
    end if;
  end if;

  v_invoice := public.next_document_number(case p_kind when 'grooming' then 'GRM' else 'INV' end);

  insert into public.transactions(
    customer_id,customer_name_snapshot,customer_phone_snapshot,kind,invoice_number,total,status
  )
  values(
    v_customer_id,trim(p_customer_name),nullif(trim(p_customer_phone),''),p_kind,v_invoice,0,'posted'
  )
  returning id into v_sale_id;

  for v_line in select value from jsonb_array_elements(p_items)
  loop
    v_quantity := coalesce((v_line->>'quantity')::integer,0);
    if v_quantity < 1 then
      raise exception 'Jumlah item minimal 1';
    end if;

    select * into v_item
    from public.items
    where id=(v_line->>'itemId')::uuid
    for update;

    if not found then
      raise exception 'Produk atau layanan tidak ditemukan';
    end if;

    if coalesce(v_item.active,true) = false then
      raise exception 'Item tidak aktif';
    end if;

    if p_kind='sale' and v_item.type <> 'product' then
      raise exception 'Jenis item tidak sesuai: pilih produk';
    end if;

    if p_kind='grooming' and v_item.type <> 'service' then
      raise exception 'Jenis item tidak sesuai: pilih layanan grooming';
    end if;

    if v_item.type='product' and v_item.stock < v_quantity then
      raise exception 'Stok tidak mencukupi untuk % (tersedia %)',v_item.name,v_item.stock;
    end if;

    insert into public.transaction_details(transaction_id,item_id,quantity,unit_price,line_total)
    values(v_sale_id,v_item.id,v_quantity,v_item.price,v_item.price*v_quantity);

    v_subtotal := v_subtotal + (v_item.price*v_quantity);

    if v_item.type='product' then
      update public.items set stock=stock-v_quantity,updated_at=now() where id=v_item.id;
      insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_out,balance_after,notes)
      values(v_item.id,'sale','sale',v_sale_id,v_quantity,(select stock from public.items where id=v_item.id),'Penjualan '||v_invoice);
    end if;
  end loop;

  v_total := greatest(v_subtotal-coalesce(p_discount,0),0);
  v_paid := coalesce(p_paid,v_total);

  if v_paid < v_total then
    raise exception 'Pembayaran tidak boleh kurang dari total';
  end if;

  update public.transactions
  set subtotal=v_subtotal,
      discount=p_discount,
      total=v_total,
      paid_amount=v_paid,
      change_amount=v_paid-v_total,
      payment_status='paid',
      payment_method=p_method,
      notes=p_notes,
      updated_at=now()
  where id=v_sale_id;

  insert into public.payments(transaction_type,transaction_id,amount,method,reference,notes)
  values('sale',v_sale_id,v_paid,p_method,v_invoice,p_notes);

  -- Ensure account setup and post a balanced journal automatically.
  insert into public.accounts(code,name,category,normal_balance)
  select '1001','Kas','asset','debit' where not exists (select 1 from public.accounts where code='1001');
  insert into public.accounts(code,name,category,normal_balance)
  select '1002','Bank','asset','debit' where not exists (select 1 from public.accounts where code='1002');
  insert into public.accounts(code,name,category,normal_balance)
  select '1101','Persediaan Barang','asset','debit' where not exists (select 1 from public.accounts where code='1101');
  insert into public.accounts(code,name,category,normal_balance)
  select '4001','Pendapatan Penjualan Produk','revenue','credit' where not exists (select 1 from public.accounts where code='4001');
  insert into public.accounts(code,name,category,normal_balance)
  select '4002','Pendapatan Grooming','revenue','credit' where not exists (select 1 from public.accounts where code='4002');
  insert into public.accounts(code,name,category,normal_balance)
  select '5001','Harga Pokok Penjualan','expense','debit' where not exists (select 1 from public.accounts where code='5001');

  v_revenue_code := case p_kind when 'grooming' then '4002' else '4001' end;
  v_cash_code := case p_method when 'bank' then '1002' else '1001' end;

  insert into public.journal_entries(journal_number,entry_date,reference_type,reference_id,description,posted)
  values(public.next_document_number('JRN'),now(),'sale',v_sale_id,'Penjualan '||v_invoice,true)
  returning id into v_journal_id;

  insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
  select v_journal_id,id,v_total,0,'Kas/Bank penerimaan penjualan setelah kembalian' from public.accounts where code=v_cash_code;
  insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
  select v_journal_id,id,0,v_total,'Pendapatan transaksi' from public.accounts where code=v_revenue_code;

  return jsonb_build_object(
    'id',v_sale_id,
    'invoice_number',v_invoice,
    'subtotal',v_subtotal,
    'total',v_total,
    'paid',v_paid,
    'change',v_paid-v_total
  );
end;
$$;

grant execute on function public.create_sale(text,text,text,jsonb,numeric,numeric,text,text) to anon, authenticated;
