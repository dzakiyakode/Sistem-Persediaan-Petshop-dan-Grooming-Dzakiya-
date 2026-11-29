-- Run after V2 and the create_sale patch.
-- Adds clear accounting journals and prevents product-only service returns.

insert into public.accounts(code,name,category,normal_balance)
select '1001','Kas','asset','debit' where not exists (select 1 from public.accounts where code='1001');
insert into public.accounts(code,name,category,normal_balance)
select '1002','Bank','asset','debit' where not exists (select 1 from public.accounts where code='1002');
insert into public.accounts(code,name,category,normal_balance)
select '1101','Persediaan Barang','asset','debit' where not exists (select 1 from public.accounts where code='1101');
insert into public.accounts(code,name,category,normal_balance)
select '1201','Piutang Usaha','asset','debit' where not exists (select 1 from public.accounts where code='1201');
insert into public.accounts(code,name,category,normal_balance)
select '2001','Utang Usaha','liability','credit' where not exists (select 1 from public.accounts where code='2001');
insert into public.accounts(code,name,category,normal_balance)
select '4001','Pendapatan Penjualan Produk','revenue','credit' where not exists (select 1 from public.accounts where code='4001');
insert into public.accounts(code,name,category,normal_balance)
select '4002','Pendapatan Grooming','revenue','credit' where not exists (select 1 from public.accounts where code='4002');
insert into public.accounts(code,name,category,normal_balance)
select '4004','Retur Penjualan','revenue','debit' where not exists (select 1 from public.accounts where code='4004');
insert into public.accounts(code,name,category,normal_balance)
select '5001','Harga Pokok Penjualan','expense','debit' where not exists (select 1 from public.accounts where code='5001');

-- COGS journal for every product sale detail.
create or replace function public.post_sale_cogs()
returns trigger language plpgsql security definer set search_path=public as $$
declare v_journal uuid; v_invoice text; v_cost numeric; v_sale_id uuid;
begin
  select coalesce(i.cost_price,0)*new.quantity into v_cost
  from public.items i where i.id=new.item_id and i.type='product';
  if coalesce(v_cost,0)<=0 then return new; end if;

  v_sale_id:=new.transaction_id;
  select invoice_number into v_invoice from public.transactions where id=v_sale_id;

  insert into public.journal_entries(journal_number,entry_date,reference_type,reference_id,description,posted)
  values(public.next_document_number('JRN'),now(),'sale_cogs',new.id,'HPP Penjualan '||coalesce(v_invoice,v_sale_id::text),true)
  returning id into v_journal;

  insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
  select v_journal,id,v_cost,0,'Harga pokok penjualan produk' from public.accounts where code='5001';
  insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
  select v_journal,id,0,v_cost,'Persediaan keluar' from public.accounts where code='1101';
  return new;
end;
$$;

drop trigger if exists post_sale_cogs_trigger on public.transaction_details;
create trigger post_sale_cogs_trigger
after insert on public.transaction_details
for each row execute function public.post_sale_cogs();

-- Replace sales return function: product-only, quantity-checked, and balanced journal.
create or replace function public.create_sales_return(p_sale_id uuid,p_items jsonb,p_reason text default null,p_restock boolean default true,p_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_number text; v_line jsonb; v_detail public.transaction_details%rowtype;
declare v_qty integer; v_returned integer; v_refund numeric:=0; v_cost numeric:=0; v_line_cost numeric:=0; v_journal uuid;
begin
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Item retur wajib diisi'; end if;
  if not exists (select 1 from public.transactions where id=p_sale_id and status='posted') then raise exception 'Transaksi penjualan tidak valid'; end if;

  v_number:=public.next_document_number('RET-SALE');
  insert into public.sales_returns(return_number,sale_id,reason,refund_amount,restock,status,notes)
  values(v_number,p_sale_id,p_reason,0,p_restock,'posted',p_notes) returning id into v_id;

  for v_line in select value from jsonb_array_elements(p_items) loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0);
    select td.* into v_detail from public.transaction_details td
    join public.items i on i.id=td.item_id
    where td.id=(v_line->>'sale_detail_id')::uuid and td.transaction_id=p_sale_id and i.type='product';
    if not found or v_qty<1 then raise exception 'Retur hanya berlaku untuk produk pada transaksi asal'; end if;

    select coalesce(sum(sri.quantity),0) into v_returned
    from public.sales_return_items sri join public.sales_returns sr on sr.id=sri.return_id
    where sri.sale_detail_id=v_detail.id and sr.status='posted';
    if v_returned+v_qty>v_detail.quantity then raise exception 'Jumlah retur melebihi jumlah produk yang dibeli'; end if;

    insert into public.sales_return_items(return_id,sale_detail_id,item_id,quantity,unit_price,line_total)
    values(v_id,v_detail.id,v_detail.item_id,v_qty,v_detail.unit_price,v_qty*v_detail.unit_price);
    v_refund:=v_refund+(v_qty*v_detail.unit_price);

    if p_restock then
      update public.items set stock=stock+v_qty,updated_at=now() where id=v_detail.item_id;
      select coalesce(cost_price,0)*v_qty into v_line_cost from public.items where id=v_detail.item_id;
      v_cost:=v_cost+coalesce(v_line_cost,0);
      insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,balance_after,notes)
      values(v_detail.item_id,'sales_return','sales_return',v_id,v_qty,(select stock from public.items where id=v_detail.item_id),'Retur penjualan '||v_number);
    end if;
  end loop;

  update public.sales_returns set refund_amount=v_refund where id=v_id;

  insert into public.journal_entries(journal_number,entry_date,reference_type,reference_id,description,posted)
  values(public.next_document_number('JRN'),now(),'sales_return',v_id,'Retur Penjualan '||v_number,true) returning id into v_journal;
  insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
  select v_journal,id,v_refund,0,'Retur dan potongan penjualan' from public.accounts where code='4004';
  insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
  select v_journal,id,0,v_refund,'Refund/Kas retur penjualan' from public.accounts where code='1001';

  if p_restock and v_cost>0 then
    insert into public.journal_entries(journal_number,entry_date,reference_type,reference_id,description,posted)
    values(public.next_document_number('JRN'),now(),'sales_return_stock',v_id,'Persediaan Kembali dari Retur '||v_number,true) returning id into v_journal;
    insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
    select v_journal,id,v_cost,0,'Persediaan barang kembali layak jual' from public.accounts where code='1101';
    insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
    select v_journal,id,0,v_cost,'Pembalikan harga pokok penjualan' from public.accounts where code='5001';
  end if;
  return v_id;
end;
$$;

-- Replace purchase return function: product-only, quantity-checked, and balanced journal.
create or replace function public.create_purchase_return(p_purchase_id uuid,p_items jsonb,p_reason text default null,p_refund_or_debit text default 'decrease_debt',p_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_number text; v_line jsonb; v_detail public.purchase_items%rowtype;
declare v_qty integer; v_returned integer; v_amount numeric:=0; v_journal uuid;
begin
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Item retur pembelian wajib diisi'; end if;
  if not exists (select 1 from public.purchases where id=p_purchase_id and status='posted') then raise exception 'Pembelian tidak valid'; end if;

  v_number:=public.next_document_number('RET-PUR');
  insert into public.purchase_returns(return_number,purchase_id,reason,refund_or_debit,amount,status,notes)
  values(v_number,p_purchase_id,p_reason,p_refund_or_debit,0,'posted',p_notes) returning id into v_id;

  for v_line in select value from jsonb_array_elements(p_items) loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0);
    select pi.* into v_detail from public.purchase_items pi
    join public.items i on i.id=pi.item_id
    where pi.id=(v_line->>'purchase_detail_id')::uuid and pi.purchase_id=p_purchase_id and i.type='product';
    if not found or v_qty<1 then raise exception 'Retur hanya berlaku untuk produk pada pembelian asal'; end if;

    select coalesce(sum(pri.quantity),0) into v_returned
    from public.purchase_return_items pri join public.purchase_returns pr on pr.id=pri.return_id
    where pri.purchase_item_id=v_detail.id and pr.status='posted';
    if v_returned+v_qty>v_detail.quantity then raise exception 'Jumlah retur melebihi jumlah produk yang dibeli'; end if;

    insert into public.purchase_return_items(return_id,purchase_item_id,item_id,quantity,unit_cost,line_total)
    values(v_id,v_detail.id,v_detail.item_id,v_qty,v_detail.unit_cost,v_qty*v_detail.unit_cost);
    v_amount:=v_amount+(v_qty*v_detail.unit_cost);

    update public.items set stock=stock-v_qty,updated_at=now() where id=v_detail.item_id;
    if (select stock from public.items where id=v_detail.item_id)<0 then raise exception 'Retur menyebabkan stok negatif'; end if;
    insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_out,balance_after,notes)
    values(v_detail.item_id,'purchase_return','purchase_return',v_id,v_qty,(select stock from public.items where id=v_detail.item_id),'Retur pembelian '||v_number);
  end loop;

  update public.purchase_returns set amount=v_amount where id=v_id;

  insert into public.journal_entries(journal_number,entry_date,reference_type,reference_id,description,posted)
  values(public.next_document_number('JRN'),now(),'purchase_return',v_id,'Retur Pembelian '||v_number,true) returning id into v_journal;
  insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
  select v_journal,id,v_amount,0,'Pengurangan utang atau refund pembelian' from public.accounts where code='2001';
  insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
  select v_journal,id,0,v_amount,'Persediaan dikembalikan kepada supplier' from public.accounts where code='1101';
  return v_id;
end;
$$;

grant execute on function public.create_sales_return(uuid,jsonb,text,boolean,text) to anon, authenticated;
grant execute on function public.create_purchase_return(uuid,jsonb,text,text,text) to anon, authenticated;
