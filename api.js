import {SUPABASE_URL,SUPABASE_KEY} from './config.js';
const SESSION_KEY='ioio-admin-session';
let session=null; let refreshing=null;
try { session=JSON.parse(sessionStorage.getItem(SESSION_KEY)||'null'); } catch {}
function remember(value) { session=value; try { value?sessionStorage.setItem(SESSION_KEY,JSON.stringify(value)):sessionStorage.removeItem(SESSION_KEY); } catch {} }
async function request(path,options={},token=null) {
  const response=await fetch(SUPABASE_URL+path,{...options,signal:options.signal||AbortSignal.timeout(20000),headers:{apikey:SUPABASE_KEY,...(token?{Authorization:`Bearer ${token}`} : {}),...options.headers}});
  const text=await response.text(); let data; try{data=text?JSON.parse(text):null;}catch{data=null;}
  if(!response.ok){const error=new Error(response.status===401?'Sessão expirada ou credenciais inválidas.':response.status===403?'Você não tem permissão para esta operação.':data?.message||data?.msg||data?.error_description||'Não foi possível concluir. Tente novamente.');error.status=response.status;error.code=data?.code;throw error;}
  return data;
}
async function token() {
  if(!session?.access_token) throw new Error('Entre novamente no painel.');
  if(session.expires_at>Date.now()/1000+60) return session.access_token;
  if(!refreshing) refreshing=request('/auth/v1/token?grant_type=refresh_token',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({refresh_token:session.refresh_token})}).then(s=>{remember({...s,expires_at:Date.now()/1000+s.expires_in});return s.access_token;}).catch(e=>{remember(null);throw e;}).finally(()=>{refreshing=null;});
  return refreshing;
}
export async function login(email,password){const s=await request('/auth/v1/token?grant_type=password',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password})});remember({...s,expires_at:Date.now()/1000+s.expires_in});}
export async function logout(){try{if(session)await request('/auth/v1/logout',{method:'POST'},await token());}finally{remember(null);}}
export async function requireAdmin(){const t=await token();const user=await request('/auth/v1/user',{},t);const rows=await request('/rest/v1/ioio_admins?select=user_id&user_id=eq.'+encodeURIComponent(user.id),{},t);if(!rows?.length){await logout();throw new Error('Este usuário não está autorizado como administrador.');}return user;}
export function listProducts(){return request('/rest/v1/ioio_products?select=*&is_published=eq.true&order=featured.desc,created_at.desc');}
export async function listAdminProducts(){return request('/rest/v1/ioio_products?select=*&order=created_at.desc',{},await token());}
export async function saveProduct(id,values){return request('/rest/v1/ioio_products'+(id?'?id=eq.'+encodeURIComponent(id):''),{method:id?'PATCH':'POST',headers:{'Content-Type':'application/json',Prefer:'return=representation'},body:JSON.stringify(values)},await token());}
export async function deleteProduct(id){try{return await request('/rest/v1/ioio_products?id=eq.'+encodeURIComponent(id),{method:'DELETE',headers:{Prefer:'return=representation'}},await token());}catch(e){if(e.code==='23503')throw new Error('Esta peça está vinculada a pedidos e não pode ser excluída. Desmarque Publicar na vitrine para ocultá-la.');throw e;}}
export async function uploadPhoto(file){const ext={'image/jpeg':'jpg','image/png':'png','image/webp':'webp'}[file.type];if(!ext||file.size>5242880)throw new Error('Use JPG, PNG ou WebP de até 5 MB.');const path=crypto.randomUUID()+'.'+ext;await request('/storage/v1/object/ioio-products/'+path,{method:'POST',headers:{'Content-Type':file.type,'x-upsert':'false'},body:file},await token());return SUPABASE_URL+'/storage/v1/object/public/ioio-products/'+path;}
export async function removeUploadedPhoto(url){const prefix=SUPABASE_URL+'/storage/v1/object/public/ioio-products/';if(!url.startsWith(prefix))return;await request('/storage/v1/object/ioio-products',{method:'DELETE',headers:{'Content-Type':'application/json'},body:JSON.stringify({prefixes:[url.slice(prefix.length)]})},await token());}


// Pedidos são privados. Escrita ocorre somente por funções transacionais do banco.
export async function listOrders(offset=0){const tail='&order=created_at.desc,id.desc&limit=50&offset='+Math.max(0,Math.trunc(offset));const t=await token();try{return await request('/rest/v1/ioio_orders?select=*,ioio_order_items(*),ioio_payments(id,amount_cents,voided_at)'+tail,{},t);}catch(e){if(e.status!==404&&e.code!=='PGRST200')throw e;return request('/rest/v1/ioio_orders?select=*,ioio_order_items(*)'+tail,{},t);}}
export async function createOrder(values){return request('/rest/v1/rpc/ioio_create_order',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(values)},await token());}
export async function transitionOrder(id,action){return request('/rest/v1/rpc/ioio_transition_order',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({p_order_id:id,p_action:action})},await token());}


// Relatórios leem todas as páginas; não usam a listagem parcial da aba Pedidos.
export async function loadReportPages(path,signal){const pageSize=100,rows=new Map();let offset=0;for(;;){const page=await request(path+`&limit=${pageSize}&offset=${offset}`,{signal},await token());if(!Array.isArray(page))throw new Error('Não foi possível carregar os dados do resumo.');for(const row of page)rows.set(row.id,row);if(page.length<pageSize)return [...rows.values()];offset+=page.length;}}
export async function fetchSalesSummary(range,signal){const dates=`&completed_at=gte.${encodeURIComponent(range.start)}&completed_at=lt.${encodeURIComponent(range.end)}`;const fields='id,status,total_cents,completed_at,ioio_order_items(product_id,product_name,product_size,quantity,unit_price_cents)';const [sales,reservations,products]=await Promise.all([
 loadReportPages('/rest/v1/ioio_orders?select='+fields+'&status=eq.completed'+dates+'&order=completed_at.asc,id.asc',signal),
 loadReportPages('/rest/v1/ioio_orders?select=id,status,ioio_order_items(quantity)&status=eq.reserved&order=id.asc',signal),
 loadReportPages('/rest/v1/ioio_products?select=id,status,stock&status=eq.available&stock=gt.0&order=id.asc',signal)
 ]);return {sales,reservations,products};}


export async function listOrderPayments(id){return loadReportPages('/rest/v1/ioio_payments?select=*&order_id=eq.'+encodeURIComponent(id)+'&order=created_at.asc,id.asc');}
export async function recordPayment(values){return request('/rest/v1/rpc/ioio_record_payment',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(values)},await token());}
export async function voidPayment(id,reason){return request('/rest/v1/rpc/ioio_void_payment',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({p_payment_id:id,p_reason:reason})},await token());}
export async function fetchPaymentSummary(range,signal){const [receipts,orders]=await Promise.all([
 loadReportPages('/rest/v1/ioio_payments?select=id,amount_cents,method,received_on,voided_at&voided_at=is.null&received_on=gte.'+encodeURIComponent(range.from)+'&received_on=lte.'+encodeURIComponent(range.to)+'&order=received_on.asc,id.asc',signal),
 loadReportPages('/rest/v1/ioio_orders?select=id,status,total_cents,ioio_payments(id,amount_cents,voided_at)&status=eq.completed&order=id.asc',signal)
 ]);return {receipts,orders};}


export async function fetchExportData(range,signal){const fields='id,customer_name,customer_phone,notes,status,total_cents,created_at,completed_at,ioio_order_items(*),ioio_payments(id,amount_cents,voided_at)';const [orders,sales,receipts,balances]=await Promise.all([
 loadReportPages('/rest/v1/ioio_orders?select='+fields+'&created_at=gte.'+encodeURIComponent(range.start)+'&created_at=lt.'+encodeURIComponent(range.end)+'&order=created_at.asc,id.asc',signal),
 loadReportPages('/rest/v1/ioio_orders?select='+fields+'&status=eq.completed&completed_at=gte.'+encodeURIComponent(range.start)+'&completed_at=lt.'+encodeURIComponent(range.end)+'&order=completed_at.asc,id.asc',signal),
 loadReportPages('/rest/v1/ioio_payments?select=*,ioio_orders(customer_name,customer_phone)&received_on=gte.'+encodeURIComponent(range.from)+'&received_on=lte.'+encodeURIComponent(range.to)+'&order=received_on.asc,id.asc',signal),
 loadReportPages('/rest/v1/ioio_orders?select=id,customer_name,customer_phone,status,total_cents,completed_at,ioio_payments(id,amount_cents,voided_at)&status=eq.completed&order=id.asc',signal)
 ]);return {orders,sales,receipts,balances};}
