-- RPC CRUD helpers for supplier, pet, booking, sales return, and purchase return modules.
-- Run after migrations 2026112801 through 2026112803.

create or replace function public.create_supplier(p_code text,p_name text,p_contact_name text default null,p_phone text default null,p_email text default null,p_address text default null,p_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid;
begin
  if nullif(trim(p_name),'') is null then raise exception 'Nama supplier wajib diisi'; end if;
  insert into public.suppliers(code,name,contact_name,phone,email,address,notes,active)
  values(nullif(trim(p_code),''),trim(p_name),nullif(trim(p_contact_name),''),nullif(trim(p_phone),''),nullif(trim(p_email),''),nullif(trim(p_address),''),nullif(trim(p_notes),''),true)
  on conflict(code) do update set name=excluded.name,contact_name=excluded.contact_name,phone=excluded.phone,email=excluded.email,address=excluded.address,notes=excluded.notes,active=true
  returning id into v_id;
  return v_id;
end $$;

create or replace function public.create_pet(p_customer_id uuid,p_name text,p_species text default null,p_breed text default null,p_sex text default null,p_birth_date date default null,p_weight_kg numeric default null,p_allergies text default null,p_special_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid;
begin
  if p_customer_id is null or nullif(trim(p_name),'') is null then raise exception 'Pemilik dan nama hewan wajib diisi'; end if;
  if not exists (select 1 from public.customers where id=p_customer_id) then raise exception 'Pelanggan tidak ditemukan'; end if;
  insert into public.pets(customer_id,name,species,breed,sex,birth_date,weight_kg,allergies,special_notes,active)
  values(p_customer_id,trim(p_name),nullif(trim(p_species),''),nullif(trim(p_breed),''),nullif(trim(p_sex),''),p_birth_date,p_weight_kg,nullif(trim(p_allergies),''),nullif(trim(p_special_notes),''),true)
  returning id into v_id;
  return v_id;
end $$;

create or replace function public.create_booking(p_customer_id uuid,p_pet_id uuid,p_item_id uuid,p_booking_at timestamptz,p_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_number text; v_item public.items%rowtype;
begin
  if p_customer_id is null or p_item_id is null or p_booking_at is null then raise exception 'Pelanggan, layanan, dan jadwal wajib diisi'; end if;
  select * into v_item from public.items where id=p_item_id and type='service' and active=true;
  if not found then raise exception 'Layanan grooming tidak valid'; end if;
  v_number:=public.next_document_number('BOOK');
  insert into public.bookings(booking_number,customer_id,pet_id,item_id,booking_at,estimated_minutes,price,status,notes)
  values(v_number,p_customer_id,nullif(p_pet_id,'00000000-0000-0000-0000-000000000000'),p_item_id,p_booking_at,v_item.duration_minutes,v_item.price,'waiting',nullif(trim(p_notes),''))
  returning id into v_id;
  return v_id;
end $$;

create or replace function public.create_sales_return(p_sale_id uuid,p_items jsonb,p_reason text default null,p_restock boolean default true,p_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_number text; v_line jsonb; v_detail public.transaction_details%rowtype; v_qty integer; v_returned integer; v_refund numeric:=0;
begin
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Item retur wajib diisi'; end if;
  if not exists (select 1 from public.transactions where id=p_sale_id and status='posted') then raise exception 'Transaksi penjualan tidak valid'; end if;
  v_number:=public.next_document_number('RET-SALE');
  insert into public.sales_returns(return_number,sale_id,reason,refund_amount,restock,status,notes)
  values(v_number,p_sale_id,nullif(trim(p_reason),''),0,p_restock,'posted',nullif(trim(p_notes),'')) returning id into v_id;

  for v_line in select value from jsonb_array_elements(p_items) loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0);
    if v_qty<1 then raise exception 'Jumlah retur minimal 1'; end if;
    select * into v_detail from public.transaction_details where id=(v_line->>'saleDetailId')::uuid and transaction_id=p_sale_id;
    if not found then raise exception 'Rincian penjualan tidak ditemukan'; end if;
    select coalesce(sum(sri.quantity),0) into v_returned from public.sales_return_items sri
    join public.sales_returns sr on sr.id=sri.return_id
    where sri.sale_detail_id=v_detail.id and sr.status='posted';
    if v_returned+v_qty>v_detail.quantity then raise exception 'Jumlah retur melebihi jumlah pembelian'; end if;

    insert into public.sales_return_items(return_id,sale_detail_id,item_id,quantity,unit_price,line_total)
    values(v_id,v_detail.id,v_detail.item_id,v_qty,v_detail.unit_price,v_qty*v_detail.unit_price);
    v_refund:=v_refund+v_qty*v_detail.unit_price;

    if p_restock then
      update public.items set stock=stock+v_qty,updated_at=now() where id=v_detail.item_id;
      insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,quantity_out,balance_after,notes)
      values(v_detail.item_id,'sales_return','sales_return',v_id,v_qty,0,(select stock from public.items where id=v_detail.item_id),'Retur penjualan '||v_number);
    end if;
  end loop;

  update public.sales_returns set refund_amount=v_refund where id=v_id;
  perform public.create_journal_entry('sales_return',v_id,'Retur penjualan '||v_number,jsonb_build_array(jsonb_build_object('account_code','4004','debit',v_refund,'description','Retur penjualan'),jsonb_build_object('account_code','1001','credit',v_refund,'description','Refund kas retur penjualan')));
  return v_id;
end $$;

create or replace function public.create_purchase_return(p_purchase_id uuid,p_items jsonb,p_reason text default null,p_refund_or_debit text default 'decrease_debt',p_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_number text; v_line jsonb; v_detail public.purchase_items%rowtype; v_qty integer; v_returned integer; v_amount numeric:=0;
begin
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Item retur pembelian wajib diisi'; end if;
  if p_refund_or_debit not in ('refund','decrease_debt') then raise exception 'Jenis pengurangan tidak valid'; end if;
  if not exists (select 1 from public.purchases where id=p_purchase_id and status='posted') then raise exception 'Pembelian tidak valid'; end if;
  v_number:=public.next_document_number('RET-PUR');
  insert into public.purchase_returns(return_number,purchase_id,reason,refund_or_debit,amount,status,notes)
  values(v_number,p_purchase_id,nullif(trim(p_reason),''),p_refund_or_debit,0,'posted',nullif(trim(p_notes),'')) returning id into v_id;

  for v_line in select value from jsonb_array_elements(p_items) loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0);
    if v_qty<1 then raise exception 'Jumlah retur minimal 1'; end if;
    select * into v_detail from public.purchase_items where id=(v_line->>'purchaseItemId')::uuid and purchase_id=p_purchase_id;
    if not found then raise exception 'Rincian pembelian tidak ditemukan'; end if;
    select coalesce(sum(pri.quantity),0) into v_returned from public.purchase_return_items pri
    join public.purchase_returns pr on pr.id=pri.return_id
    where pri.purchase_item_id=v_detail.id and pr.status='posted';
    if v_returned+v_qty>v_detail.quantity then raise exception 'Jumlah retur melebihi jumlah pembelian'; end if;

    insert into public.purchase_return_items(return_id,purchase_item_id,item_id,quantity,unit_cost,line_total)
    values(v_id,v_detail.id,v_detail.item_id,v_qty,v_detail.unit_cost,v_qty*v_detail.unit_cost);
    v_amount:=v_amount+v_qty*v_detail.unit_cost;

    update public.items set stock=stock-v_qty,updated_at=now() where id=v_detail.item_id;
    if (select stock from public.items where id=v_detail.item_id)<0 then raise exception 'Retur pembelian menyebabkan stok negatif'; end if;
    insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,quantity_out,balance_after,notes)
    values(v_detail.item_id,'purchase_return','purchase_return',v_id,0,v_qty,(select stock from public.items where id=v_detail.item_id),'Retur pembelian '||v_number);
  end loop;

  update public.purchase_returns set amount=v_amount where id=v_id;
  perform public.create_journal_entry('purchase_return',v_id,'Retur pembelian '||v_number,jsonb_build_array(jsonb_build_object('account_code','2001','debit',v_amount,'description','Pengurangan utang retur'),jsonb_build_object('account_code','1101','credit',v_amount,'description','Persediaan dikembalikan')));
  return v_id;
end $$;

grant execute on function public.create_supplier(text,text,text,text,text,text,text) to anon, authenticated;
grant execute on function public.create_pet(uuid,text,text,text,text,date,numeric,text,text) to anon, authenticated;
grant execute on function public.create_booking(uuid,uuid,uuid,timestamptz,text) to anon, authenticated;
grant execute on function public.create_sales_return(uuid,jsonb,text,boolean,text) to anon, authenticated;
grant execute on function public.create_purchase_return(uuid,jsonb,text,text,text) to anon, authenticated;
