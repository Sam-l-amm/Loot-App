import { Fragment, useEffect, useMemo, useState } from 'react';
import './App.css';

const money = (n) => (n == null ? '—' : `$${n.toFixed(2)}`);
const day = (d) => (d ? new Date(d).toLocaleDateString() : '—');

// Flags records that look wrong, so scraper problems are easy to spot.
function problems(d) {
  const out = [];
  if (!d.name) out.push('missing name');
  if (d.price == null) out.push(d.priceRaw ? `price is not a plain number: "${d.priceRaw}"` : 'missing price');
  else if (d.price <= 0) out.push('price is zero or negative');
  if (d.originalPrice != null && d.price != null && d.price > d.originalPrice) out.push('price above original');
  if (!d.validFrom || !d.validTo) out.push('missing valid dates');
  else if (new Date(d.validTo) < new Date(d.validFrom)) out.push('ends before it starts');
  return out;
}

export default function App() {
  const [collections, setCollections] = useState([]);
  const [collection, setCollection] = useState('');
  const [items, setItems] = useState([]);
  const [open, setOpen] = useState(null);
  const [error, setError] = useState('');
  const [search, setSearch] = useState('');
  const [store, setStore] = useState('');
  const [sort, setSort] = useState('name');
  const [onlyProblems, setOnlyProblems] = useState(false);

  useEffect(() => {
    fetch('/api/collections').then((r) => r.json())
      .then((d) => { setCollections(d.collections); setCollection(d.default); })
      .catch(() => setError('Cannot reach the API. Is the server running on port 4000?'));
  }, []);

  useEffect(() => {
    if (!collection) return;
    fetch('/api/items?collection=' + encodeURIComponent(collection))
      .then((r) => r.json())
      .then((d) => {
        if (d.error) return setError(d.error);
        setItems(d); setOpen(null); setStore(''); setError('');
      })
      .catch(() => setError('Cannot reach the API. Is the server running on port 4000?'));
  }, [collection]);

  const shown = useMemo(() => {
    const q = search.trim().toLowerCase();
    const list = items.filter((d) =>
      (!store || d.store === store) &&
      (!q || (d.name || '').toLowerCase().includes(q) || (d.brand || '').toLowerCase().includes(q)) &&
      (!onlyProblems || problems(d).length));
    const by = {
      name: (a, b) => (a.name || '').localeCompare(b.name || ''),
      priceAsc: (a, b) => (a.price ?? Infinity) - (b.price ?? Infinity),
      priceDesc: (a, b) => (b.price ?? -Infinity) - (a.price ?? -Infinity),
      ending: (a, b) => new Date(a.validTo || 8.64e15) - new Date(b.validTo || 8.64e15),
    };
    return [...list].sort(by[sort]);
  }, [items, search, store, sort, onlyProblems]);

  const stores = useMemo(() => [...new Set(items.map((d) => d.store).filter(Boolean))].sort(), [items]);
  const withPrice = items.filter((d) => d.price != null).length;
  const flagged = items.filter((d) => problems(d).length).length;
  const lastEnd = items.reduce((m, d) => (d.validTo && d.validTo > m ? d.validTo : m), '');

  return (
    <main>
      <header>
        <h1>Loot</h1>
        <p>Scraped grocery flyer data from MongoDB. Check that it looks right before we build on it.</p>
        <dl className="stats">
          <div><dt>Items</dt><dd>{items.length}</dd></div>
          <div><dt>With a valid price</dt><dd>{withPrice}</dd></div>
          <div><dt>With data problems</dt><dd>{flagged}</dd></div>
          <div><dt>Latest end date</dt><dd className="small">{day(lastEnd)}</dd></div>
        </dl>
      </header>

      <section className="filters">
        <select value={collection} onChange={(e) => setCollection(e.target.value)} aria-label="Collection">
          {collections.map((c) => <option key={c}>{c}</option>)}
        </select>
        {stores.length > 0 && (
          <select value={store} onChange={(e) => setStore(e.target.value)} aria-label="Store">
            <option value="">All stores</option>
            {stores.map((x) => <option key={x}>{x}</option>)}
          </select>
        )}
        <input placeholder="Search name or brand" value={search} onChange={(e) => setSearch(e.target.value)} />
        <select value={sort} onChange={(e) => setSort(e.target.value)} aria-label="Sort">
          <option value="name">Name A–Z</option>
          <option value="priceAsc">Lowest price</option>
          <option value="priceDesc">Highest price</option>
          <option value="ending">Ending soonest</option>
        </select>
        <label><input type="checkbox" checked={onlyProblems} onChange={(e) => setOnlyProblems(e.target.checked)} /> Problems only</label>
      </section>

      {error && <p className="error">{error}</p>}
      {!error && <p className="count">{shown.length} of {items.length} items</p>}

      <div className="scroll">
        <table>
          <thead>
            <tr><th>Product</th><th className="num">Price</th><th>Discount</th><th>Valid</th><th>Flyer</th></tr>
          </thead>
          <tbody>
            {shown.map((d) => {
              const issues = problems(d);
              const id = String(d._id);
              const toggle = () => setOpen(open === id ? null : id);
              return (
                <Fragment key={id}>
                  <tr className={issues.length ? 'flag' : ''} onClick={toggle} tabIndex={0}
                      onKeyDown={(e) => e.key === 'Enter' && toggle()}>
                    <td>
                      <div className="name-cell">
                        {d.image && <img className="thumb" src={d.image} alt="" loading="lazy" />}
                        <div>
                          {d.name || <i>unnamed</i>}
                          {d.brand && <span className="dim"> · {d.brand}</span>}
                          {(d.store || d.category) && <span className="sub">{[d.store, d.category].filter(Boolean).join(' · ')}</span>}
                          {issues.map((i) => <span key={i} className="issue">{i}</span>)}
                        </div>
                      </div>
                    </td>
                    <td className="num">
                      <b>{money(d.price)}</b>
                      {d.originalPrice != null && d.originalPrice !== d.price && <span className="sub was">{money(d.originalPrice)}</span>}
                      {d.priceNote && <span className="sub">{d.priceNote}</span>}
                    </td>
                    <td>{d.discount != null ? <span className="tag">{d.discount}%</span> : <span className="dim">—</span>}</td>
                    <td className="dim">{day(d.validFrom)} to {day(d.validTo)}</td>
                    <td className="dim">
                      {d.flyerId ?? '—'}
                      {d.zips?.length > 0 && <span className="issue dimzip">{d.zips[0]}</span>}
                    </td>
                  </tr>
                  {open === id && (
                    <tr className="raw"><td colSpan={5}><pre>{JSON.stringify(d.raw, null, 2)}</pre></td></tr>
                  )}
                </Fragment>
              );
            })}
          </tbody>
        </table>
        {!error && shown.length === 0 && <p className="empty">No items match. Clear the search, or pick another collection.</p>}
      </div>
    </main>
  );
}