export const ORDER_LABELS={pending:'Pendente',reserved:'Reservado',completed:'Vendido',cancelled:'Cancelado'};
export const orderCode=id=>String(id).slice(0,8).toUpperCase();
export const orderActions=status=>status==='pending'?['reserve','complete','cancel']:status==='reserved'?['complete','cancel']:[];
export function orderDraft(items,products){const byId=new Map(products.map(p=>[p.id,p]));const seen=new Set();let total=0;const lines=[];
 if(!items.length||items.length>50)throw new Error('Selecione de 1 a 50 peças diferentes.');
 for(const entry of items){const p=byId.get(entry.product_id);if(!p||p.status!=='available')throw new Error('Uma peça não está mais disponível. Atualize o acervo.');if(seen.has(p.id))throw new Error('A peça está repetida no pedido.');seen.add(p.id);if(!Number.isInteger(entry.quantity)||entry.quantity<1||entry.quantity>p.stock)throw new Error(`Confira a quantidade de ${p.name}. Disponível: ${p.stock}.`);lines.push({product_id:p.id,quantity:entry.quantity});total+=p.price_cents*entry.quantity;}
 return {lines,total};
}
export function orderContact(name,phone,notes){name=String(name).trim();phone=String(phone).replace(/\D/g,'');notes=String(notes).trim();if(!name||name.length>160)throw new Error('Informe o nome do cliente (até 160 caracteres).');if(phone&&!/^\d{10,15}$/.test(phone))throw new Error('Informe um telefone com DDD ou deixe em branco.');if(notes.length>3000)throw new Error('Use até 3000 caracteres nas observações.');return {name,phone,notes};}
