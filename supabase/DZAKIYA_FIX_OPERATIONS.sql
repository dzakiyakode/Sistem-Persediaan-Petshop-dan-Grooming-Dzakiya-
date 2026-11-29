-- Run after DZAKIYA_SUPABASE_READY_V2.sql and DZAKIYA_FIX_CREATE_SALE.sql

create or replace function public.create_sales_return(p_sale_id uuid,p_items jsonb,p_reason text default null,p_restock boolean default true,p_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_number text; v_line jsonb; v_detail public.transaction_details%rowtype; v_qty integer; v_refund numeric:=0;
begin
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Item retur wajib diisi'; end if;
  if not exists (select 1 from public.transactions where id=p_sale_id and status='posted') then raise exception 'Transaksi penjualan tidak valid'; end if;
  v_number:=public.next_document_number('RET-SALE');
  insert into public.sales_returns(return_number,sale_id,reason,refund_amount,restock,status,notes)
  values(v_number,p_sale_id,p_reason,0,p_restock,'posted',p_notes) returning id into v_id;
  for v_line in select value from jsonb_array_elements(p_items) loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0);
    select * into v_detail from public.transaction_details where id=(v_line->>'sale_detail_id')::uuid and transaction_id=p_sale_id;
    if not found or v_qty<1 then raise exception 'Rincian penjualan atau jumlah retur tidak valid'; end if;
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
  return v_id;
end;
$$;

create or replace function public.create_purchase_return(p_purchase_id uuid,p_items jsonb,p_reason text default null,p_refund_or_debit text default 'decrease_debt',p_notes text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_number text; v_line jsonb; v_detail public.purchase_items%rowtype; v_qty integer; v_amount numeric:=0;
begin
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Item retur pembelian wajib diisi'; end if;
  if not exists (select 1 from public.purchases where id=p_purchase_id and status='posted') then raise exception 'Pembelian tidak valid'; end if;
  v_number:=public.next_document_number('RET-PUR');
  insert into public.purchase_returns(return_number,purchase_id,reason,refund_or_debit,amount,status,notes)
  values(v_number,p_purchase_id,p_reason,p_refund_or_debit,0,'posted',p_notes) returning id into v_id;
  for v_line in select value from jsonb_array_elements(p_items) loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0);
    select * into v_detail from public.purchase_items where id=(v_line->>'purchase_detail_id')::uuid and purchase_id=p_purchase_id;
    if not found or v_qty<1 or v_detail.quantity<v_qty then raise exception 'Rincian pembelian atau jumlah retur tidak valid'; end if;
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

grant execute on function public.create_sales_return(uuid,jsonb,text,boolean,text) to anon, authenticated;
grant execute on function public.create_purchase_return(uuid,jsonb,text,text,text) to anon, authenticated;

-- Automatic purchase journal when purchase total is posted
insert into public.accounts(code,name,category,normal_balance)
select '1001','Kas','asset','debit' where not exists (select 1 from public.accounts where code='1001');
insert into public.accounts(code,name,category,normal_balance)
select '1002','Bank','asset','debit' where not exists (select 1 from public.accounts where code='1002');
insert into public.accounts(code,name,category,normal_balance)
select '1101','Persediaan Barang','asset','debit' where not exists (select 1 from public.accounts where code='1101');
insert into public.accounts(code,name,category,normal_balance)
select '2001','Utang Usaha','liability','credit' where not exists (select 1 from public.accounts where code='2001');

create or replace function public.auto_journal_purchase()
returns trigger language plpgsql security definer set search_path=public as $$
declare v_journal uuid; v_paid numeric := 0;
begin
  if new.status='cancelled' then return new; end if;
  if exists (select 1 from public.journal_entries where reference_type='purchase' and reference_id=new.id) then return new; end if;

  insert into public.journal_entries(journal_number,entry_date,reference_type,reference_id,description,posted)
  values(public.next_document_number('JRN'),now(),'purchase',new.id,'Pembelian '||new.purchase_number,true)
  returning id into v_journal;

  insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
  select v_journal,id,new.total,0,'Persediaan masuk' from public.accounts where code='1101';
  insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
  select v_journal,id,0,new.total,'Utang pembelian' from public.accounts where code='2001';
  return new;
end;
$$;

drop trigger if exists purchases_auto_journal on public.purchases;
create trigger purchases_auto_journal
after update of total,status on public.purchases
for each row execute function public.auto_journal_purchase();
