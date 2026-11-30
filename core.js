export const money = cents => (cents / 100).toLocaleString('pt-BR', {style:'currency',currency:'BRL'});
export const escapeHtml = value => String(value ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
export function safeImage(value) { try { const u = new URL(value); return u.protocol === 'https:' ? u.href : ''; } catch { return ''; } }
export function parsePrice(value) {
  const normalized = String(value).trim().replace(',', '.');
  if (!/^\d+(\.\d{1,2})?$/.test(normalized)) throw new Error('Informe um preço como 59,90.');
  const [whole, decimal=''] = normalized.split('.');
  const cents = Number(whole)*100 + Number(decimal.padEnd(2,'0'));
  if (!Number.isSafeInteger(cents) || cents > 2147483647) throw new Error('Preço acima do limite.');
  return cents;
}
export function reconcileCart(cart, products) {
  const catalog = new Map(products.map(p => [p.id,p]));
  const seen = new Set(); const lines=[]; const changes=[];
  for (const entry of cart) {
    if (!entry || typeof entry.id !== 'string' || seen.has(entry.id)) continue;
    seen.add(entry.id);
    const p=catalog.get(entry.id);
    if (!p || !p.is_published || p.status!=='available' || p.stock<1) { changes.push('Uma peça saiu do acervo disponível.'); continue; }
    const requested=Number.isInteger(entry.quantity)&&entry.quantity>0 ? entry.quantity : 1;
    const quantity=Math.min(requested,p.stock);
    if(quantity!==requested) changes.push(`Quantidade de ${p.name} ajustada ao estoque.`);
    if(entry.price_cents!==undefined && entry.price_cents!==p.price_cents) changes.push(`Preço de ${p.name} atualizado.`);
    lines.push({...p,quantity});
  }
  return {lines,changes,total:lines.reduce((n,p)=>n+p.price_cents*p.quantity,0)};
}
