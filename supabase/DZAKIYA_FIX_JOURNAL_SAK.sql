-- Run after DZAKIYA_SUPABASE_READY_V2.sql.
-- Adds balanced general-journal postings for existing and future expenses.

insert into public.accounts(code,name,category,normal_balance)
select '1001','Kas','asset','debit'
where not exists (select 1 from public.accounts where code='1001');

insert into public.accounts(code,name,category,normal_balance)
select '1002','Bank','asset','debit'
where not exists (select 1 from public.accounts where code='1002');

insert into public.accounts(code,name,category,normal_balance)
select '6001','Beban Operasional','expense','debit'
where not exists (select 1 from public.accounts where code='6001');

insert into public.accounts(code,name,category,normal_balance)
select '1101','Persediaan Barang','asset','debit'
where not exists (select 1 from public.accounts where code='1101');

insert into public.accounts(code,name,category,normal_balance)
select '2001','Utang Usaha','liability','credit'
where not exists (select 1 from public.accounts where code='2001');

alter table public.purchases
  add column if not exists paid_amount numeric(14,2) not null default 0;

create or replace function public.auto_journal_purchase()
returns trigger
language plpgsql
security definer
set search_path=public
as $$
declare
  v_journal_id uuid;
  v_paid numeric(14,2);
  v_cash_code text;
begin
  if new.status='cancelled' then
    return new;
  end if;

  v_paid := least(greatest(coalesce(new.paid_amount,0),0),new.total);
  v_cash_code := case
    when lower(coalesce(new.payment_method,'cash')) in ('bank','transfer') then '1002'
    else '1001'
  end;

  select id into v_journal_id
  from public.journal_entries
  where reference_type='purchase' and reference_id=new.id
  limit 1;

  if v_journal_id is null then
    insert into public.journal_entries(journal_number,entry_date,reference_type,reference_id,description,posted)
    values(
      public.next_document_number('JRN'),
      new.purchase_date,
      'purchase',
      new.id,
      'Pembelian Produk '||new.purchase_number,
      true
    )
    returning id into v_journal_id;
  end if;

  update public.journal_entry_lines
  set debit=new.total
  where journal_entry_id=v_journal_id and debit>0;

  if not exists (
    select 1 from public.journal_entry_lines
    where journal_entry_id=v_journal_id and debit>0
  ) and new.total>0 then
    insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
    select v_journal_id,id,new.total,0,'Persediaan produk masuk'
    from public.accounts where code='1101';
  end if;

  delete from public.journal_entry_lines
  where journal_entry_id=v_journal_id and credit>0;

  if v_paid>0 then
    insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
    select v_journal_id,id,0,v_paid,'Pembayaran pembelian'
    from public.accounts where code=v_cash_code;
  end if;

  if new.total-v_paid>0 then
    insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
    select v_journal_id,id,0,new.total-v_paid,'Utang usaha pembelian'
    from public.accounts where code='2001';
  end if;

  return new;
end;
$$;

drop trigger if exists purchases_auto_journal on public.purchases;
create trigger purchases_auto_journal
after update of total,status,payment_status,payment_method,paid_amount on public.purchases
for each row execute function public.auto_journal_purchase();

create or replace function public.create_purchase(
  p_supplier_id uuid,
  p_items jsonb,
  p_discount numeric default 0,
  p_additional_cost numeric default 0,
  p_paid numeric default 0,
  p_method text default 'cash',
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path=public
as $$
declare
  v_id uuid;
  v_number text;
  v_line jsonb;
  v_item public.items%rowtype;
  v_qty integer;
  v_cost numeric;
  v_subtotal numeric:=0;
  v_total numeric;
  v_paid numeric:=coalesce(p_paid,0);
begin
  if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then
    raise exception 'Item pembelian wajib diisi';
  end if;
  if v_paid<0 then
    raise exception 'Pembayaran tidak boleh negatif';
  end if;

  v_number:=public.next_document_number('PUR');
  insert into public.purchases(purchase_number,supplier_id,discount,additional_cost,payment_method,notes,status)
  values(v_number,p_supplier_id,p_discount,p_additional_cost,p_method,p_notes,'posted')
  returning id into v_id;

  for v_line in select value from jsonb_array_elements(p_items)
  loop
    v_qty:=coalesce((v_line->>'quantity')::integer,0);
    v_cost:=coalesce((v_line->>'unit_cost')::numeric,0);
    if v_qty<1 or v_cost<0 then
      raise exception 'Rincian pembelian tidak valid';
    end if;

    select * into v_item from public.items where id=(v_line->>'item_id')::uuid for update;
    if not found or v_item.type<>'product' then
      raise exception 'Produk pembelian tidak ditemukan';
    end if;

    insert into public.purchase_items(purchase_id,item_id,quantity,unit_cost,line_total)
    values(v_id,v_item.id,v_qty,v_cost,v_qty*v_cost);
    v_subtotal:=v_subtotal+(v_qty*v_cost);
    update public.items set stock=stock+v_qty,cost_price=v_cost,updated_at=now() where id=v_item.id;
    insert into public.stock_movements(item_id,movement_type,reference_type,reference_id,quantity_in,balance_after,notes)
    values(v_item.id,'purchase','purchase',v_id,v_qty,(select stock from public.items where id=v_item.id),'Pembelian '||v_number);
  end loop;

  v_total:=greatest(v_subtotal-coalesce(p_discount,0)+coalesce(p_additional_cost,0),0);
  if v_paid>v_total then
    raise exception 'Pembayaran melebihi total pembelian';
  end if;

  update public.purchases
  set subtotal=v_subtotal,
      total=v_total,
      paid_amount=v_paid,
      payment_status=case when v_paid>=v_total then 'paid' when v_paid>0 then 'partial' else 'unpaid' end,
      updated_at=now()
  where id=v_id;

  return jsonb_build_object('id',v_id,'purchase_number',v_number,'total',v_total);
end;
$$;

grant execute on function public.create_purchase(uuid,jsonb,numeric,numeric,numeric,text,text) to anon, authenticated;

create or replace function public.auto_journal_expense()
returns trigger
language plpgsql
security definer
set search_path=public
as $$
declare
  v_journal_id uuid;
  v_cash_code text;
begin
  if new.status='cancelled' then
    return new;
  end if;

  if exists (
    select 1 from public.journal_entries
    where reference_type='expense' and reference_id=new.id
  ) then
    return new;
  end if;

  v_cash_code := case
    when lower(coalesce(new.payment_method,'cash')) in ('bank','transfer') then '1002'
    else '1001'
  end;

  insert into public.journal_entries(journal_number,entry_date,reference_type,reference_id,description,posted)
  values(
    public.next_document_number('JRN'),
    new.expense_date,
    'expense',
    new.id,
    'Pengeluaran '||coalesce(new.category,'Operasional')||' - '||coalesce(new.description,''),
    true
  )
  returning id into v_journal_id;

  insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
  select v_journal_id,id,new.amount,0,'Beban '||coalesce(new.category,'Operasional')
  from public.accounts where code='6001';

  insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
  select v_journal_id,id,0,new.amount,'Pembayaran pengeluaran'
  from public.accounts where code=v_cash_code;

  return new;
end;
$$;

drop trigger if exists expenses_auto_journal on public.expenses;
create trigger expenses_auto_journal
after insert on public.expenses
for each row execute function public.auto_journal_expense();

do $$
declare
  v_expense public.expenses%rowtype;
  v_journal_id uuid;
  v_cash_code text;
begin
  for v_expense in
    select e.*
    from public.expenses e
    where e.status <> 'cancelled'
      and not exists (
        select 1 from public.journal_entries j
        where j.reference_type='expense' and j.reference_id=e.id
      )
  loop
    v_cash_code := case
      when lower(coalesce(v_expense.payment_method,'cash')) in ('bank','transfer') then '1002'
      else '1001'
    end;

    insert into public.journal_entries(journal_number,entry_date,reference_type,reference_id,description,posted)
    values(
      public.next_document_number('JRN'),
      v_expense.expense_date,
      'expense',
      v_expense.id,
      'Pengeluaran '||coalesce(v_expense.category,'Operasional')||' - '||coalesce(v_expense.description,''),
      true
    )
    returning id into v_journal_id;

    insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
    select v_journal_id,id,v_expense.amount,0,'Beban '||coalesce(v_expense.category,'Operasional')
    from public.accounts where code='6001';

    insert into public.journal_entry_lines(journal_entry_id,account_id,debit,credit,description)
    select v_journal_id,id,0,v_expense.amount,'Pembayaran pengeluaran'
    from public.accounts where code=v_cash_code;
  end loop;
end;
$$;

grant execute on function public.auto_journal_expense() to anon, authenticated;

-- Historical paid amounts can be inferred for fully paid purchases. Partial amounts
-- are not stored in older records and cannot be reconstructed, so those remain payable.
update public.purchases
set paid_amount=case when payment_status='paid' then total else 0 end
where status <> 'cancelled';

-- Re-evaluate existing purchases and create any missing purchase journal.
update public.purchases
set payment_status=payment_status
where status <> 'cancelled';

-- Net cash receipts equal the sale total; any excess tender is change returned.
update public.journal_entry_lines line
set debit=transaction_row.total,
    description='Kas/Bank penerimaan penjualan setelah kembalian'
from public.journal_entries entry
join public.transactions transaction_row on transaction_row.id=entry.reference_id
join public.accounts cash_account on cash_account.code in ('1001','1002')
where entry.id=line.journal_entry_id
  and entry.reference_type='sale'
  and cash_account.id=line.account_id
  and line.debit>0;
