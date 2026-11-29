-- Remove authentication requirement for the public Dzakiya website.
-- Run this migration after 2026112801_full_upgrade.sql.

alter table public.customers disable row level security;
alter table public.items disable row level security;
alter table public.transactions disable row level security;
alter table public.transaction_details disable row level security;
alter table public.profiles disable row level security;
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

grant execute on function public.create_sale(text,text,text,jsonb,numeric,numeric,text,text) to anon, authenticated;
grant execute on function public.create_purchase(uuid,jsonb,numeric,numeric,numeric,text,text) to anon, authenticated;
grant execute on function public.adjust_stock(uuid,integer,text) to anon, authenticated;
grant execute on function public.complete_booking(uuid,jsonb) to anon, authenticated;
grant execute on function public.record_expense(text,text,numeric,text,text,text) to anon, authenticated;
grant execute on function public.create_journal_entry(text,uuid,text,jsonb) to anon, authenticated;
grant execute on function public.next_document_number(text) to anon, authenticated;
