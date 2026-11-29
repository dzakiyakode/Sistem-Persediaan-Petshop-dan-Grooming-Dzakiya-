const currency = new Intl.NumberFormat('id-ID', {
  style: 'currency',
  currency: 'IDR',
  maximumFractionDigits: 0
});
const SUPABASE_URL = 'https://xrgclmhojwxlhpymsaxm.supabase.co';
const SUPABASE_PUBLISHABLE_KEY = 'sb_publishable_53ryJOgMG0794ZXU7s0o_A_UZyep5A4';

const state = {
  items: [],
  transactions: [],
  purchases: [],
  customers: [],
  journalEntries: [],
  returnLineData: { kind: null, lines: [], returnedByDetail: new Map() },
  catalogFilter: 'all',
  transactionFilter: 'sale',
  catalogSearch: '',
  activeView: 'ringkasan',
  toastTimer: null
};

const byId = (id) => document.getElementById(id);
const normalizedName = (value) => String(value ?? '').trim().replace(/\s+/g, ' ').toLocaleLowerCase('id');
const escapeHtml = (value) => String(value ?? '').replace(/[&<>"']/g, (character) => ({
  '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
}[character]));
const rupiah = (amount) => currency.format(Number(amount) || 0);

async function supabaseRequest(endpoint, options = {}) {
  let response;
  try {
    response = await fetch(`${SUPABASE_URL}/rest/v1/${endpoint}`, {
      ...options,
      headers: {
        apikey: SUPABASE_PUBLISHABLE_KEY,
        Authorization: 'Bearer ' + SUPABASE_PUBLISHABLE_KEY,
        'Content-Type': 'application/json',
        ...(options.headers || {})
      }
    });
  } catch {
    throw new Error('Tidak dapat menghubungi Supabase. Periksa koneksi internet dan URL project.');
  }
  const payload = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(payload.message || 'Permintaan tidak dapat diproses.');
  return payload;
}

async function api(path, options = {}) {
  const url = new URL(path, location.href);
  const routePath = path.startsWith('/') ? path.split('?')[0] : url.pathname;
  const method = options.method || 'GET';

  if (routePath === '/api/health') {
    await supabaseRequest('items?select=id&limit=1');
    return { configured: true };
  }

  if (routePath === '/api/items' && method === 'GET') {
    const type = url.searchParams.get('type');
    const filter = type ? `&type=eq.${encodeURIComponent(type)}` : '';
    return supabaseRequest(`items?select=*&order=type.asc,name.asc${filter}`);
  }

  if (routePath === '/api/items' && method === 'POST') {
    const body = JSON.parse(options.body || '{}');
    const item = {
      name: String(body.name || '').trim(),
      type: body.type,
      category: String(body.category || 'Umum').trim() || 'Umum',
      price: Number(body.price),
      stock: body.type === 'product' ? Math.max(0, Math.floor(Number(body.stock) || 0)) : 0,
      low_stock_threshold: body.type === 'product' ? Math.max(0, Math.floor(Number(body.lowStockThreshold) || 0)) : 0
    };
    const created = await supabaseRequest('items', {
      method: 'POST',
      headers: { Prefer: 'return=representation' },
      body: JSON.stringify(item)
    });
    return created[0];
  }

  if (routePath === '/api/summary') {
    const [items, transactions] = await Promise.all([
      supabaseRequest('items?select=id,type,stock,low_stock_threshold'),
      supabaseRequest('transactions?select=id,kind,total,created_at&status=eq.posted&order=created_at.desc&limit=1000')
    ]);
    const now = new Date();
    const monthTransactions = transactions.filter((transaction) => {
      const date = new Date(transaction.created_at);
      return date.getFullYear() === now.getFullYear() && date.getMonth() === now.getMonth();
    });
    return {
      productCount: items.filter((item) => item.type === 'product').length,
      serviceCount: items.filter((item) => item.type === 'service').length,
      lowStockCount: items.filter((item) => item.type === 'product' && item.stock <= item.low_stock_threshold).length,
      stockUnits: items.filter((item) => item.type === 'product').reduce((sum, item) => sum + item.stock, 0),
      monthlyRevenue: monthTransactions.reduce((sum, transaction) => sum + Number(transaction.total), 0),
      monthlyTransactionCount: monthTransactions.length
    };
  }

  if (routePath === '/api/customers') {
    return supabaseRequest('customers?select=id,name,phone,address,notes,created_at&order=name.asc');
  }

  if (routePath === '/api/transactions' && method === 'GET') {
    return supabaseRequest('transactions?select=*,customer:customers(id,name,phone),transaction_details(id,quantity,unit_price,line_total,item:items(id,name,type))&status=eq.posted&order=created_at.desc&limit=100');
  }

  if (routePath === '/api/transactions' && method === 'POST') {
    const body = JSON.parse(options.body || '{}');
    return supabaseRequest('rpc/create_sale', {
      method: 'POST',
      body: JSON.stringify({
        p_customer_name: body.customerName,
        p_customer_phone: body.customerPhone || null,
        p_kind: body.kind,
        p_items: body.items,
        p_discount: Number(body.discount) || 0,
        p_paid: body.paidAmount == null ? null : Number(body.paidAmount),
        p_method: body.paymentMethod || 'cash',
        p_notes: body.notes || null
      })
    });
  }

  throw new Error('Endpoint tidak ditemukan.');
}

function showToast(message, isError = false) {
  const toast = byId('toast');
  toast.textContent = message;
  toast.classList.toggle('is-error', isError);
  toast.classList.add('is-visible');
  clearTimeout(state.toastTimer);
  state.toastTimer = setTimeout(() => toast.classList.remove('is-visible'), 3200);
}

function setConnection(configured, message = '') {
  const status = byId('connection-status');
  status.classList.toggle('is-online', configured);
  status.classList.toggle('is-offline', !configured);
  status.querySelector('span:last-child').textContent = configured ? 'Supabase aktif' : 'Belum terhubung';
  const error = byId('page-error');
  if (!configured) {
    error.hidden = false;
    error.innerHTML = `<strong>Belum dapat terhubung ke Supabase.</strong> ${escapeHtml(message || 'Periksa koneksi internet, URL dan publishable key Supabase, lalu jalankan supabase/DZAKIYA_DATABASE_SCHEMA.sql di SQL Editor.')}`;
  } else {
    error.hidden = true;
  }
}

const moduleViews = ['ringkasan','katalog','transaksi','pelanggan','pemasok','retur','hewan','laporan'];

function setView(view) {
  if (!moduleViews.includes(view)) return;
  state.activeView = view;
  document.querySelectorAll('.view-panel').forEach((panel) => {
    const visible = panel.id === `view-${view}`;
    panel.hidden = !visible;
    panel.classList.toggle('is-visible', visible);
  });
  document.querySelectorAll('.nav-link').forEach((link) => {
    const active = link.dataset.view === view;
    link.classList.toggle('is-active', active);
    if (active) link.setAttribute('aria-current', 'page');
    else link.removeAttribute('aria-current');
  });
  byId('current-page').textContent = view.charAt(0).toUpperCase() + view.slice(1);
  if (location.hash !== `#${view}`) history.replaceState(null, '', `#${view}`);
  if (view !== 'ringkasan') loadModuleData(view);
}

function renderSummary(summary) {
  byId('monthly-revenue').textContent = rupiah(summary.monthlyRevenue);
  byId('product-count').textContent = summary.productCount;
  byId('stock-units').textContent = summary.stockUnits;
  byId('low-stock-count').textContent = summary.lowStockCount;
  const count = Number(summary.monthlyTransactionCount) || 0;
  byId('monthly-transactions').textContent = count
    ? `${count} transaksi tercatat bulan ini`
    : 'Belum ada transaksi bulan ini';

  const lowStock = state.items.filter((item) => item.type === 'product' && item.stock <= item.low_stock_threshold);
  const body = byId('low-stock-table');
  if (!lowStock.length) {
    body.innerHTML = '<tr><td colspan="4"><div class="empty-state compact-empty"><span class="empty-icon">✓</span><strong>Stok aman semua</strong><span>Produk yang perlu restock akan muncul di sini.</span></div></td></tr>';
    return;
  }
  body.innerHTML = lowStock.slice(0, 5).map((item) => `
    <tr>
      <td><span class="item-name">${escapeHtml(item.name)}</span></td>
      <td>${escapeHtml(item.category)}</td>
      <td><strong class="stock-number ${item.stock === 0 ? 'is-zero' : ''}">${item.stock}</strong><span class="stock-unit"> unit</span></td>
      <td><span class="status-pill ${item.stock === 0 ? 'pill-empty' : 'pill-low'}">${item.stock === 0 ? 'Habis' : 'Menipis'}</span></td>
    </tr>`).join('');
}

function renderCatalog() {
  const query = state.catalogSearch.trim().toLocaleLowerCase('id');
  const filtered = state.items.filter((item) => {
    const matchesType = state.catalogFilter === 'all' || item.type === state.catalogFilter;
    const matchesText = !query || `${item.name} ${item.category}`.toLocaleLowerCase('id').includes(query);
    return matchesType && matchesText;
  });
  const body = byId('catalog-table');
  if (!filtered.length) {
    body.innerHTML = '<tr><td class="loading-cell" colspan="7">Belum ada item yang cocok.</td></tr>';
    return;
  }
  body.innerHTML = filtered.map((item) => {
    const isProduct = item.type === 'product';
    const status = !isProduct ? '<span class="status-pill pill-service">Aktif</span>'
      : item.stock === 0 ? '<span class="status-pill pill-empty">Habis</span>'
        : item.stock <= item.low_stock_threshold ? '<span class="status-pill pill-low">Menipis</span>'
          : '<span class="status-pill pill-good">Tersedia</span>';
    return `<tr>
      <td><span class="item-name">${escapeHtml(item.name)}</span></td>
      <td>${escapeHtml(item.category)}</td>
      <td><span class="type-label ${isProduct ? 'type-product' : 'type-service'}">${isProduct ? 'Produk' : 'Layanan'}</span></td>
      <td class="price-cell">${rupiah(item.price)}</td>
      <td>${isProduct ? `${item.stock} <span class="stock-unit">unit</span>` : '<span class="stock-unit">Tidak berlaku</span>'}</td>
      <td>${status}</td>
      <td><div class="table-actions"><button class="action-button action-edit" type="button" data-edit-item="${item.id}" aria-label="Edit ${escapeHtml(item.name)}" title="Edit item"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m14 5 5 5M4 20l4.5-1 10.8-10.8a2.1 2.1 0 0 0-3-3L5.5 16 4 20Z"/></svg><span>Edit</span></button><button class="action-button action-delete" type="button" data-delete-item="${item.id}" aria-label="Hapus ${escapeHtml(item.name)}" title="Hapus item"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h16m-10 4v6m4-6v6M6.5 7l1 13h9l1-13M9 7V4h6v3"/></svg><span>Hapus</span></button></div></td>
    </tr>`
  }).join('');
}

function renderCustomers() {
  byId('customer-count').textContent = `${state.customers.length} pelanggan`;
  const table = byId('customers-table');
  const suggestions = byId('customer-options');
  if (!state.customers.length) {
    table.innerHTML = '<tr><td class="loading-cell" colspan="5">Belum ada pelanggan.</td></tr>';
    suggestions.replaceChildren();
    return;
  }
  table.innerHTML = state.customers.map((customer) => `
    <tr>
      <td><span class="item-name">${escapeHtml(customer.name)}</span></td>
      <td>${escapeHtml(customer.phone || 'Belum dicatat')}</td>
      <td>${escapeHtml(customer.address || '-')}</td>
      <td>${formatDate(customer.created_at)}</td>
      <td><div class="table-actions"><button class="action-button action-edit" type="button" data-edit-customer="${customer.id}" aria-label="Edit ${escapeHtml(customer.name)}" title="Edit pelanggan"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m14 5 5 5M4 20l4.5-1 10.8-10.8a2.1 2.1 0 0 0-3-3L5.5 16 4 20Z"/></svg><span>Edit</span></button><button class="action-button action-delete" type="button" data-delete-customer="${customer.id}" aria-label="Hapus ${escapeHtml(customer.name)}" title="Hapus pelanggan"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h16m-10 4v6m4-6v6M6.5 7l1 13h9l1-13M9 7V4h6v3"/></svg><span>Hapus</span></button></div></td>
    </tr>`).join('');
  const uniqueNames = new Map();
  state.customers.forEach((customer) => {
    const key = normalizedName(customer.name);
    if (!uniqueNames.has(key)) uniqueNames.set(key, customer);
  });
  suggestions.innerHTML = [...uniqueNames.values()].map((customer) => `<option value="${escapeHtml(customer.name)}"></option>`).join('');
}

function formatDate(value) {
  return new Intl.DateTimeFormat('id-ID', { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' }).format(new Date(value));
}

function transactionKind(kind) {
  return kind === 'grooming'
    ? '<span class="type-label type-service">Grooming</span>'
    : '<span class="type-label type-product">Penjualan</span>';
}

function transactionDetail(transaction) {
  return (transaction.transaction_details || []).map((detail) =>
    `${escapeHtml(detail.item?.name || 'Item')} <span class="detail-quantity"> ×  ${detail.quantity}</span>`
  ).join('<span class="detail-separator">, </span>');
}

function recordActions(editAttribute, deleteAttribute, id, label) {
  const safeId = escapeHtml(id);
  const safeLabel = escapeHtml(label);
  return `<div class="table-actions"><button class="action-button action-edit" type="button" ${editAttribute}="${safeId}" aria-label="Edit ${safeLabel}" title="Edit"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m14 5 5 5M4 20l4.5-1 10.8-10.8a2.1 2.1 0 0 0-3-3L5.5 16 4 20Z"/></svg><span>Edit</span></button><button class="action-button action-delete" type="button" ${deleteAttribute}="${safeId}" aria-label="Hapus ${safeLabel}" title="Hapus"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h16m-10 4v6m4-6v6M6.5 7l1 13h9l1-13M9 7V4h6v3"/></svg><span>Hapus</span></button></div>`;
}

function renderTransactions() {
  const body = byId('transactions-table');
  byId('transaction-contact-heading').textContent = state.transactionFilter === 'purchase' ? 'PEMASOK' : 'PELANGGAN';
  if (state.transactionFilter === 'purchase') {
    byId('transaction-count').textContent = `${state.purchases.length} pembelian`;
    if (!state.purchases.length) {
      body.innerHTML = '<tr><td class="loading-cell" colspan="6">Belum ada pembelian.</td></tr>';
      return;
    }
    body.innerHTML = state.purchases.map((purchase) => `<tr>
      <td><span class="date-cell">${formatDate(purchase.purchase_date)}</span></td>
      <td><strong class="item-name">${escapeHtml(purchase.supplier?.name || 'Pemasok')}</strong></td>
      <td class="detail-cell"><strong>Pembelian Produk</strong>${(purchase.purchase_items || []).map((line) => `<span class="purchase-detail">${escapeHtml(line.item?.name || 'Produk')} × ${line.quantity}</span>`).join('')}</td>
      <td><span class="type-label type-product">Pembelian Produk</span></td>
      <td class="price-cell">${rupiah(purchase.total)}</td>
      <td>${recordActions('data-edit-purchase', 'data-delete-purchase', purchase.id, purchase.purchase_number)}</td>
    </tr>`).join('');
    return;
  }

  const transactions = state.transactions.filter((transaction) =>
    state.transactionFilter === 'all' || transaction.kind === state.transactionFilter
  );
  byId('transaction-count').textContent = `${transactions.length} transaksi`;
  if (!transactions.length) {
    body.innerHTML = '<tr><td class="loading-cell" colspan="6">Belum ada transaksi.</td></tr>';
    return;
  }
  body.innerHTML = transactions.map((transaction) => `<tr>
    <td><span class="date-cell">${formatDate(transaction.created_at)}</span></td>
    <td><strong class="item-name">${escapeHtml(transaction.customer_name_snapshot || transaction.customer?.name || 'Pelanggan')}</strong><span class="customer-phone">${escapeHtml(transaction.customer_phone_snapshot || transaction.customer?.phone || '')}</span></td>
    <td class="detail-cell">${transactionDetail(transaction)}</td>
    <td>${transactionKind(transaction.kind)}</td>
    <td class="price-cell">${rupiah(transaction.total)}</td>
    <td>${recordActions('data-edit-transaction', 'data-delete-transaction', transaction.id, transaction.invoice_number || 'transaksi')}</td>
  </tr>`).join('');
}

function renderRecentTransactions() {
  const container = byId('recent-transactions');
  if (!state.transactions.length) {
    container.innerHTML = '<div class="empty-state"><span class="empty-icon">↗</span><strong>Belum ada aktivitas</strong><span>Transaksi baru akan muncul di sini.</span></div>';
    return;
  }
  container.innerHTML = state.transactions.slice(0, 4).map((transaction) => `
    <article class="activity-item">
      <span class="activity-icon ${transaction.kind === 'grooming' ? 'activity-grooming' : 'activity-sale'}" aria-hidden="true">${transaction.kind === 'grooming' ? '✳' : '↗'}</span>
      <div class="activity-copy"><strong>${escapeHtml(transaction.customer_name_snapshot || transaction.customer?.name || 'Pelanggan')}</strong><span>${transaction.kind === 'grooming' ? 'Transaksi grooming' : 'Transaksi produk'} · ${formatDate(transaction.created_at)}</span></div>
      <strong class="activity-amount">${rupiah(transaction.total)}</strong>
    </article>`).join('');
}

function journalReferenceType(type) {
  return ({
    sale: 'Penjualan',
    sale_correction: 'Koreksi Penjualan',
    sale_cancellation: 'Pembatalan Penjualan',
    sale_cogs_correction: 'Koreksi HPP Penjualan',
    sale_cogs_cancellation: 'Pembatalan HPP Penjualan',
    purchase: 'Pembelian Produk',
    purchase_correction: 'Koreksi Pembelian',
    purchase_cancellation: 'Pembatalan Pembelian',
    sales_return: 'Retur Penjualan',
    sales_return_correction: 'Koreksi Retur Penjualan',
    sales_return_cancellation: 'Pembatalan Retur Penjualan',
    purchase_return: 'Retur Pembelian',
    purchase_return_correction: 'Koreksi Retur Pembelian',
    purchase_return_cancellation: 'Pembatalan Retur Pembelian',
    sale_cogs: 'HPP Penjualan',
    sales_return_stock: 'Persediaan Retur Penjualan',
    expense: 'Pengeluaran'
  })[type] || 'Jurnal Umum';
}

function journalReferenceLabel(entry) {
  if (entry.reference_kind === 'grooming') {
    if (entry.reference_type === 'sale') return 'Penjualan Grooming';
    if (entry.reference_type === 'sale_correction') return 'Koreksi Penjualan Grooming';
    if (entry.reference_type === 'sale_cancellation') return 'Pembatalan Penjualan Grooming';
  }
  return journalReferenceType(entry.reference_type);
}

function journalReferenceNumber(entry) {
  if (entry.reference_number) return entry.reference_number;
  if (entry.reference_type === 'sale_cogs') {
    return entry.description?.match(/\b(?:INV|GRM)-[A-Z0-9-]+\b/i)?.[0] || entry.reference_id || '-';
  }
  return entry.reference_id || '-';
}

function filteredJournalEntries() {
  const from = byId('journal-date-from').value;
  const to = byId('journal-date-to').value;
  const query = byId('journal-search').value.trim().toLocaleLowerCase('id');
  return state.journalEntries.filter((entry) => {
    const date = String(entry.entry_date || '').slice(0, 10);
    if (from && date < from) return false;
    if (to && date > to) return false;
    const lines = entry.journal_entry_lines || [];
    const searchable = [
      entry.journal_number,
      entry.reference_type,
      entry.description,
      ...lines.flatMap((line) => [line.account?.code, line.account?.name, line.description])
    ].join(' ').toLocaleLowerCase('id');
    return !query || searchable.includes(query);
  });
}

function renderJournals() {
  const entries = filteredJournalEntries();
  const body = byId('journals-table');
  const totalDebit = entries.reduce((sum, entry) =>
    sum + (entry.journal_entry_lines || []).reduce((lineSum, line) => lineSum + Number(line.debit || 0), 0), 0);
  const totalCredit = entries.reduce((sum, entry) =>
    sum + (entry.journal_entry_lines || []).reduce((lineSum, line) => lineSum + Number(line.credit || 0), 0), 0);

  if (!entries.length) {
    body.innerHTML = '<tr><td class="loading-cell" colspan="8">Tidak ada jurnal pada filter ini.</td></tr>';
  } else {
    body.innerHTML = entries.map((entry, index) => {
      const lines = entry.journal_entry_lines || [];
      const reference = journalReferenceLabel(entry);
      const referenceNumber = journalReferenceNumber(entry);
      const entryDebit = lines.reduce((sum, line) => sum + Number(line.debit || 0), 0);
      const entryCredit = lines.reduce((sum, line) => sum + Number(line.credit || 0), 0);
      const entryBalanced = lines.length > 0 && Math.abs(entryDebit - entryCredit) < 0.005;
      const date = new Intl.DateTimeFormat('id-ID', { day: 'numeric', month: 'short', year: 'numeric' }).format(new Date(entry.entry_date));
      const accountCell = lines.length
        ? lines.map((line) => `<span class="journal-line-account">${escapeHtml([line.account?.code, line.account?.name].filter(Boolean).join(' · ') || 'Akun')}</span>`).join('')
        : '<span class="journal-line-account">Akun belum dicatat</span>';
      const debitCell = lines.length
        ? lines.map((line) => `<span class="journal-line-amount">${Number(line.debit) > 0 ? rupiah(line.debit) : '−'}</span>`).join('')
        : '<span class="journal-line-amount">−</span>';
      const creditCell = lines.length
        ? lines.map((line) => `<span class="journal-line-amount">${Number(line.credit) > 0 ? rupiah(line.credit) : '−'}</span>`).join('')
        : '<span class="journal-line-amount">−</span>';
      const description = entry.description || lines.map((line) => line.description).filter(Boolean).join('; ') || reference;
      return `<tr>
        <td>${index + 1}</td>
        <td class="journal-date">${escapeHtml(date)}</td>
        <td><strong class="journal-number">${escapeHtml(entry.journal_number || '-')}</strong></td>
        <td><span class="journal-reference">${escapeHtml(referenceNumber)}</span><span class="journal-reference-type">${escapeHtml(reference)}</span></td>
        <td class="journal-accounts">${accountCell}</td>
        <td class="journal-amounts">${debitCell}</td>
        <td class="journal-amounts">${creditCell}</td>
        <td class="journal-description">${escapeHtml(description)}<span class="${entryBalanced ? 'journal-balanced' : 'journal-unbalanced'}">${entryBalanced ? 'Seimbang' : lines.length ? 'Tidak seimbang' : 'Belum ada baris akun'}</span></td>
      </tr>`;
    }).join('');
  }
  byId('journals-total').innerHTML = `<tr><th colspan="5">Total</th><th class="journal-total-amount">${rupiah(totalDebit)}</th><th class="journal-total-amount">${rupiah(totalCredit)}</th><th>${Math.abs(totalDebit - totalCredit) < 0.005 ? '<span class="journal-balanced">Seimbang</span>' : '<span class="journal-unbalanced">Selisih ' + rupiah(Math.abs(totalDebit - totalCredit)) + '</span>'}</th></tr>`;
}

function exportJournalCsv() {
  const rows = [['No', 'Tanggal', 'No. Jurnal', 'No. Referensi', 'Jenis Referensi', 'Kode Akun', 'Akun', 'Debit', 'Kredit', 'Keterangan']];
  filteredJournalEntries().forEach((entry, index) => {
    const lines = entry.journal_entry_lines || [];
    const date = new Date(entry.entry_date).toLocaleDateString('id-ID');
    if (!lines.length) rows.push([index + 1, date, entry.journal_number || '', journalReferenceNumber(entry), journalReferenceLabel(entry), '', '', 0, 0, entry.description || '']);
    lines.forEach((line) => rows.push([
      index + 1, date, entry.journal_number || '', journalReferenceNumber(entry),
      journalReferenceLabel(entry), line.account?.code || '', line.account?.name || '',
      Number(line.debit || 0), Number(line.credit || 0), line.description || entry.description || ''
    ]));
  });
  const csv = '\uFEFF' + rows.map((row) => row.map((cell) => `"${String(cell).replace(/"/g, '""')}"`).join(',')).join('\r\n');
  const url = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' }));
  const link = document.createElement('a');
  link.href = url;
  link.download = 'jurnal-umum.csv';
  link.click();
  URL.revokeObjectURL(url);
}

async function loadModuleData(view) {
  try {
    if (view === 'pemasok') {
      const rows = await supabaseRequest('suppliers?select=*&order=name.asc');
      byId('suppliers-table').innerHTML = rows.length ? rows.map((row) => `<tr><td>${escapeHtml(row.code || '-')}</td><td><strong>${escapeHtml(row.name)}</strong></td><td>${escapeHtml(row.contact_name || '-')}</td><td>${escapeHtml(row.phone || '-')}</td><td><span class="status-pill ${row.active ? 'pill-low' : 'pill-empty'}">${row.active ? 'Aktif' : 'Nonaktif'}</span></td><td><div class="table-actions"><button class="action-button action-edit" type="button" data-edit-supplier="${row.id}" aria-label="Edit ${escapeHtml(row.name)}" title="Edit pemasok"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m14 5 5 5M4 20l4.5-1 10.8-10.8a2.1 2.1 0 0 0-3-3L5.5 16 4 20Z"/></svg><span>Edit</span></button><button class="action-button action-delete" type="button" data-delete-supplier="${row.id}" aria-label="Hapus ${escapeHtml(row.name)}" title="Hapus pemasok"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h16m-10 4v6m4-6v6M6.5 7l1 13h9l1-13M9 7V4h6v3"/></svg><span>Hapus</span></button></div></td></tr>`).join('') : '<tr><td colspan="6" class="loading-cell">Belum ada pemasok.</td></tr>';
    } else if (view === 'pembelian') {
      const rows = await supabaseRequest('purchases?select=*,supplier:suppliers(name)&order=purchase_date.desc&limit=100');
      byId('purchases-table').innerHTML = rows.length ? rows.map((row) => `<tr><td>${escapeHtml(row.purchase_number)}</td><td>${escapeHtml(row.supplier?.name || '-')}</td><td>${formatDate(row.purchase_date)}</td><td class="price-cell">${rupiah(row.total)}</td><td>${escapeHtml(row.payment_status)}</td></tr>`).join('') : '<tr><td colspan="5" class="loading-cell">Belum ada pembelian.</td></tr>';
    } else if (view === 'persediaan') {
      const rows = await supabaseRequest('stock_movements?select=*,item:items(name)&order=created_at.desc&limit=150');
      byId('movements-table').innerHTML = rows.length ? rows.map((row) => `<tr><td>${formatDate(row.created_at)}</td><td>${escapeHtml(row.item?.name || '-')}</td><td>${escapeHtml(row.movement_type)}</td><td>${row.quantity_in || 0}</td><td>${row.quantity_out || 0}</td><td><strong>${row.balance_after}</strong></td></tr>`).join('') : '<tr><td colspan="6" class="loading-cell">Belum ada pergerakan stok.</td></tr>';
    } else if (view === 'retur') {
      const [sales, purchases] = await Promise.all([supabaseRequest('sales_returns?select=*&status=eq.posted&order=return_date.desc&limit=50'),supabaseRequest('purchase_returns?select=*&status=eq.posted&order=return_date.desc&limit=50')]);
      byId('sales-returns-list').innerHTML = sales.length ? sales.map((row) => `<article><div><strong>${escapeHtml(row.return_number)}</strong><span>${formatDate(row.return_date)} · ${rupiah(row.refund_amount)}</span></div><div class="table-actions"><button class="action-button action-edit" type="button" data-edit-return="sale" data-id="${row.id}" aria-label="Edit ${escapeHtml(row.return_number)}"><span>Edit</span></button><button class="action-button action-delete" type="button" data-delete-return="sale" data-id="${row.id}" aria-label="Hapus ${escapeHtml(row.return_number)}"><span>Hapus</span></button></div></article>`).join('') : 'Belum ada data retur penjualan.';
      byId('purchase-returns-list').innerHTML = purchases.length ? purchases.map((row) => `<article><div><strong>${escapeHtml(row.return_number)}</strong><span>${formatDate(row.return_date)} · ${rupiah(row.amount)}</span></div><div class="table-actions"><button class="action-button action-edit" type="button" data-edit-return="purchase" data-id="${row.id}" aria-label="Edit ${escapeHtml(row.return_number)}"><span>Edit</span></button><button class="action-button action-delete" type="button" data-delete-return="purchase" data-id="${row.id}" aria-label="Hapus ${escapeHtml(row.return_number)}"><span>Hapus</span></button></div></article>`).join('') : 'Belum ada data retur pembelian.';
    } else if (view === 'hewan') {
      const rows = await supabaseRequest('pets?select=*,customer:customers(name)&order=name.asc');
      byId('pets-table').innerHTML = rows.length ? rows.map((row) => `<tr><td><strong>${escapeHtml(row.name)}</strong></td><td>${escapeHtml(row.customer?.name || '-')}</td><td>${escapeHtml(row.species || '-')}</td><td>${escapeHtml(row.breed || '-')}</td><td>${row.weight_kg ? `${row.weight_kg} kg` : '-'}</td><td>${recordActions('data-edit-pet', 'data-delete-pet', row.id, row.name)}</td></tr>`).join('') : '<tr><td colspan="6" class="loading-cell">Belum ada profil hewan.</td></tr>';
    } else if (view === 'booking') {
      const rows = await supabaseRequest('bookings?select=*,customer:customers(name),item:items(name)&order=booking_at.desc&limit=100');
      byId('bookings-table').innerHTML = rows.length ? rows.map((row) => `<tr><td>${escapeHtml(row.booking_number)}</td><td>${escapeHtml(row.customer?.name || '-')}</td><td>${escapeHtml(row.item?.name || '-')}</td><td>${formatDate(row.booking_at)}</td><td><span class="status-pill pill-low">${escapeHtml(row.status)}</span></td></tr>`).join('') : '<tr><td colspan="5" class="loading-cell">Belum ada booking.</td></tr>';
    } else if (view === 'pengeluaran') {
      const rows = await supabaseRequest('expenses?select=*&order=expense_date.desc&limit=100');
      byId('expenses-table').innerHTML = rows.length ? rows.map((row) => `<tr><td>${escapeHtml(row.expense_number)}</td><td>${formatDate(row.expense_date)}</td><td>${escapeHtml(row.category)}</td><td>${escapeHtml(row.description)}</td><td class="price-cell">${rupiah(row.amount)}</td></tr>`).join('') : '<tr><td colspan="5" class="loading-cell">Belum ada pengeluaran.</td></tr>';
    } else if (view === 'laporan') {
        const [sales,purchases,expenses,items,journals,transactions,purchaseRefs,salesReturns,purchaseReturns,expenseRefs] = await Promise.all([
          supabaseRequest('transactions?select=total,kind,status'),
          supabaseRequest('purchases?select=total,status'),
          supabaseRequest('expenses?select=amount,status'),
          supabaseRequest('items?select=stock,cost_price,type'),
          supabaseRequest('journal_entries?select=*,journal_entry_lines(id,debit,credit,description,account:accounts(code,name))&posted=eq.true&order=entry_date.desc&limit=1000'),
          supabaseRequest('transactions?select=id,invoice_number,kind&limit=1000'),
          supabaseRequest('purchases?select=id,purchase_number&limit=1000'),
          supabaseRequest('sales_returns?select=id,return_number&limit=1000'),
          supabaseRequest('purchase_returns?select=id,return_number&limit=1000'),
          supabaseRequest('expenses?select=id,expense_number&limit=1000')
        ]);
      byId('report-sales').textContent = rupiah(sales.filter(r => r.status !== 'cancelled').reduce((n,r)=>n+Number(r.total||0),0));
      byId('report-purchases').textContent = rupiah(purchases.filter(r => r.status !== 'cancelled').reduce((n,r)=>n+Number(r.total||0),0));
      byId('report-expenses').textContent = rupiah(expenses.filter(r => r.status !== 'cancelled').reduce((n,r)=>n+Number(r.amount||0),0));
      byId('report-inventory').textContent = rupiah(items.reduce((n,r)=>n+(r.type==='product'?Number(r.stock||0)*Number(r.cost_price||0):0),0));
      const references = new Map([
        ...transactions.map((row) => [row.id, { number: row.invoice_number, kind: row.kind }]),
        ...purchaseRefs.map((row) => [row.id, { number: row.purchase_number }]),
        ...salesReturns.map((row) => [row.id, { number: row.return_number }]),
        ...purchaseReturns.map((row) => [row.id, { number: row.return_number }]),
        ...expenseRefs.map((row) => [row.id, { number: row.expense_number }])
      ]);
      state.journalEntries = journals.map((entry) => {
        const reference = references.get(entry.reference_id);
        return { ...entry, reference_number: reference?.number, reference_kind: reference?.kind };
      });
      renderJournals();
    } else if (view === 'pengaturan') {
      const settings = await supabaseRequest('settings?select=*');
      const business = settings.find((row) => row.key === 'business')?.value || {};
      byId('setting-name').value = business.name || 'Dzakiya Petshop & Grooming';
      byId('setting-address').value = business.address || '';
      byId('setting-phone').value = business.phone || '';
      byId('settings-db-status').textContent = 'Supabase terhubung.';
    }
  } catch (error) {
    showToast(error.message || 'Modul belum dapat dimuat.', true);
  }
}

async function loadData() {
  const [health, items, transactions, summary, customers, purchases] = await Promise.all([
    api('/api/health'),
    api('/api/items'),
    api('/api/transactions'),
    api('/api/summary'),
    api('/api/customers'),
    supabaseRequest('purchases?select=*,supplier:suppliers(name),purchase_items(id,item_id,quantity,unit_cost,item:items(id,name))&status=eq.posted&order=purchase_date.desc&limit=100')
  ]);
  setConnection(health.configured);
  state.items = items;
  state.transactions = transactions;
  state.customers = customers;
  state.purchases = purchases;
  renderSummary(summary);
  renderCatalog();
  renderTransactions();
  renderRecentTransactions();
  renderCustomers();
}

function openDialog(dialog) {
  if (typeof dialog.showModal === 'function') dialog.showModal();
  else dialog.setAttribute('open', '');
}

function closeDialog(dialog) {
  if (typeof dialog.close === 'function') dialog.close();
  else dialog.removeAttribute('open');
}

function syncItemFormType() {
  const service = byId('item-type').value === 'service';
  document.querySelector('.stock-fields').hidden = service;
}

function makeLineRow(items = state.items.filter((item) => item.type === byId('transaction-kind').value)) {
  const row = document.createElement('div');
  row.className = 'transaction-line';
  const options = items.map((item) => `<option value="${escapeHtml(item.id)}" data-price="${item.price}" data-stock="${item.stock}">${escapeHtml(item.name)} · ${rupiah(item.price)}${item.type === 'product' ? ` (stok ${item.stock})` : ''}</option>`).join('');
  row.innerHTML = `<select class="line-item-select" aria-label="Pilih item"><option value="">Pilih ${byId('transaction-kind').value === 'sale' ? 'produk' : 'layanan'}...</option>${options}</select><input class="line-quantity" aria-label="Jumlah" type="number" min="1" step="1" value="1"><button class="icon-button remove-line" type="button" aria-label="Hapus item" title="Hapus item"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h16m-10 4v6m4-6v6M6.5 7l1 13h9l1-13M9 7V4h6v3"/></svg></button>`;
  row.querySelector('.line-item-select').addEventListener('change', updateTransactionTotal);
  row.querySelector('.line-quantity').addEventListener('input', updateTransactionTotal);
  row.querySelector('.remove-line').addEventListener('click', () => {
    row.remove();
    updateTransactionTotal();
  });
  return row;
}

function updateTransactionItems() {
  const kind = byId('transaction-kind').value;
  const available = state.items.filter((item) => item.type === (kind === 'sale' ? 'product' : 'service'));
  const lines = byId('transaction-lines');
  lines.replaceChildren();
  if (available.length) lines.append(makeLineRow(available));
  else lines.innerHTML = `<p class="inline-empty">${kind === 'sale' ? 'Belum ada produk di katalog.' : 'Belum ada layanan di katalog.'} <button class="text-button" type="button" data-add-catalog-item>Tambah ke katalog</button></p>`;
  lines.querySelector('[data-add-catalog-item]')?.addEventListener('click', () => {
    closeDialog(byId('transaction-dialog'));
    byId('item-type').value = kind === 'sale' ? 'product' : 'service';
    syncItemFormType();
    openDialog(byId('item-dialog'));
  });
  updateTransactionTotal();
}

function updateTransactionTotal() {
  let total = 0;
  document.querySelectorAll('.transaction-line').forEach((row) => {
    const select = row.querySelector('.line-item-select');
    const selected = select.options[select.selectedIndex];
    total += (Number(selected?.dataset.price) || 0) * (Math.max(1, Number(row.querySelector('.line-quantity').value) || 1));
  });
  byId('transaction-total').textContent = rupiah(total);
}

function openTransactionDialog() {
  const form = byId('transaction-form');
  form.reset();
  form.elements.kind.disabled = false;
  byId('transaction-form-error').textContent = '';
  byId('transaction-dialog-title').textContent = 'Transaksi baru';
  form.querySelector('[type="submit"]').textContent = 'Simpan transaksi';
  updateTransactionItems();
  openDialog(byId('transaction-dialog'));
}

function openEditTransaction(id) {
  const transaction = state.transactions.find((row) => row.id === id);
  if (!transaction) throw new Error('Transaksi tidak ditemukan. Muat ulang data lalu coba lagi.');
  const form = byId('transaction-form');
  form.reset();
  form.elements.transactionId.value = transaction.id;
  form.elements.kind.value = transaction.kind;
  form.elements.kind.disabled = true;
  form.elements.customerName.value = transaction.customer_name_snapshot || transaction.customer?.name || '';
  form.elements.customerPhone.value = transaction.customer_phone_snapshot || transaction.customer?.phone || '';
  byId('transaction-form-error').textContent = '';
  byId('transaction-dialog-title').textContent = `Edit ${transaction.invoice_number || 'transaksi'}`;
  form.querySelector('[type="submit"]').textContent = 'Simpan perubahan';
  updateTransactionItems();
  byId('transaction-lines').replaceChildren();
  (transaction.transaction_details || []).forEach((detail) => {
    const item = state.items.find((row) => row.id === detail.item?.id);
    if (!item) return;
    const selectableItems = state.items.filter((row) => row.type === (transaction.kind === 'sale' ? 'product' : 'service'));
    const line = makeLineRow(selectableItems);
    line.querySelector('.line-item-select').value = item.id;
    line.querySelector('.line-quantity').value = detail.quantity;
    byId('transaction-lines').append(line);
  });
  if (!byId('transaction-lines').children.length) updateTransactionItems();
  updateTransactionTotal();
  openDialog(byId('transaction-dialog'));
}

async function saveItem(event) {
  event.preventDefault();
  const form = event.currentTarget;
  const data = new FormData(form);
  const error = byId('item-form-error');
  error.textContent = '';
  const submitButton = form.querySelector('[type="submit"]');
  submitButton.disabled = true;
  try {
    const payload = Object.fromEntries(data.entries());
    const itemId = payload.itemId;
    delete payload.itemId;
    if (itemId) {
      await supabaseRequest(`items?id=eq.${itemId}`, {
        method: 'PATCH',
        headers: { Prefer: 'return=minimal' },
        body: JSON.stringify({
          name: String(payload.name || '').trim(),
          type: payload.type,
          category: String(payload.category || 'Umum').trim() || 'Umum',
          price: Number(payload.price),
          stock: payload.type === 'product' ? Math.max(0, Math.floor(Number(payload.stock) || 0)) : 0,
          low_stock_threshold: payload.type === 'product' ? Math.max(0, Math.floor(Number(payload.lowStockThreshold) || 0)) : 0
        })
      });
      showToast('Item berhasil diperbarui.');
    } else {
      await api('/api/items', { method: 'POST', body: JSON.stringify(payload) });
      showToast('Item berhasil ditambahkan.');
    }
    closeDialog(byId('item-dialog'));
    form.reset();
    syncItemFormType();
    await loadData();
  } catch (problem) {
    error.textContent = problem.message;
  } finally {
    submitButton.disabled = false;
  }
}

async function saveTransaction(event) {
  event.preventDefault();
  const form = event.currentTarget;
  const error = byId('transaction-form-error');
  error.textContent = '';
  const lines = [...document.querySelectorAll('.transaction-line')].map((row) => ({
    itemId: row.querySelector('.line-item-select').value,
    quantity: Number(row.querySelector('.line-quantity').value)
  })).filter((line) => line.itemId);
  if (!lines.length) {
    error.textContent = 'Pilih minimal satu item transaksi.';
    return;
  }
  const data = new FormData(form);
  const submitButton = form.querySelector('[type="submit"]');
  submitButton.disabled = true;
  try {
    const transactionId = data.get('transactionId');
    const result = transactionId
      ? await supabaseRequest('rpc/update_sale', { method: 'POST', body: JSON.stringify({
          p_transaction_id: transactionId,
          p_customer_name: data.get('customerName'),
          p_customer_phone: data.get('customerPhone') || null,
          p_kind: form.elements.kind.value,
          p_items: lines
        }) })
      : await api('/api/transactions', {
          method: 'POST',
          body: JSON.stringify({
            kind: form.elements.kind.value,
            customerName: data.get('customerName'),
            customerPhone: data.get('customerPhone'),
            items: lines
          })
        });
    closeDialog(byId('transaction-dialog'));
    await loadData();
    showToast(`${transactionId ? 'Transaksi diperbarui' : 'Transaksi tersimpan'} · ${rupiah(result.total)}`);
  } catch (problem) {
    error.textContent = problem.message;
  } finally {
    submitButton.disabled = false;
  }
}

function setFilter(buttons, activeButton, selectedClass) {
  buttons.forEach((button) => {
    const selected = button === activeButton;
    button.classList.toggle(selectedClass, selected);
    button.setAttribute('aria-selected', String(selected));
  });
}

async function loadReturnSources(kind, excludeReturnId = null) {
  const sourceSelect = byId('return-source');
  const detailSelect = byId('return-detail');
  const formError = byId('return-form-error');
  formError.textContent = '';
  sourceSelect.innerHTML = '<option value="">Memuat transaksi...</option>';
  detailSelect.innerHTML = '<option value="">Pilih transaksi asal terlebih dahulu</option>';
  byId('return-quantity').removeAttribute('max');

  const sale = kind === 'sale';
  const linesEndpoint = sale
    ? 'transaction_details?select=id,transaction_id,quantity,unit_price,item:items!inner(name,type),transaction:transactions!inner(id,invoice_number,kind,created_at,status,customer:customers(name))&item.type=eq.product&transaction.status=eq.posted'
    : 'purchase_items?select=id,purchase_id,quantity,unit_cost,item:items!inner(name,type),purchase:purchases!inner(id,purchase_number,purchase_date,status,supplier:suppliers(name))&item.type=eq.product&purchase.status=eq.posted';
  const returnsEndpoint = sale
    ? 'sales_return_items?select=return_id,sale_detail_id,quantity,return:sales_returns!inner(status)&return.status=eq.posted'
    : 'purchase_return_items?select=return_id,purchase_item_id,quantity,return:purchase_returns!inner(status)&return.status=eq.posted';
  const [lines, returns] = await Promise.all([
    supabaseRequest(`${linesEndpoint}&limit=1000`),
    supabaseRequest(`${returnsEndpoint}&limit=5000`)
  ]);
  const detailKey = sale ? 'sale_detail_id' : 'purchase_item_id';
  const returnedByDetail = new Map();
  returns.filter((row) => row.return_id !== excludeReturnId).forEach((row) => returnedByDetail.set(
    row[detailKey],
    (returnedByDetail.get(row[detailKey]) || 0) + Number(row.quantity || 0)
  ));
  const returnableLines = lines.filter((line) =>
    Number(line.quantity) - (returnedByDetail.get(line.id) || 0) > 0
  );
  state.returnLineData = { kind, lines: returnableLines, returnedByDetail };

  const sources = new Map();
  returnableLines.forEach((line) => {
    const source = sale ? line.transaction : line.purchase;
    const sourceId = sale ? line.transaction_id : line.purchase_id;
    if (!source || !sourceId) return;
    if (!sources.has(sourceId)) sources.set(sourceId, { source, lines: [] });
    sources.get(sourceId).lines.push(line);
  });

  const options = [...sources.entries()].sort(([, left], [, right]) => {
    const leftDate = sale ? left.source.created_at : left.source.purchase_date;
    const rightDate = sale ? right.source.created_at : right.source.purchase_date;
    return new Date(rightDate) - new Date(leftDate);
  }).map(([id, entry]) => {
    const source = entry.source;
    const number = sale ? source.invoice_number : source.purchase_number;
    const contact = sale ? source.customer?.name : source.supplier?.name;
    const date = formatDate(sale ? source.created_at : source.purchase_date);
    return `<option value="${escapeHtml(id)}">${escapeHtml(number || 'Transaksi')} · ${escapeHtml(contact || (sale ? 'Pelanggan' : 'Pemasok'))} · ${escapeHtml(date)}</option>`;
  });
  sourceSelect.innerHTML = options.length
    ? `<option value="">Pilih transaksi...</option>${options.join('')}`
    : '<option value="">Tidak ada transaksi dengan produk yang dapat diretur</option>';
  sourceSelect.disabled = !options.length;
  detailSelect.disabled = true;
}

function renderReturnDetails() {
  const kind = byId('return-form').elements.kind.value;
  const sourceId = byId('return-source').value;
  const detailSelect = byId('return-detail');
  const quantityInput = byId('return-quantity');
  const idKey = kind === 'sale' ? 'transaction_id' : 'purchase_id';
  const sourceLines = state.returnLineData.kind === kind
    ? state.returnLineData.lines.filter((line) => line[idKey] === sourceId)
    : [];
  const eligibleLines = sourceLines.map((line) => ({
    line,
    remaining: Number(line.quantity) - (state.returnLineData.returnedByDetail.get(line.id) || 0)
  })).filter(({ remaining }) => remaining > 0);

  if (!eligibleLines.length) {
    detailSelect.innerHTML = '<option value="">Tidak ada produk yang tersisa untuk diretur</option>';
    detailSelect.disabled = true;
    quantityInput.value = '1';
    quantityInput.removeAttribute('max');
    return;
  }

  detailSelect.innerHTML = eligibleLines.map(({ line, remaining }) => {
    const price = kind === 'sale' ? line.unit_price : line.unit_cost;
    return `<option value="${escapeHtml(line.id)}" data-max="${remaining}">${escapeHtml(line.item?.name || 'Produk')} — dibeli ${line.quantity}, tersisa ${remaining} · ${rupiah(price)}</option>`;
  }).join('');
  detailSelect.disabled = false;
  quantityInput.value = '1';
  quantityInput.max = detailSelect.selectedOptions[0]?.dataset.max || '1';
}

async function savePurchase(event) {
  event.preventDefault();
  const form = event.currentTarget;
  const data = new FormData(form);
  const error = byId('purchase-form-error');
  error.textContent = '';
  try {
    const quantity = Number(data.get('quantity')); const unitCost = Number(data.get('unitCost'));
    const purchaseId = data.get('purchaseId');
    const result = await supabaseRequest(`rpc/${purchaseId ? 'update_purchase' : 'create_purchase'}`,{method:'POST',body:JSON.stringify(purchaseId
      ? {p_purchase_id:purchaseId,p_supplier_id:data.get('supplierId'),p_item_id:data.get('itemId'),p_quantity:quantity,p_unit_cost:unitCost,p_notes:data.get('notes')||null}
      : {p_supplier_id:data.get('supplierId'),p_items:[{item_id:data.get('itemId'),quantity,unit_cost:unitCost}],p_discount:0,p_additional_cost:0,p_paid:Number(data.get('paid'))||0,p_method:data.get('method'),p_notes:data.get('notes')||null})});
    closeDialog(byId('purchase-dialog')); await loadData(); showToast(`${purchaseId ? 'Pembelian diperbarui' : 'Pembelian tersimpan'} · ${rupiah(result.total)}`);
  } catch (problem) { error.textContent = problem.message; }
}

async function savePet(event) {
  event.preventDefault();
  const form = event.currentTarget; const data = new FormData(form); const error = byId('pet-form-error'); error.textContent = '';
  try {
    const petId = data.get('petId');
    const pet = {customer_id:data.get('customerId'),name:data.get('name'),species:data.get('species'),breed:data.get('breed')||null,sex:data.get('sex'),birth_date:data.get('birthDate')||null,weight_kg:data.get('weight')?Number(data.get('weight')):null,allergies:data.get('allergies')||null,special_notes:data.get('specialNotes')||null,updated_at:new Date().toISOString()};
    if (petId) await supabaseRequest(`pets?id=eq.${petId}`,{method:'PATCH',headers:{Prefer:'return=minimal'},body:JSON.stringify(pet)});
    else await supabaseRequest('rpc/create_pet',{method:'POST',body:JSON.stringify({p_customer_id:pet.customer_id,p_name:pet.name,p_species:pet.species,p_breed:pet.breed,p_sex:pet.sex,p_birth_date:pet.birth_date,p_weight_kg:pet.weight_kg,p_allergies:pet.allergies,p_special_notes:pet.special_notes})});
    closeDialog(byId('pet-dialog')); await loadModuleData('hewan'); showToast(`Profil hewan berhasil ${petId ? 'diperbarui' : 'ditambahkan'}.`);
  } catch (problem) { error.textContent = problem.message; }
}

async function saveReturn(event) {
  event.preventDefault();
  const form = event.currentTarget; const data = new FormData(form); const error = byId('return-form-error'); error.textContent = '';
  try {
    const quantity = Number(data.get('quantity')); const detailId = data.get('detailId');
    const selectedDetail = byId('return-detail').selectedOptions[0];
    const maxQuantity = Number(selectedDetail?.dataset.max || 0);
    if (!detailId || maxQuantity < 1) throw new Error('Pilih rincian produk yang masih dapat diretur.');
    if (!Number.isInteger(quantity) || quantity < 1 || quantity > maxQuantity) {
      throw new Error(`Jumlah retur harus antara 1 dan ${maxQuantity}.`);
    }
    const returnId = data.get('returnId');
    const kind = form.elements.kind.value;
    if (kind === 'sale') {
      await supabaseRequest(`rpc/${returnId ? 'update_sales_return' : 'create_sales_return'}`,{method:'POST',body:JSON.stringify(returnId
        ? {p_return_id:returnId,p_sale_detail_id:detailId,p_quantity:quantity,p_reason:data.get('reason'),p_restock:data.get('restock')==='on'}
        : {p_sale_id:data.get('sourceId'),p_items:[{sale_detail_id:detailId,quantity}],p_reason:data.get('reason'),p_restock:data.get('restock')==='on',p_notes:'Retur penjualan'})});
    } else {
      await supabaseRequest(`rpc/${returnId ? 'update_purchase_return' : 'create_purchase_return'}`,{method:'POST',body:JSON.stringify(returnId
        ? {p_return_id:returnId,p_purchase_detail_id:detailId,p_quantity:quantity,p_reason:data.get('reason')}
        : {p_purchase_id:data.get('sourceId'),p_items:[{purchase_detail_id:detailId,quantity}],p_reason:data.get('reason'),p_refund_or_debit:'decrease_debt',p_notes:'Retur pembelian'})});
    }
    closeDialog(byId('return-dialog')); await loadModuleData('retur'); showToast(`Retur berhasil ${returnId ? 'diperbarui' : 'disimpan'}.`);
  } catch (problem) { error.textContent = problem.message; }
}

async function openPurchaseDialog(purchaseId = null) {
  const form = byId('purchase-form');
  const [suppliers, products] = await Promise.all([
    supabaseRequest(`suppliers?select=id,name${purchaseId ? '' : '&active=eq.true'}&order=name.asc&limit=500`),
    supabaseRequest(`items?select=id,name,cost_price&type=eq.product${purchaseId ? '' : '&active=eq.true'}&order=name.asc&limit=1000`)
  ]);
  if (!suppliers.length || !products.length) throw new Error('Pemasok atau produk belum tersedia.');
  form.reset();
  form.elements.purchaseId.value = '';
  form.elements.paid.disabled = false;
  form.elements.method.disabled = false;
  byId('purchase-supplier').innerHTML = suppliers.map((row) => `<option value="${row.id}">${escapeHtml(row.name)}</option>`).join('');
  byId('purchase-item').innerHTML = products.map((row) => `<option value="${row.id}" data-cost="${row.cost_price || 0}">${escapeHtml(row.name)}</option>`).join('');
  byId('purchase-form-error').textContent = '';
  if (purchaseId) {
    const purchase = state.purchases.find((row) => row.id === purchaseId);
    if (!purchase) throw new Error('Data pembelian tidak ditemukan. Muat ulang data lalu coba lagi.');
    if (purchase.purchase_items?.length !== 1) throw new Error('Pembelian dengan lebih dari satu produk belum dapat diedit lewat formulir ini.');
    form.elements.purchaseId.value = purchase.id;
    form.elements.supplierId.value = purchase.supplier_id;
    form.elements.itemId.value = purchase.purchase_items[0].item_id;
    form.elements.quantity.value = purchase.purchase_items[0].quantity;
    form.elements.unitCost.value = purchase.purchase_items[0].unit_cost;
    form.elements.paid.value = purchase.paid_amount || 0;
    form.elements.method.value = purchase.payment_method || 'cash';
    form.elements.paid.disabled = true;
    form.elements.method.disabled = true;
    form.elements.notes.value = purchase.notes || '';
    byId('purchase-dialog-title').textContent = `Edit ${purchase.purchase_number}`;
    form.querySelector('[type="submit"]').textContent = 'Simpan perubahan';
  } else {
    form.elements.unitCost.value = byId('purchase-item').selectedOptions[0]?.dataset.cost || 0;
    byId('purchase-dialog-title').textContent = 'Pembelian baru';
    form.querySelector('[type="submit"]').textContent = 'Simpan pembelian';
  }
  openDialog(byId('purchase-dialog'));
}

async function openPetDialog(petId = null) {
  const [customers, pets] = await Promise.all([
    supabaseRequest('customers?select=id,name&order=name.asc&limit=500'),
    petId ? supabaseRequest(`pets?select=*&id=eq.${petId}`) : Promise.resolve([])
  ]);
  if (!customers.length) throw new Error('Tambahkan pelanggan terlebih dahulu.');
  const pet = pets[0];
  if (petId && !pet) throw new Error('Profil hewan tidak ditemukan. Muat ulang data lalu coba lagi.');
  const form = byId('pet-form');
  form.reset();
  form.elements.petId.value = pet?.id || '';
  byId('pet-customer').innerHTML = customers.map((row) => `<option value="${row.id}">${escapeHtml(row.name)}</option>`).join('');
  byId('pet-form-error').textContent = '';
  byId('pet-dialog-title').textContent = pet ? 'Edit profil hewan' : 'Tambah hewan';
  form.querySelector('[type="submit"]').textContent = pet ? 'Simpan perubahan' : 'Simpan hewan';
  if (pet) {
    for (const [field, value] of Object.entries({
      customerId: pet.customer_id, name: pet.name, species: pet.species, breed: pet.breed,
      sex: pet.sex, birthDate: pet.birth_date, weight: pet.weight_kg,
      allergies: pet.allergies, specialNotes: pet.special_notes
    })) form.elements[field].value = value ?? '';
  }
  openDialog(byId('pet-dialog'));
}

async function openReturnEdit(kind, returnId) {
  const sale = kind === 'sale';
  const [headers, lines] = await Promise.all([
    supabaseRequest(`${sale ? 'sales_returns' : 'purchase_returns'}?select=*&id=eq.${returnId}`),
    supabaseRequest(`${sale ? 'sales_return_items' : 'purchase_return_items'}?select=*&return_id=eq.${returnId}`)
  ]);
  const record = headers[0];
  if (!record || lines.length !== 1) throw new Error('Retur ini tidak ditemukan atau memiliki beberapa rincian; edit langsung dibatasi agar stok dan jurnal tetap konsisten.');
  const detail = lines[0];
  const form = byId('return-form');
  form.reset();
  form.elements.returnId.value = returnId;
  form.elements.kind.value = kind;
  form.elements.kind.disabled = true;
  byId('return-form-error').textContent = '';
  byId('return-dialog-title').textContent = `Edit ${record.return_number}`;
  form.querySelector('[type="submit"]').textContent = 'Simpan perubahan';
  form.elements.reason.value = record.reason || '';
  form.elements.restock.checked = sale ? record.restock : false;
  await loadReturnSources(kind, returnId);
  const sourceId = sale ? record.sale_id : record.purchase_id;
  byId('return-source').value = sourceId;
  byId('return-source').disabled = true;
  renderReturnDetails();
  const detailId = sale ? detail.sale_detail_id : detail.purchase_item_id;
  byId('return-detail').value = detailId;
  const maxQuantity = byId('return-detail').selectedOptions[0]?.dataset.max || String(detail.quantity);
  byId('return-quantity').max = maxQuantity;
  byId('return-quantity').value = detail.quantity;
  openDialog(byId('return-dialog'));
}

async function saveCustomer(event) {
  event.preventDefault(); const form=event.currentTarget; const data=new FormData(form); const id=data.get('customerId');
  try {
    const payload={name:String(data.get('name')).trim(),phone:String(data.get('phone')).trim()||null,address:String(data.get('address')).trim()||null,notes:String(data.get('notes')).trim()||null,active:true};
    const existing = id ? null : state.customers.find((customer) => normalizedName(customer.name) === normalizedName(payload.name));
    if (id && state.customers.some((customer) => customer.id !== id && normalizedName(customer.name) === normalizedName(payload.name))) {
      throw new Error('Pelanggan dengan nama tersebut sudah terdaftar.');
    }
    const customerId = id || existing?.id;
    if(customerId) await supabaseRequest(`customers?id=eq.${customerId}`,{method:'PATCH',headers:{Prefer:'return=minimal'},body:JSON.stringify(payload)}); else await supabaseRequest('customers',{method:'POST',headers:{Prefer:'return=minimal'},body:JSON.stringify(payload)});
    closeDialog(byId('customer-dialog')); await loadData(); showToast(customerId?'Pelanggan berhasil diperbarui.':'Pelanggan berhasil ditambahkan.');
  } catch(error){byId('customer-form-error').textContent=error.message;}
}

async function saveSupplier(event) {
  event.preventDefault(); const form=event.currentTarget; const data=new FormData(form); const id=data.get('supplierId');
  try {
    const payload={code:String(data.get('code')).trim()||null,name:String(data.get('name')).trim(),contact_name:String(data.get('contactName')).trim()||null,phone:String(data.get('phone')).trim()||null,email:String(data.get('email')).trim()||null,address:String(data.get('address')).trim()||null,notes:String(data.get('notes')).trim()||null,active:true};
    if(id) await supabaseRequest(`suppliers?id=eq.${id}`,{method:'PATCH',headers:{Prefer:'return=minimal'},body:JSON.stringify(payload)}); else await supabaseRequest('suppliers',{method:'POST',headers:{Prefer:'return=minimal'},body:JSON.stringify(payload)});
    closeDialog(byId('supplier-dialog')); await loadModuleData('pemasok'); showToast(id?'Pemasok berhasil diperbarui.':'Pemasok berhasil ditambahkan.');
  } catch(error){byId('supplier-form-error').textContent=error.message;}
}

function bindEvents() {
  document.addEventListener('click', async (event) => {
    const editItem = event.target.closest('[data-edit-item]');
    if (editItem) {
      const item = state.items.find((row) => row.id === editItem.dataset.editItem); if (!item) return;
      const form = byId('item-form'); form.reset(); form.elements.itemId.value=item.id; form.elements.name.value=item.name; form.elements.type.value=item.type; form.elements.category.value=item.category||''; form.elements.price.value=item.price; form.elements.stock.value=item.stock||0; form.elements.lowStockThreshold.value=item.low_stock_threshold||0;
      byId('item-dialog-title').textContent='Edit item'; syncItemFormType(); openDialog(byId('item-dialog')); return;
    }
    const deleteItem = event.target.closest('[data-delete-item]');
    if (deleteItem) { if (!confirm('Hapus item ini dari katalog?')) return; try { await supabaseRequest(`items?id=eq.${deleteItem.dataset.deleteItem}`,{method:'DELETE',headers:{Prefer:'return=minimal'}}); await loadData(); showToast('Item berhasil dihapus.'); } catch(error){showToast(error.message,true);} return; }

    const editCustomer = event.target.closest('[data-edit-customer]');
    if (editCustomer) { const row=state.customers.find((c)=>c.id===editCustomer.dataset.editCustomer); if(!row)return; const form=byId('customer-form');form.reset();form.elements.customerId.value=row.id;form.elements.name.value=row.name||'';form.elements.phone.value=row.phone||'';form.elements.address.value=row.address||'';form.elements.notes.value=row.notes||'';byId('customer-dialog-title').textContent='Edit pelanggan';openDialog(byId('customer-dialog'));return; }
    const deleteCustomer = event.target.closest('[data-delete-customer]');
    if (deleteCustomer) { if(!confirm('Hapus pelanggan ini?'))return; try{await supabaseRequest(`customers?id=eq.${deleteCustomer.dataset.deleteCustomer}`,{method:'DELETE'});await loadData();showToast('Pelanggan berhasil dihapus.');}catch(error){showToast(error.message,true);} return; }

    const editSupplier = event.target.closest('[data-edit-supplier]');
    if(editSupplier){try{const rows=await supabaseRequest(`suppliers?select=*&id=eq.${editSupplier.dataset.editSupplier}`);const row=rows[0];if(!row)return;const form=byId('supplier-form');form.reset();form.elements.supplierId.value=row.id;form.elements.code.value=row.code||'';form.elements.name.value=row.name||'';form.elements.contactName.value=row.contact_name||'';form.elements.phone.value=row.phone||'';form.elements.email.value=row.email||'';form.elements.address.value=row.address||'';form.elements.notes.value=row.notes||'';byId('supplier-dialog-title').textContent='Edit pemasok';openDialog(byId('supplier-dialog'));}catch(error){showToast(error.message,true);}return;}
    const deleteSupplier=event.target.closest('[data-delete-supplier]');
    if(deleteSupplier){if(!confirm('Hapus pemasok ini?'))return;try{await supabaseRequest(`suppliers?id=eq.${deleteSupplier.dataset.deleteSupplier}`,{method:'DELETE'});await loadModuleData('pemasok');showToast('Pemasok berhasil dihapus.');}catch(error){showToast(error.message,true);} }

    const editTransaction = event.target.closest('[data-edit-transaction]');
    if (editTransaction) { try { openEditTransaction(editTransaction.dataset.editTransaction); } catch (error) { showToast(error.message, true); } return; }
    const deleteTransaction = event.target.closest('[data-delete-transaction]');
    if (deleteTransaction) {
      if (!confirm('Batalkan transaksi ini? Stok dan jurnal akan disesuaikan. Booking grooming terkait akan dibatalkan, sementara catatan grooming tetap tersimpan. Transaksi dengan retur tidak dapat dibatalkan.')) return;
      try {
        await supabaseRequest('rpc/delete_sale', {method:'POST',body:JSON.stringify({p_transaction_id:deleteTransaction.dataset.deleteTransaction})});
        await loadData(); showToast('Transaksi berhasil dihapus dan stok/jurnal disesuaikan.');
      } catch (error) { showToast(error.message, true); }
      return;
    }

    const editPurchase = event.target.closest('[data-edit-purchase]');
    if (editPurchase) { try { await openPurchaseDialog(editPurchase.dataset.editPurchase); } catch (error) { showToast(error.message, true); } return; }
    const deletePurchase = event.target.closest('[data-delete-purchase]');
    if (deletePurchase) {
      if (!confirm('Hapus pembelian ini? Stok dan jurnal akan disesuaikan otomatis. Pembelian dengan retur terkait tidak dapat dihapus.')) return;
      try {
        await supabaseRequest('rpc/delete_purchase', {method:'POST',body:JSON.stringify({p_purchase_id:deletePurchase.dataset.deletePurchase})});
        await loadData(); showToast('Pembelian berhasil dihapus dan stok/jurnal disesuaikan.');
      } catch (error) { showToast(error.message, true); }
      return;
    }

    const editPet = event.target.closest('[data-edit-pet]');
    if (editPet) { try { await openPetDialog(editPet.dataset.editPet); } catch (error) { showToast(error.message, true); } return; }
    const deletePet = event.target.closest('[data-delete-pet]');
    if (deletePet) {
      if (!confirm('Hapus profil hewan ini? Profil yang masih dipakai booking atau riwayat grooming tidak dapat dihapus.')) return;
      try {
        await supabaseRequest(`pets?id=eq.${deletePet.dataset.deletePet}`, {method:'DELETE',headers:{Prefer:'return=minimal'}});
        await loadModuleData('hewan'); showToast('Profil hewan berhasil dihapus.');
      } catch (error) { showToast(error.message, true); }
      return;
    }

    const editReturn = event.target.closest('[data-edit-return]');
    if (editReturn) { try { await openReturnEdit(editReturn.dataset.editReturn, editReturn.dataset.id); } catch (error) { showToast(error.message, true); } return; }
    const deleteReturn = event.target.closest('[data-delete-return]');
    if (deleteReturn) {
      if (!confirm('Hapus retur ini? Dampak stok dan jurnal akan disesuaikan otomatis.')) return;
      try {
        const rpc = deleteReturn.dataset.deleteReturn === 'sale' ? 'delete_sales_return' : 'delete_purchase_return';
        await supabaseRequest(`rpc/${rpc}`, {method:'POST',body:JSON.stringify({p_return_id:deleteReturn.dataset.id})});
        await loadModuleData('retur'); showToast('Retur berhasil dihapus dan stok/jurnal disesuaikan.');
      } catch (error) { showToast(error.message, true); }
    }
  });
  document.querySelectorAll('.nav-link').forEach((link) => link.addEventListener('click', (event) => {
    event.preventDefault();
    setView(link.dataset.view);
  }));
  document.querySelectorAll('[data-go]').forEach((button) => button.addEventListener('click', () => setView(button.dataset.go)));
  document.querySelectorAll('[data-open-transaction]').forEach((button) => button.addEventListener('click', openTransactionDialog));
  byId('new-transaction-button')?.addEventListener('click', openTransactionDialog);
  byId('add-item-button')?.addEventListener('click', () => {
    byId('item-form').reset();
    byId('item-dialog-title').textContent = 'Tambah item';
    byId('item-form-error').textContent = '';
    syncItemFormType();
    openDialog(byId('item-dialog'));
  });
  document.querySelectorAll('[data-edit-item]').forEach((button) => button.addEventListener('click', () => {
    const item = state.items.find((row) => row.id === button.dataset.editItem);
    if (!item) return;
    const form = byId('item-form'); form.reset();
    form.elements.itemId.value = item.id; form.elements.name.value = item.name; form.elements.type.value = item.type; form.elements.category.value = item.category || ''; form.elements.price.value = item.price; form.elements.stock.value = item.stock || 0; form.elements.lowStockThreshold.value = item.low_stock_threshold || 0;
    byId('item-dialog-title').textContent = 'Edit item'; syncItemFormType(); openDialog(byId('item-dialog'));
  }));
  document.querySelectorAll('[data-delete-item]').forEach((button) => button.addEventListener('click', async () => {
    if (!confirm('Hapus item ini dari katalog?')) return;
    try { await supabaseRequest(`items?id=eq.${button.dataset.deleteItem}`, { method:'DELETE', headers:{Prefer:'return=minimal'} }); await loadData(); showToast('Item berhasil dihapus.'); } catch(error){showToast(error.message,true);} 
  }));
  byId('item-type')?.addEventListener('change', syncItemFormType);
  byId('item-form')?.addEventListener('submit', saveItem);
  byId('transaction-form')?.addEventListener('submit', saveTransaction);
  byId('transaction-customer-name')?.addEventListener('change', (event) => {
    const customer = state.customers.find((row) => normalizedName(row.name) === normalizedName(event.target.value));
    if (!customer) return;
    event.target.value = customer.name;
    const phoneInput = byId('transaction-customer-phone');
    if (!phoneInput.value.trim() && customer.phone) phoneInput.value = customer.phone;
  });
  byId('customer-form')?.addEventListener('submit', saveCustomer);
  byId('supplier-form')?.addEventListener('submit', saveSupplier);
  byId('purchase-form')?.addEventListener('submit', savePurchase);
  byId('pet-form')?.addEventListener('submit', savePet);
  byId('return-form')?.addEventListener('submit', saveReturn);
  byId('return-form')?.elements.kind.addEventListener('change', async (event) => {
    try {
      await loadReturnSources(event.target.value);
      renderReturnDetails();
    } catch (error) {
      byId('return-form-error').textContent = error.message;
    }
  });
  byId('return-source')?.addEventListener('change', renderReturnDetails);
  byId('return-detail')?.addEventListener('change', (event) => {
    const maxQuantity = event.target.selectedOptions[0]?.dataset.max || '1';
    byId('return-quantity').max = maxQuantity;
    byId('return-quantity').value = '1';
  });
  byId('return-quantity')?.addEventListener('input', (event) => {
    const maxQuantity = Number(event.target.max || 0);
    if (maxQuantity && Number(event.target.value) > maxQuantity) event.target.value = String(maxQuantity);
  });
  byId('purchase-item')?.addEventListener('change', (event) => {
    byId('purchase-form').elements.unitCost.value = event.target.selectedOptions[0]?.dataset.cost || 0;
  });
  byId('transaction-kind')?.addEventListener('change', updateTransactionItems);
  byId('add-line-button')?.addEventListener('click', () => {
    const available = state.items.filter((item) => item.type === (byId('transaction-kind').value === 'sale' ? 'product' : 'service'));
    if (available.length) byId('transaction-lines').append(makeLineRow(available));
    updateTransactionTotal();
  });
  document.querySelectorAll('[data-close-dialog]').forEach((button) => button.addEventListener('click', () => closeDialog(button.closest('dialog'))));
  document.querySelectorAll('.app-dialog').forEach((dialog) => dialog.addEventListener('click', (event) => {
    if (event.target === dialog) closeDialog(dialog);
  }));
  document.querySelectorAll('.filter-tab').forEach((button) => button.addEventListener('click', () => {
    state.catalogFilter = button.dataset.filter;
    setFilter([...document.querySelectorAll('.filter-tab')], button, 'is-selected');
    renderCatalog();
  }));
  document.querySelectorAll('.transaction-filter').forEach((button) => button.addEventListener('click', () => {
    state.transactionFilter = button.dataset.kindFilter;
    setFilter([...document.querySelectorAll('.transaction-filter')], button, 'is-selected');
    renderTransactions();
  }));
  byId('catalog-search')?.addEventListener('input', (event) => {
    state.catalogSearch = event.target.value;
    renderCatalog();
  });
  ['journal-date-from', 'journal-date-to', 'journal-search'].forEach((id) => {
    byId(id)?.addEventListener('input', renderJournals);
  });
  byId('journal-export')?.addEventListener('click', exportJournalCsv);
  byId('save-settings')?.addEventListener('click', async () => {
    try {
      await supabaseRequest('settings?on_conflict=key', { method: 'POST', headers: { Prefer: 'resolution=merge-duplicates,return=minimal' }, body: JSON.stringify({ key: 'business', value: { name: byId('setting-name').value.trim(), address: byId('setting-address').value.trim(), phone: byId('setting-phone').value.trim() } }) });
      showToast('Pengaturan bisnis tersimpan.');
    } catch (error) { showToast(error.message, true); }
  });
  document.querySelectorAll('[data-open-purchase], [data-purchase]').forEach((button) => button.addEventListener('click', async () => {
    try {
      await openPurchaseDialog();
    } catch (error) { showToast(error.message, true); }
  }));
  document.querySelectorAll('[data-supplier]').forEach((button) => button.addEventListener('click', () => {
    const form=byId('supplier-form'); form.reset(); form.elements.supplierId.value=''; byId('supplier-dialog-title').textContent='Tambah pemasok'; openDialog(byId('supplier-dialog'));
  }));
  document.querySelectorAll('[data-customer]').forEach((button) => button.addEventListener('click', () => {
    const form=byId('customer-form'); form.reset(); form.elements.customerId.value=''; byId('customer-dialog-title').textContent='Tambah pelanggan'; openDialog(byId('customer-dialog'));
  }));
  document.querySelectorAll('[data-pet]').forEach((button) => button.addEventListener('click', async () => {
    try {
      await openPetDialog();
    } catch(error){showToast(error.message,true);} 
  }));
  document.querySelectorAll('[data-booking]').forEach((button) => button.addEventListener('click', async () => {
    try {
      const [customers,pets,services] = await Promise.all([
        supabaseRequest('customers?select=id,name&order=name.asc&limit=100'),
        supabaseRequest('pets?select=id,name,customer_id&order=name.asc&limit=100'),
        supabaseRequest('items?select=id,name,price&type=eq.service&active=eq.true&order=name.asc')
      ]);
      if (!customers.length || !services.length) { showToast('Tambahkan pelanggan dan layanan grooming terlebih dahulu.',true); return; }
      const customerName = prompt('Nama pelanggan:', customers[0].name); if (!customerName) return;
      const customer = customers.find((row)=>row.name.toLowerCase()===customerName.toLowerCase()) || customers[0];
      const pet = pets.find((row)=>row.customer_id===customer.id);
      const serviceName = prompt('Nama layanan:', services[0].name); if (!serviceName) return;
      const service = services.find((row)=>row.name.toLowerCase()===serviceName.toLowerCase()) || services[0];
      const dateValue = prompt('Tanggal dan waktu booking (YYYY-MM-DDTHH:mm)', new Date(Date.now()+86400000).toISOString().slice(0,16));
      if (!dateValue) return;
      await supabaseRequest('rpc/create_booking',{method:'POST',body:JSON.stringify({p_customer_id:customer.id,p_pet_id:pet?.id||null,p_item_id:service.id,p_booking_at:new Date(dateValue).toISOString(),p_notes:'Booking dibuat dari website'})});
      showToast('Booking berhasil ditambahkan.'); await loadModuleData('booking');
    } catch(error){showToast(error.message,true);} 
  }));
  const openReturnDialog = async (kind) => {
    try {
      const form = byId('return-form');
      form.reset();
      form.elements.kind.disabled = false;
      byId('return-source').disabled = false;
      form.elements.returnId.value = '';
      form.elements.kind.value = kind;
      byId('return-form-error').textContent = '';
      byId('return-dialog-title').textContent = 'Tambah retur';
      form.querySelector('[type="submit"]').textContent = 'Simpan retur';
      await loadReturnSources(kind);
      if (byId('return-source').options.length && byId('return-source').value) renderReturnDetails();
      openDialog(byId('return-dialog'));
    } catch (error) {
      byId('return-form-error').textContent = error.message;
      openDialog(byId('return-dialog'));
    }
  };
  document.querySelectorAll('[data-sales-return]').forEach((button) => button.addEventListener('click', () => openReturnDialog('sale')));
  document.querySelectorAll('[data-purchase-return]').forEach((button) => button.addEventListener('click', () => openReturnDialog('purchase')));
  document.querySelectorAll('[data-expense]').forEach((button) => button.addEventListener('click', async () => {
    const category = prompt('Kategori pengeluaran','Perlengkapan'); if (!category) return;
    const description = prompt('Deskripsi pengeluaran','Pembelian operasional'); if (!description) return;
    const amount = Number(prompt('Nominal pengeluaran','100000') || 0); if (amount<=0) return;
    const method = prompt('Metode pembayaran (cash/bank)','cash') || 'cash';
    try { await supabaseRequest('rpc/record_expense',{method:'POST',body:JSON.stringify({p_category:category,p_description:description,p_amount:amount,p_method:method,p_notes:'Dicatat dari website',p_receipt_url:null})}); showToast('Pengeluaran berhasil dicatat.'); await loadModuleData('pengeluaran'); } catch(error){showToast(error.message,true);} 
  }));
  byId('refresh-button')?.addEventListener('click', async () => {
    try {
      await loadData();
      showToast('Data berhasil diperbarui.');
    } catch (error) {
      showToast(error.message, true);
    }
  });
  window.addEventListener('hashchange', () => setView(location.hash.slice(1)));
}

function initializeDate() {
  byId('today-date').textContent = new Intl.DateTimeFormat('id-ID', {
    weekday: 'long', day: 'numeric', month: 'long', year: 'numeric'
  }).format(new Date());
}

async function initialize() {
  initializeDate();
  bindEvents();
  const requestedView = location.hash.slice(1);
  setView(moduleViews.includes(requestedView) ? requestedView : 'ringkasan');
  try {
    await loadData();
  } catch (error) {
    setConnection(false, error.message);
    byId('low-stock-table').innerHTML = `<tr><td class="loading-cell" colspan="4">${escapeHtml(error.message)}</td></tr>`;
    byId('catalog-table').innerHTML = `<tr><td class="loading-cell" colspan="7">${escapeHtml(error.message)}</td></tr>`;
    byId('transactions-table').innerHTML = `<tr><td class="loading-cell" colspan="6">${escapeHtml(error.message)}</td></tr>`;
    byId('customers-table').innerHTML = `<tr><td class="loading-cell" colspan="5">${escapeHtml(error.message)}</td></tr>`;
    byId('recent-transactions').innerHTML = `<p class="loading-cell">${escapeHtml(error.message)}</p>`;
  }
}

document.addEventListener('DOMContentLoaded', initialize);
